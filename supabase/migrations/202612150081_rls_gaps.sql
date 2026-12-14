-- ============================================================================
-- 202612150081_rls_gaps.sql
--
-- مقترح — **مش منفذ**.
--
-- 1) app_releases: الـanon عنده TRUNCATE/INSERT/UPDATE/DELETE. الـTRUNCATE
--    مش بيخضع لRLS أصلًا، فأي حد عنده الـanon key (المنشور في الباكندج) كان
--    يقدر يفضّي جدول الإصدارات. بنسحب الكتابة من anon و public، ونسحب
--    TRUNCATE من authenticated كمان (الكتابة العادية محمية بالـRLS، لكن
--    TRUNCATE لأ). الـSELECT سايبينه زي ما هو.
--
-- 2) loans و payroll: سياسة «Allow all» بـusing true لدور public، فبتفتح
--    الجدولين بالكامل لأي دور عنده grant. بنشيلها. الجدولين إرث (مفيش أي
--    قراءة مباشرة من التطبيق)، والسياسات الباقية عليهم (tenant_isolation،
--    Admins have full access) بتفضل زي ما هي.
--
-- 3) returns: جدول قديم، RLS مفعّل عليه ومفيش عليه أي سياسة (تقرير الإنتاج
--    2026-12-14: policies=0، rows=0)، ومفيش أي قراءة أو كتابة ليه من كود
--    التطبيق. القفل الحالي فعال بالفعل، وبنضيف سحب TRUNCATE للاحتياط لأن
--    TRUNCATE بيتخطى RLS. **قرار محمد المطلوب:** يتشال الجدول نهائيًا ولا
--    يتساب موثّق كإرث؟ الملف مبيشيلوش.
--
-- تصحيح لملاحظة سابقة: attendance_records (2 سياسة)، support_tickets (4)،
-- ticket_replies (3)، operating_expenses (1) — كلهم عليهم سياسات على
-- الإنتاج ومش مكسورين. الجرد اللي كان بيقول إنهم بدون سياسة كان من baseline
-- 2026-12-12، وده كان قديم.
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) app_releases
-- ---------------------------------------------------------------------------
revoke truncate, insert, update, delete on table public.app_releases from anon;
revoke truncate, insert, update, delete on table public.app_releases from public;
revoke truncate on table public.app_releases from authenticated;

-- ---------------------------------------------------------------------------
-- 2) loans / payroll: شيل السياسة المفتوحة
-- ---------------------------------------------------------------------------
drop policy if exists "Allow all" on public.loans;
drop policy if exists "Allow all" on public.payroll;

-- ---------------------------------------------------------------------------
-- 3) returns: سحب TRUNCATE فقط، الجدول مقفول بالفعل بـRLS بدون سياسات
-- ---------------------------------------------------------------------------
revoke truncate on table public.returns from anon;
revoke truncate on table public.returns from authenticated;
revoke truncate on table public.returns from public;

-- ---------------------------------------------------------------------------
-- تحقق داخل نفس المعاملة
-- ---------------------------------------------------------------------------
do $$
declare
  v_left text;
begin
  select string_agg(c.relname || '.' || p.polname, ', ')
    into v_left
    from pg_policy p
    join pg_class c on c.oid = p.polrelid
    join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public'
     and c.relname in ('loans', 'payroll')
     and p.polname = 'Allow all';

  if v_left is not null then
    raise exception 'permissive policy still present: %', v_left;
  end if;

  if has_table_privilege('anon', 'public.app_releases', 'TRUNCATE') then
    raise exception 'anon can still TRUNCATE app_releases';
  end if;

  if has_table_privilege('authenticated', 'public.app_releases', 'TRUNCATE') then
    raise exception 'authenticated can still TRUNCATE app_releases';
  end if;

  if has_table_privilege('authenticated', 'public.returns', 'TRUNCATE') then
    raise exception 'authenticated can still TRUNCATE returns';
  end if;

  raise notice 'rls gaps closed';
end $$;

commit;

-- ---------------------------------------------------------------------------
-- جرد لإعادة التشغيل في أي وقت: جداول عليها RLS بدون أي سياسة
-- ---------------------------------------------------------------------------
--   select c.relname
--     from pg_class c
--     join pg_namespace n on n.oid = c.relnamespace
--    where n.nspname = 'public' and c.relkind = 'r' and c.relrowsecurity
--      and not exists (select 1 from pg_policy p where p.polrelid = c.oid)
--    order by 1;
