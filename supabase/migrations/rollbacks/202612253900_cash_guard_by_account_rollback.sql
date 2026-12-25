-- ============================================================================
-- rollback لـ 202612253900_cash_guard_by_account.sql
--
-- بيرجّع جسم 202612253700 بالحرف: الحارس بيجمع بالـ`treasury_id` لما الحركة
-- عليها خزنة، وبالحساب للصفوف اللي مالهاش خزنة.
--
-- **تحذير صريح:** الرجوع ده بيرجّع العيب: الحارس هيشوف 1,177 والشاشة 3,242
-- على QA Load Test، وأي صرف أكبر من اللي الحارس شايفه هيترفض وهو مشروع.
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

commit;
