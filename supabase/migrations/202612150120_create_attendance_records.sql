-- ============================================================================
-- 202612150120_create_attendance_records.sql
--
-- بند (10) من مراجعة الأمان: جداول موجودة على الإنتاج ومش موجودة في
-- `supabase/migrations`، فأي install جديد بيطلع ناقص. الملف ده بيسجّل
-- `attendance_records` زي ما هي على الإنتاج.
--
-- المصدر: baseline الإنتاج (2026-12-12) المأخوذ من الكتالوج مباشرة —
-- CREATE TABLE + القيود + الـFKs + التريجر + RLS + السياستين، منقولة بالحرف.
--
-- اللي الملف ده بيعمله: يعمل الجدول وملحقاته على قاعدة فاضية.
-- اللي مش بيمسّه: مفيش أي دالة أو تقرير بيتغيّر. الدوال اللي بتقرا الجدول
-- موجودة في migrations تانية.
--
-- ملاحظة متسجّلة (مش متصلحة هنا): السياستين بشكل 2026-06 القديم — subquery
-- على `company_members` + `role in (owner, manager)` — ومش بتستخدم
-- `has_permission`. توحيدهم مع 078/092 بيغيّر سلوك صلاحيات، فمحتاج قرار لوحده.
--
-- التشغيل: مرجعي — الـDB agent هو اللي بينفذ.
-- ============================================================================

begin;

create table if not exists public.attendance_records (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null,
  employee_id uuid not null,
  date date not null,
  status text not null default 'present',
  check_in_time timestamptz,
  check_out_time timestamptz,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint attendance_records_company_id_employee_id_date_key
    unique (company_id, employee_id, date),
  constraint attendance_records_status_check
    check (status in ('present', 'absent', 'late', 'leave'))
);

alter table public.attendance_records
  drop constraint if exists attendance_records_company_id_fkey;
alter table public.attendance_records
  add constraint attendance_records_company_id_fkey
  foreign key (company_id) references public.companies(id) on delete cascade;

alter table public.attendance_records
  drop constraint if exists attendance_records_employee_id_fkey;
alter table public.attendance_records
  add constraint attendance_records_employee_id_fkey
  foreign key (employee_id) references public.employees(id) on delete cascade;

drop trigger if exists set_attendance_updated_at on public.attendance_records;
create trigger set_attendance_updated_at
before update on public.attendance_records
for each row execute function public.set_updated_at();

alter table public.attendance_records enable row level security;

drop policy if exists "Allow read for company members" on public.attendance_records;
create policy "Allow read for company members"
  on public.attendance_records as permissive for select to public
  using (
    company_id in (
      select company_members.company_id
        from public.company_members
       where company_members.user_id = auth.uid()
    )
  );

drop policy if exists "Allow write for company managers" on public.attendance_records;
create policy "Allow write for company managers"
  on public.attendance_records as permissive for all to public
  using (
    company_id in (
      select company_members.company_id
        from public.company_members
       where company_members.user_id = auth.uid()
         and company_members.role = any (array['owner'::text, 'manager'::text])
    )
  );

-- ---------------------------------------------------------------------------
-- تحقق داخل نفس المعاملة
-- ---------------------------------------------------------------------------
do $$
declare
  v_policies int;
begin
  if to_regclass('public.attendance_records') is null then
    raise exception 'attendance_records was not created';
  end if;

  if not (select relrowsecurity from pg_class where oid = 'public.attendance_records'::regclass) then
    raise exception 'RLS is not enabled on attendance_records';
  end if;

  select count(*) into v_policies
    from pg_policies
   where schemaname = 'public' and tablename = 'attendance_records';
  if v_policies <> 2 then
    raise exception 'expected 2 policies on attendance_records, found %', v_policies;
  end if;

  if not exists (
    select 1 from pg_trigger
     where tgname = 'set_attendance_updated_at'
       and tgrelid = 'public.attendance_records'::regclass
  ) then
    raise exception 'updated_at trigger is missing on attendance_records';
  end if;

  raise notice 'attendance_records is in place';
end $$;

commit;
