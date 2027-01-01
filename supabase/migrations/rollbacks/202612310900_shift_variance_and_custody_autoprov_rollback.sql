-- ============================================================================
-- Rollback : 202612310900_shift_variance_and_custody_autoprov
-- بيرجّع الدوال الأربعة لتعريفها اللي كان على القاعدة الحية قبل الميجريشن
-- (منسوخ من pg_get_functiondef بتاريخ 2026-12-31)، ويشيل نوع الحركة
-- 'shift_variance' من قيد cash_transactions.
--
-- ملاحظة: حركات الفرق اللي اتسجلت بالفعل لازم تتحذف/تترجع قبل الـrollback،
-- وإلا قيد source_type هيرفضها. الملف بيشيلها بشرط نوعها بس.
-- ============================================================================

begin;

delete from public.gl_journal_entries
 where source_type = 'shift_variance';
delete from public.cash_transactions
 where source_type = 'shift_variance';

alter table public.cash_transactions
  drop constraint if exists cash_transactions_source_type_valid;

alter table public.cash_transactions
  add constraint cash_transactions_source_type_valid check (
    source_type = any (array[
      'sale', 'sale_return', 'purchase', 'purchase_return',
      'customer_payment', 'customer_refund',
      'supplier_payment', 'supplier_refund',
      'expense', 'salary', 'advance', 'transfer', 'opening',
      'shift_opening', 'manual',
      'custody_transfer_in', 'custody_transfer_out'
    ])
  );

CREATE OR REPLACE FUNCTION public.close_shift_with_count(p_shift_id uuid, p_counted_cash numeric, p_notes text DEFAULT NULL::text)
 RETURNS shifts
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_shift       public.shifts;
  v_movement    numeric;
  v_expected    numeric;
  v_has_opening boolean;
  v_actor       uuid := auth.uid();
begin
  select * into v_shift from public.shifts where id = p_shift_id for update;

  if v_shift.id is null then
    raise exception using errcode = 'P0001', message = 'shift_not_found';
  end if;

  -- الملكية: العضو النشط في نفس الشركة، وبعدها إما صاحب الوردية أو دور
  -- إداري. الرد واحد في الحالتين عشان ما نسرّبش وجود وردية لغير أعضاء الشركة.
  if v_actor is not null then
    if not public.is_company_member(v_shift.company_id) then
      raise exception using errcode = 'P0001', message = 'shift_not_found';
    end if;

    if v_shift.user_id is distinct from v_actor
       and not public.has_company_role(
             v_shift.company_id,
             array['owner', 'admin', 'manager']
           ) then
      raise exception using
        errcode = '42501',
        message = 'shift_not_yours',
        detail  = 'Only the person whose shift this is, or an owner/admin/manager of the company, can close it.',
        hint    = 'Ask a manager to close the shift.';
    end if;
  end if;

  if v_shift.status <> 'open' then
    raise exception using errcode = 'P0001', message = 'shift_already_closed';
  end if;

  if p_counted_cash is null or p_counted_cash < 0 then
    raise exception using errcode = 'P0001', message = 'counted_cash_required';
  end if;

  -- اللي بيتعد في الدرج هو حركات حسابات الكاش. بطاقة أو بنك أو إنستاباي
  -- مش موجودين في الدرج، فمش بيدخلوا في المتوقع.
  select coalesce(sum(case when ct.direction = 'in' then ct.amount else -ct.amount end), 0)
    into v_movement
    from public.cash_transactions ct
    join public.cash_accounts ca on ca.id = ct.account_id
   where ct.shift_id = p_shift_id
     and ca.type     = 'cash';

  -- الوردية اللي ليها حركة افتتاحي: الافتتاحي داخل في الحركات خلاص.
  -- الوردية اللي ملهاش (قديمة، أو مفتوحة قبل ما التريجر يتنفذ): الأساس القديم.
  select exists (
    select 1 from public.cash_transactions ct
     where ct.shift_id = p_shift_id
       and ct.source_type = 'shift_opening'
  ) into v_has_opening;

  if v_has_opening then
    v_expected := v_movement;
  else
    v_expected := coalesce(v_shift.opening_float, v_shift.opening_balance, 0) + v_movement;
  end if;

  update public.shifts
     set status                  = 'closed',
         closed_at               = now(),
         opening_float           = coalesce(v_shift.opening_float, v_shift.opening_balance, 0),
         counted_cash            = p_counted_cash,
         expected_closing_balance = v_expected,
         actual_closing_balance  = p_counted_cash,
         variance                = p_counted_cash - v_expected,
         notes                   = coalesce(p_notes, v_shift.notes)
   where id = p_shift_id
  returning * into v_shift;

  return v_shift;
end;
$function$;

CREATE OR REPLACE FUNCTION public.gl_post_other_cash(p_cash_transaction_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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

CREATE OR REPLACE FUNCTION public.gl_cash_movement_has_entry(p_cash_transaction_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1
      from public.cash_transactions ct
      join public.gl_journal_entries e
        on e.company_id = ct.company_id
       and e.reversal_of is null
     where ct.id = p_cash_transaction_id
       and (
         -- manual: المفتاح هو رقم الحركة.
         (ct.source_type = 'manual'
          and e.source_type = 'cash_manual'
          and e.source_id = ct.id)

         -- advance: رقم الحركة في المسار الحالي، ومستند السلفة في مسارات
         -- أقدم/تانية — بنقبل الاتنين.
         or (ct.source_type = 'advance'
             and e.source_type = 'advance'
             and e.source_id in (ct.id, ct.source_id))

         -- transfer: المفتاح المشترك بين الرجلين.
         or (ct.source_type = 'transfer'
             and e.source_type = 'transfer'
             and e.source_id = ct.source_id)

         -- تحويل العهدة: المفتاح هو رقم رجل الـout.
         or (ct.source_type in ('custody_transfer_in', 'custody_transfer_out')
             and e.source_type = 'custody_transfer'
             and e.source_id in (
               select ct2.id
                 from public.cash_transactions ct2
                where ct2.company_id = ct.company_id
                  and ct2.source_type in ('custody_transfer_in', 'custody_transfer_out')
                  and ct2.reference = ct.reference
             ))

         -- الحركات المرتبطة بمستند: القيد مفتاحه رقم المستند.
         or (ct.source_type in (
               'sale', 'sale_return',
               'purchase', 'purchase_return',
               'customer_payment', 'customer_refund',
               'supplier_payment', 'supplier_refund',
               'expense', 'salary'
             )
             and ct.source_id is not null
             and e.source_id = ct.source_id)

         -- الرصيد الافتتاحي: قيد واحد للشركة.
         or (ct.source_type = 'opening'
             and e.source_type = 'opening'
             and e.source_id = ct.company_id)
       )
  );
$function$;

CREATE OR REPLACE FUNCTION public.shift_expected_cash(p_shift_id uuid)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
           when exists (
             select 1 from public.cash_transactions ct
              where ct.shift_id = p_shift_id
                and ct.source_type = 'shift_opening'
           )
           then coalesce(m.movement, 0)
           else coalesce(s.opening_float, s.opening_balance, 0) + coalesce(m.movement, 0)
         end
    from public.shifts s
    left join lateral (
      select coalesce(sum(case when ct.direction = 'in' then ct.amount else -ct.amount end), 0) as movement
        from public.cash_transactions ct
        join public.cash_accounts ca on ca.id = ct.account_id
       where ct.shift_id = p_shift_id
         and ca.type = 'cash'
    ) m on true
   where s.id = p_shift_id;
$function$;

drop function if exists public.shift_cash_account_id(uuid);

commit;
