-- 202612240003_invoice_scan_calls.sql
--
-- عدّاد استهلاك قراءة الفواتير: صف لكل نداء، والـEdge Function
-- (`invoice-scan`) بتعدّ صفوف آخر دقيقة لكل مستخدم قبل ما تنادي Gemini.
--
-- ليه جدول وليه مش عدّاد في الذاكرة: الدالة بتشتغل في نسخ متعددة، والعدّاد
-- في الذاكرة بيتصفّر مع كل نسخة باردة، فمايمنعش استهلاك حقيقي.
--
-- مفيش وصول من التطبيق: RLS مقفولة، والقراءة/الكتابة بس بمفتاح الخدمة
-- (service role) من داخل الدالة.

create table if not exists public.invoice_scan_calls (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);

create index if not exists invoice_scan_calls_user_created_idx
  on public.invoice_scan_calls (user_id, created_at desc);

alter table public.invoice_scan_calls enable row level security;

-- مفيش سياسة = مفيش وصول للعميل. الخدمة بتتخطى RLS بمفتاح الخدمة.
revoke all on public.invoice_scan_calls from anon, authenticated;

comment on table public.invoice_scan_calls is
  'عدّاد استهلاك قراءة الفواتير (Edge Function invoice-scan) — بمفتاح الخدمة فقط.';
