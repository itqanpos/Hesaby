// supabase/functions/invoice-scan/index.ts
//
// قراءة فاتورة مورد من صورة: التطبيق يبعت صورة، والدالة تنادي Gemini
// وترجّع JSON بنفس شكل محرّك القراءة.
//
// المفتاح هنا فقط: `GEMINI_API_KEY` في أسرار الدالة (Deno.env). مفيش مفتاح
// في التطبيق ولا في الريبو، عشان أي مفتاح في بيلد الويب/APK بيتقرا.
//
// حدود الاستهلاك:
//   • أقصى حجم صورة 4 ميجا بايت (base64 بعد الفك).
//   • أقصى 20 قراءة في الدقيقة لكل مستخدم.
//   • fallback بين موديلين لو الأساسي رجّع 503/429.

import { serve } from "https://deno.land/std@0.224.0/http/server.ts";
import { createClient, SupabaseClient } from "https://esm.sh/@supabase/supabase-js@2.45.0";

const corsHeaders: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

/** أقصى حجم صورة مقبول (بعد فك base64). */
const MAX_IMAGE_BYTES = 4 * 1024 * 1024;

/** أقصى عدد قراءات في الدقيقة للمستخدم الواحد. */
const MAX_CALLS_PER_MINUTE = 20;

/**
 * ترتيب الموديلات: الأخف/الأسرع أولًا لأنه أقل عرضة لـ503 وقت الزحمة،
 * والثقيل يبقى بديل لو الأخف رجّع خطأ.
 */
const MODELS = ["gemini-3.5-flash-lite", "gemini-3.8-flash"];

/**
 * ميزانية الوقت الكلية للقراءة. المستخدم واقف مستني على شاشة فيها عدّاد
 * ثواني، فالسقف ~٢٥ ثانية، وأي نداء بياخد أقصى ما تسمح بيه الميزانية.
 */
const TOTAL_BUDGET_MS = 24_000;

/** أقصى وقت لنداء موديل واحد. */
const PER_MODEL_MS = 11_000;

const INSTRUCTION = `أنت تقرأ فاتورة مورد مطبوعة أو مكتوبة بخط اليد وتُرجع JSON فقط.
أرجع الكائن بهذا الشكل بالضبط:
{
  "supplier_name": {"value": string|null, "confidence": 0..1},
  "invoice_number": {"value": string|null, "confidence": 0..1},
  "date": {"value": "YYYY-MM-DD"|null, "confidence": 0..1},
  "lines": [{"name": string, "quantity": number, "unit_cost": number, "confidence": 0..1}],
  "printed_total": {"value": number|null, "confidence": 0..1},
  "printed_tax": {"value": number|null, "confidence": 0..1},
  "printed_discount": {"value": number|null, "confidence": 0..1}
}
قواعد: الأرقام بدون فواصل آلاف وبدون عملة. لا تخترع صنفًا ولا رقمًا غير ظاهر.
printed_discount هو مبلغ الخصم المطبوع على الفاتورة كرقم موجب، و0 لو مفيش خصم.
printed_total هو الإجمالي النهائي المطبوع بعد الخصم والضريبة.
لو الحقل غير واضح حط value = null و confidence منخفضة. confidence تعبّر عن يقينك الحقيقي.`;

interface ScanRequest {
  image_base64?: string;
  mime_type?: string;
}

function cleanBase64(value: string): string {
  return value.replace(/^data:[^;]+;base64,/, "").trim();
}

function base64ToBytes(base64: string): Uint8Array {
  const binary = atob(base64);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  return bytes;
}

/** ينادي موديل واحد ويرجّع نص الرد. */
async function callModel(
  apiKey: string,
  model: string,
  imageBase64: string,
  mimeType: string,
  timeoutMs: number,
): Promise<{ text: string; status: number }> {
  const url =
    `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`;
  const response = await fetch(url, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "x-goog-api-key": apiKey,
    },
    // مهلة صارمة: من غيرها النداء ممكن يعلّق دقيقتين والمستخدم واقف.
    signal: AbortSignal.timeout(timeoutMs),
    body: JSON.stringify({
      contents: [{
        parts: [
          { text: INSTRUCTION },
          { inline_data: { mime_type: mimeType, data: imageBase64 } },
        ],
      }],
      generationConfig: { temperature: 0, responseMimeType: "application/json" },
    }),
  });

  if (!response.ok) {
    return { text: "", status: response.status };
  }

  const payload = await response.json();
  const text = payload?.candidates?.[0]?.content?.parts?.[0]?.text ?? "";
  return { text, status: 200 };
}

serve(async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const authHeader = req.headers.get("Authorization");
  if (!authHeader) return json({ error: "Missing Authorization header" }, 401);

  const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
  const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY")!;
  const GEMINI_API_KEY = Deno.env.get("GEMINI_API_KEY");

  // المستخدم لازم يكون داخل بجلسة صحيحة — الدالة مش مفتوحة للعالم.
  const userClient: SupabaseClient = createClient(SUPABASE_URL, ANON_KEY, {
    global: { headers: { Authorization: authHeader } },
    auth: { persistSession: false },
  });
  const { data: userData, error: userError } = await userClient.auth.getUser();
  if (userError || !userData?.user) return json({ error: "Unauthorized" }, 401);
  const userId = userData.user.id;

  // المفتاح مش متظبّط → التطبيق بيعرض الرسالة الهادية.
  if (!GEMINI_API_KEY) {
    console.error("GEMINI_API_KEY is not set for invoice-scan");
    return json({ ok: false, error: "not_configured" }, 503);
  }

  let body: ScanRequest;
  try {
    body = await req.json();
  } catch {
    return json({ ok: false, error: "bad_json" }, 400);
  }

  const raw = typeof body.image_base64 === "string" ? cleanBase64(body.image_base64) : "";
  if (!raw) return json({ ok: false, error: "missing_image" }, 400);

  const bytes = base64ToBytes(raw);
  if (bytes.length === 0) return json({ ok: false, error: "empty_image" }, 400);
  if (bytes.length > MAX_IMAGE_BYTES) return json({ ok: false, error: "image_too_large" }, 413);

  const mimeType = typeof body.mime_type === "string" && body.mime_type.startsWith("image/")
    ? body.mime_type
    : "image/jpeg";

  // حد الاستهلاك لكل مستخدم — العد من جدول القراءات.
  const admin: SupabaseClient = createClient(SUPABASE_URL, SERVICE_ROLE_KEY, {
    auth: { persistSession: false },
  });
  const since = new Date(Date.now() - 60_000).toISOString();
  const { count, error: countError } = await admin
    .from("invoice_scan_calls")
    .select("id", { count: "exact", head: true })
    .eq("user_id", userId)
    .gte("created_at", since);

  if (countError) {
    // لو الجدول مش موجود بنكمل من غير حد — القراءة أهم من العد.
    console.error("invoice_scan_calls count failed:", countError.message);
  } else if ((count ?? 0) >= MAX_CALLS_PER_MINUTE) {
    return json({ ok: false, error: "rate_limited" }, 429);
  }

  await admin.from("invoice_scan_calls").insert({ user_id: userId });

  // محاولة أولى على الموديلين، ومحاولة تانية واحدة بس لو فيه وقت متبقّي.
  // السقف الكلي ٢٤ ثانية، والنداء الواحد ١١ ثانية.
  const deadline = Date.now() + TOTAL_BUDGET_MS;
  let lastStatus = 0;
  let text = "";
  for (let pass = 0; pass < 2 && !text; pass++) {
    for (const model of MODELS) {
      const remaining = deadline - Date.now();
      if (remaining < 3_000) break;
      try {
        const result = await callModel(
          GEMINI_API_KEY,
          model,
          raw,
          mimeType,
          Math.min(PER_MODEL_MS, remaining),
        );
        lastStatus = result.status;
        if (result.status === 200 && result.text.trim().length > 0) {
          text = result.text;
          break;
        }
        // 400/401/403 مش هتتحسن بإعادة المحاولة.
        if (result.status === 400 || result.status === 401 || result.status === 403) {
          return json({ ok: false, error: "unreadable", status: result.status }, 422);
        }
      } catch (e) {
        console.error(`invoice-scan model ${model} pass ${pass} threw:`, e);
        lastStatus = 504;
      }
    }
  }

  if (!text) {
    return json({ ok: false, error: "unreadable", status: lastStatus }, 422);
  }

  let invoice: unknown;
  try {
    invoice = JSON.parse(text);
  } catch {
    // بعض الردود بتيجي ملفوفة في ```json.
    const match = text.match(/\{[\s\S]*\}/);
    if (!match) return json({ ok: false, error: "unreadable" }, 422);
    try {
      invoice = JSON.parse(match[0]);
    } catch {
      return json({ ok: false, error: "unreadable" }, 422);
    }
  }

  return json({ ok: true, invoice });
});
