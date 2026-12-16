-- ============================================================================
-- Migration : 202612160810_adopt_live_state.sql
-- Purpose   : **adopt live state** — تسجيل حالة الإنتاج كما هي بالحرف.
--
--             `guard_sale_permissions` والتريجر `aa_sales_permission_guard`
--             وسياسة `treasuries_write` موجودين على اللايف وشغالين، ومش
--             موجودين في أي ميجريشن من 140. يعني الريبو مش قادر يبني قاعدة
--             مطابقة للبرودكشن، وأي حد يقرا الميجريشنز مش هيشوف الحماية
--             الفعلية للفواتير.
--
--             الميجريشن دي **نسخ أمين، مش تحسين**. مفيش أي تغيير في السلوك،
--             ومفيش لمس لأي كائن تاني. أي تعديل على أي تعريف هنا لازم يكون
--             في **ميجريشن تانية منفصلة** — ممنوع تعدّل الملف ده بعد كده.
--
-- Source    : pg_get_functiondef / pg_get_triggerdef / pg_policies من اللايف
--             (Supabase project emvqitmpdkkuyjzegyxf)، 2026-12-16.
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) guard_sale_permissions — جسم اللايف بالحرف، بما فيه تعليقاته.
--    SECURITY DEFINER + search_path ثابت زي ما هما على اللايف.
-- ---------------------------------------------------------------------------
create or replace function public.guard_sale_permissions()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public', 'auth'
as $function$
declare
  v_company      uuid;
  v_created_here boolean;
begin
  v_company := new.company_id;

  -- خدمة أو سكربت أو ترحيل: مفيش هوية JWT، مش شغلنا.
  if auth.uid() is null then
    return new;
  end if;

  -- مش عضو نشط: RLS أو حارس الـRPC هو اللي بيحكم.
  if not public.is_company_member(v_company) then
    return new;
  end if;

  -- INSERT: الفحص في سياسة الجدول (sales.create). التريجر بيسجّل بس إن الصف
  -- اتولد في المعاملة دي، عشان تحديث paid_amount اللي create_sale_draft
  -- بيعمله بعد الإدخال مباشرةً يتفهم كجزء من الإنشاء مش كتعديل مسودة.
  if tg_op = 'INSERT' then
    perform set_config('app.sale_created_here', new.id::text, true);
    return new;
  end if;

  -- ------------------------------------------------------------------ UPDATE
  if new.status is distinct from old.status then
    if new.status = 'confirmed' and old.status = 'draft' then
      if not public.has_permission(v_company, 'sales.confirm') then
        raise exception 'تأكيد الفواتير مسحوب من حسابك (sales.confirm). كلّم صاحب الشركة.'
          using errcode = '42501';
      end if;
    elsif new.status = 'cancelled' and old.status = 'confirmed' then
      if not public.has_permission(v_company, 'sales.cancel') then
        raise exception 'إلغاء فاتورة مؤكدة مسحوب من حسابك (sales.cancel). كلّم صاحب الشركة.'
          using errcode = '42501';
      end if;
    elsif new.status = 'cancelled' and old.status = 'draft' then
      if not public.has_permission(v_company, 'sales.delete') then
        raise exception 'مسح مسودة فاتورة مسحوب من حسابك (sales.delete). كلّم صاحب الشركة.'
          using errcode = '42501';
      end if;
    end if;
    -- أي انتقال تاني بيرفضه trg_sales_apply_status_change برسالته هو.
    return new;
  end if;

  -- أي تعديل من غير تغيير حالة = تعديل فاتورة → sales.edit. ده نفس اللي
  -- سياسة sales.update على اللايف كانت بتفرضه، فمفيش أي توسيع.
  -- الاستثناء الوحيد: التحديثات اللي بتحصل في نفس معاملة إنشاء الفاتورة
  -- (paid_amount اللي create_sale_draft بيزامنه، وإعادة حساب الإجماليات من
  -- بنود لسه بتتكتب).
  v_created_here :=
    coalesce(current_setting('app.sale_created_here', true), '') = old.id::text;
  if not v_created_here
     and not public.has_permission(v_company, 'sales.edit') then
    raise exception 'تعديل فاتورة مسحوب من حسابك (sales.edit). كلّم صاحب الشركة.'
      using errcode = '42501';
  end if;

  return new;
end;
$function$;

-- ---------------------------------------------------------------------------
-- 2) aa_sales_permission_guard — التريجر الوحيد على sales للحارس ده.
--    BEFORE INSERT OR UPDATE، FOR EACH ROW.
--    مش بنضيف تريجر تاني على sales ولا بنلمس أي تريجر موجود.
-- ---------------------------------------------------------------------------
drop trigger if exists aa_sales_permission_guard on public.sales;

create trigger aa_sales_permission_guard
  before insert or update on public.sales
  for each row
  execute function public.guard_sale_permissions();

-- ---------------------------------------------------------------------------
-- 3) treasuries_write — PERMISSIVE، FOR ALL، TO authenticated.
--
--    ليه `for all` مش `for insert, update, delete`: في RLS الـALL بتشمل
--    SELECT، وكل السياسات permissive فبتتجمع بـOR. الشكل ده هو اللي على
--    اللايف، وتغييره بيغيّر مين يقدر يقرا الخزائن.
--
--    USING و WITH CHECK **نفس الشرط بالحرف** — مش بنفصلهم.
-- ---------------------------------------------------------------------------
drop policy if exists treasuries_write on public.treasuries;

create policy treasuries_write on public.treasuries
  as permissive
  for all
  to authenticated
  using (
    public.is_company_member(company_id)
    and public.has_permission(company_id, 'cash.manage_accounts'::text)
  )
  with check (
    public.is_company_member(company_id)
    and public.has_permission(company_id, 'cash.manage_accounts'::text)
  );

-- ---------------------------------------------------------------------------
-- 4) treasuries_select — PERMISSIVE، FOR SELECT، **من غير TO** (يعني public،
--    بتشمل anon زي اللايف بالحرف). متوحّدهاش مع authenticated.
-- ---------------------------------------------------------------------------
drop policy if exists treasuries_select on public.treasuries;

create policy treasuries_select on public.treasuries
  as permissive
  for select
  using (
    (
      company_id in (
        select company_members.company_id
          from public.company_members
         where company_members.user_id = auth.uid()
      )
    )
    or (
      sales_rep_id in (
        select sales_reps.id
          from public.sales_reps
         where sales_reps.user_id = auth.uid()
      )
    )
  );

-- ملاحظة: `force row level security` على treasuries سايبه زي ما هو (false).
-- الميجريشن دي مش بتلمسه.

-- ---------------------------------------------------------------------------
-- 5) تحقّق بعد التنفيذ: لو أي تعريف فوق مش مطابق للشكل اللي على اللايف،
--    الميجريشن تفشل وتترجع كلها — بدل ما تفضل حالة نص-مسجّلة.
-- ---------------------------------------------------------------------------
do $$
declare
  v_ok boolean;
begin
  -- treasuries_write: ALL + permissive + authenticated + الشرطين متطابقين
  select exists (
    select 1
      from pg_policies p
     where p.schemaname = 'public'
       and p.tablename  = 'treasuries'
       and p.policyname = 'treasuries_write'
       and p.permissive = 'PERMISSIVE'
       and p.cmd        = 'ALL'
       and p.roles      = array['authenticated']::name[]
       and p.qual       is not null
       and p.with_check is not null
  ) into v_ok;
  if not v_ok then
    raise exception 'adopt_live_state: treasuries_write مش FOR ALL TO authenticated بالشكل المطلوب';
  end if;

  -- treasuries_select: SELECT + permissive + من غير TO (public)
  select exists (
    select 1
      from pg_policies p
     where p.schemaname = 'public'
       and p.tablename  = 'treasuries'
       and p.policyname = 'treasuries_select'
       and p.permissive = 'PERMISSIVE'
       and p.cmd        = 'SELECT'
       and p.roles      = array['public']::name[]
       and p.qual       is not null
  ) into v_ok;
  if not v_ok then
    raise exception 'adopt_live_state: treasuries_select مش FOR SELECT TO public بالشكل المطلوب';
  end if;

  -- التريجر: موجود، مفعّل، وبينادي الدالة الصح، ومفيش نسخة تانية بنفس الاسم
  select exists (
    select 1
      from pg_trigger t
      join pg_proc f on f.oid = t.tgfoid
     where t.tgrelid = 'public.sales'::regclass
       and t.tgname  = 'aa_sales_permission_guard'
       and not t.tgisinternal
       and t.tgenabled <> 'D'
       and f.proname = 'guard_sale_permissions'
  ) into v_ok;
  if not v_ok then
    raise exception 'adopt_live_state: التريجر aa_sales_permission_guard مش موجود أو مش بينادي guard_sale_permissions';
  end if;

  -- ومفيش تريجر تاني على sales بينادي نفس الدالة
  if (select count(*)
        from pg_trigger t
        join pg_proc f on f.oid = t.tgfoid
       where t.tgrelid = 'public.sales'::regclass
         and not t.tgisinternal
         and f.proname = 'guard_sale_permissions') <> 1 then
    raise exception 'adopt_live_state: في أكتر من تريجر على sales بينادي guard_sale_permissions';
  end if;
end $$;

commit;
