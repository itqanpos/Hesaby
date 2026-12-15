-- ============================================================================
-- Migration : 202612150125_sale_payment_legs_guard_no_bypass.sql
-- Purpose   : الحارس اللي بيرفض تأكيد فاتورة عليها مبلغ مدفوع ومفيهاش أرجل دفع
--             كان ليه مسارين بيرجّعوه للسلوك القديم (تسجيلها كاش بالكامل).
--
-- المسارين اتشالوا:
--   1) `hesaby.legacy_confirm_leg = 'on'` — إعداد جلسة بيرجّع السلوك القديم
--      لأي فاتورة. إعداد جلسة مش حارس: أي حد عنده وصول للـSQL كان يقدر
--      يفعّله ويكتب فاتورة نقدي بالكامل وهي متعددة الطرق.
--   2) كات أوف بالتاريخ (`new.created_at < 2026-12-14 14:00`) — 33 مسودة قديمة
--      عليها مبلغ مدفوع كانت هتاخد المسار القديم لو اتأكدت النهاردة، فالحارس
--      كان فعليًا على الفواتير الجديدة بس.
--
-- بعد الميجريشن: أي فاتورة عليها `paid_amount > 0` ومفيهاش `sale_payments`
-- بترفض بـ`SALE_PAYMENT_LEGS_MISSING`، مهما كان تاريخها ومهما كانت إعدادات
-- الجلسة. والـhint بقى يدل على الطريق الصح (كتابة أرجل الدفع) بدل ما يدل على
-- الفلاج اللي اتشال.
--
-- الجسم منقول حرفيًا من النسخة اللايف (من DevOps، 2026-12-15) مع شيل الشرطين
-- وتغيير الـhint بس: نفس الـloop، نفس النداء لـ`cash_record_sale_payment`،
-- نفس الـraise.
--
-- مفيش أي تغيير على صفوف. آمنة تتكرر.
-- ============================================================================

begin;

do $$
declare
  v_def text;
begin
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'trg_cash_on_sale_confirm';
  if v_def is null then
    raise exception 'trg_cash_on_sale_confirm مش موجودة.';
  end if;
  if position('cash_record_sale_payment' in v_def) = 0
     or position('SALE_PAYMENT_LEGS_MISSING' in v_def) = 0 then
    raise exception
      'trg_cash_on_sale_confirm اللايف مش زي اللي الميجريشن ده اتبنى عليه.';
  end if;
end $$;

create or replace function public.trg_cash_on_sale_confirm()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_leg  record;
  v_legs int := 0;
begin
  for v_leg in
    select id, company_id, sale_id, amount, payment_method, created_by
      from public.sale_payments
     where sale_id = new.id
     order by created_at, id
  loop
    perform public.cash_record_sale_payment(
      v_leg.company_id, v_leg.sale_id, v_leg.id, v_leg.amount,
      v_leg.payment_method, v_leg.created_by
    );
    v_legs := v_legs + 1;
  end loop;

  if v_legs = 0 and new.paid_amount > 0 then
    raise exception using
      errcode = 'P0001',
      message = 'SALE_PAYMENT_LEGS_MISSING',
      detail  = format('Sale %s has paid_amount %s and no sale_payments rows. Refusing to book it as cash.', new.id, new.paid_amount),
      hint    = 'اكتب أرجل الدفع على الفاتورة (طريقة ومبلغ كل دفعة) قبل التأكيد.';
  end if;

  return null;
end;
$function$;

comment on function public.trg_cash_on_sale_confirm() is
  'AFTER UPDATE on sales: turns every sale_payments leg into a cash movement, '
  'and refuses a confirmed sale that carries paid_amount with no legs. No '
  'session flag and no date cutoff: the rule is the same for every invoice.';

-- إعادة المنح زي الأصل: التريجر بيلفّ على تعريف الـdefiner، والدالة نفسها ما
-- بيتندهاش من العميل.
revoke all on function public.trg_cash_on_sale_confirm() from public, anon, authenticated;

do $$
declare
  v_def text;
  v_n   int;
begin
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'trg_cash_on_sale_confirm';

  if position('legacy_confirm_leg' in v_def) > 0 then
    raise exception 'الفلاج hesaby.legacy_confirm_leg لسه في الدالة.';
  end if;
  if position('v_cutoff' in v_def) > 0 or position('created_at <' in v_def) > 0 then
    raise exception 'كات أوف التاريخ لسه في الدالة.';
  end if;
  if position('SALE_PAYMENT_LEGS_MISSING' in v_def) = 0 then
    raise exception 'الحارس نفسه اختفى من الدالة.';
  end if;
  if position('cash_record_sale_payment' in v_def) = 0 then
    raise exception 'نداء cash_record_sale_payment اختفى من الدالة.';
  end if;

  select count(*) into v_n
    from pg_trigger t
   where t.tgrelid = 'public.sales'::regclass
     and t.tgname = 'trg_cash_sale_confirm'
     and not t.tgisinternal;
  if v_n <> 1 then
    raise exception 'تريجر trg_cash_sale_confirm مش موجود على sales.';
  end if;

  raise notice 'sale payment legs guard ready (no flag, no cutoff)';
end $$;

commit;

-- ============================================================================
-- أثر متوقع على البيانات الحالية (معلومة، مش تنفيذ):
--   33 مسودة عليها paid_amount > 0 ومفيهاش sale_payments — 20 في شركة محمد
--   (أحدثها 2026-12-09) و13 في شركة مصر. بعد التنفيذ أي واحدة فيهم لو اتأكدت
--   هترفض بـSALE_PAYMENT_LEGS_MISSING لحد ما تتكتب أرجل دفعها.
-- ============================================================================
