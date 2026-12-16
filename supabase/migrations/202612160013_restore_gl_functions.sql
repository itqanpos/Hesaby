-- ============================================================================
-- 202612160013_restore_gl_functions.sql
--
-- بند (10) — تصدير دوال `public` الموجودة على الإنتاج ومش في `supabase/migrations`.
-- المجموعة: المحاسبة والترحيل (gl_*)
-- عدد الدوال: 12
--
-- المصدر: تفريغ `pg_get_functiondef` الحي (16 ديسمبر 2026) — منقول بايت ببايت.
-- الترتيب داخل الملف: الدوال اللي بتتنادى من دالة تانية بتتأخر عن اللي بتناديها
-- (مهم لدوال `LANGUAGE sql` لأن Postgres بيتحقق من جسمها وقت الإنشاء).
--
-- الصلاحيات: مسحوبة من public و anon، وممنوحة لـauthenticated و service_role.
-- أي دالة محتاجة anon لازم تتسجّل في whitelist 075 صراحةً.
--
-- التشغيل: مرجعي — محمد / الـDB agent هو اللي بينفذ.
-- ============================================================================


begin;

-- _gl_link_drawer_opening_core(uuid, uuid, date)
CREATE OR REPLACE FUNCTION public._gl_link_drawer_opening_core(p_company_id uuid, p_cash_transaction_id uuid, p_as_of date DEFAULT NULL::date)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tx        public.cash_transactions%rowtype;
  v_account   public.cash_accounts%rowtype;
  v_gl        public.gl_accounts%rowtype;
  v_capital   public.gl_accounts%rowtype;
  v_existing  public.gl_journal_entries%rowtype;
  v_entry_id  uuid;
  v_date      date;
  v_amount    numeric(15,4);
  v_lines     jsonb;
begin
  select * into v_tx
    from public.cash_transactions ct
   where ct.id = p_cash_transaction_id
     and ct.company_id = p_company_id;
  if v_tx.id is null then
    raise exception 'حركة الخزنة % مش موجودة في الشركة %.',
      p_cash_transaction_id, p_company_id using errcode = '23503';
  end if;

  if v_tx.source_type is distinct from 'opening' then
    raise exception 'الحركة % مش رصيد افتتاحي (نوعها %).', v_tx.id, v_tx.source_type
      using errcode = '23514';
  end if;

  if v_tx.source_id is not null then
    raise exception 'الحركة % مربوطة بقيد بالفعل (%).', v_tx.id, v_tx.source_id
      using errcode = '23505';
  end if;

  v_amount := abs(coalesce(v_tx.amount, 0));
  if v_amount = 0 then
    raise exception 'حركة الافتتاحي % مبلغها صفر.', v_tx.id using errcode = '22023';
  end if;

  select * into v_account
    from public.cash_accounts ca
   where ca.id = v_tx.account_id
     and ca.company_id = p_company_id;
  if v_account.id is null then
    raise exception 'حركة الافتتاحي % على حساب خزنة مش تابع للشركة.', v_tx.id
      using errcode = '23503';
  end if;

  select * into v_gl
    from public.gl_accounts a
   where a.company_id = p_company_id
     and a.cash_account_id = v_account.id;
  if v_gl.id is null then
    raise exception
      'حساب الخزنة «%» مش مربوط بحساب في دليل الحسابات، فمفيش حساب يترحّل عليه.',
      v_account.name using errcode = '23503';
  end if;

  select * into v_capital
    from public.gl_accounts a
   where a.company_id = p_company_id
     and a.code = '3101';
  if v_capital.id is null then
    select * into v_capital
      from public.gl_accounts a
     where a.company_id = p_company_id
       and a.kind = 'equity'
       and a.normal_side = 'credit'
       and a.is_postable
     order by a.code
     limit 1;
  end if;
  if v_capital.id is null then
    raise exception 'مفيش حساب حقوق ملكية في دليل الحسابات.'
      using errcode = '23503';
  end if;

  select * into v_existing
    from public.gl_journal_entries e
   where e.company_id = p_company_id
     and e.source_type = 'opening'
     and e.source_id = p_company_id
     and e.reversal_of is null
   limit 1;
  if v_existing.id is not null then
    raise exception
      'الشركة عندها قيد أرصدة افتتاحية بالفعل (قيد #%). بيتعدّل من شاشة «الأرصدة الافتتاحية»، مش بربط حركة تانية.',
      v_existing.entry_no using errcode = '23514';
  end if;

  v_date := coalesce(p_as_of, v_tx.transaction_date::date,
                     public.gl_fiscal_year_start(p_company_id, current_date));

  if v_tx.direction = 'in' then
    v_lines := jsonb_build_array(
      jsonb_build_object('account', v_gl.code, 'debit', v_amount, 'credit', 0,
                         'memo', 'رصيد افتتاحي للخزنة'),
      jsonb_build_object('account', v_capital.code, 'debit', 0, 'credit', v_amount,
                         'memo', 'رصيد افتتاحي للخزنة')
    );
  else
    v_lines := jsonb_build_array(
      jsonb_build_object('account', v_gl.code, 'debit', 0, 'credit', v_amount,
                         'memo', 'رصيد افتتاحي للخزنة'),
      jsonb_build_object('account', v_capital.code, 'debit', v_amount, 'credit', 0,
                         'memo', 'رصيد افتتاحي للخزنة')
    );
  end if;

  v_entry_id := public._gl_post_entry_core(
    p_company_id,
    (v_date::timestamp + interval '12 hours') at time zone 'UTC',
    'opening',
    p_company_id,
    v_lines,
    'أرصدة افتتاحية ' || to_char(v_date, 'YYYY-MM-DD'),
    null
  );

  -- الربط: لو حد تاني ربطها في نفس اللحظة، مفيش صفوف بتتحدّث ونفشل.
  update public.cash_transactions
     set source_id = v_entry_id
   where id = v_tx.id
     and source_id is null;
  if not found then
    raise exception 'الحركة % ات ربطت بقيد تاني في نفس اللحظة.', v_tx.id
      using errcode = '40001';
  end if;

  return v_entry_id;
end;
$function$;
revoke all on function public._gl_link_drawer_opening_core(uuid, uuid, date) from public, anon;
grant execute on function public._gl_link_drawer_opening_core(uuid, uuid, date) to authenticated, service_role;

-- gl_active_entry_id(uuid, text, uuid)
CREATE OR REPLACE FUNCTION public.gl_active_entry_id(p_company_id uuid, p_source_type text, p_source_id uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select id
    from public.gl_journal_entries
   where company_id = p_company_id
     and source_type = p_source_type
     and source_id = p_source_id
     and reversal_of is null
     and reversed_by is null
   order by entry_no desc
   limit 1;
$function$;
revoke all on function public.gl_active_entry_id(uuid, text, uuid) from public, anon;
grant execute on function public.gl_active_entry_id(uuid, text, uuid) to authenticated, service_role;

-- gl_cash_movement_has_entry(uuid)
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
revoke all on function public.gl_cash_movement_has_entry(uuid) from public, anon;
grant execute on function public.gl_cash_movement_has_entry(uuid) to authenticated, service_role;

-- gl_cash_reconciliation(uuid)
CREATE OR REPLACE FUNCTION public.gl_cash_reconciliation(p_company_id uuid)
 RETURNS TABLE(account_id uuid, account_name text, account_type text, gl_code text, gl_name text, drawer_total numeric, gl_total numeric, difference numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not (public.is_company_member(p_company_id)
          and public.has_permission(p_company_id, 'accounting.view')
          and public.has_permission(p_company_id, 'cash.view')) then
    raise exception
      'Permission denied: % needs membership, accounting.view and cash.view',
      p_company_id
      using errcode = '42501';
  end if;

  return query
  with drawer as (
    select ct.account_id,
           coalesce(sum(case when ct.direction = 'in' then ct.amount
                             else -ct.amount end), 0)::numeric as total
      from public.cash_transactions ct
     where ct.company_id = p_company_id
     group by ct.account_id
  ),
  acct as (
    select ca.id, ca.name, ca.type,
           coalesce(
             ca.gl_code,
             (select a.code from public.gl_accounts a
               where a.company_id = ca.company_id
                 and a.cash_account_id = ca.id
               limit 1),
             case when ca.type is not null and ca.type <> 'cash' then '1102'
                  else '1101' end
           ) as code
      from public.cash_accounts ca
     where ca.company_id = p_company_id
  ),
  ledger as (
    select a.code,
           max(a.name) as gl_name,
           coalesce(sum(case when e.id is null then 0
                             else l.debit - l.credit end), 0)::numeric as total
      from public.gl_accounts a
      left join public.gl_journal_lines l on l.account_id = a.id
      left join public.gl_journal_entries e
             on e.id = l.entry_id
            and e.status = 'posted'
            and e.reversal_of is null
     where a.company_id = p_company_id
     group by a.code
  ),
  shared as (
    select ac.code
      from acct ac
     group by ac.code
    having count(*) > 1
  )
  select ac.id,
         ac.name,
         ac.type,
         ac.code,
         lg.gl_name,
         coalesce(d.total, 0),
         case when sh.code is null then coalesce(lg.total, 0) end,
         case when sh.code is null
              then coalesce(d.total, 0) - coalesce(lg.total, 0) end
    from acct ac
    left join drawer d on d.account_id = ac.id
    left join ledger lg on lg.code = ac.code
    left join shared sh on sh.code = ac.code

  union all

  select null::uuid,
         'إجمالي ' || sh.code || ' (' || count(*) || ' حساب)'::text,
         null::text,
         sh.code,
         max(lg.gl_name),
         coalesce(sum(d.total), 0),
         coalesce(max(lg.total), 0),
         coalesce(sum(d.total), 0) - coalesce(max(lg.total), 0)
    from shared sh
    join acct ac on ac.code = sh.code
    left join drawer d on d.account_id = ac.id
    left join ledger lg on lg.code = sh.code
   group by sh.code

  union all

  -- حركات الخزنة اللي مالهاش حساب خزنة أصلًا: بتتعرض بدل ما تسقط.
  select null::uuid,
         'حركات بدون حساب خزنة'::text,
         null::text,
         null::text,
         null::text,
         coalesce(d.total, 0),
         null::numeric,
         null::numeric
    from drawer d
   where d.account_id is null

   order by 3 nulls last, 2;
end;
$function$;
revoke all on function public.gl_cash_reconciliation(uuid) from public, anon;
grant execute on function public.gl_cash_reconciliation(uuid) to authenticated, service_role;

-- gl_fix_purchase_double_credit(uuid[], boolean)
CREATE OR REPLACE FUNCTION public.gl_fix_purchase_double_credit(p_company_ids uuid[], p_dry_run boolean DEFAULT true)
 RETURNS TABLE(company_id uuid, supplier_id uuid, cash_code text, amount numeric, invoices integer, action text, note text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r       record;
  v_entry uuid;
begin
  if p_company_ids is null or coalesce(array_length(p_company_ids, 1), 0) = 0 then
    raise exception 'لازم تحدد الشركات صريح — مفيش تصحيح على «كل الشركات»'
      using errcode = '22023';
  end if;

  -- كل شركة في القائمة لازم يكون المُنادي عضو فيها.
  if exists (
    select 1 from unnest(p_company_ids) c(id)
     where not public.is_company_member(c.id)
  ) then
    raise exception 'مفيش صلاحية على شركة من الشركات المطلوبة'
      using errcode = '42501';
  end if;

  for r in
    select p.company_id,
           p.supplier_id,
           coalesce(
             (select public.gl_cash_code_for_cash_account(p.company_id, ct.account_id)
                from public.cash_transactions ct
               where ct.company_id = p.company_id
                 and ct.source_type = 'supplier_payment'
                 and ct.source_id = sp.id
               order by ct.created_at
               limit 1),
             '1101') as cash_code,
           sum(sp.amount) as amt,
           count(distinct p.id) as invoices
      from public.purchases p
      join public.supplier_payments sp on sp.purchase_id = p.id
     where p.company_id = any (p_company_ids)
       and p.status <> 'cancelled'
       and coalesce(sp.amount, 0) > 0
       -- القيدين لازم يكونوا موجودين فعلًا، وإلا مفيش خصم مزدوج.
       and exists (
         select 1 from public.gl_journal_entries e
          where e.company_id = p.company_id
            and e.source_type = 'purchase'
            and e.source_id = p.id
            and e.reversal_of is null)
       and exists (
         select 1 from public.gl_journal_entries e
          where e.company_id = p.company_id
            and e.source_type = 'supplier_payment'
            and e.source_id = sp.id
            and e.reversal_of is null)
     group by p.company_id, p.supplier_id, 3
    having sum(sp.amount) > 0
  loop
    company_id  := r.company_id;
    supplier_id := r.supplier_id;
    cash_code   := r.cash_code;
    amount      := r.amt;
    invoices    := r.invoices;

    if p_dry_run then
      action := 'would_post';
      note   := null;
      return next;
      continue;
    end if;

    begin
      v_entry := public._gl_post_entry_core(
        r.company_id,
        now(),
        'cash_manual',
        md5(r.company_id::text || coalesce(r.supplier_id::text, '-') || r.cash_code
            || 'purchase-double-fix-20261215')::uuid,
        jsonb_build_array(
          jsonb_build_object('account', r.cash_code, 'debit', r.amt, 'credit', 0,
                             'memo', 'تصحيح: دفعة شراء خصمت الخزنة مرتين'),
          jsonb_build_object('account', '2201', 'debit', 0, 'credit', r.amt,
                             'memo', 'تصحيح: دفعة شراء خصمت الخزنة مرتين')
            || public.gl_party('supplier', r.supplier_id)
        ),
        'تصحيح خصم مزدوج لدفعة شراء',
        null
      );

      if v_entry is null then
        action := 'skipped';
        note   := 'مفيش قيد اتكوّن';
      else
        action := 'posted';
        note   := format('قيد %s', v_entry);
      end if;
    exception when others then
      action := 'failed';
      note   := sqlerrm;
    end;

    return next;
  end loop;
end;
$function$;
revoke all on function public.gl_fix_purchase_double_credit(uuid[], boolean) from public, anon;
grant execute on function public.gl_fix_purchase_double_credit(uuid[], boolean) to authenticated, service_role;

-- gl_fix_purchase_double_credit_v2(uuid[], boolean)
CREATE OR REPLACE FUNCTION public.gl_fix_purchase_double_credit_v2(p_company_ids uuid[], p_dry_run boolean DEFAULT true)
 RETURNS TABLE(company_id uuid, supplier_id uuid, gl_code text, needed numeric, already numeric, adjustment numeric, action text, note text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r       record;
  v_entry uuid;
  v_amt   numeric;
begin
  if p_company_ids is null or coalesce(array_length(p_company_ids, 1), 0) = 0 then
    raise exception 'لازم تحدد الشركات صريح — مفيش تصحيح على «كل الشركات»'
      using errcode = '22023';
  end if;

  -- مفتاح التسوية لازم يكون في السجل، وإلا قيدها مش هيظهر في `already`
  -- والتقرير هيقول «فيه فرق» بعد ما التنفيذ يخلص.
  if not (public.gl_purchase_correction_salt_current()
          = any (public.gl_purchase_correction_salts())) then
    raise exception 'مفتاح التسوية مش مسجّل في gl_purchase_correction_salts'
      using errcode = '22023';
  end if;

  if exists (
    select 1 from unnest(p_company_ids) c(id)
     where not public.is_company_member(c.id)
  ) then
    raise exception 'مفيش صلاحية على شركة من الشركات المطلوبة'
      using errcode = '42501';
  end if;

  for r in
    select * from public.gl_purchase_double_credit_report(p_company_ids) rep
     where rep.row_kind = 'supplier_total'
       and abs(coalesce(rep.adjustment, 0)) > 0.005
  loop
    company_id  := r.company_id;
    supplier_id := r.supplier_id;
    gl_code     := r.gl_code;
    needed      := r.needed;
    already     := r.already;
    adjustment  := r.adjustment;

    if p_dry_run then
      action := 'would_adjust';
      note   := null;
      return next;
      continue;
    end if;

    v_amt := r.adjustment;

    begin
      v_entry := public._gl_post_entry_core(
        r.company_id,
        now(),
        'cash_manual',
        md5(r.company_id::text || coalesce(r.supplier_id::text, '-') || r.gl_code
            || public.gl_purchase_correction_salt_current())::uuid,
        case when v_amt > 0
             then jsonb_build_array(
                    jsonb_build_object('account', r.gl_code, 'debit', v_amt, 'credit', 0,
                                       'memo', 'تسوية تصحيح خصم الشراء المزدوج'),
                    jsonb_build_object('account', '2201', 'debit', 0, 'credit', v_amt,
                                       'memo', 'تسوية تصحيح خصم الشراء المزدوج')
                      || public.gl_party('supplier', r.supplier_id))
             else jsonb_build_array(
                    jsonb_build_object('account', r.gl_code, 'debit', 0, 'credit', -v_amt,
                                       'memo', 'تسوية تصحيح خصم الشراء المزدوج'),
                    jsonb_build_object('account', '2201', 'debit', -v_amt, 'credit', 0,
                                       'memo', 'تسوية تصحيح خصم الشراء المزدوج')
                      || public.gl_party('supplier', r.supplier_id))
        end,
        'تسوية تصحيح خصم الشراء المزدوج',
        null
      );

      if v_entry is null then
        action := 'skipped';
        note   := 'مفيش قيد اتكوّن';
      else
        action := 'posted';
        note   := format('قيد %s', v_entry);
      end if;
    exception when others then
      action := 'failed';
      note   := sqlerrm;
    end;

    return next;
  end loop;
end;
$function$;
revoke all on function public.gl_fix_purchase_double_credit_v2(uuid[], boolean) from public, anon;
grant execute on function public.gl_fix_purchase_double_credit_v2(uuid[], boolean) to authenticated, service_role;

-- gl_link_drawer_opening(uuid, uuid, date)
CREATE OR REPLACE FUNCTION public.gl_link_drawer_opening(p_company_id uuid, p_cash_transaction_id uuid, p_as_of date DEFAULT NULL::date)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not (public.is_company_member(p_company_id)
          and public.has_permission(p_company_id, 'accounting.manage')) then
    raise exception 'Permission denied: % needs membership and accounting.manage', p_company_id
      using errcode = '42501';
  end if;

  return public._gl_link_drawer_opening_core(
    p_company_id, p_cash_transaction_id, p_as_of
  );
end;
$function$;
revoke all on function public.gl_link_drawer_opening(uuid, uuid, date) from public, anon;
grant execute on function public.gl_link_drawer_opening(uuid, uuid, date) to authenticated, service_role;

-- gl_purchase_correction_salt_current()
CREATE OR REPLACE FUNCTION public.gl_purchase_correction_salt_current()
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select 'purchase-double-fix-v2-20261215'::text;
$function$;
revoke all on function public.gl_purchase_correction_salt_current() from public, anon;
grant execute on function public.gl_purchase_correction_salt_current() to authenticated, service_role;

-- gl_purchase_correction_salts()
CREATE OR REPLACE FUNCTION public.gl_purchase_correction_salts()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select array[
    'purchase-double-fix-20261215',      -- 149: الدفعة الأولى (اللي زوّدت)
    'purchase-double-fix-v2-20261215'    -- 152: تسوية الفرق فاتورة بفاتورة
  ]::text[];
$function$;
revoke all on function public.gl_purchase_correction_salts() from public, anon;
grant execute on function public.gl_purchase_correction_salts() to authenticated, service_role;

-- gl_purchase_double_credit_report(uuid[])
CREATE OR REPLACE FUNCTION public.gl_purchase_double_credit_report(p_company_ids uuid[])
 RETURNS TABLE(row_kind text, company_id uuid, supplier_id uuid, invoice_id uuid, invoice_number text, paid_amount numeric, has_purchase_cash boolean, gl_code text, gl_cash_credit numeric, needed numeric, already numeric, adjustment numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  g record;
  v_already numeric;
  v_needed  numeric;
  v_has_code boolean;
begin
  if p_company_ids is null or coalesce(array_length(p_company_ids, 1), 0) = 0 then
    raise exception 'لازم تحدد الشركات صريح' using errcode = '22023';
  end if;

  -- (أ) صف لكل فاتورة ولكل كود نقد في قيدها.
  for g in
    select p.id as purchase_id,
           p.company_id,
           p.supplier_id,
           p.invoice_number,
           coalesce(p.paid_amount, 0) as paid_amount,
           a.code as gl_code,
           sum(l.credit) as gl_credit,
           exists (
             select 1 from public.cash_transactions ct
              where ct.company_id = p.company_id
                and ct.source_type = 'purchase'
                and ct.source_id = p.id
           ) as has_purchase_cash
      from public.purchases p
      join public.gl_journal_entries e
        on e.company_id = p.company_id
       and e.source_type = 'purchase'
       and e.source_id = p.id
       and e.reversal_of is null
      join public.gl_journal_lines l
        on l.entry_id = e.id
       and l.credit > 0
      join public.gl_accounts a
        on a.id = l.account_id
       and a.code in ('1101', '1102', '1203')
     where p.company_id = any (p_company_ids)
       and p.status <> 'cancelled'
     group by p.id, p.company_id, p.supplier_id, p.invoice_number, p.paid_amount, a.code
     order by p.invoice_number, a.code
  loop
    row_kind          := 'invoice';
    company_id        := g.company_id;
    supplier_id       := g.supplier_id;
    invoice_id        := g.purchase_id;
    invoice_number    := g.invoice_number;
    paid_amount       := round(g.paid_amount, 2);
    has_purchase_cash := g.has_purchase_cash;
    gl_code           := g.gl_code;
    gl_cash_credit    := round(g.gl_credit, 2);
    needed            := case when g.has_purchase_cash then 0 else round(g.gl_credit, 2) end;
    already           := null;
    adjustment        := null;
    return next;
  end loop;

  -- (ب) إجمالي لكل (شركة · مورد · كود): المطلوب مقابل اللي `149` عملته.
  for g in
    select p.company_id,
           p.supplier_id,
           a.code as gl_code,
           sum(case
                 when exists (
                   select 1 from public.cash_transactions ct
                    where ct.company_id = p.company_id
                      and ct.source_type = 'purchase'
                      and ct.source_id = p.id)
                 then 0
                 else l.credit
               end) as needed
      from public.purchases p
      join public.gl_journal_entries e
        on e.company_id = p.company_id
       and e.source_type = 'purchase'
       and e.source_id = p.id
       and e.reversal_of is null
      join public.gl_journal_lines l
        on l.entry_id = e.id
       and l.credit > 0
      join public.gl_accounts a
        on a.id = l.account_id
       and a.code in ('1101', '1102', '1203')
     where p.company_id = any (p_company_ids)
       and p.status <> 'cancelled'
     group by p.company_id, p.supplier_id, a.code
  loop
    v_needed := round(coalesce(g.needed, 0), 2);

    -- اللي اتصحح فعلًا: **صافي** الأثر على كود الخزنة عبر كل مفاتيح
    -- التصحيح المسجّلة. مدين − دائن، لأن قيد `149` بيدين الخزنة وقيد التسوية
    -- بيدائنها لما `149` تكون زوّدت. جمع المدين لوحده بيسيب فرق وهمي للأبد.
    select coalesce(sum(l.debit - l.credit), 0)
      into v_already
      from public.gl_journal_entries e
      join public.gl_journal_lines l on l.entry_id = e.id
      join public.gl_accounts a on a.id = l.account_id
     where e.company_id = g.company_id
       and e.source_type = 'cash_manual'
       and e.reversal_of is null
       and e.status <> 'reversed'
       and a.code = g.gl_code
       and e.source_id in (
             select md5(g.company_id::text || coalesce(g.supplier_id::text, '-')
                        || g.gl_code || s)::uuid
               from unnest(public.gl_purchase_correction_salts()) s);

    row_kind          := 'supplier_total';
    company_id        := g.company_id;
    supplier_id       := g.supplier_id;
    invoice_id        := null;
    invoice_number    := null;
    paid_amount       := null;
    has_purchase_cash := null;
    gl_code           := g.gl_code;
    gl_cash_credit    := null;
    needed            := v_needed;
    already           := round(coalesce(v_already, 0), 2);
    adjustment        := round(v_needed - coalesce(v_already, 0), 2);
    return next;
  end loop;
end;
$function$;
revoke all on function public.gl_purchase_double_credit_report(uuid[]) from public, anon;
grant execute on function public.gl_purchase_double_credit_report(uuid[]) to authenticated, service_role;

-- gl_register_orphan_cash(uuid[], boolean)
CREATE OR REPLACE FUNCTION public.gl_register_orphan_cash(p_company_ids uuid[], p_dry_run boolean DEFAULT true)
 RETURNS TABLE(movement_id uuid, company_id uuid, source_type text, direction text, amount numeric, movement_date timestamp with time zone, reason text, action text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r record;
begin
  if p_company_ids is null or coalesce(array_length(p_company_ids, 1), 0) = 0 then
    raise exception 'لازم تحدد الشركات صريح'
      using errcode = '22023';
  end if;

  if exists (
    select 1 from unnest(p_company_ids) c(id)
     where not public.is_company_member(c.id)
  ) then
    raise exception 'مفيش صلاحية على شركة من الشركات المطلوبة'
      using errcode = '42501';
  end if;

  for r in
    select ct.id, ct.company_id, ct.source_type, ct.direction, ct.amount,
           ct.transaction_date, ct.source_id
      from public.cash_transactions ct
     where ct.company_id = any (p_company_ids)
       and coalesce(ct.amount, 0) > 0
       -- اليتيمة: حركة مرتبطة بمستند، والمستند مش موجود (أو مش محدد أصلًا).
       -- أي نوع مش مستندي (manual/opening/transfer/custody_transfer_*) مابيتلمسش.
       and case ct.source_type
             when 'sale' then
               ct.source_id is null
               or not exists (select 1 from public.sales s where s.id = ct.source_id)
             when 'sale_return' then
               ct.source_id is null
               or not exists (select 1 from public.sale_returns s where s.id = ct.source_id)
             when 'purchase' then
               ct.source_id is null
               or not exists (select 1 from public.purchases s where s.id = ct.source_id)
             when 'purchase_return' then
               ct.source_id is null
               or not exists (select 1 from public.purchase_returns s where s.id = ct.source_id)
             when 'customer_payment' then
               ct.source_id is null
               or not exists (select 1 from public.customer_payments s where s.id = ct.source_id)
             when 'supplier_payment' then
               ct.source_id is null
               or not exists (select 1 from public.supplier_payments s where s.id = ct.source_id)
             when 'expense' then
               ct.source_id is null
               or not exists (select 1 from public.expenses s where s.id = ct.source_id)
             when 'salary' then
               ct.source_id is null
               or not exists (select 1 from public.employee_salaries s where s.id = ct.source_id)
             else false
           end
       -- متسجّلة قبل كده؟ ما نكرّرهاش.
       and not exists (
         select 1 from public.gl_posting_errors g
          where g.company_id = ct.company_id
            and g.source_id = ct.id
       )
     order by ct.company_id, ct.transaction_date, ct.id
  loop
    movement_id   := r.id;
    company_id    := r.company_id;
    source_type   := r.source_type;
    direction     := r.direction;
    amount        := r.amount;
    movement_date := r.transaction_date;
    reason        := case when r.source_id is null
                          then 'حركة نقدية بلا مستند (source_id = NULL) — يتيمة'
                          else format('حركة نقدية مستندها (%s) مش موجود — يتيمة', r.source_id)
                     end;

    if p_dry_run then
      action := 'would_register';
    else
      perform public.gl_record_error(
        r.company_id, coalesce(r.source_type, '(null)'), r.id, reason
      );
      action := 'registered';
    end if;

    return next;
  end loop;
end;
$function$;
revoke all on function public.gl_register_orphan_cash(uuid[], boolean) from public, anon;
grant execute on function public.gl_register_orphan_cash(uuid[], boolean) to authenticated, service_role;

-- gl_repost_unposted_cash(uuid, boolean)
CREATE OR REPLACE FUNCTION public.gl_repost_unposted_cash(p_company_id uuid, p_dry_run boolean DEFAULT true)
 RETURNS TABLE(movement_id uuid, source_type text, direction text, amount numeric, gl_code text, action text, note text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r        record;
  v_entry  uuid;
  v_action text;
  v_note   text;
  v_codes  int;
begin
  if not (public.is_company_member(p_company_id)
          and public.has_permission(p_company_id, 'accounting.view')) then
    raise exception 'Permission denied: % needs membership and accounting.view',
      p_company_id using errcode = '42501';
  end if;

  if not public.gl_ready(p_company_id) then
    raise exception 'الشركة % من غير شجرة حسابات — مفيش ترحيل ممكن', p_company_id;
  end if;

  for r in
    select ct.id, ct.source_type, ct.direction, ct.amount, ct.account_id,
           ct.source_id, ct.reference
      from public.cash_transactions ct
     where ct.company_id = p_company_id
       and coalesce(ct.amount, 0) > 0
       and not public.gl_cash_movement_has_entry(ct.id)
     order by ct.transaction_date, ct.id
  loop
    movement_id := r.id;
    source_type := r.source_type;
    direction   := r.direction;
    amount      := r.amount;
    gl_code     := public.gl_cash_code_for_cash_account(p_company_id, r.account_id);

    if r.source_type in (
         'sale', 'sale_return', 'purchase', 'purchase_return',
         'customer_payment', 'customer_refund',
         'supplier_payment', 'supplier_refund',
         'expense', 'salary'
       ) then
      action := 'document_linked';
      note   := format('الترحيل بيتم من المستند (%s) — استخدم gl_retry_posting على source_id %s',
                       r.source_type, r.source_id);
      return next;
      continue;
    end if;

    if r.source_type = 'opening' then
      action := 'company_opening';
      note   := case when exists (
                       select 1 from public.gl_journal_entries e
                        where e.company_id = p_company_id
                          and e.source_type = 'opening'
                          and e.source_id = p_company_id
                          and e.reversal_of is null
                     )
                     then 'الشركة عندها قيد أرصدة افتتاحية — الحركة دي متغطّاة بالقيد'
                     else 'الشركة من غير قيد أرصدة افتتاحية — الربط من شاشة الأرصدة الافتتاحية (gl_link_drawer_opening)'
                end;
      return next;
      continue;
    end if;

    if r.source_type not in ('manual', 'advance', 'transfer',
                             'custody_transfer_in', 'custody_transfer_out') then
      action := 'unknown_type';
      note   := 'نوع من غير مسار ترحيل — بيتسجّل في gl_posting_errors';
      if not p_dry_run then
        perform public.gl_post_other_cash(r.id);
      end if;
      return next;
      continue;
    end if;

    -- تحويل طرفيه على نفس كود الحساب: مفيش أثر محاسبي، ومفيش قيد صفري.
    -- لازم يتسجّل `skipped` بسببه مش `posted`.
    if r.source_type in ('transfer', 'custody_transfer_in', 'custody_transfer_out') then
      select count(distinct public.gl_cash_code_for_cash_account(p_company_id, ct2.account_id))
        into v_codes
        from public.cash_transactions ct2
       where ct2.company_id = p_company_id
         and ct2.source_type in ('transfer', 'custody_transfer_in', 'custody_transfer_out')
         and (
           (ct2.source_id is not null and ct2.source_id = r.source_id)
           or (ct2.reference is not null and ct2.reference = r.reference)
         );

      if coalesce(v_codes, 0) <= 1 then
        action := 'skipped';
        note   := 'الطرفين على نفس كود الحساب — مفيش أثر محاسبي يستاهل قيد';
        return next;
        continue;
      end if;
    end if;

    if p_dry_run then
      action := 'would_post';
      note   := null;
      return next;
      continue;
    end if;

    begin
      v_entry := public.gl_retry_posting(p_company_id, r.source_type, r.id);
      if v_entry is null then
        action := 'skipped';
        note   := 'مفيش قيد اتكوّن — الطرف التاني لسه ما اتكتبش أو الحركة صفرية';
      else
        action := 'posted';
        note   := format('قيد %s', v_entry);
      end if;
    exception when others then
      action := 'failed';
      note   := sqlerrm;
    end;

    return next;
  end loop;
end;
$function$;
revoke all on function public.gl_repost_unposted_cash(uuid, boolean) from public, anon;
grant execute on function public.gl_repost_unposted_cash(uuid, boolean) to authenticated, service_role;

do $$
declare
  v_missing text;
begin
  select string_agg(f, ', ') into v_missing from unnest(array['_gl_link_drawer_opening_core','gl_active_entry_id','gl_cash_movement_has_entry','gl_cash_reconciliation','gl_fix_purchase_double_credit','gl_fix_purchase_double_credit_v2','gl_link_drawer_opening','gl_purchase_correction_salt_current','gl_purchase_correction_salts','gl_purchase_double_credit_report','gl_register_orphan_cash','gl_repost_unposted_cash']) f
   where not exists (select 1 from pg_proc p
                        join pg_namespace n on n.oid = p.pronamespace
                       where n.nspname = 'public' and p.proname = f);
  if v_missing is not null then
    raise exception 'functions missing after migration: %', v_missing;
  end if;
  raise notice '12 function(s) in place';
end $$;

commit;
