-- ============================================================================
-- ROLLBACK_202612280001_cash_guard_allow_reversals.sql
--
-- بيرجّع حارس رصيد الخزنة زي ما هو على القاعدة الحيّة قبل الميجريشن:
-- أي حركة صادرة بتترفض لو الرصيد هيبقى تحت الصفر، بالقيود العكسية كمان.
-- ============================================================================

begin;

CREATE OR REPLACE FUNCTION public.cash_transactions_balance_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$

-- rows: 1;

comment on function public.cash_transactions_balance_guard() is
  'قرار محمد ٢٥ ديسمبر: بيمنع أي حركة نقدية صادرة تودّي رصيد الخزنة تحت الصفر. الرصيد = مجموع حركات حساب الخزنة (نفس رقم الشاشة)، وبالخزنة لو مالهاش حساب (عهد المندوبين).';

drop trigger if exists zz_cash_transactions_balance_guard on public.cash_transactions;
create trigger zz_cash_transactions_balance_guard
  before insert on public.cash_transactions
  for each row execute function public.cash_transactions_balance_guard();

commit;
