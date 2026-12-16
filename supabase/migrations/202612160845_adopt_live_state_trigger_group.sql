-- ============================================================================
-- Migration : 202612160845_adopt_live_state_trigger_group.sql
-- Purpose   : **adopt live state** — تسجيل ٨ دوال تريجر + التريجرات الـ١٦
--             المربوطة بيهم، كما هي على اللايف.
--
--             دول مش دوال مساعدة: دي مسارات كتابة وحماية شغالة على البرودكشن.
--             الريبو فيه ٩٨ تريجر وكلهم بينادوا دوال موجودة فيه — يعني الريبو
--             متسق داخليًا، لكن المجموعة دي مش موجودة فيه خالص، فإعادة بناء
--             القاعدة من الريبو بتطلع من غير الحماية دي.
--
--             **نسخ أمين، مش تحسين.** الأجسام والتعريفات تحت منقولة من
--             `pg_get_functiondef` / `pg_get_triggerdef` حرفيًا، بمسافاتها
--             وسطورها الفاضية.
--
-- Source    : pg_get_functiondef + pg_get_triggerdef من اللايف (Supabase project
--             emvqitmpdkkuyjzegyxf)، مسحوب 2026-12-16 08:42 القاهرة.
--             الملف الأصلي: trigger_group_pull_v2_result_2026-12-16T0842.txt
--
-- حالات التريجرات على اللايف: كل الـ١٦ `tgenabled = 'O'` (مفعّلة)،
--             `tgisinternal = false`، `tgdeferrable = false`. اتسجلوا مفعّلين
--             زي ما هما. وفحص أوسع وقتها: كل الـ١٥٠ تريجر على `public` في
--             البرودكشن حالتهم `'O'` — صفر `D`/`R`/`A`.
--
-- التبعيات  : `public.notify_managers_except` (موجودة في الريبو).
--
-- ⚠ مش بنلمس `aa_sale_cost_snapshot` على `sales`: ده CONSTRAINT TRIGGER
--   DEFERRABLE INITIALLY DEFERRED بينادي `snapshot_sale_line_costs` (موجودة في
--   الريبو). أي ميجريشن تلمسه لازم تحافظ على DEFERRABLE INITIALLY DEFERRED،
--   وإلا هيتنفذ فورًا بدل آخر المعاملة وده بيغيّر سلوك محاسبي.
--   الميجريشن دي بتعمل drop/create للتريجرات المسماة تحت بس.
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- ١) الدوال (٨)
-- ---------------------------------------------------------------------------
-- ===== cash_accounts_validate_gl_code =====
CREATE OR REPLACE FUNCTION public.cash_accounts_validate_gl_code()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
declare
  v_kind text;
  v_side text;
begin
  if new.gl_code is null then
    return new;
  end if;

  -- الخزنة الرئيسية بتفضل على حساب النوع (1101/1102) وما بتتقاسش بكود.
  if exists (
    select 1 from public.treasuries t
     where t.cash_account_id = new.id and t.kind = 'main'
  ) then
    raise exception 'حساب الخزنة الرئيسية % مينفعش ياخد كود GL (%)', new.id, new.gl_code
      using errcode = 'check_violation';
  end if;

  select a.kind, a.normal_side into v_kind, v_side
    from public.gl_accounts a
   where a.company_id = new.company_id
     and a.code = new.gl_code;

  if v_kind is null then
    raise exception 'مفيش حساب GL بكود % في الشركة %', new.gl_code, new.company_id
      using errcode = 'check_violation';
  end if;

  if v_kind <> 'asset' or v_side <> 'debit' then
    raise exception 'حساب GL % نوعه «%» وطبيعته «%» — لازم asset/debit', new.gl_code, v_kind, v_side
      using errcode = 'check_violation';
  end if;

  return new;
end;
$function$
;

-- ===== cash_guard_custody_transfer_account =====
CREATE OR REPLACE FUNCTION public.cash_guard_custody_transfer_account()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
declare
  v_account uuid;
begin
  if new.source_type not in ('custody_transfer_in', 'custody_transfer_out') then
    return new;
  end if;

  if new.treasury_id is null then
    -- الرجل الداخلة لازم تعرف خزنتها، وإلا مفيش طريقة نعرف حسابها.
    if new.source_type = 'custody_transfer_in' then
      raise exception 'حركة عهدة داخلة من غير خزنة — مينفعش تتسجل'
        using errcode = 'check_violation';
    end if;
    return new;
  end if;

  select t.cash_account_id into v_account
    from public.treasuries t where t.id = new.treasury_id;

  if v_account is null then
    raise exception 'الخزنة % من غير حساب نقدي — اربطها الأول', new.treasury_id
      using errcode = 'check_violation';
  end if;

  if new.account_id is distinct from v_account then
    raise exception 'حركة % على خزنة % لازم تتسجل على حسابها % مش %',
      new.source_type, new.treasury_id, v_account, new.account_id
      using errcode = 'check_violation';
  end if;

  return new;
end;
$function$
;

-- ===== cash_guard_document_delete =====
CREATE OR REPLACE FUNCTION public.cash_guard_document_delete()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_types text[];
  v_count int;
begin
  v_types := case tg_table_name
               when 'sales'              then array['sale', 'sale_return']
               when 'sale_returns'       then array['sale_return']
               when 'purchases'          then array['purchase', 'purchase_return']
               when 'purchase_returns'   then array['purchase_return']
               when 'customer_payments'  then array['customer_payment', 'customer_refund']
               when 'supplier_payments'  then array['supplier_payment', 'supplier_refund']
               when 'expenses'           then array['expense']
               when 'employee_salaries'  then array['salary']
               else array[]::text[]
             end;

  if array_length(v_types, 1) is null then
    return old;
  end if;

  select count(*) into v_count
    from public.cash_transactions ct
   where ct.source_id = old.id
     and ct.source_type = any (v_types)
     and (ct.company_id = old.company_id or old.company_id is null);

  if v_count > 0 then
    raise exception
      'مينفعش تمسح مستند من «%» ليه % حركة نقدية مسجّلة. اعكس الحركة أو ألغي المستند بدل ما تمسحه.',
      tg_table_name, v_count
      using errcode = 'restrict_violation';
  end if;

  return old;
end;
$function$
;

-- ===== gl_guard_single_transfer_entry =====
CREATE OR REPLACE FUNCTION public.gl_guard_single_transfer_entry()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  if new.source_type in ('custody_transfer', 'transfer')
     and coalesce(new.reversal_of, '00000000-0000-0000-0000-000000000000'::uuid)
         = '00000000-0000-0000-0000-000000000000'::uuid
     and new.source_id is not null
     and exists (
       select 1 from public.gl_journal_entries e
        where e.company_id = new.company_id
          and e.source_type = new.source_type
          and e.source_id = new.source_id
          and e.reversal_of is null
     )
  then
    raise exception 'فيه قيد شغّال بالفعل لنفس التحويل (%, %) — التحويل بيتسجل بقيد واحد بس',
      new.source_type, new.source_id
      using errcode = 'check_violation';
  end if;
  return new;
end;
$function$
;

-- ===== notify_sale_cancelled =====
CREATE OR REPLACE FUNCTION public.notify_sale_cancelled()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_number text;
  v_actor  text;
begin
  if new.status <> 'cancelled' or old.status is not distinct from 'cancelled' then
    return new;
  end if;

  v_number := coalesce(nullif(trim(new.invoice_number), ''), left(new.id::text, 8));

  select nullif(trim(p.full_name), '')
    into v_actor
    from public.profiles p
   where p.user_id = auth.uid();

  perform public.notify_managers_except(
    p_company_id    => new.company_id,
    p_actor_user_id => auth.uid(),
    p_type          => 'sale_cancelled',
    p_severity      => 'warning',
    p_title         => 'إلغاء فاتورة ' || v_number,
    p_body          => coalesce(v_actor, 'مستخدم')
                       || ' لغى فاتورة بمبلغ '
                       || to_char(coalesce(new.total, 0), 'FM999G999G990D00'),
    p_route         => 'sales',
    p_entity_id     => new.id,
    p_dedupe_prefix => 'sale_cancel:' || new.id::text
  );

  return new;
exception
  when others then
    -- الإلغاء ما يفشلش عشان إشعار. الخطأ بيتسجل في اللوجز بس.
    return new;
end;
$function$
;

-- ===== notify_sale_return_cancelled =====
CREATE OR REPLACE FUNCTION public.notify_sale_return_cancelled()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_number text;
  v_actor  text;
begin
  if new.status <> 'cancelled' or old.status is not distinct from 'cancelled' then
    return new;
  end if;

  v_number := coalesce(nullif(trim(new.return_number), ''), left(new.id::text, 8));

  select nullif(trim(p.full_name), '')
    into v_actor
    from public.profiles p
   where p.user_id = auth.uid();

  perform public.notify_managers_except(
    p_company_id    => new.company_id,
    p_actor_user_id => auth.uid(),
    p_type          => 'sale_return_cancelled',
    p_severity      => 'warning',
    p_title         => 'إلغاء مرتجع ' || v_number,
    p_body          => coalesce(v_actor, 'مستخدم')
                       || ' لغى مرتجع بمبلغ '
                       || to_char(coalesce(new.total, 0), 'FM999G999G990D00'),
    p_route         => 'sales',
    p_entity_id     => new.id,
    p_dedupe_prefix => 'sale_return_cancel:' || new.id::text
  );

  return new;
exception
  when others then
    return new;
end;
$function$
;

-- ===== shifts_fill_difference =====
CREATE OR REPLACE FUNCTION public.shifts_fill_difference()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  -- الفرق محسوب من الرقمين، مش مُدخل من المستخدم.
  if new.actual_closing_balance is not null
     and new.expected_closing_balance is not null then
    new.difference := new.actual_closing_balance - new.expected_closing_balance;
  end if;
  return new;
end;
$function$
;

-- ===== stamp_cancelled_by =====
CREATE OR REPLACE FUNCTION public.stamp_cancelled_by()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if new.status = 'cancelled' and old.status is distinct from 'cancelled' then
    new.cancelled_by := coalesce(auth.uid(), new.cancelled_by);
  end if;
  return new;
end;
$function$
;

-- ---------------------------------------------------------------------------
-- ٢) التريجرات (١٦) — كلهم مفعّلين على اللايف، واتسجلوا مفعّلين
-- ---------------------------------------------------------------------------
-- trg_cash_accounts_validate_gl_code على public.cash_accounts — tgenabled='O'
drop trigger if exists trg_cash_accounts_validate_gl_code on public.cash_accounts;
CREATE TRIGGER trg_cash_accounts_validate_gl_code BEFORE INSERT OR UPDATE OF gl_code, company_id ON public.cash_accounts FOR EACH ROW EXECUTE FUNCTION cash_accounts_validate_gl_code()
;

-- trg_cash_guard_custody_transfer_account على public.cash_transactions — tgenabled='O'
drop trigger if exists trg_cash_guard_custody_transfer_account on public.cash_transactions;
CREATE TRIGGER trg_cash_guard_custody_transfer_account BEFORE INSERT OR UPDATE OF account_id, treasury_id, source_type ON public.cash_transactions FOR EACH ROW EXECUTE FUNCTION cash_guard_custody_transfer_account()
;

-- trg_cash_guard_document_delete على public.purchase_returns — tgenabled='O'
drop trigger if exists trg_cash_guard_document_delete on public.purchase_returns;
CREATE TRIGGER trg_cash_guard_document_delete BEFORE DELETE ON public.purchase_returns FOR EACH ROW EXECUTE FUNCTION cash_guard_document_delete()
;

-- trg_cash_guard_document_delete على public.customer_payments — tgenabled='O'
drop trigger if exists trg_cash_guard_document_delete on public.customer_payments;
CREATE TRIGGER trg_cash_guard_document_delete BEFORE DELETE ON public.customer_payments FOR EACH ROW EXECUTE FUNCTION cash_guard_document_delete()
;

-- trg_cash_guard_document_delete على public.supplier_payments — tgenabled='O'
drop trigger if exists trg_cash_guard_document_delete on public.supplier_payments;
CREATE TRIGGER trg_cash_guard_document_delete BEFORE DELETE ON public.supplier_payments FOR EACH ROW EXECUTE FUNCTION cash_guard_document_delete()
;

-- trg_cash_guard_document_delete على public.expenses — tgenabled='O'
drop trigger if exists trg_cash_guard_document_delete on public.expenses;
CREATE TRIGGER trg_cash_guard_document_delete BEFORE DELETE ON public.expenses FOR EACH ROW EXECUTE FUNCTION cash_guard_document_delete()
;

-- trg_cash_guard_document_delete على public.sale_returns — tgenabled='O'
drop trigger if exists trg_cash_guard_document_delete on public.sale_returns;
CREATE TRIGGER trg_cash_guard_document_delete BEFORE DELETE ON public.sale_returns FOR EACH ROW EXECUTE FUNCTION cash_guard_document_delete()
;

-- trg_cash_guard_document_delete على public.employee_salaries — tgenabled='O'
drop trigger if exists trg_cash_guard_document_delete on public.employee_salaries;
CREATE TRIGGER trg_cash_guard_document_delete BEFORE DELETE ON public.employee_salaries FOR EACH ROW EXECUTE FUNCTION cash_guard_document_delete()
;

-- trg_cash_guard_document_delete على public.purchases — tgenabled='O'
drop trigger if exists trg_cash_guard_document_delete on public.purchases;
CREATE TRIGGER trg_cash_guard_document_delete BEFORE DELETE ON public.purchases FOR EACH ROW EXECUTE FUNCTION cash_guard_document_delete()
;

-- trg_cash_guard_document_delete على public.sales — tgenabled='O'
drop trigger if exists trg_cash_guard_document_delete on public.sales;
CREATE TRIGGER trg_cash_guard_document_delete BEFORE DELETE ON public.sales FOR EACH ROW EXECUTE FUNCTION cash_guard_document_delete()
;

-- trg_gl_guard_single_transfer_entry على public.gl_journal_entries — tgenabled='O'
drop trigger if exists trg_gl_guard_single_transfer_entry on public.gl_journal_entries;
CREATE TRIGGER trg_gl_guard_single_transfer_entry BEFORE INSERT ON public.gl_journal_entries FOR EACH ROW EXECUTE FUNCTION gl_guard_single_transfer_entry()
;

-- trg_notify_sale_cancelled على public.sales — tgenabled='O'
drop trigger if exists trg_notify_sale_cancelled on public.sales;
CREATE TRIGGER trg_notify_sale_cancelled AFTER UPDATE ON public.sales FOR EACH ROW EXECUTE FUNCTION notify_sale_cancelled()
;

-- trg_notify_sale_return_cancelled على public.sale_returns — tgenabled='O'
drop trigger if exists trg_notify_sale_return_cancelled on public.sale_returns;
CREATE TRIGGER trg_notify_sale_return_cancelled AFTER UPDATE ON public.sale_returns FOR EACH ROW EXECUTE FUNCTION notify_sale_return_cancelled()
;

-- trg_sale_returns_stamp_cancelled_by على public.sale_returns — tgenabled='O'
drop trigger if exists trg_sale_returns_stamp_cancelled_by on public.sale_returns;
CREATE TRIGGER trg_sale_returns_stamp_cancelled_by BEFORE UPDATE ON public.sale_returns FOR EACH ROW EXECUTE FUNCTION stamp_cancelled_by()
;

-- trg_sales_stamp_cancelled_by على public.sales — tgenabled='O'
drop trigger if exists trg_sales_stamp_cancelled_by on public.sales;
CREATE TRIGGER trg_sales_stamp_cancelled_by BEFORE UPDATE ON public.sales FOR EACH ROW EXECUTE FUNCTION stamp_cancelled_by()
;

-- trg_shifts_fill_difference على public.shifts — tgenabled='O'
drop trigger if exists trg_shifts_fill_difference on public.shifts;
CREATE TRIGGER trg_shifts_fill_difference BEFORE INSERT OR UPDATE OF actual_closing_balance, expected_closing_balance ON public.shifts FOR EACH ROW EXECUTE FUNCTION shifts_fill_difference()
;


-- ---------------------------------------------------------------------------
-- ٣) تحقّق: كل دالة موجودة وجسمها فيه سطرها المميز، وكل تريجر موجود على
--    جدوله، مفعّل، وبينادي الدالة الصح. أي اختلاف = الميجريشن تفشل كلها.
-- ---------------------------------------------------------------------------
do $guard$
declare
  r     record;
  v_bad text[] := array[]::text[];
  v_oid oid;
begin
  -- cash_accounts_validate_gl_code
  select p.oid into v_oid
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'cash_accounts_validate_gl_code';
  if v_oid is null then
    v_bad := v_bad || 'cash_accounts_validate_gl_code: مش موجودة';
  elsif position('raise exception ''حساب GL % نوعه «%» وطبيعته «%» — لازم asset/debit'', new.gl_code, v_kind, v_side' in (select p.prosrc from pg_proc p where p.oid = v_oid)) = 0 then
    v_bad := v_bad || 'cash_accounts_validate_gl_code: الجسم مش مطابق';
  end if;
  -- cash_guard_custody_transfer_account
  select p.oid into v_oid
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'cash_guard_custody_transfer_account';
  if v_oid is null then
    v_bad := v_bad || 'cash_guard_custody_transfer_account: مش موجودة';
  elsif position('if new.source_type not in (''custody_transfer_in'', ''custody_transfer_out'') then' in (select p.prosrc from pg_proc p where p.oid = v_oid)) = 0 then
    v_bad := v_bad || 'cash_guard_custody_transfer_account: الجسم مش مطابق';
  end if;
  -- cash_guard_document_delete
  select p.oid into v_oid
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'cash_guard_document_delete';
  if v_oid is null then
    v_bad := v_bad || 'cash_guard_document_delete: مش موجودة';
  elsif position('''مينفعش تمسح مستند من «%» ليه % حركة نقدية مسجّلة. اعكس الحركة أو ألغي المستند بدل ما تمسحه.'',' in (select p.prosrc from pg_proc p where p.oid = v_oid)) = 0 then
    v_bad := v_bad || 'cash_guard_document_delete: الجسم مش مطابق';
  end if;
  -- gl_guard_single_transfer_entry
  select p.oid into v_oid
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'gl_guard_single_transfer_entry';
  if v_oid is null then
    v_bad := v_bad || 'gl_guard_single_transfer_entry: مش موجودة';
  elsif position('raise exception ''فيه قيد شغّال بالفعل لنفس التحويل (%, %) — التحويل بيتسجل بقيد واحد بس'',' in (select p.prosrc from pg_proc p where p.oid = v_oid)) = 0 then
    v_bad := v_bad || 'gl_guard_single_transfer_entry: الجسم مش مطابق';
  end if;
  -- notify_sale_cancelled
  select p.oid into v_oid
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'notify_sale_cancelled';
  if v_oid is null then
    v_bad := v_bad || 'notify_sale_cancelled: مش موجودة';
  elsif position('v_number := coalesce(nullif(trim(new.invoice_number), ''''), left(new.id::text, 8));' in (select p.prosrc from pg_proc p where p.oid = v_oid)) = 0 then
    v_bad := v_bad || 'notify_sale_cancelled: الجسم مش مطابق';
  end if;
  -- notify_sale_return_cancelled
  select p.oid into v_oid
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'notify_sale_return_cancelled';
  if v_oid is null then
    v_bad := v_bad || 'notify_sale_return_cancelled: مش موجودة';
  elsif position('v_number := coalesce(nullif(trim(new.return_number), ''''), left(new.id::text, 8));' in (select p.prosrc from pg_proc p where p.oid = v_oid)) = 0 then
    v_bad := v_bad || 'notify_sale_return_cancelled: الجسم مش مطابق';
  end if;
  -- shifts_fill_difference
  select p.oid into v_oid
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'shifts_fill_difference';
  if v_oid is null then
    v_bad := v_bad || 'shifts_fill_difference: مش موجودة';
  elsif position('new.difference := new.actual_closing_balance - new.expected_closing_balance;' in (select p.prosrc from pg_proc p where p.oid = v_oid)) = 0 then
    v_bad := v_bad || 'shifts_fill_difference: الجسم مش مطابق';
  end if;
  -- stamp_cancelled_by
  select p.oid into v_oid
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'stamp_cancelled_by';
  if v_oid is null then
    v_bad := v_bad || 'stamp_cancelled_by: مش موجودة';
  elsif position('if new.status = ''cancelled'' and old.status is distinct from ''cancelled'' then' in (select p.prosrc from pg_proc p where p.oid = v_oid)) = 0 then
    v_bad := v_bad || 'stamp_cancelled_by: الجسم مش مطابق';
  end if;

  for r in
    select * from (values
      ('public.cash_accounts', 'trg_cash_accounts_validate_gl_code', 'cash_accounts_validate_gl_code'),
      ('public.cash_transactions', 'trg_cash_guard_custody_transfer_account', 'cash_guard_custody_transfer_account'),
      ('public.purchase_returns', 'trg_cash_guard_document_delete', 'cash_guard_document_delete'),
      ('public.customer_payments', 'trg_cash_guard_document_delete', 'cash_guard_document_delete'),
      ('public.supplier_payments', 'trg_cash_guard_document_delete', 'cash_guard_document_delete'),
      ('public.expenses', 'trg_cash_guard_document_delete', 'cash_guard_document_delete'),
      ('public.sale_returns', 'trg_cash_guard_document_delete', 'cash_guard_document_delete'),
      ('public.employee_salaries', 'trg_cash_guard_document_delete', 'cash_guard_document_delete'),
      ('public.purchases', 'trg_cash_guard_document_delete', 'cash_guard_document_delete'),
      ('public.sales', 'trg_cash_guard_document_delete', 'cash_guard_document_delete'),
      ('public.gl_journal_entries', 'trg_gl_guard_single_transfer_entry', 'gl_guard_single_transfer_entry'),
      ('public.sales', 'trg_notify_sale_cancelled', 'notify_sale_cancelled'),
      ('public.sale_returns', 'trg_notify_sale_return_cancelled', 'notify_sale_return_cancelled'),
      ('public.sale_returns', 'trg_sale_returns_stamp_cancelled_by', 'stamp_cancelled_by'),
      ('public.sales', 'trg_sales_stamp_cancelled_by', 'stamp_cancelled_by'),
      ('public.shifts', 'trg_shifts_fill_difference', 'shifts_fill_difference')
    ) as x(tbl, tgname, fname)
  loop
    if not exists (
      select 1
        from pg_trigger t
        join pg_proc p on p.oid = t.tgfoid
       where t.tgrelid = r.tbl::regclass
         and t.tgname  = r.tgname
         and not t.tgisinternal
         and t.tgenabled = 'O'
         and p.proname = r.fname
    ) then
      v_bad := v_bad || (r.tbl || '.' || r.tgname || ': مش موجود أو مش مفعّل أو بينادي دالة تانية');
    end if;
  end loop;

  if cardinality(v_bad) > 0 then
    raise exception 'adopt_live_state trigger_group: %', array_to_string(v_bad, ' | ');
  end if;
end
$guard$;

commit;
