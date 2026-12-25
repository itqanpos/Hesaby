-- ============================================================================
-- 202612253500_shift_opening_cash_movement.sql
--
-- **عيب حقيقي (المحاسب، ٢٥ ديسمبر):** أول وردية في شركة جديدة بتتفتح بـ1,000
-- في الدرج، والدفتر بيقول الخزنة 0.00. الفلوس اللي دخلت الشركة مش مسجلة في
-- أي مكان، والميزانية بتطلع من غيرها، وحارس الصرف بيقفل على «المتاح 0.00».
--
-- الإصلاح: افتتاحي **أول** وردية في الشركة بيتسجل كحركة نقدية `shift_opening`
-- على الخزنة الرئيسية بتاعة الفرع، والقيد Dr الخزنة / Cr 3101 رأس المال.
--
-- **ليه أول وردية بس:** «الافتتاحي إقرار بمكان الفلوس، مش إيداع» (#214).
-- بعد أول وردية الفلوس بتبقى في الدفتر، فأي رصيد افتتاحي بعد كده إقرار
-- بمكانها — تسجيله حركة تانية بيعدّ نفس الفلوس مرتين، والطرف الدائن بتاعه
-- مش رأس مال جديد (المفروض يكون حساب درج منفصل، وده قرار محاسبي مش متاخد).
-- والفرق بين المعدود والدفتر عند القفل بيتسجل `shifts.variance` — مش افتتاحي.
--
-- الشرط: الشركة مالهاش أي حركة نقدية **و** مالهاش حركة `shift_opening` قبل
-- كده. يعني حركة واحدة كحد أقصى لكل شركة، مهما فتحت ورديات.
--
-- ثلاث حقائق من الحي بتحكم الشكل (مسحوبة ٢٥ ديسمبر):
--   * `trg_gl_cash_other` عليه WHEN بيرشّح الأنواع، فالنوع الجديد مش هيلاقي
--     تريجر ينده عليه — لازم يتضاف للقائمة، وإلا الحركة تتحفظ من غير قيد.
--   * `gl_journal_entries.source_type` عليه CHECK بـ17 قيمة، ومفيش فيها
--     `shift_opening` — القيد كان هيرفض القيد نفسه. التسمية دي هي اللي
--     الواجهة بتعرفها أصلاً (`journal_entry.dart` و`ledger_table.dart`).
--   * `gl_post_other_cash` بتبلّغ عن أي نوع مش معروف في `gl_posting_errors`.
-- ============================================================================

begin;

create or replace function public.trg_shifts_opening_cash()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_float   numeric;
  v_account uuid;
begin
  if new.status is distinct from 'open' then
    return null;
  end if;

  v_float := coalesce(nullif(new.opening_float, 0), new.opening_balance, 0);
  if v_float <= 0 then
    return null;
  end if;

  -- من غير صاحب للوردية مينفعش نربط الحركة بحد، والحارس هيرفضها.
  if new.user_id is null then
    return null;
  end if;

  -- أول وردية في الشركة بس.
  if exists (
    select 1 from public.cash_transactions ct
     where ct.company_id = new.company_id
  ) then
    return null;
  end if;

  if exists (
    select 1 from public.cash_transactions ct
     where ct.company_id = new.company_id
       and ct.source_type = 'shift_opening'
  ) then
    return null;
  end if;

  -- الخزنة الرئيسية بتاعة الفرع، وإلا الرئيسية العامة للشركة.
  select t.cash_account_id into v_account
    from public.treasuries t
   where t.company_id = new.company_id
     and t.kind = 'main'
     and t.is_active
     and t.cash_account_id is not null
     and (t.branch_id = new.branch_id or t.branch_id is null)
   order by (t.branch_id = new.branch_id) desc, t.created_at nulls last, t.id
   limit 1;

  if v_account is null then
    return null;  -- مفيش خزنة مربوطة بحساب: منعملش حركة على حساب غلط
  end if;

  -- فتح الوردية أهم من تسجيل الافتتاحي: لو الحركة نفسها فشلت (حارس، قيد،
  -- حساب مقفول) بنسجلها في gl_posting_errors ونكمّل — مش بنمنع الكاشير
  -- يفتح وردية. الاستثناء هنا جوّه block، فبيرجع لـsavepoint ومابيلغيش
  -- إدخال الوردية.
  begin
    insert into public.cash_transactions (
      company_id, branch_id, account_id, direction, amount,
      source_type, source_id, reference, notes,
      transaction_date, recorded_by, shift_id
    ) values (
      new.company_id,
      new.branch_id,
      v_account,
      'in',
      v_float,
      'shift_opening',
      new.id,
      'رصيد افتتاحي للوردية',
      'رصيد افتتاحي للوردية',
      new.opened_at,
      new.user_id,
      new.id
    );
  exception when others then
    raise warning 'shift_opening cash movement failed for shift %: %', new.id, sqlerrm;
    perform public.gl_record_error(
      new.company_id, 'shift_opening', new.id,
      format('حركة افتتاحي الوردية ماقدرتش تتسجل: %s (مبلغ %s · حساب %s)',
             sqlerrm, v_float, v_account)
    );
  end;

  return null;
end;
$function$;

comment on function public.trg_shifts_opening_cash() is
  'أول وردية في الشركة: بيسجل رصيدها الافتتاحي كحركة نقدية shift_opening على الخزنة الرئيسية. الورديات اللي بعدها مالهاش حركة (#214).';

drop trigger if exists trg_shifts_opening_cash on public.shifts;
create trigger trg_shifts_opening_cash
  after insert on public.shifts
  for each row execute function public.trg_shifts_opening_cash();

-- ----------------------------------------------------------------------------
-- مسار الترحيل: shift_opening كانت نوع مش معروف في gl_post_other_cash، فكانت
-- بتتسجل في gl_posting_errors ومش بتترحّل. بقت Dr الخزنة / Cr 3101.
-- ----------------------------------------------------------------------------

-- (1) النوع مسموح في اليومية.
alter table public.gl_journal_entries
  drop constraint if exists gl_journal_entries_source_type_check;

alter table public.gl_journal_entries
  add constraint gl_journal_entries_source_type_check
  check (source_type = any (array[
    'sale', 'sale_return', 'purchase', 'purchase_return',
    'customer_payment', 'supplier_payment', 'expense',
    'payroll', 'payroll_payment', 'stock_adjustment',
    'opening', 'manual', 'advance', 'payroll_advance_offset',
    'transfer', 'custody_transfer', 'cash_manual',
    'shift_opening'
  ]::text[]));

-- (2) التريجر ينده على الحركة الجديدة.
drop trigger if exists trg_gl_cash_other on public.cash_transactions;
create trigger trg_gl_cash_other
  after insert on public.cash_transactions
  for each row
  when (new.source_type = any (array[
    'transfer', 'custody_transfer_in', 'custody_transfer_out',
    'manual', 'shift_opening'
  ]::text[]))
  execute function public.gl_trigger_cash_other();

-- (3) الدالة تعرف النوع. باقي الجسم زي الحي بالحرف.
create or replace function public.gl_post_other_cash(p_cash_transaction_id uuid)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_row         public.cash_transactions%rowtype;
  v_counterpart text;
  v_source_type text;
  v_memo        text;
begin
  select * into v_row from public.cash_transactions
   where id = p_cash_transaction_id;
  if v_row.id is null then
    return null;
  end if;
  if coalesce(v_row.amount, 0) <= 0 then
    return null;
  end if;
  if not public.gl_ready(v_row.company_id) then
    return null;
  end if;

  case v_row.source_type
    when 'manual' then
      -- الطرف المقابل: اللي الشاشة بعتته، وإلا 1299 زي قبل كده بالحرف.
      -- coalesce + nullif + btrim بتغطي الحالات التلاتة: NULL، سلسلة فاضية،
      -- ومسافات بس.
      v_counterpart := coalesce(
        nullif(btrim(coalesce(v_row.counterpart_code, '')), ''),
        '1299'
      );
      v_source_type := 'cash_manual';
      v_memo := 'حركة خزنة يدوية';
    when 'shift_opening' then
      -- رصيد افتتاحي لأول وردية: فلوس دخلت الشركة أول مرة، فالطرف المقابل
      -- رأس المال. (الورديات اللي بعدها مبتعملش حركة أصلًا.)
      v_counterpart := '3101';
      v_source_type := 'shift_opening';
      v_memo := 'رصيد افتتاحي للوردية';
    else
      -- الأنواع دي ليها مسار ترحيل تاني، فمش خطأ إنها توصل هنا:
      --   transfer / custody_transfer_*  → gl_post_cash_transfer
      --   advance                        → gl_post_advance_cash
      --   opening                        → قيد الأرصدة الافتتاحية للشركة
      --   sale / purchase / …            → الترحيل من المستند نفسه
      if v_row.source_type in (
           'transfer', 'custody_transfer_in', 'custody_transfer_out',
           'advance', 'opening',
           'sale', 'sale_return', 'purchase', 'purchase_return',
           'supplier_payment', 'supplier_refund',
           'customer_payment', 'customer_refund',
           'expense', 'salary'
         ) then
        return null;
      end if;

      -- نوع مش معروف: مش هيترحّل في أي مكان. بنسجّله بدل ما يختفي.
      perform public.gl_record_error(
        v_row.company_id,
        coalesce(v_row.source_type, '(null)'),
        v_row.id,
        format('نوع حركة نقدية من غير مسار ترحيل: % (مبلغ %s · حساب %s)',
               coalesce(v_row.source_type, '(null)'), v_row.amount, v_row.account_id)
      );
      return null;
  end case;

  perform public.gl_ensure_cash_movement_accounts(v_row.company_id);

  return public._gl_post_entry_core(
    v_row.company_id,
    coalesce(v_row.transaction_date, now()),
    v_source_type,
    v_row.id,
    public.gl_other_cash_lines(
      v_row.company_id, v_row.account_id, coalesce(v_row.direction, 'out'),
      v_row.amount, v_counterpart,
      coalesce(v_row.reference, v_row.notes, v_memo)
    ),
    v_memo || ': ' || coalesce(v_row.reference, v_row.notes, ''),
    null
  );
end;
$function$;

commit;
