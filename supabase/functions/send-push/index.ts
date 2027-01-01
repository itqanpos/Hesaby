// supabase/functions/send-push/index.ts
//
// Sends a push notification for a row in public.notifications.
//
// A row addressed to one person (user_id set) goes to that person's devices.
// A company-wide row (user_id null) fans out to every active member of the
// notification's company who has a device registered.
//
// Wiring (done once, in the Supabase dashboard):
//   Database -> Webhooks -> Create a new hook
//     table: notifications, events: INSERT
//     type: HTTP Request, method POST
//     URL: https://<project-ref>.supabase.co/functions/v1/send-push
//   The trigger public.notify_send_push() posts here with
//   Authorization: Bearer <push_dispatch_secret>, and this function verifies it
//   through public.push_verify_token() before reading the body.
//   `verify_jwt = false` is set for this function in supabase/config.toml: the
//   database cannot mint a JWT, and the platform's default JWT check accepts
//   the public anon key.
//
// Required secret:
//   FCM_SERVICE_ACCOUNT  the whole Firebase service account JSON, one line
//
// SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are provided by the runtime.
//
// The function accepts either a database webhook payload
// ({ type, table, record }) or {"notification_id": "..."} for a manual retry.

import { serve } from "https://deno.land/std@0.224.0/http/server.ts";
import { createClient, SupabaseClient } from "https://esm.sh/@supabase/supabase-js@2.45.0";

/// Verified-token cache: sha256(token) -> ok, one minute. Good tokens only.
const tokenCache = new Map<string, { ok: boolean; at: number }>();
const TOKEN_CACHE_MS = 60_000;

async function sha256Hex(text: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

interface ServiceAccount {
  project_id: string;
  client_email: string;
  private_key: string;
}

interface NotificationRow {
  id: string;
  user_id: string | null;
  company_id: string | null;
  title: string;
  body: string | null;
  route: string | null;
  type: string;
  severity: string;
  // التطبيق اللي الإشعار بيخصه (hesaby / rep). null = التطبيقين.
  app?: string | null;
}

interface DeviceToken {
  id: string;
  token: string;
  platform: string;
  app: string;
  user_id?: string | null;
}

const SCOPES = "https://www.googleapis.com/auth/firebase.messaging";

/// A company-wide alert fans out to every active member. These caps keep one
/// runaway company from turning a single insert into thousands of FCM calls
/// (and past the edge runtime's wall clock).
const MAX_MEMBERS = 500;
const MAX_TOKENS = 1000;
const TOKEN_URL = "https://oauth2.googleapis.com/token";

let cachedToken: { value: string; expiresAt: number } | null = null;

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

function base64Url(bytes: Uint8Array): string {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function base64UrlText(text: string): string {
  return base64Url(new TextEncoder().encode(text));
}

function privateKeyDer(pem: string): Uint8Array {
  const body = pem
    .replace(/-----BEGIN PRIVATE KEY-----/, "")
    .replace(/-----END PRIVATE KEY-----/, "")
    .replace(/\s+/g, "");
  const raw = atob(body);
  const bytes = new Uint8Array(raw.length);
  for (let i = 0; i < raw.length; i++) bytes[i] = raw.charCodeAt(i);
  return bytes;
}

/// Exchanges the service account for a short-lived OAuth access token.
async function accessToken(account: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cachedToken && cachedToken.expiresAt > now + 60) return cachedToken.value;

  const header = base64UrlText(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claim = base64UrlText(
    JSON.stringify({
      iss: account.client_email,
      scope: SCOPES,
      aud: TOKEN_URL,
      iat: now,
      exp: now + 3600,
    }),
  );
  const unsigned = `${header}.${claim}`;

  const key = await crypto.subtle.importKey(
    "pkcs8",
    privateKeyDer(account.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = new Uint8Array(
    await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(unsigned)),
  );

  const response = await fetch(TOKEN_URL, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: `${unsigned}.${base64Url(signature)}`,
    }),
  });

  if (!response.ok) {
    throw new Error(`Google token exchange failed: ${response.status} ${await response.text()}`);
  }

  const payload = await response.json() as { access_token: string; expires_in: number };
  cachedToken = {
    value: payload.access_token,
    expiresAt: now + (payload.expires_in ?? 3600),
  };
  return cachedToken.value;
}

/// Where a web token's site lives.
///
/// FCM wants an absolute URL in `webpush.fcm_options.link`: a relative one is
/// rejected outright, which is why a web push can look "sent" on the server and
/// never arrive. The two apps are hosted on different origins and share this
/// function, so the token's app decides.
function siteOrigin(app: string): string {
  if (app === "rep") return "https://hesabi-rep.pages.dev";
  return "https://hesaby.pages.dev";
}

/// How many alerts the recipient still has unread, which is the number the
/// phone shows on the app icon while the app is closed.
///
/// The count has to come from the database: the service worker cannot read it,
/// and incrementing a number it cannot see would drift away from the badge the
/// app itself shows. `push_badge_count` is the service-role twin of the app's
/// `my_unread_notification_count`. When it is missing or fails, the push still
/// goes out without a badge: a wrong number on the icon is worse than none.
async function badgeCount(
  client: SupabaseClient,
  userId: string | null | undefined,
  companyId: string | null,
): Promise<number | null> {
  if (!userId) return null;
  const { data, error } = await client.rpc("push_badge_count", {
    p_user_id: userId,
    p_company_id: companyId,
  });
  if (error) {
    console.error(`badge count unavailable: ${error.message}`);
    return null;
  }
  const value = typeof data === "number" ? data : Number(data);
  return Number.isFinite(value) && value >= 0 ? value : null;
}

/// Builds the FCM v1 message for one device.
function message(
  projectId: string,
  token: DeviceToken,
  row: NotificationRow,
  badge: number | null,
) {
  const route = row.route ?? "";
  return {
    message: {
      token: token.token,
      notification: { title: row.title, body: row.body ?? "" },
      data: {
        notification_id: row.id,
        route,
        type: row.type,
        severity: row.severity,
        // FCM only accepts string values here; the service worker turns it back
        // into a number for the icon badge.
        ...(badge === null ? {} : { badge: String(badge) }),
      },
      android: {
        priority: "high",
        // Must match alertsChannelId in the app
        // (lib/core/push/platform/notification_channel_io.dart). The channel
        // is created at app startup with importance high and the device's
        // default sound; Android ignores the sound here and uses the
        // channel's settings, so both halves have to agree.
        notification: { channel_id: "hesaby_alerts", sound: "default" },
      },
      webpush: {
        // Absolute, or FCM rejects the whole message.
        fcm_options: {
          link: route
            ? `${siteOrigin(token.app)}/${route.replace(/^\/+/, "")}`
            : `${siteOrigin(token.app)}/`,
        },
        notification: {
          icon: `${siteOrigin(token.app)}/icons/notification-icon-192.png`,
        },
      },
    },
  };
}

serve(async (request: Request): Promise<Response> => {
  if (request.method !== "POST") return json({ error: "method not allowed" }, 405);

  // Shared-secret guard, before anything else is read. The secret lives in
  // Vault and is compared there by public.push_verify_token(); this function
  // never holds it. Only a hash of a good token is kept, for one minute, so a
  // stranger hitting this public URL cannot make us ask the database to
  // decrypt the secret on every request, and cannot grow the cache either.
  // Worst case a revoked token keeps working for 60 seconds.
  const presented = (request.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "").trim();
  if (!presented) return json({ error: "unauthorized" }, 401);

  const tokenHash = await sha256Hex(presented);
  const cached = tokenCache.get(tokenHash);
  const fresh = cached != null && Date.now() - cached.at < TOKEN_CACHE_MS;

  if (!fresh) {
    const verifier = createClient(
      Deno.env.get("SUPABASE_URL") ?? "",
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
      { auth: { persistSession: false } },
    );
    const { data: verified, error: verifyError } = await verifier.rpc("push_verify_token", {
      p_token: presented,
    });
    if (verifyError) {
      return json({ error: `could not verify the dispatch token: ${verifyError.message}` }, 500);
    }
    if (verified === true) {
      if (tokenCache.size > 8) tokenCache.clear();
      tokenCache.set(tokenHash, { ok: true, at: Date.now() });
    } else {
      return json({ error: "unauthorized" }, 401);
    }
  }

  const raw = await request.text();
  if (!raw) return json({ error: "empty body" }, 400);

  let body: Record<string, unknown>;
  try {
    body = JSON.parse(raw);
  } catch {
    return json({ error: "invalid json" }, 400);
  }

  const record = (body.record ?? null) as NotificationRow | null;
  const notificationId = (record?.id ?? body.notification_id ?? null) as string | null;
  if (!notificationId) return json({ error: "no notification id" }, 400);

  const accountRaw = Deno.env.get("FCM_SERVICE_ACCOUNT");
  if (!accountRaw) return json({ error: "FCM_SERVICE_ACCOUNT is not set" }, 500);

  let account: ServiceAccount;
  try {
    account = JSON.parse(accountRaw) as ServiceAccount;
  } catch {
    return json({ error: "FCM_SERVICE_ACCOUNT is not valid json" }, 500);
  }

  const client: SupabaseClient = createClient(
    Deno.env.get("SUPABASE_URL") ?? "",
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
    { auth: { persistSession: false } },
  );

  // The webhook carries the row, but a manual retry carries only the id, so
  // read the row when the payload does not have one.
  let row = record;
  if (!row) {
    const { data, error } = await client
      .from("notifications")
      .select("id, user_id, company_id, title, body, route, type, severity, app")
      .eq("id", notificationId)
      .maybeSingle();
    if (error) return json({ error: `could not read notification: ${error.message}` }, 500);
    row = data as NotificationRow | null;
  }

  if (!row) return json({ error: "notification not found" }, 404);

  // Who should hear about this row:
  //   * a row with user_id is addressed to that one person;
  //   * a company-wide row (user_id null) is news for the whole company, so it
  //     goes to every active member with a device registered.
  let userIds: string[];
  if (row.user_id) {
    userIds = [row.user_id];
  } else {
    if (!row.company_id) {
      return json({ skipped: "notification has neither user nor company" });
    }
    const { data: members, error: memberError } = await client
      .from("company_members")
      .select("user_id")
      .eq("company_id", row.company_id)
      .eq("is_active", true)
      .limit(MAX_MEMBERS);
    if (memberError) {
      return json({ error: `could not read company members: ${memberError.message}` }, 500);
    }
    // One person may appear twice (a re-added membership); the set keeps the
    // fan-out to one entry per user.
    const memberRows = (members ?? []) as { user_id: string }[];
    userIds = [...new Set(memberRows.map((member) => member.user_id))];
  }
  if (userIds.length === 0) return json({ skipped: "nobody to notify" });

  const { data: tokens, error: tokenError } = await client
    .from("device_tokens")
    .select("id, token, platform, app, user_id")
    .in("user_id", userIds)
    .limit(MAX_TOKENS);
  if (tokenError) return json({ error: `could not read tokens: ${tokenError.message}` }, 500);

  // The same phone can be registered under two accounts (an owner who also
  // works as a rep), so dedupe on the token itself, not the row id.
  const byToken = new Map<string, DeviceToken>();
  for (const device of (tokens ?? []) as DeviceToken[]) {
    if (!byToken.has(device.token)) byToken.set(device.token, device);
  }
  // إشعار كل تطبيق بيروح لأجهزة التطبيق ده بس.
  //
  // حسابي وتطبيق المندوب على نفس القاعدة ونفس جدول الإشعارات، ومن غير
  // الفلتر ده إشعار تحديث حسابي بيوصل على موبايل المندوب ويفتحله لينك
  // حسابي. التوكن اللي مالوش `app` اتسجل قبل وجود تطبيق المندوب، فبيتحسب
  // حسابي.
  const notificationApp = row.app ?? null;
  const devices = [...byToken.values()].filter((device) =>
    notificationApp === null ? true : (device.app ?? "hesaby") === notificationApp,
  );
  if (devices.length === 0) {
    return json({
      sent: 0,
      failed: 0,
      recipients: userIds.length,
      reason: notificationApp === null ? "no devices" : `no ${notificationApp} devices`,
    });
  }

  let access: string;
  try {
    access = await accessToken(account);
  } catch (error) {
    return json({ error: String(error) }, 500);
  }

  const endpoint = `https://fcm.googleapis.com/v1/projects/${account.project_id}/messages:send`;
  const stale: string[] = [];
  let sent = 0;
  let failed = 0;

  // One count per person per company, not per device: a phone and a tablet on
  // the same account share the number.
  const badges = new Map<string, number | null>();

  for (const device of devices) {
    const recipient = device.user_id ?? row.user_id;
    const badgeKey = `${recipient ?? ""}|${row.company_id ?? ""}`;
    if (!badges.has(badgeKey)) {
      badges.set(badgeKey, await badgeCount(client, recipient, row.company_id));
    }
    const response = await fetch(endpoint, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${access}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify(
        message(account.project_id, device, row, badges.get(badgeKey) ?? null),
      ),
    });

    if (response.ok) {
      sent += 1;
      continue;
    }

    const text = await response.text();
    failed += 1;
    // A token that FCM no longer knows is dead weight: drop it so the next
    // send does not wait on it again.
    if (response.status === 404 || text.includes("UNREGISTERED") || text.includes("INVALID_ARGUMENT")) {
      stale.push(device.id);
    }
    console.error(`push failed for token ${device.id}: ${response.status} ${text}`);
  }

  if (stale.length > 0) {
    await client.from("device_tokens").delete().in("id", stale);
  }

  return json({
    sent,
    failed,
    removed: stale.length,
    devices: devices.length,
    recipients: userIds.length,
  });
});
