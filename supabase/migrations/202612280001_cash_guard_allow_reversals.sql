-- ============================================================================
-- 202612280001_cash_guard_allow_reversals.sql
--
-- **مقترح — مستني قرار محمد. مش مطبّق على القاعدة الحيّة.**
--
-- المشكلة (٢٨ ديسمبر، QA على شركة QA Fresh 1557): إلغاء فاتورة كاش بيفشل
-- برسالة عامة، والفاتورة تفضل «مؤكدة» والمخزون مايرجعش. السبب مش دالة ناقصة:
-- الإلغاء بيكتب قيد عكسي صادر، والحارس `cash_transactions_balance_guard`
-- بيرفض أي صادر لو رصيد الخزنة سالب — فشركة خزنتها −1,400 مش بتقدر تلغي أي
-- فاتورة كاش خالص. نفس الحارس هو اللي بيرفض سلفة الموظف ودفعة المورد.
--
-- قاعدة محمد (٢٥ ديسمبر، 202612253700) صح للصرف الجديد: مفيش كاش في الدرج
-- يعني مفيش صرف. لكن القيد العكسي مش صرف جديد — هو تصحيح لحركة اتسجلت قبل
-- كده. رفضه بيسيب الدفاتر غلط، وبيحوّل خطأ كاشير لفاتورة مش ممكن تتصلح.
--
-- التغيير: الحارس يعدّي أي حركة `reversal_of` مش null — وده اللي بيكتبه
-- `cash_reverse_source` في كل عكس (إلغاء فاتورة، إلغاء مرتجع، عكس قيد).
-- السلف ودفعات المورد والمصروفات والتحويلات تفضل تحت الحارس زي ما هي.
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
  v_treasury_account uuid;
begin
  if new.direction is distinct from 'out' then
    return new;
  end if;
  if coalesce(new.amount, 0) <= 0 then
    return new;
  end if;

  -- القيد العكسي تصحيح لحركة قديمة، مش صرف جديد: بيعدّي حتى لو الرصيد سالب.
  if new.reversal_of is not null then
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
    select t.cash_account_id into v_treasury_account
      from public.treasuries t
     where t.id = new.treasury_id;
  end if;

  if new.treasury_id is not null and v_treasury_account is null then
    -- عهدة بلا حساب: بالخزنة، عشان مندوب مايصرفش من نصيب زميله على نفس الحساب.
    select coalesce(sum(case when ct.direction = 'in' then ct.amount else -ct.amount end), 0)
      into v_available
      from public.cash_transactions ct
     where ct.company_id = new.company_id
       and ct.treasury_id = new.treasury_id;
  elsif new.account_id is not null then
    -- نفس رقم الشاشة: كل حركات الشركة على الحساب، بالخزنة أو من غيرها.
    select coalesce(sum(case when ct.direction = 'in' then ct.amount else -ct.amount end), 0)
      into v_available
      from public.cash_transactions ct
     where ct.company_id = new.company_id
       and ct.account_id = new.account_id;
  else
    -- دفاعي بس: `cash_transactions.account_id` NOT NULL.
    select coalesce(sum(case when ct.direction = 'in' then ct.amount else -ct.amount end), 0)
      into v_available
      from public.cash_transactions ct
     where ct.company_id = new.company_id
       and ct.treasury_id = new.treasury_id
       and ct.account_id is null;
  end if;

  -- اسم الخزنة زي ما الكاشير شايفها، وبعدها اسم الحساب.
  if new.treasury_id is not null then
    select t.name into v_label
      from public.treasuries t
     where t.id = new.treasury_id;
  end if;
  if v_label is null and new.account_id is not null then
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
  'قرار محمد ٢٥ ديسمبر: بيمنع أي حركة نقدية صادرة تودّي رصيد الخزنة تحت الصفر — ما عدا القيود العكسية (reversal_of) لأنها تصحيح مش صرف جديد. الرصيد = مجموع حركات حساب الخزنة (نفس رقم الشاشة)، وبالخزنة لو مالهاش حساب (عهد المندوبين).';

drop trigger if exists zz_cash_transactions_balance_guard on public.cash_transactions;
create trigger zz_cash_transactions_balance_guard
  before insert on public.cash_transactions
  for each row execute function public.cash_transactions_balance_guard();

commit;
