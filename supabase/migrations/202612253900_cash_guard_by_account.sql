-- ============================================================================
-- 202612253900_cash_guard_by_account.sql
--
-- **عيب حقيقي (طارق + قراءة الحي، ٢٥ ديسمبر):** حارس الرصيد بيجمع بالـ
-- `treasury_id`، والشاشة بتعرض مجموع الحساب. على QA Load Test (da2a1f54):
--   * الشاشة: الخزنة الرئيسية 3,242 (224 حركة على الحساب).
--   * الحارس: 1,177 بس، لأن 206 حركة قديمة مالهاش `treasury_id` فمش شايفها.
--   * النتيجة: أي صرف أكبر من 1,177 يترفض و«المتاح» على الشاشة 3,242.
--
-- القرار (محمد/المراجعة، ٢٥ ديسمبر): الحارس يقيس نفس الرقم اللي المستخدم شايفه.
-- أي قاعدة أشد من الشاشة بترفض عمليات مشروعة، وده أسوأ من أي عيب تاني.
--
-- القاعدة الجديدة (الحارس والشاشة متسقين في كل الحالات):
--   * الخزنة ليها `cash_account_id` (خزنة الفرع) → مجموع **الحساب**: كل حركات
--     الشركة على نفس `account_id`، بالـ`treasury_id` أو من غيره. الصفوف القديمة
--     اللي مالهاش خزنة بتتحسب معاه.
--   * الخزنة مالهاش `cash_account_id` (عهد المندوبين) → مجموع **الخزنة** بالـ
--     `treasury_id`. الحساب ممكن يكون مشترك بين مندوبين، والجمع بالحساب كان
--     بيسمح لمندوب رصيده صفر يصرف من نصيب زميله — ده فلوس ناس.
--   * مفيش خزنة على الحركة (دفاعي) → مجموع الحساب، أو الخزنة لو الحساب مش موجود.
--   * اسم الخزنة في الرسالة زي ما هو (ده اللي الكاشير شايفه على الشاشة).
--   * مفيش أي تعديل على صفوف قديمة، ومفيش أي حركة بأثر رجعي.
--
-- **ليه الجمع بالحساب آمن لخزنة الفرع:** `treasuries_cash_account_unique`
-- (UNIQUE على `cash_account_id`) بيمنع خزنتين على نفس الحساب، فمجموع الحساب =
-- مجموع الخزنة بالظبط.
--
-- **خزائن العهدة:** `cash_guard_custody_transfer_account` بيرفض أصلًا أي تحويل
-- عهدة على خزنة مالهاش حساب نقدي، فالصفوف اللي على خزنة عهدة بلا حساب هي داتا
-- قائمة (أو حركات يدوية) على حساب ممكن يكون مشترك بين مندوبين — وده بالظبط
-- اللي كان بيسمح لمندوب رصيده صفر يصرف من نصيب زميله لو جمعنا بالحساب.
--
-- الرصيد بيتحسب من **مجموع الحركات** زي ما كان. الحارس `zz_` بيتشغّل بعد
-- `trg_cash_transactions_default_treasury`، فالخزنة مليانة وقت الفحص.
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
  'قرار محمد ٢٥ ديسمبر: بيمنع أي حركة نقدية صادرة تودّي رصيد الخزنة تحت الصفر. الرصيد = مجموع حركات حساب الخزنة (نفس رقم الشاشة)، وبالخزنة لو مالهاش حساب (عهد المندوبين).';

-- التريجر موجود من 202612253700؛ بنعيد تأكيده عشان الحالة تبقى معروفة.
drop trigger if exists zz_cash_transactions_balance_guard on public.cash_transactions;
create trigger zz_cash_transactions_balance_guard
  before insert on public.cash_transactions
  for each row execute function public.cash_transactions_balance_guard();

commit;
