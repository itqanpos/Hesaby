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
//     header: Authorization: Bearer <service role key>
//
// The service role key in that header is what the edge runtime verifies, so
// the function needs no secret of its own beyond the Firebase credentials.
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
  if (app === "rep") return "https://itqanpos.github.io/hesabi_sales_rep";
  return "https://hesaby.pages.dev";
}

/// `notifications.route` → المسار الداخلي في كل تطبيق.
///
/// نفس الخريطة في `lib/core/push/notification_routes.dart` في الريبوهين.
/// التطبيقين مساراتهم مختلفة (المندوب عنده وردية وتحصيل، لوحة التحكم عندها
/// مخزون واشتراك)، فالمفتاح الواحد بيدي مسارين. أي قيمة مش معروفة بتروح
/// لصفحة الإشعارات — المستخدم يشوف الإشعار اللي داس عليه بدل شاشة غلط.
const NOTIFICATION_PATHS: Record<string, Record<string, string>> = {
  hesaby: {
    inventory: "/inventory",
    sales: "/sales",
    "custody-requests": "/custody/requests",
    custody: "/custody/me",
    subscription: "/subscription",
    release: "/notifications",
  },
  rep: {
    inventory: "/custody",
    sales: "/sales",
    "custody-requests": "/custody",
    custody: "/custody",
    subscription: "/settings",
    shift: "/shifts",
    collections: "/collections",
    release: "/notifications",
  },
};

function pathFor(route: string | null, app: string): string {
  const map = NOTIFICATION_PATHS[app === "rep" ? "rep" : "hesaby"];
  return map[(route ?? "").trim()] ?? "/notifications";
}

/// لينك كامل لضغطة الإشعار.
///
/// التطبيقين hash-routed (`/#/inventory`)، فلينك `/inventory` بيفتح الرئيسية
/// بدل الشاشة المطلوبة.
function deepLink(app: string, route: string | null): string {
  return `${siteOrigin(app)}/#${pathFor(route, app)}`;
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
        // اللينك كامل ومحسوب هنا، فالـservice worker مايحلّش مسار غلط.
        url: deepLink(token.app, route),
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
          link: deepLink(token.app, route),
        },
        notification: {
          icon: `${siteOrigin(token.app)}/icons/Icon-192.png`,
        },
      },
    },
  };
}

serve(async (request: Request): Promise<Response> => {
  if (request.method !== "POST") return json({ error: "method not allowed" }, 405);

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
      .select("id, user_id, company_id, title, body, route, type, severity")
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
  const devices = [...byToken.values()];
  if (devices.length === 0) {
    return json({ sent: 0, failed: 0, recipients: userIds.length, reason: "no devices" });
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
