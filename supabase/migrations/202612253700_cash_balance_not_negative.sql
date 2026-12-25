-- ============================================================================
-- 202612253700_cash_balance_not_negative.sql
--
-- **قرار محمد (٢٥ ديسمبر): «١ عند صفر».** الخزنة/الدرج مابينزلوش تحت الصفر.
--
-- المشكلة اللي كشفها: مفيش أي فحص رصيد في القاعدة. `cash_transactions` كل
-- قيودها على الشكل (مبلغ موجب، اتجاه، نوع) — والحماية الوحيدة كانت فحص في
-- شاشة فاتورة الشراء. أي مسار تاني (اعتماد من القايمة، دفعة مورد، مصروف،
-- تحويل، صرف) بيكتب حركة والرصيد ينزل سالب عادي. طارق وصل −1,200.
--
-- الحارس:
--   * BEFORE INSERT على `cash_transactions`، للحركات الصادرة بس.
--   * الرصيد بيتحسب من **مجموع الحركات** (وارد − صادر) لكل خزنة، أو لكل
--     حساب لما مفيش خزنة. مفيش عمود رصيد مخزّن يتحدّث ويغلط.
--   * اسمه `zz_` عشان يشتغل بعد `trg_cash_transactions_default_treasury`
--     (اللي بيملّي `treasury_id`) — التريجرات BEFORE بتشتغل أبجديًا، والاسم
--     هنا لترتيب **قراءة** الخزنة، مش لترتيب الكتابة.
--   * مابيلمسش أي صف موجود: الصفوف السالبة القديمة بتفضل زي ما هي، والحركة
--     الجديدة بس هي اللي بتترفض.
--   * علامة `cash_balance_guard` في `hesaby_guard_marks` بتوقف الحارس
--     لـtransaction واحد — للسكربتات الإدارية بس (الجدول مفيش عليه أي صلاحية
--     للعميل).
-- ============================================================================

begin;

create or replace function public.cash_transactions_balance_guard()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_available numeric(15,2) := 0;
  v_label     text;
begin
  if new.direction is distinct from 'out' then
    return new;
  end if;
  if coalesce(new.amount, 0) <= 0 then
    return new;
  end if;

  -- سكربت إداري بيصلّح بيانات: بيعلّم الـtransaction وبيعدّي.
  if exists (
    select 1 from public.hesaby_guard_marks m
     where m.tx = pg_current_xact_id()
       and m.purpose = 'cash_balance_guard'
  ) then
    return new;
  end if;

  if new.treasury_id is not null then
    select coalesce(sum(case when ct.direction = 'in' then ct.amount else -ct.amount end), 0)
      into v_available
      from public.cash_transactions ct
     where ct.company_id = new.company_id
       and ct.treasury_id = new.treasury_id;

    select t.name into v_label
      from public.treasuries t
     where t.id = new.treasury_id;
  else
    select coalesce(sum(case when ct.direction = 'in' then ct.amount else -ct.amount end), 0)
      into v_available
      from public.cash_transactions ct
     where ct.company_id = new.company_id
       and ct.account_id = new.account_id
       and ct.treasury_id is null;

    select a.name into v_label
      from public.cash_accounts a
     where a.id = new.account_id;
  end if;

  if v_available - new.amount < -0.005 then
    raise exception using
      errcode = 'P0001',
      message = format(
        'الرصيد المتاح في %s %s والمطلوب %s — العملية اتلغت.',
        coalesce(nullif(btrim(coalesce(v_label, '')), ''), 'الخزنة'),
        to_char(v_available, 'FM999999990.00'),
        to_char(new.amount, 'FM999999990.00')
      ),
      detail = 'insufficient_cash',
      hint = 'قلّل المبلغ، أو سجّل إيداع/رصيد افتتاحي في الخزنة الأول، وبعدين أعد المحاولة.';
  end if;

  return new;
end;
$function$;

comment on function public.cash_transactions_balance_guard() is
  'قرار محمد ٢٥ ديسمبر: بيمنع أي حركة نقدية صادرة تودّي رصيد الخزنة (أو الحساب) تحت الصفر. الرصيد من مجموع الحركات.';

drop trigger if exists zz_cash_transactions_balance_guard on public.cash_transactions;
create trigger zz_cash_transactions_balance_guard
  before insert on public.cash_transactions
  for each row execute function public.cash_transactions_balance_guard();

commit;
