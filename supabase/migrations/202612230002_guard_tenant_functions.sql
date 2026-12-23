-- 202612230002_guard_tenant_functions.sql
-- تحصين دوال الشركة: فحص عضوية صريح جوه الدالة نفسها، بدل الاعتماد على الـRLS بس.
--
-- ٥ دوال بيانات + حارس واحد:
--   • gl_opening_balances       — and public.is_company_member(p_company_id)
--   • gl_account_ledger         — نفس الشرط في التلات فلاتر بتاعة الشركة
--   • rebuild_inventory_balances— نفس الشرط في الـdelete والـselect
--   • next_sale_invoice_number  — رفض مبكر لو مش عضو
--   • next_sale_return_number   — رفض مبكر لو مش عضو
--   • guard_role_change         — الحالة (١) بس: تغيير user_id أو company_id على صف
--                                 عضو يتطلب owner أو platform admin. الباقي زي ما هو.
--
-- الأساس: pg_get_functiondef الحي بتاريخ 2026-12-23. مفيش تغيير في أي منطق تاني،
-- ولا أسماء باراميترز، ولا ترتيبها. مفيش أي تنفيذ على الحي من الوكيل.

-- ── 1) gl_opening_balances ──
CREATE OR REPLACE FUNCTION public.gl_opening_balances(p_company_id uuid)
 RETURNS TABLE(entry_id uuid, entry_date timestamp with time zone, entry_no bigint, debit_total numeric, credit_total numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select e.id,
         e.entry_date,
         e.entry_no,
         coalesce(sum(l.debit), 0),
         coalesce(sum(l.credit), 0)
    from public.gl_journal_entries e
    left join public.gl_journal_lines l on l.entry_id = e.id
   where public.is_company_member(p_company_id)
     and e.id = public.gl_opening_entry_id(p_company_id)
   group by e.id, e.entry_date, e.entry_no;
$function$;

-- ── 2) gl_account_ledger ──
CREATE OR REPLACE FUNCTION public.gl_account_ledger(p_company_id uuid, p_account_code text, p_from date, p_to date)
 RETURNS TABLE(entry_id uuid, entry_no bigint, entry_date timestamp with time zone, source_type text, memo text, debit numeric, credit numeric, running numeric, opening_balance numeric, normal_side text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with account as (
    select a.id, a.normal_side
      from public.gl_accounts a
     where a.company_id = p_company_id
       and public.is_company_member(p_company_id)
       and a.code = p_account_code
     limit 1
  ),
  opening as (
    select coalesce(
             sum(
               case when (select normal_side from account) = 'debit'
                    then l.debit - l.credit
                    else l.credit - l.debit
               end
             ), 0) as amount
      from public.gl_journal_lines l
      join public.gl_journal_entries e on e.id = l.entry_id
     where l.company_id = p_company_id
       and public.is_company_member(p_company_id)
       and l.account_id = (select id from account)
       and e.status = 'posted'
       and e.reversal_of is null
       and (e.entry_date::date) < p_from
  ),
  rows_in_window as (
    select e.id            as entry_id,
           e.entry_no      as entry_no,
           e.entry_date    as entry_date,
           e.source_type   as source_type,
           coalesce(l.memo, e.memo) as memo,
           l.debit         as debit,
           l.credit        as credit,
           case when (select normal_side from account) = 'debit'
                then l.debit - l.credit
                else l.credit - l.debit
           end             as delta,
           l.line_no       as line_no
      from public.gl_journal_lines l
      join public.gl_journal_entries e on e.id = l.entry_id
     where l.company_id = p_company_id
       and public.is_company_member(p_company_id)
       and l.account_id = (select id from account)
       and e.status = 'posted'
       and e.reversal_of is null
       and (e.entry_date::date) >= p_from
       and (e.entry_date::date) <= p_to
  )
  select r.entry_id,
         r.entry_no,
         r.entry_date,
         r.source_type,
         r.memo,
         r.debit,
         r.credit,
         (select amount from opening)
           + sum(r.delta) over (
               order by r.entry_date, r.entry_no, r.line_no
               rows between unbounded preceding and current row
             ) as running,
         (select amount from opening) as opening_balance,
         (select normal_side from account) as normal_side
    from rows_in_window r
   order by r.entry_date, r.entry_no, r.line_no;
$function$;

-- ── 3) rebuild_inventory_balances ──
CREATE OR REPLACE FUNCTION public.rebuild_inventory_balances(p_company_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_catalog'
AS $function$
declare
  v_branch  uuid;
  v_product uuid;
  v_qty     numeric := 0;
  v_avg     numeric := 0;
  v_in_cost numeric;
  v_new_qty numeric;
  v_rec     record;
  v_rows    int := 0;
begin
  delete from public.inventory_balances
   where company_id = p_company_id
     and public.is_company_member(p_company_id);

  for v_rec in
    select m.branch_id, m.product_id, m.quantity, m.unit_cost
      from public.stock_movements m
      left join public.warehouses w on w.id = m.warehouse_id
     where m.company_id = p_company_id
       and public.is_company_member(p_company_id)
       and coalesce(w.kind, '') <> 'rep_custody'
     order by m.branch_id, m.product_id, m.created_at nulls last, m.id
  loop
    if v_branch is distinct from v_rec.branch_id
       or v_product is distinct from v_rec.product_id then
      if v_product is not null then
        insert into public.inventory_balances
          (company_id, branch_id, product_id, quantity_on_hand, average_cost,
           last_movement_at)
        values (p_company_id, v_branch, v_product, v_qty, v_avg, now());
      end if;
      v_branch  := v_rec.branch_id;
      v_product := v_rec.product_id;
      v_qty     := 0;
      v_avg     := 0;
    end if;

    if v_rec.quantity < 0 then
      -- الخروج: المتوسط ثابت. التقريب 4 خانات زي عمود numeric(15,4) في
      -- inventory_balances — من غيره النتيجة بتفرق في آخر خانة.
      v_qty := round(v_qty + v_rec.quantity, 4);
    else
      v_in_cost := coalesce(v_rec.unit_cost, nullif(v_avg, 0), 0);
      v_new_qty := v_qty + v_rec.quantity;
      v_avg := case when v_new_qty = 0 then 0
                    else round((v_qty * v_avg + v_rec.quantity * v_in_cost)
                               / v_new_qty, 4)
               end;
      v_qty := round(v_new_qty, 4);
    end if;

    v_rows := v_rows + 1;
  end loop;

  if v_product is not null then
    insert into public.inventory_balances
      (company_id, branch_id, product_id, quantity_on_hand, average_cost,
       last_movement_at)
    values (p_company_id, v_branch, v_product, v_qty, v_avg, now());
  end if;
end;
$function$;

-- ── 4) next_sale_invoice_number ──
CREATE OR REPLACE FUNCTION public.next_sale_invoice_number(p_company_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_year int := extract(year from now())::int;
  v_next bigint;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not_a_company_member'
      using errcode = 'insufficient_privilege';
  end if;

  insert into public.company_invoice_counters (company_id, year, last_sale_number)
  values (p_company_id, v_year, 1)
  on conflict (company_id, year) do update
    set last_sale_number = public.company_invoice_counters.last_sale_number + 1,
        updated_at = now()
  returning last_sale_number into v_next;

  return 'INV-' || v_year || '-' || lpad(v_next::text, 4, '0');
end;
$function$;

-- ── 5) next_sale_return_number ──
CREATE OR REPLACE FUNCTION public.next_sale_return_number(p_company_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_year int := extract(year from now())::int;
  v_next bigint;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not_a_company_member'
      using errcode = 'insufficient_privilege';
  end if;

  insert into public.company_invoice_counters
    (company_id, year, last_sale_number, last_return_number)
  values
    (p_company_id, v_year, 0, 1)
  on conflict (company_id, year) do update
    set last_return_number =
          public.company_invoice_counters.last_return_number + 1,
        updated_at = now()
  returning last_return_number into v_next;

  return 'RET-' || v_year || '-' || lpad(v_next::text, 4, '0');
end;
$function$;

-- ── 6) guard_role_change ──
CREATE OR REPLACE FUNCTION public.guard_role_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  -- Direct DB access is always allowed.
  if auth.uid() is null then
    return new;
  end if;

  -- Moving a member to another user or company needs an owner (or a platform
  -- admin). Same style and same exceptions as the rest of this guard.
  if (new.user_id is distinct from old.user_id
      or new.company_id is distinct from old.company_id)
     and not public.is_platform_admin()
     and not exists (
       select 1
         from public.company_members m
        where m.company_id = old.company_id
          and m.user_id    = auth.uid()
          and m.is_active  = true
          and m.role       = 'owner'
     ) then
    raise exception
      'Only an owner can move a member to another user or company'
      using errcode = 'insufficient_privilege';
  end if;

  -- Only concern ourselves with changes to the role.
  if new.role is not distinct from old.role then
    return new;
  end if;

  -- Promote-to-owner requires an existing owner in the same company.
  if new.role = 'owner' then
    if not exists (
      select 1
        from public.company_members m
       where m.company_id = new.company_id
         and m.user_id    = auth.uid()
         and m.is_active  = true
         and m.role       = 'owner'
    ) then
      raise exception
        'Only an existing owner can grant the owner role'
        using errcode = 'insufficient_privilege';
    end if;
  end if;

  -- Demote-from-owner also requires an existing owner (prevents removing
  -- the last owner implicitly; `guard_last_active_owner` covers the
  -- "leave zero owners" case separately).
  if old.role = 'owner' and new.role <> 'owner' then
    if not exists (
      select 1
        from public.company_members m
       where m.company_id = new.company_id
         and m.user_id    = auth.uid()
         and m.is_active  = true
         and m.role       = 'owner'
    ) then
      raise exception
        'Only an existing owner can remove the owner role'
        using errcode = 'insufficient_privilege';
    end if;
  end if;

  return new;
end;
$function$;
