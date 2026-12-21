-- 202612200002_internal_tables_from_live.sql
--
-- جدولان داخليان موجودان على القاعدة الحية ومفيش لهما `create table` في أي ملف
-- في الريبو: backup_stage_rows و push_dispatch_log. من غيرهم بناء قاعدة من الصفر
-- بيفشل عند 202612200004 (أول ملف بينادي backup_stage_rows).
--
-- مسحوبان من الحي بتاريخ 2026-12-21: الأعمدة والأنواع والافتراضيات والقيود
-- والفهارس وRLS والصلاحيات. مفيش أي عمود مخمَّن، ومفيش تريجرز على الجدولين على الحي.
--
-- الترتيب مقصود: بعد 202612200001 (اللي بيعمل backup_restore_jobs صاحب الـFK)
-- وقبل 202612200004.

-- ===== backup_stage_rows =====
create table if not exists public.backup_stage_rows (
  job_id     uuid    not null,
  table_name text    not null,
  row_no     integer not null,
  data       jsonb   not null,
  constraint backup_stage_rows_pkey primary key (job_id, table_name, row_no),
  constraint backup_stage_rows_job_id_fkey foreign key (job_id)
    references public.backup_restore_jobs (id) on delete cascade
);

create index if not exists backup_stage_rows_job_idx
  on public.backup_stage_rows using btree (job_id, table_name);

alter table public.backup_stage_rows enable row level security;

comment on table public.backup_stage_rows is
  'صفوف ملف النسخة قبل التطبيق: الشركة ما بتتلمسش وهي بتترفع. بتتـمسح بعد النجاح، وبتفضل 24 ساعة بعد الفشل عشان إعادة المحاولة.';

-- الصلاحيات زي الحي: postgres (المالك) و service_role بس. مفيش anon ولا authenticated.
revoke all on public.backup_stage_rows from public, anon, authenticated;
grant all on public.backup_stage_rows to service_role;

-- ===== push_dispatch_log =====
create sequence if not exists public.push_dispatch_log_id_seq;

create table if not exists public.push_dispatch_log (
  id              bigint      not null default nextval('public.push_dispatch_log_id_seq'::regclass),
  notification_id uuid,
  company_id      uuid,
  user_id         uuid,
  request_id      bigint,
  state           text        not null default 'queued',
  reason          text,
  status_code     integer,
  response        jsonb,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  constraint push_dispatch_log_pkey primary key (id),
  constraint push_dispatch_log_state_chk check (
    state = any (array['queued'::text, 'ok'::text, 'http_error'::text, 'timeout'::text, 'error'::text, 'skipped'::text])
  )
);

alter sequence public.push_dispatch_log_id_seq owned by public.push_dispatch_log.id;

create index if not exists idx_push_dispatch_log_created
  on public.push_dispatch_log using btree (created_at desc);

create index if not exists idx_push_dispatch_log_queued
  on public.push_dispatch_log using btree (request_id) where (state = 'queued'::text);

alter table public.push_dispatch_log enable row level security;

comment on table public.push_dispatch_log is
  'سجل كل محاولة إرسال push: الحالة والسبب وكود الرد. بيتحدّث من push_dispatch_reconcile() بعد ما pg_net يستقبل الرد.';

-- الصلاحيات زي الحي: postgres (المالك) و service_role بس. مفيش anon ولا authenticated.
revoke all on public.push_dispatch_log from public, anon, authenticated;
grant all on public.push_dispatch_log to service_role;
