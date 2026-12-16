-- ============================================================================
-- 202612150121_create_operating_expenses.sql
--
-- بند (10) من مراجعة الأمان: جدول موجود على الإنتاج ومش موجود في
-- `supabase/migrations`. الملف ده بيسجّله زي ما هو على الإنتاج.
--
-- المصدر: baseline الإنتاج (2026-12-12) المأخوذ من الكتالوج مباشرة —
-- CREATE TABLE + الـPK + الـFK + RLS + السياسة الوحيدة، منقولين بالحرف.
--
-- ⚠ ملاحظة أمنية متسجّلة، ومش متصلحة هنا لأن تصليحها بيغيّر سلوك:
--   الجدول **مفيهوش `company_id`** خالص، وسياسته الوحيدة بتسمح لمالك المنصة
--   (`profiles.is_platform_admin`) بس. يعني:
--     * مفيش أي عزل بين الشركات — لأنه أصلاً مش مربوط بشركة.
--     * أي مستخدم عادي مش platform admin مش قادر يقرا أو يكتب صف واحد.
--   الشكل ده يبان جدول تشغيلي داخلي للـSaaS نفسه، مش مصروفات شركة. لو
--   المقصود إنه مصروفات تشغيل لكل شركة، فده تغيير schema + backfill + قرار
--   محمد، وبيتنقل لتذكرة لوحده.
--
-- التشغيل: مرجعي — الـDB agent هو اللي بينفذ.
-- ============================================================================

begin;

create table if not exists public.operating_expenses (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  amount numeric not null,
  category text not null,
  expense_date date default current_date,
  notes text,
  created_by uuid,
  created_at timestamptz default now()
);

alter table public.operating_expenses
  drop constraint if exists operating_expenses_created_by_fkey;
alter table public.operating_expenses
  add constraint operating_expenses_created_by_fkey
  foreign key (created_by) references auth.users(id);

alter table public.operating_expenses enable row level security;

drop policy if exists "Admin full access on expenses" on public.operating_expenses;
create policy "Admin full access on expenses"
  on public.operating_expenses as permissive for all to public
  using (
    exists (
      select 1
        from public.profiles
       where profiles.user_id = auth.uid()
         and profiles.is_platform_admin = true
    )
  );

-- ---------------------------------------------------------------------------
-- تحقق داخل نفس المعاملة
-- ---------------------------------------------------------------------------
do $$
declare
  v_policies int;
begin
  if to_regclass('public.operating_expenses') is null then
    raise exception 'operating_expenses was not created';
  end if;

  if not (select relrowsecurity from pg_class where oid = 'public.operating_expenses'::regclass) then
    raise exception 'RLS is not enabled on operating_expenses';
  end if;

  select count(*) into v_policies
    from pg_policies
   where schemaname = 'public' and tablename = 'operating_expenses';
  if v_policies <> 1 then
    raise exception 'expected 1 policy on operating_expenses, found %', v_policies;
  end if;

  if exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'operating_expenses'
       and column_name = 'company_id'
  ) then
    raise exception 'operating_expenses now has company_id — update this note and the policy';
  end if;

  raise notice 'operating_expenses is in place';
end $$;

commit;
