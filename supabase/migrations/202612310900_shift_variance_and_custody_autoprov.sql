-- ============================================================================
-- Migration : 202612310900_shift_variance_and_custody_autoprov.sql
-- Purpose   : ثلاث إصلاحات متأكدة بمراجعة على التطبيق الحقيقي:
--
--   1) فرق إغلاق الوردية (عجز/زيادة) بقى بيتحرك في الخزنة: حركة خزنة
--      source_type = 'shift_variance' بتتسجل مع قفل الوردية، فالمعدود هو اللي
--      بيظهر في الدرج، وبيتسجل لها قيد في اليومية (عجز → 1302 فروق الجرد
--      مدين / الدرج دائن، زيادة → الدرج مدين / 4201 إيرادات أخرى دائن).
--      وردية المندوب بتتحرك على حساب عهدته (1203) لأن
--      gl_cash_code_for_cash_account بترجّع كود الحساب.
--   2) تحويل العهدة (بضاعة أو نقدية) مابقاش يوقف على ربط ناقص: بيجيب مخزن/
--      خزنة العهدة الموجودين ملكية للمندوب، ولو مفيش بيفعّل العهدة بنفسه
--      (نفس admin_grant_rep_custody) بدل رسالة «المندوب ليس لديه مخزن عهدة».
--
-- آمنة تتكرر (create or replace / drop constraint if exists).
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 0) نوع حركة جديد: فرق إغلاق الوردية
-- ---------------------------------------------------------------------------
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
      'custody_transfer_in', 'custody_transfer_out',
      'shift_variance'
    ])
  );

-- ---------------------------------------------------------------------------
-- 0.02) قيد اليومية بيقبل نوع 'shift_variance'
-- ---------------------------------------------------------------------------
alter table public.gl_journal_entries
  drop constraint if exists gl_journal_entries_source_type_check;

alter table public.gl_journal_entries
  add constraint gl_journal_entries_source_type_check check (
    source_type = any (array[
      'sale', 'sale_return', 'purchase', 'purchase_return',
      'customer_payment', 'supplier_payment', 'expense',
      'payroll', 'payroll_payment', 'stock_adjustment', 'opening',
      'manual', 'advance', 'payroll_advance_offset', 'transfer',
      'custody_transfer', 'cash_manual', 'shift_opening', 'shift_variance'
    ])
  );

-- ---------------------------------------------------------------------------
-- 0.05) ترحيل قيد فرق الوردية
-- ---------------------------------------------------------------------------
-- تريجر الترحيل العام بيشتغل على قائمة أنواع ثابتة؛ 'shift_variance' مش فيها،
-- فالحركة كانت هتتسجل في الخزنة من غير قيد. بنضيفها للقائمة.
drop trigger if exists trg_gl_cash_other on public.cash_transactions;
create trigger trg_gl_cash_other
  after insert on public.cash_transactions
  for each row
  when (new.source_type = any (array[
    'transfer', 'custody_transfer_in', 'custody_transfer_out',
    'manual', 'shift_opening', 'shift_variance'
  ]))
  execute function public.gl_trigger_cash_other();

-- ---------------------------------------------------------------------------
-- 0.1) حساب الدرج اللي الوردية بتتحرك عليه
-- ---------------------------------------------------------------------------
create or replace function public.shift_cash_account_id(p_shift_id uuid)
returns uuid
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_account uuid;
  v_company uuid;
begin
  -- الحساب اللي الوردية اشتغلت عليه فعلاً (أكتر حساب نقدي اتكرر في حركاتها).
  select ct.account_id
    into v_account
    from public.cash_transactions ct
    join public.cash_accounts ca on ca.id = ct.account_id
   where ct.shift_id = p_shift_id
     and ca.type = 'cash'
   group by ct.account_id
   order by count(*) desc, min(ct.created_at)
   limit 1;

  if v_account is not null then
    return v_account;
  end if;

  select company_id into v_company from public.shifts where id = p_shift_id;
  if v_company is null then
    return null;
  end if;

  return public.cash_default_account_id(v_company, 'cash');
end;
$function$;

revoke all on function public.shift_cash_account_id(uuid) from public;
grant execute on function public.shift_cash_account_id(uuid) to authenticated, service_role;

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
  v_account     uuid;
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

  -- فرق الإغلاق (عجز/زيادة) لازم يتحرك في الخزنة ويتسجل في اليومية. قبل كده
  -- الرقم كان بيتكتب على الوردية بس، فالدرج يفضل بالمتوقع والدفاتر عليه.
  -- الحركة بتتسجل بعد قفل الوردية، والحارس بيتوقف للحركة دي بس لأن الوردية
  -- بقت مقفولة (ومن غير كده كان قفل وردية يوم سابق هيرفض الفرق).
  if coalesce(v_shift.variance, 0) <> 0 then
    v_account := public.shift_cash_account_id(p_shift_id);
    if v_account is not null then
      perform set_config('hesaby.cash_shift_guard', 'off', true);
      insert into public.cash_transactions (
        company_id, branch_id, account_id, direction, amount, source_type,
        source_id, reference, notes, transaction_date, recorded_by, shift_id
      ) values (
        v_shift.company_id, v_shift.branch_id, v_account,
        case when v_shift.variance < 0 then 'out' else 'in' end,
        abs(v_shift.variance), 'shift_variance', v_shift.id,
        'فرق إغلاق وردية',
        (case when v_shift.variance < 0 then 'عجز وردية' else 'زيادة وردية' end)
          || ' — متوقع ' || to_char(v_expected, 'FM999999990.00')
          || ' · معدود ' || to_char(p_counted_cash, 'FM999999990.00'),
        coalesce(v_shift.closed_at, now()), v_shift.user_id, v_shift.id
      );
      perform set_config('hesaby.cash_shift_guard', 'on', true);
    end if;
  end if;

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
    when 'shift_variance' then
      -- فرق إغلاق الوردية: العجز مصروف (فروق الجرد 1302)، والزيادة إيراد
      -- آخر (4201). الحركة نفسها في الدرج (1101) أو حساب عهدة المندوب (1203).
      v_counterpart := case when v_row.direction = 'out' then '1302' else '4201' end;
      v_source_type := 'shift_variance';
      v_memo := case when v_row.direction = 'out' then 'عجز وردية' else 'زيادة وردية' end;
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

         -- فرق إغلاق الوردية: المفتاح هو رقم حركة الخزنة.
         or (ct.source_type = 'shift_variance'
             and e.source_type = 'shift_variance'
             and e.source_id = ct.id)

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
         -- حركة فرق الإغلاق بترجع الرصيد للمعدود، مش بتغيّر المتوقع.
         and ct.source_type <> 'shift_variance'
    ) m on true
   where s.id = p_shift_id;
$function$;


CREATE OR REPLACE FUNCTION public.custody_transfer_stock(p_company_id uuid, p_rep_id uuid, p_direction text, p_items jsonb, p_notes text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_rep_wh uuid; v_main_wh uuid; v_from_wh uuid; v_to_wh uuid;
  v_from_branch uuid; v_to_branch uuid; v_from_kind text;
  v_ref uuid := gen_random_uuid(); v_item jsonb;
  v_product_id uuid; v_unit_id uuid; v_quantity numeric; v_available numeric;
  v_processed jsonb := '[]'::jsonb;
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then raise exception 'Permission denied'; end if;
  if p_direction not in ('assign','return') then raise exception 'Invalid direction: %', p_direction; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'items must be non-empty array'; end if;

  select sr.warehouse_id into v_rep_wh from public.sales_reps sr where sr.id = p_rep_id and sr.company_id = p_company_id;
  -- مخزن العهدة: الربط على المندوب، وإلا المخزن الموجود ملكية له، وإلا بنجهّز
  -- العهدة على طول. قبل كده الربط الناقص كان بيوقف التسليم برسالة
  -- «المندوب ليس لديه مخزن عهدة» ومفيش أي مسار في الواجهة يعمل المخزن.
  if v_rep_wh is null then
    select w.id into v_rep_wh
      from public.warehouses w
     where w.company_id = p_company_id
       and w.kind = 'rep_custody'
       and w.sales_rep_id = p_rep_id
     limit 1;
  end if;
  if v_rep_wh is null then
    perform public.admin_grant_rep_custody(p_company_id, p_rep_id);
    select sr.warehouse_id into v_rep_wh
      from public.sales_reps sr
     where sr.id = p_rep_id and sr.company_id = p_company_id;
  end if;
  if v_rep_wh is null then raise exception 'Rep % has no custody warehouse', p_rep_id; end if;

  -- deterministic choice of the main warehouse (was: limit 1 with no ORDER BY)
  select w.id into v_main_wh
    from public.warehouses w
   where w.company_id = p_company_id and w.kind = 'main'
   order by w.created_at nulls last, w.id
   limit 1;
  if v_main_wh is null then raise exception 'No main warehouse'; end if;

  if p_direction = 'assign' then v_from_wh := v_main_wh; v_to_wh := v_rep_wh;
  else v_from_wh := v_rep_wh; v_to_wh := v_main_wh; end if;

  select w.kind, coalesce(w.branch_id, (select b.id from public.branches b where b.company_id = p_company_id limit 1))
    into v_from_kind, v_from_branch from public.warehouses w where w.id = v_from_wh;

  select coalesce(w.branch_id, (select b.id from public.branches b where b.company_id = p_company_id limit 1))
    into v_to_branch from public.warehouses w where w.id = v_to_wh;

  if v_from_branch is null or v_to_branch is null then raise exception 'Cannot resolve branch'; end if;

  for v_item in select jsonb_array_elements(p_items) loop
    v_product_id := nullif(v_item->>'product_id','')::uuid;
    v_quantity   := nullif(v_item->>'quantity','')::numeric;
    if v_product_id is null or v_quantity is null or v_quantity <= 0 then
      raise exception 'Invalid item: product_id=%, quantity=%', v_product_id, v_quantity; end if;

    select p.default_unit_id into v_unit_id from public.products p where p.id = v_product_id and p.company_id = p_company_id;

    -- availability from the SOURCE WAREHOUSE ledger, for both directions
    select coalesce(quantity_on_hand, 0) into v_available
      from public.warehouse_balances
     where warehouse_id = v_from_wh and product_id = v_product_id;

    if coalesce(v_available, 0) < v_quantity then
      raise exception 'Insufficient stock in warehouse % for product %: available %, requested %',
        v_from_wh, v_product_id, coalesce(v_available, 0), v_quantity;
    end if;

    insert into public.stock_movements (
      company_id, branch_id, product_id, warehouse_id, unit_id,
      movement_type, quantity, unit_cost,
      reference_type, reference_id, notes, created_by
    ) values (
      p_company_id, v_from_branch, v_product_id, v_from_wh, v_unit_id,
      'custody_out', -v_quantity, null,
      'custody_transfer', v_ref, p_notes, auth.uid()
    );

    insert into public.stock_movements (
      company_id, branch_id, product_id, warehouse_id, unit_id,
      movement_type, quantity, unit_cost,
      reference_type, reference_id, notes, created_by
    ) values (
      p_company_id, v_to_branch, v_product_id, v_to_wh, v_unit_id,
      'custody_in', v_quantity, null,
      'custody_transfer', v_ref, p_notes, auth.uid()
    );

    v_processed := v_processed || jsonb_build_object('product_id', v_product_id, 'quantity', v_quantity);
  end loop;

  return jsonb_build_object(
    'reference', v_ref, 'direction', p_direction,
    'from_warehouse', v_from_wh, 'to_warehouse', v_to_wh,
    'items_count', jsonb_array_length(v_processed), 'items', v_processed
  );
end $function$;



CREATE OR REPLACE FUNCTION public.custody_transfer_cash(p_company_id uuid, p_rep_id uuid, p_direction text, p_amount numeric, p_notes text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_rep_treasury uuid;
  v_main_treasury uuid;
  v_from uuid; v_to uuid;
  v_ref uuid := gen_random_uuid();
  v_account_from uuid;
  v_account_to   uuid;
  v_from_bal numeric;
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied';
  end if;
  if p_amount is null or p_amount <= 0 then
    raise exception 'Amount must be positive';
  end if;
  if p_direction not in ('assign','return') then
    raise exception 'Invalid direction: %', p_direction;
  end if;

  select treasury_id into v_rep_treasury
  from sales_reps
  where id = p_rep_id and company_id = p_company_id;
  -- نفس مسار البضاعة: خزنة المندوب من الربط، وإلا الخزنة الموجودة ملكية له،
  -- وإلا بنجهّز العهدة (خزنة + حساب نقدي + مخزن) بدل ما التحصيل يفشل.
  if v_rep_treasury is null then
    select t.id into v_rep_treasury
      from public.treasuries t
     where t.company_id = p_company_id
       and t.kind = 'rep_custody'
       and t.sales_rep_id = p_rep_id
     limit 1;
  end if;
  if v_rep_treasury is null then
    perform public.admin_grant_rep_custody(p_company_id, p_rep_id);
    select treasury_id into v_rep_treasury
      from sales_reps
     where id = p_rep_id and company_id = p_company_id;
  end if;
  if v_rep_treasury is null then
    raise exception 'Rep % has no custody treasury', p_rep_id;
  end if;

  v_main_treasury := public._custody_main_treasury(p_company_id);

  if p_direction = 'assign' then
    v_from := v_main_treasury; v_to := v_rep_treasury;
  else
    v_from := v_rep_treasury; v_to := v_main_treasury;
  end if;

  -- ⚠️ NEW: balance check for BOTH directions
  select coalesce(balance,0) into v_from_bal
  from treasury_balances where treasury_id = v_from;

  if v_from_bal < p_amount then
    raise exception 'Insufficient source treasury balance: available % < requested %',
      v_from_bal, p_amount;
  end if;

  -- كل رجل بتاخد حساب خزنتها. قبل كده الاتنين كانوا بياخدوا أول حساب نقدي
  -- في الشركة، فالفلوس كانت بتتحرك في الخزنة وتفضل في حساب الفرع.
  select t.cash_account_id into v_account_from
    from public.treasuries t where t.id = v_from;
  select t.cash_account_id into v_account_to
    from public.treasuries t where t.id = v_to;

  if v_account_from is null or v_account_to is null then
    raise exception 'Treasury % or % has no cash account', v_from, v_to;
  end if;

  -- The drawer legs of a custody transfer are ordinary cash movements: they
  -- need an open shift for whoever records them, and the guard says so. The
  -- refusal is re-worded here so the app shows a message about the transfer.
  begin
  insert into cash_transactions
    (company_id, account_id, treasury_id, direction, amount,
     source_type, reference, notes, recorded_by, transaction_date)
  values
    (p_company_id, v_account_from, v_from, 'out', p_amount,
     'custody_transfer_out', v_ref::text, p_notes, auth.uid(), now());

  insert into cash_transactions
    (company_id, account_id, treasury_id, direction, amount,
     source_type, reference, notes, recorded_by, transaction_date)
  values
    (p_company_id, v_account_to, v_to, 'in', p_amount,
     'custody_transfer_in', v_ref::text, p_notes, auth.uid(), now());
  exception when others then
    if sqlerrm in ('shift_required', 'shift_previous_day_open') then
      raise exception using
        errcode = 'P0001',
        message = sqlerrm,
        detail  = 'A custody cash transfer was refused because the person recording it has no open shift for today.',
        hint    = case when sqlerrm = 'shift_required'
                       then 'افتح وردية أولًا، ثم أعد تحويل العهدة.'
                       else 'اقفل وردية اليوم السابق أولًا، ثم أعد تحويل العهدة.'
                  end;
    end if;
    raise;
  end;

  return jsonb_build_object(
    'reference', v_ref,
    'direction', p_direction,
    'from_treasury', v_from,
    'to_treasury', v_to,
    'amount', p_amount
  );
end $function$;


commit;
