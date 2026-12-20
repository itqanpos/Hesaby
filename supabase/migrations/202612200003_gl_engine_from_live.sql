-- GL / payroll engine aligned with the live production definitions (2026-12-20).
-- Source: pg_get_functiondef() snapshot of the live database.
--
-- WHY THIS FILE EXISTS
--   Comparing every GL/payroll function in the repository against production:
--   91 identical, 15 different, 1 missing (gl_code_for_cash_type).
--   The 15 differences are not cosmetic. Production carries four things the
--   migrations never got:
--     1. The reversal model - "reversed_by is null" guards on every lookup that
--        binds a journal entry to its source, plus gl_active_entry_id in
--        gl_reverse_source. Without them a reversed entry counts as live.
--     2. Cash-account aware account codes - cash_accounts.gl_code wins over the
--        method-based code (gl_cash_code_for_cash_account), used by the sale and
--        customer-payment line builders.
--     3. Custody transfers as a first-class cash source type
--        (custody_transfer_in / custody_transfer_out) across the posting
--        function, the trigger, the retry router and the other-cash logic.
--     4. Supplier-payment aware purchase lines - a purchase whose paid_amount
--        has no supplier_payments row splits the cash leg differently.
--
-- WHAT IT DOES
--   create or replace only. Bodies copied verbatim from production. No drops, no
--   table changes, no logic changes, no reformatting.
--
-- RUN ORDER
--   After the baseline, like any other migration.
--
-- NOTE
--   Already applied in production. This file exists so that a fresh or staging
--   environment matches production.

-- ===== gl_customer_payment_lines(p_payment customer_payments) =====
CREATE OR REPLACE FUNCTION public.gl_customer_payment_lines(p_payment customer_payments)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_array(
    jsonb_build_object('account',
      coalesce(
        -- حساب الحركة النقدية اللي التحصيل ده اتسجل عليها فعلاً.
        (select case when ct.account_id is not null
                     then public.gl_cash_code_for_cash_account(p_payment.company_id, ct.account_id)
                     else public.gl_cash_code_for_method(p_payment.company_id, p_payment.method)
                end
           from public.cash_transactions ct
          where ct.company_id  = p_payment.company_id
            and ct.source_type = 'customer_payment'
            and ct.source_id   = p_payment.id
          order by ct.created_at
          limit 1),
        -- مفيش حركة نقدية (تحصيل قديم أو بلا صندوق): طريقة الدفع زي الأول.
        public.gl_cash_code_for_method(p_payment.company_id, p_payment.method)),
      'debit', p_payment.amount, 'credit', 0),
    jsonb_build_object('account', '1201', 'debit', 0, 'credit', p_payment.amount)
      || public.gl_party('customer', p_payment.customer_id)
  );
$function$;

-- ===== gl_purchase_lines(p_purchase purchases) =====
CREATE OR REPLACE FUNCTION public.gl_purchase_lines(p_purchase purchases)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_lines    jsonb := '[]'::jsonb;
  v_paid     numeric(15,4) := coalesce(p_purchase.paid_amount, 0);
  v_direct   numeric(15,4) := 0;
  v_net      numeric(15,4);
  v_owed     numeric(15,4);
  v_cash     text;
begin
  v_net := coalesce(p_purchase.subtotal, 0) - coalesce(p_purchase.discount, 0);
  if v_net > 0 then
    v_lines := v_lines || jsonb_build_object(
      'account', '1301', 'debit', v_net, 'credit', 0
    );
  end if;
  if coalesce(p_purchase.tax_amount, 0) > 0 then
    v_lines := v_lines || jsonb_build_object(
      'account', '1401', 'debit', p_purchase.tax_amount, 'credit', 0
    );
  end if;

  -- المدفوع «نقدًا وقت الإنشاء» بس. لو فيه صف دفعة مورد، الفلوس خرجت من قيد
  -- الدفعة، وخصمها هنا تاني بيدائن الخزنة مرتين.
  if v_paid > 0 and not exists (
       select 1 from public.supplier_payments sp
        where sp.purchase_id = p_purchase.id
     ) then
    v_direct := v_paid;
  end if;

  if v_direct > 0 then
    -- كود الحساب من الحركة النقدية اللي اتكتبت فعلاً، ومش من طريقة الدفع.
    v_cash := coalesce(
      (select public.gl_cash_code_for_cash_account(p_purchase.company_id, ct.account_id)
         from public.cash_transactions ct
        where ct.company_id = p_purchase.company_id
          and ct.source_type = 'purchase'
          and ct.source_id = p_purchase.id
        order by ct.created_at
        limit 1),
      public.gl_cash_code_for_method(p_purchase.company_id, p_purchase.payment_method)
    );
    v_lines := v_lines || jsonb_build_object(
      'account', v_cash, 'debit', 0, 'credit', v_direct
    );
  end if;

  v_owed := coalesce(p_purchase.total, 0) - v_direct;
  if v_owed > 0 then
    v_lines := v_lines || (jsonb_build_object(
      'account', '2201', 'debit', 0, 'credit', v_owed
    ) || public.gl_party('supplier', p_purchase.supplier_id));
  elsif v_owed < 0 then
    v_lines := v_lines || (jsonb_build_object(
      'account', '2201', 'debit', -v_owed, 'credit', 0
    ) || public.gl_party('supplier', p_purchase.supplier_id));
  end if;

  return v_lines;
end;
$function$;

-- ===== gl_sale_lines(p_sale sales) =====
CREATE OR REPLACE FUNCTION public.gl_sale_lines(p_sale sales)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_lines     jsonb := '[]'::jsonb;
  v_pay       record;
  v_collected numeric(15,4) := 0;
  v_owed      numeric(15,4);
  v_cogs      numeric(15,4) := 0;
begin
  for v_pay in
    select case when x.account_id is not null
                then public.gl_cash_code_for_cash_account(p_sale.company_id, x.account_id)
                else public.gl_cash_code_for_method(p_sale.company_id, x.payment_method)
           end as code,
           sum(x.amount) as amount
      from (
        select sp.payment_method,
               sp.amount,
               -- `cash_transactions.sale_payment_id` هو الربط المباشر بين
               -- صف الدفعة والحركة النقدية. (مفيش `source_type='sale_payment'`
               -- في القاعدة: حركة البيع بتتسجل `source_type='sale'` و
               -- `source_id` = الفاتورة، فالربط الصح بالعمود ده.)
               (select ct.account_id
                  from public.cash_transactions ct
                 where ct.sale_payment_id = sp.id
                 order by ct.created_at
                 limit 1) as account_id
          from public.sale_payments sp
         where sp.sale_id = p_sale.id
           and sp.amount > 0
      ) x
     group by 1
  loop
    v_collected := v_collected + v_pay.amount;
    v_lines := v_lines || jsonb_build_object(
      'account', v_pay.code,
      'debit', v_pay.amount,
      'credit', 0,
      'memo', 'تحصيل بيع'
    );
  end loop;

  if v_collected = 0 and coalesce(p_sale.paid_amount, 0) > 0 then
    v_collected := p_sale.paid_amount;
    v_lines := v_lines || jsonb_build_object(
      'account', '1101',
      'debit', p_sale.paid_amount,
      'credit', 0,
      'memo', 'محصَّل بدون صف دفع'
    );
  end if;

  v_owed := coalesce(p_sale.total, 0) - v_collected;
  if v_owed > 0 then
    v_lines := v_lines || (jsonb_build_object(
      'account', '1201', 'debit', v_owed, 'credit', 0
    ) || public.gl_party('customer', p_sale.customer_id));
  elsif v_owed < 0 then
    v_lines := v_lines || (jsonb_build_object(
      'account', '1201', 'debit', 0, 'credit', -v_owed,
      'memo', 'دفعة زيادة على الفاتورة'
    ) || public.gl_party('customer', p_sale.customer_id));
  end if;

  if coalesce(p_sale.discount, 0) > 0 then
    v_lines := v_lines || jsonb_build_object(
      'account', '4102', 'debit', p_sale.discount, 'credit', 0
    );
  end if;
  if coalesce(p_sale.subtotal, 0) > 0 then
    v_lines := v_lines || jsonb_build_object(
      'account', '4101', 'debit', 0, 'credit', p_sale.subtotal
    );
  end if;
  if coalesce(p_sale.tax_amount, 0) > 0 then
    v_lines := v_lines || jsonb_build_object(
      'account', '2101', 'debit', 0, 'credit', p_sale.tax_amount
    );
  end if;

  select coalesce(sum(-sm.quantity * coalesce(sm.unit_cost, 0)), 0)
    into v_cogs
    from public.stock_movements sm
   where sm.company_id = p_sale.company_id
     and sm.reference_type = 'sale'
     and sm.reference_id = p_sale.id
     and sm.quantity < 0;

  if v_cogs > 0 then
    v_lines := v_lines || jsonb_build_object(
      'account', '5101', 'debit', v_cogs, 'credit', 0
    ) || jsonb_build_object(
      'account', '1301', 'debit', 0, 'credit', v_cogs
    );
  end if;

  return v_lines;
end;
$function$;

-- ===== _gl_post_entry_core(p_company_id uuid, p_entry_date timestamp with time zone, p_source_type text, p_source_id uuid, p_lines jsonb, p_memo text, p_reversal_of uuid) =====
CREATE OR REPLACE FUNCTION public._gl_post_entry_core(p_company_id uuid, p_entry_date timestamp with time zone, p_source_type text, p_source_id uuid, p_lines jsonb, p_memo text DEFAULT NULL::text, p_reversal_of uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_existing  uuid;
  v_entry_id  uuid;
  v_entry_no  bigint;
  v_debit     numeric(15,4) := 0;
  v_credit    numeric(15,4) := 0;
  v_line      jsonb;
  v_i         int := 0;
  v_d         numeric(15,4);
  v_c         numeric(15,4);
  v_account   public.gl_accounts%rowtype;
begin
  if p_source_id is not null and p_reversal_of is null then
    select id into v_existing
      from public.gl_journal_entries
     where company_id = p_company_id
       and source_type = p_source_type
       and source_id = p_source_id
       and reversal_of is null
       and reversed_by is null;
    if v_existing is not null then
      return v_existing;
    end if;
  end if;

  if p_lines is null or jsonb_typeof(p_lines) <> 'array' or jsonb_array_length(p_lines) = 0 then
    raise exception 'A journal entry needs at least one line' using errcode = '22023';
  end if;

  perform pg_advisory_xact_lock(hashtext('gl_entry_no:' || p_company_id::text));
  select coalesce(max(entry_no), 0) + 1 into v_entry_no
    from public.gl_journal_entries where company_id = p_company_id;

  insert into public.gl_journal_entries
    (company_id, entry_no, entry_date, memo, source_type, source_id, status,
     reversal_of, created_by)
  values
    (p_company_id, v_entry_no, p_entry_date, left(p_memo, 500), p_source_type,
     p_source_id, 'posted', p_reversal_of, auth.uid())
  returning id into v_entry_id;

  for v_line in select * from jsonb_array_elements(p_lines) loop
    v_d := coalesce((v_line ->> 'debit')::numeric, 0);
    v_c := coalesce((v_line ->> 'credit')::numeric, 0);

    if v_d = 0 and v_c = 0 then
      continue;
    end if;
    if v_d < 0 or v_c < 0 then
      raise exception 'A journal line cannot carry a negative amount (%)',
        v_line using errcode = '23514';
    end if;
    if v_d > 0 and v_c > 0 then
      raise exception 'A journal line moves one side only (%)', v_line
        using errcode = '23514';
    end if;

    select * into v_account
      from public.gl_accounts
     where company_id = p_company_id
       and code = (v_line ->> 'account');
    if v_account.id is null then
      raise exception 'GL account % does not exist for this company',
        (v_line ->> 'account') using errcode = '23503';
    end if;

    v_i := v_i + 1;
    insert into public.gl_journal_lines
      (entry_id, company_id, line_no, account_id, debit, credit, memo,
       party_type, party_id)
    values (
      v_entry_id, p_company_id, v_i, v_account.id, v_d, v_c,
      v_line ->> 'memo',
      v_line ->> 'party_type',
      (v_line ->> 'party_id')::uuid
    );

    v_debit := v_debit + v_d;
    v_credit := v_credit + v_c;
  end loop;

  if v_i = 0 then
    raise exception 'A journal entry needs at least one line with a value'
      using errcode = '22023';
  end if;
  if v_debit <> v_credit then
    raise exception 'Journal entry does not balance: debit % <> credit %',
      v_debit, v_credit using errcode = '23514';
  end if;

  return v_entry_id;
end;
$function$;

-- ===== gl_post_cash_transfer(p_cash_transaction_id uuid) =====
CREATE OR REPLACE FUNCTION public.gl_post_cash_transfer(p_cash_transaction_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row       public.cash_transactions%rowtype;
  v_pair      public.cash_transactions%rowtype;
  v_out       public.cash_transactions%rowtype;
  v_in        public.cash_transactions%rowtype;
  v_code_out  text;
  v_code_in   text;
  v_is_custody boolean;
  v_entry_type text;
  v_entry_key uuid;
  v_pair_type text;
begin
  select * into v_row from public.cash_transactions
   where id = p_cash_transaction_id;

  if v_row.id is null then
    return null;
  end if;
  if v_row.source_type not in ('transfer', 'custody_transfer_in', 'custody_transfer_out') then
    return null;
  end if;
  if coalesce(v_row.amount, 0) <= 0 then
    return null;
  end if;
  if not public.gl_ready(v_row.company_id) then
    return null;
  end if;

  v_is_custody := v_row.source_type in ('custody_transfer_in', 'custody_transfer_out');
  v_pair_type  := case when v_is_custody then v_row.source_type
                       else 'transfer' end;
  v_entry_type := case when v_is_custody then 'custody_transfer'
                       else 'transfer' end;

  -- الطرف التاني:
  --   تحويل عادي: نفس `source_id` (زي الأول بالحرف).
  --   تحويل عهدة: نفس `reference` (الرجلين بيتكتبوا بـv_ref واحد، والـid
  --   مختلف على كل رجل) — ومن غير reference بنرجع لـsource_id.
  if v_is_custody and v_row.reference is not null then
    select * into v_pair
      from public.cash_transactions ct
     where ct.company_id = v_row.company_id
       and ct.source_type in ('custody_transfer_in', 'custody_transfer_out')
       and ct.reference = v_row.reference
       and ct.direction <> v_row.direction
       and ct.id <> v_row.id
     order by abs(extract(epoch from (ct.transaction_date - v_row.transaction_date))),
              ct.id
     limit 1;
  elsif v_row.source_id is not null then
    select * into v_pair
      from public.cash_transactions ct
     where ct.company_id = v_row.company_id
       and ct.source_type = v_pair_type
       and ct.source_id = v_row.source_id
       and ct.direction <> v_row.direction
       and ct.id <> v_row.id
     order by abs(extract(epoch from (ct.transaction_date - v_row.transaction_date))),
              ct.id
     limit 1;
  end if;

  if v_pair.id is null then
    -- لسه ما اتكتبش (أو التحويل اتسجل بحركة واحدة). مش بنرحّل حاجة،
    -- والحركة بتظهر في gl_unpaired_cash_movements للمراجعة.
    return null;
  end if;

  v_out := case when v_row.direction = 'out' then v_row else v_pair end;
  v_in  := case when v_row.direction = 'in' then v_row else v_pair end;

  v_code_out := public.gl_cash_code_for_cash_account(v_row.company_id, v_out.account_id);
  v_code_in  := public.gl_cash_code_for_cash_account(v_row.company_id, v_in.account_id);

  if v_code_out = v_code_in then
    -- الخزنتين على نفس حساب الدفتر: مفيش أثر محاسبي، ومفيش قيد صفري.
    return null;
  end if;

  -- مفتاح القيد: id رجل الـout. نداء الـtrigger من أي رجل بيحسب نفس المفتاح،
  -- فالحماية من التكرار بتخلي القيد واحد.
  v_entry_key := case when v_is_custody then v_out.id
                      else coalesce(v_row.source_id, v_out.id) end;

  return public._gl_post_entry_core(
    v_row.company_id,
    coalesce(v_in.transaction_date, v_row.transaction_date, now()),
    v_entry_type,
    v_entry_key,
    jsonb_build_array(
      jsonb_build_object('account', v_code_in, 'debit', v_in.amount, 'credit', 0,
                         'memo', case when v_is_custody then 'عهدة واردة' else 'تحويل وارد' end),
      jsonb_build_object('account', v_code_out, 'debit', 0, 'credit', v_out.amount,
                         'memo', case when v_is_custody then 'عهدة صادرة' else 'تحويل صادر' end)
    ),
    case when v_is_custody
         then 'تحويل عهدة: ' else 'تحويل بين خزنتين: ' end
      || coalesce(v_row.reference, ''),
    null
  );
end;
$function$;

-- ===== gl_post_other_cash(p_cash_transaction_id uuid) =====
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

-- ===== gl_add_document_cost(p_source_type text, p_source_id uuid) =====
CREATE OR REPLACE FUNCTION public.gl_add_document_cost(p_source_type text, p_source_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_entry       public.gl_journal_entries%rowtype;
  v_cogs        numeric(15,4) := 0;
  v_line_no     int;
  v_company     uuid;
  v_debit_id    uuid;
  v_credit_id   uuid;
  v_debit_line  uuid;
  v_credit_line uuid;
begin
  select * into v_entry
    from public.gl_journal_entries
   where source_type = p_source_type
     and source_id = p_source_id
     and reversal_of is null
     and reversed_by is null
     and status = 'posted'
   order by entry_no desc
   limit 1;

  if v_entry.id is null then
    return;
  end if;

  v_company := v_entry.company_id;

  if p_source_type = 'sale' then
    select coalesce(sum(-sm.quantity * coalesce(sm.unit_cost, 0)), 0)
      into v_cogs
      from public.stock_movements sm
     where sm.company_id = v_company
       and sm.reference_type = 'sale'
       and sm.reference_id = p_source_id
       and sm.quantity < 0;
  elsif p_source_type = 'sale_return' then
    select coalesce(sum(sm.quantity * coalesce(sm.unit_cost, 0)), 0)
      into v_cogs
      from public.stock_movements sm
     where sm.company_id = v_company
       and sm.reference_type = 'sale_return'
       and sm.reference_id = p_source_id
       and sm.quantity > 0;
  else
    return;
  end if;

  if v_cogs <= 0 then
    return;
  end if;

  if p_source_type = 'sale' then
    select id into v_debit_id from public.gl_accounts
     where company_id = v_company and code = '5101';
    select id into v_credit_id from public.gl_accounts
     where company_id = v_company and code = '1301';
  else
    select id into v_debit_id from public.gl_accounts
     where company_id = v_company and code = '1301';
    select id into v_credit_id from public.gl_accounts
     where company_id = v_company and code = '5101';
  end if;

  if v_debit_id is null or v_credit_id is null then
    return;
  end if;

  select id into v_debit_line
    from public.gl_journal_lines
   where entry_id = v_entry.id and account_id = v_debit_id and debit > 0
   limit 1;
  select id into v_credit_line
    from public.gl_journal_lines
   where entry_id = v_entry.id and account_id = v_credit_id and credit > 0
   limit 1;

  -- A sale with several items writes one movement per item, so this runs more
  -- than once per document: the pair is set to the total, not added to.
  if v_debit_line is not null and v_credit_line is not null then
    update public.gl_journal_lines set debit = v_cogs where id = v_debit_line;
    update public.gl_journal_lines set credit = v_cogs where id = v_credit_line;
    return;
  end if;

  select coalesce(max(line_no), 0) into v_line_no
    from public.gl_journal_lines where entry_id = v_entry.id;

  if v_debit_line is null then
    insert into public.gl_journal_lines
      (entry_id, company_id, line_no, account_id, debit, credit, memo)
    values (v_entry.id, v_company, v_line_no + 1, v_debit_id, v_cogs, 0,
            'تكلفة المستند');
    v_line_no := v_line_no + 1;
  end if;

  if v_credit_line is null then
    insert into public.gl_journal_lines
      (entry_id, company_id, line_no, account_id, debit, credit, memo)
    values (v_entry.id, v_company, v_line_no + 1, v_credit_id, 0, v_cogs,
            'تكلفة المستند');
  end if;
end;
$function$;

-- ===== gl_balance_sheet(p_company_id uuid, p_as_of date) =====
CREATE OR REPLACE FUNCTION public.gl_balance_sheet(p_company_id uuid, p_as_of date)
 RETURNS TABLE(section text, code text, name text, amount numeric, sort_key integer)
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_fy_start date;
  v_prior    numeric;
  v_current  numeric;
begin
  v_fy_start := public.gl_fiscal_year_start(p_company_id, p_as_of);

  return query
  select case a.kind
           when 'asset' then 'asset'
           when 'liability' then 'liability'
           else 'equity'
         end,
         a.code,
         a.name,
         case when a.kind = 'asset'
              then sum(l.debit - l.credit)
              else sum(l.credit - l.debit)
         end,
         (case a.kind when 'asset' then 1 when 'liability' then 2 else 3 end) * 1000
           + row_number() over (order by a.code)::int
    from public.gl_accounts a
    join public.gl_journal_lines l on l.account_id = a.id
    join public.gl_journal_entries e on e.id = l.entry_id
   where a.company_id = p_company_id
     and a.kind in ('asset', 'liability', 'equity')
     and e.status = 'posted'
       and e.reversal_of is null
     and e.entry_date::date <= p_as_of
   group by a.id, a.kind, a.code, a.name
  having sum(l.debit - l.credit) <> 0;

  select coalesce(sum(l.credit - l.debit), 0) into v_prior
    from public.gl_journal_lines l
    join public.gl_journal_entries e on e.id = l.entry_id
    join public.gl_accounts a on a.id = l.account_id
   where l.company_id = p_company_id
     and a.kind in ('revenue', 'expense')
     and e.status = 'posted'
       and e.reversal_of is null
     and e.entry_date::date < v_fy_start;

  select coalesce(sum(l.credit - l.debit), 0) into v_current
    from public.gl_journal_lines l
    join public.gl_journal_entries e on e.id = l.entry_id
    join public.gl_accounts a on a.id = l.account_id
   where l.company_id = p_company_id
     and a.kind in ('revenue', 'expense')
     and e.status = 'posted'
       and e.reversal_of is null
     and e.entry_date::date >= v_fy_start
     and e.entry_date::date <= p_as_of;

  if v_prior <> 0 then
    return query select 'equity'::text, '3299'::text,
      'أرباح سنوات سابقة غير مقفلة'::text, v_prior, 3300;
  end if;
  if v_current <> 0 then
    return query select 'equity'::text, '3298'::text,
      'صافي ربح الفترة'::text, v_current, 3301;
  end if;
  return;
end;
$function$;

-- ===== gl_cash_code_for_cash_account(p_company_id uuid, p_cash_account_id uuid) =====
CREATE OR REPLACE FUNCTION public.gl_cash_code_for_cash_account(p_company_id uuid, p_cash_account_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_code text;
  v_type text;
begin
  if p_cash_account_id is not null then
    -- كود الحساب نفسه بيتقدّم: حساب عهدة مندوب مرحّل على 1203 مش على 1101.
    select ca.gl_code into v_code
      from public.cash_accounts ca
     where ca.id = p_cash_account_id
       and ca.company_id = p_company_id;
    if v_code is not null then
      return v_code;
    end if;

    select code into v_code
      from public.gl_accounts
     where company_id = p_company_id
       and cash_account_id = p_cash_account_id;
    if v_code is not null then
      return v_code;
    end if;

    select type into v_type
      from public.cash_accounts
     where id = p_cash_account_id
       and company_id = p_company_id;
  end if;

  if v_type is not null and v_type <> 'cash' then
    return '1102';
  end if;
  return '1101';
end;
$function$;

-- ===== gl_code_for_cash_type(p_type text) =====
CREATE OR REPLACE FUNCTION public.gl_code_for_cash_type(p_type text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case
    when p_type = 'card' then '1102'
    when p_type = 'bank' then '1102'
    when p_type = 'instapay' then '1102'
    else '1101'
  end;
$function$;

-- ===== gl_income_statement(p_company_id uuid, p_from date, p_to date) =====
CREATE OR REPLACE FUNCTION public.gl_income_statement(p_company_id uuid, p_from date, p_to date)
 RETURNS TABLE(code text, name text, kind text, amount numeric)
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select a.code,
         a.name,
         a.kind,
         sum(case when a.kind = 'revenue'
                  then l.credit - l.debit
                  else l.debit - l.credit end)
    from public.gl_accounts a
    join public.gl_journal_lines l on l.account_id = a.id
    join public.gl_journal_entries e on e.id = l.entry_id
   where a.company_id = p_company_id
     and a.kind in ('revenue', 'expense')
     and e.status = 'posted'
       and e.reversal_of is null
     and e.entry_date::date >= p_from
     and e.entry_date::date <= p_to
   group by a.id, a.code, a.name, a.kind
  having sum(case when a.kind = 'revenue'
                  then l.credit - l.debit
                  else l.debit - l.credit end) <> 0
   order by a.code;
$function$;

-- ===== gl_retry_posting(p_company_id uuid, p_source_type text, p_source_id uuid) =====
CREATE OR REPLACE FUNCTION public.gl_retry_posting(p_company_id uuid, p_source_type text, p_source_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_entry uuid;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;
  if p_source_id is null then
    raise exception 'A retry needs the document id' using errcode = '22023';
  end if;

  case p_source_type
    when 'sale' then
      v_entry := public.gl_post_sale(p_source_id);
    when 'sale_return' then
      v_entry := public.gl_post_sale_return(p_source_id);
    when 'purchase' then
      v_entry := public.gl_post_purchase(p_source_id);
    when 'purchase_return' then
      v_entry := public.gl_post_purchase_return(p_source_id);
    when 'expense' then
      v_entry := public.gl_post_expense(p_source_id);
    when 'customer_payment' then
      v_entry := public.gl_post_customer_payment(p_source_id);
    when 'supplier_payment' then
      v_entry := public.gl_post_supplier_payment(p_source_id);
    when 'payroll' then
      v_entry := public.gl_post_payroll_accrual(p_source_id);
      if v_entry is null and public.gl_post_salary(p_source_id) is not null then
        select id into v_entry
          from public.gl_journal_entries
         where company_id = p_company_id
           and source_type = 'payroll_payment'
           and source_id = p_source_id
           and reversal_of is null
         limit 1;
      end if;
    when 'payroll_payment' then
      v_entry := public.gl_post_salary(p_source_id);
    -- الحركات النقدية: `p_source_id` هو `cash_transactions.id`.
    when 'manual' then
      v_entry := public.gl_post_other_cash(p_source_id);
    when 'advance' then
      v_entry := public.gl_post_advance_cash(p_source_id);
    when 'transfer', 'custody_transfer_in', 'custody_transfer_out' then
      v_entry := public.gl_post_cash_transfer(p_source_id);
    else
      raise exception 'Unknown document type %', p_source_type
        using errcode = '22023';
  end case;

  if v_entry is null then
    select id into v_entry
      from public.gl_journal_entries
     where company_id = p_company_id
       and source_id = p_source_id
       and reversal_of is null
     order by entry_no
     limit 1;
  end if;

  if v_entry is null and not public.gl_document_has_value(p_source_type, p_source_id) then
    delete from public.gl_posting_errors
     where company_id = p_company_id and source_id = p_source_id;
    return null;
  end if;

  if v_entry is null then
    raise exception 'The document still cannot be posted; the reason is unchanged.'
      using errcode = '23514';
  end if;

  delete from public.gl_posting_errors
   where company_id = p_company_id
     and source_id = p_source_id
     and source_type in (p_source_type, 'payroll', 'payroll_payment');

  return v_entry;
end;
$function$;

-- ===== gl_reverse_source(p_company_id uuid, p_source_type text, p_source_id uuid) =====
CREATE OR REPLACE FUNCTION public.gl_reverse_source(p_company_id uuid, p_source_type text, p_source_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_entry_id uuid;
begin
  v_entry_id := public.gl_active_entry_id(p_company_id, p_source_type, p_source_id);
  if v_entry_id is null then
    return null;
  end if;
  return public.gl_reverse_entry(v_entry_id);
end;
$function$;

-- ===== gl_salary_has_accrual(p_salary_id uuid) =====
CREATE OR REPLACE FUNCTION public.gl_salary_has_accrual(p_salary_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1
      from public.gl_journal_entries e
      join public.gl_journal_lines l on l.entry_id = e.id
      join public.gl_accounts a on a.id = l.account_id
     where e.source_type = 'payroll'
       and e.source_id = p_salary_id
       and e.reversal_of is null
       and e.reversed_by is null
       and a.code = '2301'
       and l.credit > 0
  );
$function$;

-- ===== gl_trigger_cash_other() =====
CREATE OR REPLACE FUNCTION public.gl_trigger_cash_other()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  begin
    if new.source_type in ('transfer', 'custody_transfer_in', 'custody_transfer_out') then
      perform public.gl_post_cash_transfer(new.id);
    else
      perform public.gl_post_other_cash(new.id);
    end if;
  exception when others then
    perform public.gl_record_error(new.company_id, new.source_type, new.id, sqlerrm);
  end;
  return null;
end;
$function$;

-- ===== gl_trigger_purchase_return() =====
CREATE OR REPLACE FUNCTION public.gl_trigger_purchase_return()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_posted   boolean;
  v_is_new   boolean := tg_op = 'INSERT';
  v_post_now boolean;
begin
  begin
    -- القرار من حالة الصف نفسه، مش من إعداد جلسة: أي مستخدم authenticated
    -- يقدر يظبط إعداد جلسة، فما ينفعش يبقى الإعداد حارس للترحيل.
    select exists (
      select 1
        from public.gl_journal_entries je
       where je.company_id = new.company_id
         and je.source_type = 'purchase_return'
         and je.source_id = new.id
         and je.reversal_of is null
         and je.reversed_by is null
    ) into v_posted;

    if v_is_new then
      -- الإدخال: بس لو الرأس داخل جاهز (confirmed بإجمالي موجب).
      v_post_now := new.status = 'confirmed' and coalesce(new.total, 0) > 0;
    else
      -- التحديث: لازم يكون انتقال فعلي، مش مجرد تعديل على صف مؤكد قديم.
      v_post_now := new.status = 'confirmed'
                    and coalesce(new.total, 0) > 0
                    and (
                      old.status is distinct from 'confirmed'
                      or (coalesce(old.total, 0) <= 0 and new.total > 0)
                    );
    end if;

    if v_post_now and not v_posted then
      perform public.gl_post_purchase_return(new.id);

    elsif not v_is_new
          and new.status = 'cancelled'
          and old.status is distinct from 'cancelled'
          and v_posted then
      -- عكس القيد بيسيب القيد الأصلي، فشرط الانتقال هو اللي بيمنع العكس
      -- المكرر لو الصف الملغي اتحدّث تاني.
      perform public.gl_reverse_source(new.company_id, 'purchase_return', new.id);
    end if;

  exception when others then
    perform public.gl_record_error(new.company_id, 'purchase_return', new.id, sqlerrm);
  end;
  return null;
end;
$function$;
