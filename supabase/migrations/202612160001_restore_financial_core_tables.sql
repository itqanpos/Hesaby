-- ============================================================================
-- 202612160001_restore_financial_core_tables.sql
--
-- بند (10) من مراجعة الأمان: جداول ودوال موجودة على الإنتاج ومش موجودة في
-- `supabase/migrations`، فأي install جديد بيطلع ناقص. الدفعة دي = النواة
-- المالية + الدوال المساعدة اللي سياساتها وتريجرزها بتعتمد عليها.
--
-- المصدر: baseline الإنتاج (2026-12-12)، مأخوذ من الكتالوج مباشرة. التعريفات
-- منقولة بالحرف: أعمدة وأنواع وdefaults، قيود، مفاتيح أجنبية، فهارس، تريجرز،
-- RLS وسياسات، وأجسام الدوال.
--
-- الملف idempotent: كل خطوة بتتخطى لو موجودة، فتشغيله على قاعدة فيها الجداول
-- مش بيعمل حاجة.
--
-- الترتيب: دوال ← جداول ← قيود ← مفاتيح أجنبية ← فهارس ← تريجرز ← RLS ← سياسات.
-- المفاتيح الأجنبية بعد كل الجداول لأن فيه مراجع متبادلة
-- (`sales_reps` ↔ `treasuries` / `warehouses`).
--
-- الصلاحيات: الدوال المساعدة اللي سياسات RLS بتناديها بتاخد `authenticated`
-- و`service_role`. سبعة منها في whitelist 075 فبتاخد `anon` كمان (075 بيفشل
-- لو واحدة منهم فقدت anon). `has_permission` **مش** من الـwhitelist فبتتسحب
-- منها `public` و`anon` — نفس وضع الإنتاج.
--
-- **دالتين متشالين عن قصد** (مش نسيان): `get_my_tenant_id` و`get_my_tenant`.
-- أجسامهم بتقرا `profiles.tenant_id` و`profiles.deleted_at`، والعمودين مش
-- موجودين في `public.profiles` على الإنتاج. يعني الدالتين معطوبتين هناك،
-- و`create or replace` ليهم بيفشل على قاعدة نضيفة. التفاصيل في قسم السياسات.
--
-- اللي مش بيمسّه: أي بيانات، وأي جدول أو دالة مش في القائمة.
-- مفيش أي أمر كتابة داتا على مستوى الملف. أجسام الدوال فيها DML زي ما هي على
-- الإنتاج بالحرف، وبتشتغل بس لما الدالة نفسها تتنادى (مش وقت التطبيق).
--
-- التشغيل: مرجعي — الـDB agent هو اللي بينفذ.
-- ============================================================================


begin;

-- ---------------------------------------------------------------------------
-- 0) دوال مساعدة الجداول بتعتمد عليها (سياسات وتريجرز)
-- ---------------------------------------------------------------------------

-- is_company_manager
CREATE OR REPLACE FUNCTION public.is_company_manager(target_company_id uuid)
 RETURNS boolean
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  SELECT EXISTS (
    SELECT 1 FROM public.company_members
    WHERE company_id = target_company_id
      AND user_id = auth.uid()
      AND role IN ('owner', 'manager')
  );
$function$;
grant execute on function public.is_company_manager(uuid) to authenticated, service_role, anon;

-- current_user_role
CREATE OR REPLACE FUNCTION public.current_user_role()
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
BEGIN
  RETURN (SELECT role FROM profiles WHERE id = auth.uid());
END;
$function$;
grant execute on function public.current_user_role() to authenticated, service_role, anon;

-- current_user_company_ids
CREATE OR REPLACE FUNCTION public.current_user_company_ids()
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
AS $function$
  SELECT company_id FROM public.company_members 
  WHERE user_id = auth.uid() AND is_active = true;
$function$;
grant execute on function public.current_user_company_ids() to authenticated, service_role, anon;

-- is_my_admin
CREATE OR REPLACE FUNCTION public.is_my_admin()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
    SELECT EXISTS (
        SELECT 1 FROM profiles
        WHERE id = auth.uid()
          AND role IN ('admin','super_admin')
          AND is_active = TRUE
          AND deleted_at IS NULL
    );
$function$;
grant execute on function public.is_my_admin() to authenticated, service_role, anon;

-- has_permission
CREATE OR REPLACE FUNCTION public.has_permission(p_company_id uuid, p_permission text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  select coalesce(
    (
      select
        case
          when m.role = 'owner' then true
          else not (p_permission = any(m.denied_permissions))
        end
      from public.company_members m
      where m.company_id = p_company_id
        and m.user_id    = auth.uid()
        and m.is_active  = true
      limit 1
    ),
    false
  );
$function$;
revoke all on function public.has_permission(uuid, text) from public, anon;
grant execute on function public.has_permission(uuid, text) to authenticated, service_role;

-- assign_sale_return_number
CREATE OR REPLACE FUNCTION public.assign_sale_return_number()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if new.return_number is null
     or trim(new.return_number) = '' then
    new.return_number := public.next_sale_return_number(new.company_id);
  end if;
  return new;
end;
$function$;
revoke all on function public.assign_sale_return_number() from public, anon;
grant execute on function public.assign_sale_return_number() to authenticated, service_role;

-- block_sale_return_delete
CREATE OR REPLACE FUNCTION public.block_sale_return_delete()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if old.status != 'draft' then
    raise exception 'Cannot delete a % return', old.status
      using errcode = '23514';
  end if;
  return old;
end;
$function$;
revoke all on function public.block_sale_return_delete() from public, anon;
grant execute on function public.block_sale_return_delete() to authenticated, service_role;

-- guard_sale_return_items_mutation
CREATE OR REPLACE FUNCTION public.guard_sale_return_items_mutation()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_status text;
  v_return_id uuid;
begin
  v_return_id := coalesce(new.return_id, old.return_id);

  select status
    into v_status
    from public.sale_returns
   where id = v_return_id;

  if v_status is null then
    return coalesce(new, old);
  end if;

  if v_status != 'draft' then
    raise exception 'Cannot modify items of a % return', v_status
      using errcode = '23514';
  end if;

  return coalesce(new, old);
end;
$function$;
revoke all on function public.guard_sale_return_items_mutation() from public, anon;
grant execute on function public.guard_sale_return_items_mutation() to authenticated, service_role;

-- set_warehouses_treasuries_updated_at
CREATE OR REPLACE FUNCTION public.set_warehouses_treasuries_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  new.updated_at = now();
  return new;
end;
$function$;
revoke all on function public.set_warehouses_treasuries_updated_at() from public, anon;
grant execute on function public.set_warehouses_treasuries_updated_at() to authenticated, service_role;

-- trg_sales_reps_set_updated_at
CREATE OR REPLACE FUNCTION public.trg_sales_reps_set_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  new.updated_at := now();
  return new;
end;
$function$;
revoke all on function public.trg_sales_reps_set_updated_at() from public, anon;
grant execute on function public.trg_sales_reps_set_updated_at() to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 1) الجداول
-- ---------------------------------------------------------------------------

-- shifts
create table if not exists public.shifts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid,
    cashier_id uuid NOT NULL,
    opened_at timestamp with time zone DEFAULT now() NOT NULL,
    closed_at timestamp with time zone,
    opening_balance numeric(12,2) DEFAULT 0 NOT NULL,
    expected_closing_balance numeric(12,2),
    actual_closing_balance numeric(12,2),
    difference numeric(12,2),
    status text DEFAULT 'open'::text NOT NULL,
    notes text,
    user_id uuid DEFAULT auth.uid(),
    business_date date,
    opening_float numeric,
    counted_cash numeric,
    variance numeric,
    client_uuid uuid
);

-- supplier_payments
create table if not exists public.supplier_payments (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    supplier_id uuid NOT NULL,
    purchase_id uuid,
    amount numeric(15,4) NOT NULL,
    payment_method text DEFAULT 'cash'::text NOT NULL,
    payment_date date DEFAULT CURRENT_DATE NOT NULL,
    reference text,
    notes text,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    client_uuid uuid
);

-- sale_returns
create table if not exists public.sale_returns (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    sale_id uuid,
    customer_id uuid,
    return_number text,
    return_date date DEFAULT CURRENT_DATE NOT NULL,
    status text DEFAULT 'draft'::text NOT NULL,
    subtotal numeric(15,4) DEFAULT 0 NOT NULL,
    discount numeric(15,4) DEFAULT 0 NOT NULL,
    tax_amount numeric(15,4) DEFAULT 0 NOT NULL,
    total numeric(15,4) DEFAULT 0 NOT NULL,
    refund_method text DEFAULT 'credit_note'::text NOT NULL,
    notes text,
    created_by uuid,
    confirmed_at timestamp with time zone,
    cancelled_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    sales_rep_id uuid,
    client_uuid uuid,
    cash_refund_amount numeric(15,4) DEFAULT 0 NOT NULL,
    credit_amount numeric(15,4) DEFAULT 0 NOT NULL
);

-- sale_return_items
create table if not exists public.sale_return_items (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    return_id uuid NOT NULL,
    sale_item_id uuid,
    product_id uuid NOT NULL,
    unit_id uuid NOT NULL,
    quantity numeric(15,4) NOT NULL,
    unit_price numeric(15,4) NOT NULL,
    line_total numeric(15,4) NOT NULL,
    notes text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);

-- sales_reps
create table if not exists public.sales_reps (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    user_id uuid NOT NULL,
    rep_id uuid,
    branch_id uuid NOT NULL,
    warehouse_id uuid,
    treasury_id uuid,
    rep_type text DEFAULT 'no_custody'::text NOT NULL,
    employee_code text,
    phone text,
    region text,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);

-- reps
create table if not exists public.reps (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    name text NOT NULL,
    phone text,
    region text,
    target numeric(12,2) DEFAULT 15000,
    commission numeric(5,2) DEFAULT 5,
    sales numeric(12,2) DEFAULT 0,
    collections numeric(12,2) DEFAULT 0,
    created_at timestamp with time zone DEFAULT now(),
    tenant_id uuid
);

-- treasuries
create table if not exists public.treasuries (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid,
    name text NOT NULL,
    kind text DEFAULT 'main'::text NOT NULL,
    sales_rep_id uuid,
    cash_account_id uuid,
    is_active boolean DEFAULT true NOT NULL,
    notes text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);

-- warehouses
create table if not exists public.warehouses (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid,
    name text NOT NULL,
    kind text DEFAULT 'main'::text NOT NULL,
    sales_rep_id uuid,
    is_active boolean DEFAULT true NOT NULL,
    notes text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);

-- cash_accounts
create table if not exists public.cash_accounts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    name text NOT NULL,
    type text NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    notes text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);

-- cash_categories
create table if not exists public.cash_categories (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    name text NOT NULL,
    kind text NOT NULL,
    is_system boolean DEFAULT false NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);

-- cash_transactions
create table if not exists public.cash_transactions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid,
    account_id uuid NOT NULL,
    category_id uuid,
    direction text NOT NULL,
    amount numeric(14,2) NOT NULL,
    source_type text NOT NULL,
    source_id uuid,
    reference text,
    notes text,
    transaction_date timestamp with time zone DEFAULT now() NOT NULL,
    reversed_by uuid,
    recorded_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    shift_id uuid,
    treasury_id uuid,
    sale_payment_id uuid,
    sale_return_id uuid,
    reversal_of uuid
);

-- ---------------------------------------------------------------------------
-- 2) المفاتيح والقيود
-- ---------------------------------------------------------------------------
alter table public.shifts drop constraint if exists shifts_pkey;
ALTER TABLE public.shifts ADD CONSTRAINT shifts_pkey PRIMARY KEY (id);
alter table public.shifts drop constraint if exists shifts_status_check;
ALTER TABLE public.shifts ADD CONSTRAINT shifts_status_check CHECK ((status = ANY (ARRAY['open'::text, 'closed'::text])));
alter table public.supplier_payments drop constraint if exists supplier_payments_amount_positive;
ALTER TABLE public.supplier_payments ADD CONSTRAINT supplier_payments_amount_positive CHECK ((amount > (0)::numeric));
alter table public.supplier_payments drop constraint if exists supplier_payments_method_valid;
ALTER TABLE public.supplier_payments ADD CONSTRAINT supplier_payments_method_valid CHECK ((payment_method = ANY (ARRAY['cash'::text, 'card'::text, 'transfer'::text, 'cheque'::text, 'other'::text])));
alter table public.supplier_payments drop constraint if exists supplier_payments_notes_length;
ALTER TABLE public.supplier_payments ADD CONSTRAINT supplier_payments_notes_length CHECK (((notes IS NULL) OR (char_length(notes) <= 2000)));
alter table public.supplier_payments drop constraint if exists supplier_payments_pkey;
ALTER TABLE public.supplier_payments ADD CONSTRAINT supplier_payments_pkey PRIMARY KEY (id);
alter table public.supplier_payments drop constraint if exists supplier_payments_reference_length;
ALTER TABLE public.supplier_payments ADD CONSTRAINT supplier_payments_reference_length CHECK (((reference IS NULL) OR (char_length(reference) <= 64)));
alter table public.sale_returns drop constraint if exists sale_returns_company_number_unique;
ALTER TABLE public.sale_returns ADD CONSTRAINT sale_returns_company_number_unique UNIQUE (company_id, return_number);
alter table public.sale_returns drop constraint if exists sale_returns_id_company_unique;
ALTER TABLE public.sale_returns ADD CONSTRAINT sale_returns_id_company_unique UNIQUE (id, company_id);
alter table public.sale_returns drop constraint if exists sale_returns_notes_length;
ALTER TABLE public.sale_returns ADD CONSTRAINT sale_returns_notes_length CHECK (((notes IS NULL) OR (char_length(notes) <= 1000)));
alter table public.sale_returns drop constraint if exists sale_returns_pkey;
ALTER TABLE public.sale_returns ADD CONSTRAINT sale_returns_pkey PRIMARY KEY (id);
alter table public.sale_returns drop constraint if exists sale_returns_refund_method_valid;
ALTER TABLE public.sale_returns ADD CONSTRAINT sale_returns_refund_method_valid CHECK ((refund_method = ANY (ARRAY['cash'::text, 'card'::text, 'credit_note'::text, 'none'::text])));
alter table public.sale_returns drop constraint if exists sale_returns_status_valid;
ALTER TABLE public.sale_returns ADD CONSTRAINT sale_returns_status_valid CHECK ((status = ANY (ARRAY['draft'::text, 'confirmed'::text, 'cancelled'::text])));
alter table public.sale_returns drop constraint if exists sale_returns_totals_non_negative;
ALTER TABLE public.sale_returns ADD CONSTRAINT sale_returns_totals_non_negative CHECK (((subtotal >= (0)::numeric) AND (discount >= (0)::numeric) AND (tax_amount >= (0)::numeric) AND (total >= (0)::numeric)));
alter table public.sale_return_items drop constraint if exists sale_return_items_line_total_non_negative;
ALTER TABLE public.sale_return_items ADD CONSTRAINT sale_return_items_line_total_non_negative CHECK ((line_total >= (0)::numeric));
alter table public.sale_return_items drop constraint if exists sale_return_items_pkey;
ALTER TABLE public.sale_return_items ADD CONSTRAINT sale_return_items_pkey PRIMARY KEY (id);
alter table public.sale_return_items drop constraint if exists sale_return_items_quantity_positive;
ALTER TABLE public.sale_return_items ADD CONSTRAINT sale_return_items_quantity_positive CHECK ((quantity > (0)::numeric));
alter table public.sale_return_items drop constraint if exists sale_return_items_unit_price_non_negative;
ALTER TABLE public.sale_return_items ADD CONSTRAINT sale_return_items_unit_price_non_negative CHECK ((unit_price >= (0)::numeric));
alter table public.sales_reps drop constraint if exists sales_reps_company_id_user_id_key;
ALTER TABLE public.sales_reps ADD CONSTRAINT sales_reps_company_id_user_id_key UNIQUE (company_id, user_id);
alter table public.sales_reps drop constraint if exists sales_reps_pkey;
ALTER TABLE public.sales_reps ADD CONSTRAINT sales_reps_pkey PRIMARY KEY (id);
alter table public.sales_reps drop constraint if exists sales_reps_rep_type_check;
ALTER TABLE public.sales_reps ADD CONSTRAINT sales_reps_rep_type_check CHECK ((rep_type = ANY (ARRAY['custody'::text, 'no_custody'::text])));
alter table public.reps drop constraint if exists reps_pkey;
ALTER TABLE public.reps ADD CONSTRAINT reps_pkey PRIMARY KEY (id);
alter table public.treasuries drop constraint if exists treasuries_cash_account_unique;
ALTER TABLE public.treasuries ADD CONSTRAINT treasuries_cash_account_unique UNIQUE (cash_account_id);
alter table public.treasuries drop constraint if exists treasuries_kind_check;
ALTER TABLE public.treasuries ADD CONSTRAINT treasuries_kind_check CHECK ((kind = ANY (ARRAY['main'::text, 'branch'::text, 'rep_custody'::text, 'other'::text])));
alter table public.treasuries drop constraint if exists treasuries_name_length;
ALTER TABLE public.treasuries ADD CONSTRAINT treasuries_name_length CHECK (((char_length(TRIM(BOTH FROM name)) >= 1) AND (char_length(TRIM(BOTH FROM name)) <= 100)));
alter table public.treasuries drop constraint if exists treasuries_notes_length;
ALTER TABLE public.treasuries ADD CONSTRAINT treasuries_notes_length CHECK (((notes IS NULL) OR (char_length(notes) <= 1000)));
alter table public.treasuries drop constraint if exists treasuries_pkey;
ALTER TABLE public.treasuries ADD CONSTRAINT treasuries_pkey PRIMARY KEY (id);
alter table public.treasuries drop constraint if exists treasuries_rep_custody_requires_rep;
ALTER TABLE public.treasuries ADD CONSTRAINT treasuries_rep_custody_requires_rep CHECK (((kind <> 'rep_custody'::text) OR (sales_rep_id IS NOT NULL)));
alter table public.treasuries drop constraint if exists treasuries_unique_name_per_company;
ALTER TABLE public.treasuries ADD CONSTRAINT treasuries_unique_name_per_company UNIQUE (company_id, name);
alter table public.warehouses drop constraint if exists warehouses_kind_check;
ALTER TABLE public.warehouses ADD CONSTRAINT warehouses_kind_check CHECK ((kind = ANY (ARRAY['main'::text, 'branch'::text, 'rep_custody'::text, 'other'::text])));
alter table public.warehouses drop constraint if exists warehouses_name_length;
ALTER TABLE public.warehouses ADD CONSTRAINT warehouses_name_length CHECK (((char_length(TRIM(BOTH FROM name)) >= 1) AND (char_length(TRIM(BOTH FROM name)) <= 100)));
alter table public.warehouses drop constraint if exists warehouses_notes_length;
ALTER TABLE public.warehouses ADD CONSTRAINT warehouses_notes_length CHECK (((notes IS NULL) OR (char_length(notes) <= 1000)));
alter table public.warehouses drop constraint if exists warehouses_pkey;
ALTER TABLE public.warehouses ADD CONSTRAINT warehouses_pkey PRIMARY KEY (id);
alter table public.warehouses drop constraint if exists warehouses_rep_custody_requires_rep;
ALTER TABLE public.warehouses ADD CONSTRAINT warehouses_rep_custody_requires_rep CHECK (((kind <> 'rep_custody'::text) OR (sales_rep_id IS NOT NULL)));
alter table public.warehouses drop constraint if exists warehouses_unique_name_per_company;
ALTER TABLE public.warehouses ADD CONSTRAINT warehouses_unique_name_per_company UNIQUE (company_id, name);
alter table public.cash_accounts drop constraint if exists cash_accounts_name_length;
ALTER TABLE public.cash_accounts ADD CONSTRAINT cash_accounts_name_length CHECK (((char_length(TRIM(BOTH FROM name)) >= 1) AND (char_length(TRIM(BOTH FROM name)) <= 100)));
alter table public.cash_accounts drop constraint if exists cash_accounts_pkey;
ALTER TABLE public.cash_accounts ADD CONSTRAINT cash_accounts_pkey PRIMARY KEY (id);
alter table public.cash_accounts drop constraint if exists cash_accounts_type_valid;
ALTER TABLE public.cash_accounts ADD CONSTRAINT cash_accounts_type_valid CHECK ((type = ANY (ARRAY['cash'::text, 'card'::text, 'bank'::text, 'instapay'::text, 'other'::text])));
alter table public.cash_accounts drop constraint if exists cash_accounts_unique_name_per_company;
ALTER TABLE public.cash_accounts ADD CONSTRAINT cash_accounts_unique_name_per_company UNIQUE (company_id, name);
alter table public.cash_categories drop constraint if exists cash_categories_kind_valid;
ALTER TABLE public.cash_categories ADD CONSTRAINT cash_categories_kind_valid CHECK ((kind = ANY (ARRAY['income'::text, 'expense'::text, 'transfer'::text])));
alter table public.cash_categories drop constraint if exists cash_categories_name_length;
ALTER TABLE public.cash_categories ADD CONSTRAINT cash_categories_name_length CHECK (((char_length(TRIM(BOTH FROM name)) >= 1) AND (char_length(TRIM(BOTH FROM name)) <= 100)));
alter table public.cash_categories drop constraint if exists cash_categories_pkey;
ALTER TABLE public.cash_categories ADD CONSTRAINT cash_categories_pkey PRIMARY KEY (id);
alter table public.cash_categories drop constraint if exists cash_categories_unique_name_per_company;
ALTER TABLE public.cash_categories ADD CONSTRAINT cash_categories_unique_name_per_company UNIQUE (company_id, name);
alter table public.cash_transactions drop constraint if exists cash_transactions_amount_positive;
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_amount_positive CHECK ((amount > (0)::numeric));
alter table public.cash_transactions drop constraint if exists cash_transactions_custody_requires_treasury;
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_custody_requires_treasury CHECK (((source_type <> ALL (ARRAY['custody_transfer_in'::text, 'custody_transfer_out'::text])) OR (treasury_id IS NOT NULL) OR (source_type = 'sale_return'::text)));
alter table public.cash_transactions drop constraint if exists cash_transactions_direction_valid;
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_direction_valid CHECK ((direction = ANY (ARRAY['in'::text, 'out'::text])));
alter table public.cash_transactions drop constraint if exists cash_transactions_pkey;
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_pkey PRIMARY KEY (id);
alter table public.cash_transactions drop constraint if exists cash_transactions_source_type_valid;
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_source_type_valid CHECK ((source_type = ANY (ARRAY['sale'::text, 'sale_return'::text, 'purchase'::text, 'purchase_return'::text, 'customer_payment'::text, 'customer_refund'::text, 'supplier_payment'::text, 'supplier_refund'::text, 'expense'::text, 'salary'::text, 'advance'::text, 'transfer'::text, 'opening'::text, 'manual'::text, 'custody_transfer_in'::text, 'custody_transfer_out'::text])));

-- ---------------------------------------------------------------------------
-- 3) المفاتيح الأجنبية (بعد كل الجداول — فيه مراجع متبادلة)
-- ---------------------------------------------------------------------------
alter table public.shifts drop constraint if exists shifts_branch_id_fkey;
ALTER TABLE public.shifts ADD CONSTRAINT shifts_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES branches(id) ON DELETE SET NULL;
alter table public.shifts drop constraint if exists shifts_company_id_fkey;
ALTER TABLE public.shifts ADD CONSTRAINT shifts_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
alter table public.supplier_payments drop constraint if exists supplier_payments_company_id_fkey;
ALTER TABLE public.supplier_payments ADD CONSTRAINT supplier_payments_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
alter table public.supplier_payments drop constraint if exists supplier_payments_created_by_fkey;
ALTER TABLE public.supplier_payments ADD CONSTRAINT supplier_payments_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
alter table public.supplier_payments drop constraint if exists supplier_payments_purchase_company_fk;
ALTER TABLE public.supplier_payments ADD CONSTRAINT supplier_payments_purchase_company_fk FOREIGN KEY (purchase_id, company_id) REFERENCES purchases(id, company_id) ON DELETE SET NULL;
alter table public.supplier_payments drop constraint if exists supplier_payments_supplier_company_fk;
ALTER TABLE public.supplier_payments ADD CONSTRAINT supplier_payments_supplier_company_fk FOREIGN KEY (supplier_id, company_id) REFERENCES suppliers(id, company_id) ON DELETE RESTRICT;
alter table public.sale_returns drop constraint if exists sale_returns_branch_company_fk;
ALTER TABLE public.sale_returns ADD CONSTRAINT sale_returns_branch_company_fk FOREIGN KEY (branch_id, company_id) REFERENCES branches(id, company_id) ON DELETE RESTRICT;
alter table public.sale_returns drop constraint if exists sale_returns_company_id_fkey;
ALTER TABLE public.sale_returns ADD CONSTRAINT sale_returns_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
alter table public.sale_returns drop constraint if exists sale_returns_created_by_fkey;
ALTER TABLE public.sale_returns ADD CONSTRAINT sale_returns_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
alter table public.sale_returns drop constraint if exists sale_returns_customer_company_fk;
ALTER TABLE public.sale_returns ADD CONSTRAINT sale_returns_customer_company_fk FOREIGN KEY (customer_id, company_id) REFERENCES customers(id, company_id) ON DELETE RESTRICT;
alter table public.sale_returns drop constraint if exists sale_returns_sale_company_fk;
ALTER TABLE public.sale_returns ADD CONSTRAINT sale_returns_sale_company_fk FOREIGN KEY (sale_id, company_id) REFERENCES sales(id, company_id) ON DELETE SET NULL;
alter table public.sale_returns drop constraint if exists sale_returns_sale_id_fkey;
ALTER TABLE public.sale_returns ADD CONSTRAINT sale_returns_sale_id_fkey FOREIGN KEY (sale_id) REFERENCES sales(id) ON DELETE SET NULL;
alter table public.sale_returns drop constraint if exists sale_returns_sales_rep_id_fkey;
ALTER TABLE public.sale_returns ADD CONSTRAINT sale_returns_sales_rep_id_fkey FOREIGN KEY (sales_rep_id) REFERENCES sales_reps(id) ON DELETE SET NULL;
alter table public.sale_return_items drop constraint if exists sale_return_items_company_id_fkey;
ALTER TABLE public.sale_return_items ADD CONSTRAINT sale_return_items_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
alter table public.sale_return_items drop constraint if exists sale_return_items_product_company_fk;
ALTER TABLE public.sale_return_items ADD CONSTRAINT sale_return_items_product_company_fk FOREIGN KEY (product_id, company_id) REFERENCES products(id, company_id) ON DELETE RESTRICT;
alter table public.sale_return_items drop constraint if exists sale_return_items_return_company_fk;
ALTER TABLE public.sale_return_items ADD CONSTRAINT sale_return_items_return_company_fk FOREIGN KEY (return_id, company_id) REFERENCES sale_returns(id, company_id) ON DELETE CASCADE;
alter table public.sale_return_items drop constraint if exists sale_return_items_sale_item_company_fk;
ALTER TABLE public.sale_return_items ADD CONSTRAINT sale_return_items_sale_item_company_fk FOREIGN KEY (sale_item_id, company_id) REFERENCES sale_items(id, company_id) ON DELETE SET NULL;
alter table public.sale_return_items drop constraint if exists sale_return_items_sale_item_id_fkey;
ALTER TABLE public.sale_return_items ADD CONSTRAINT sale_return_items_sale_item_id_fkey FOREIGN KEY (sale_item_id) REFERENCES sale_items(id) ON DELETE SET NULL;
alter table public.sale_return_items drop constraint if exists sale_return_items_unit_company_fk;
ALTER TABLE public.sale_return_items ADD CONSTRAINT sale_return_items_unit_company_fk FOREIGN KEY (unit_id, company_id) REFERENCES units(id, company_id) ON DELETE RESTRICT;
alter table public.sales_reps drop constraint if exists sales_reps_branch_id_fkey;
ALTER TABLE public.sales_reps ADD CONSTRAINT sales_reps_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES branches(id);
alter table public.sales_reps drop constraint if exists sales_reps_company_id_fkey;
ALTER TABLE public.sales_reps ADD CONSTRAINT sales_reps_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
alter table public.sales_reps drop constraint if exists sales_reps_rep_id_fkey;
ALTER TABLE public.sales_reps ADD CONSTRAINT sales_reps_rep_id_fkey FOREIGN KEY (rep_id) REFERENCES reps(id) ON DELETE SET NULL;
alter table public.sales_reps drop constraint if exists sales_reps_treasury_fk;
ALTER TABLE public.sales_reps ADD CONSTRAINT sales_reps_treasury_fk FOREIGN KEY (treasury_id) REFERENCES treasuries(id) ON DELETE SET NULL;
alter table public.sales_reps drop constraint if exists sales_reps_user_id_fkey;
ALTER TABLE public.sales_reps ADD CONSTRAINT sales_reps_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;
alter table public.sales_reps drop constraint if exists sales_reps_warehouse_fk;
ALTER TABLE public.sales_reps ADD CONSTRAINT sales_reps_warehouse_fk FOREIGN KEY (warehouse_id) REFERENCES warehouses(id) ON DELETE SET NULL;
alter table public.treasuries drop constraint if exists treasuries_branch_company_fk;
ALTER TABLE public.treasuries ADD CONSTRAINT treasuries_branch_company_fk FOREIGN KEY (branch_id, company_id) REFERENCES branches(id, company_id) ON DELETE SET NULL;
alter table public.treasuries drop constraint if exists treasuries_cash_account_id_fkey;
ALTER TABLE public.treasuries ADD CONSTRAINT treasuries_cash_account_id_fkey FOREIGN KEY (cash_account_id) REFERENCES cash_accounts(id) ON DELETE RESTRICT;
alter table public.treasuries drop constraint if exists treasuries_company_id_fkey;
ALTER TABLE public.treasuries ADD CONSTRAINT treasuries_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
alter table public.treasuries drop constraint if exists treasuries_sales_rep_id_fkey;
ALTER TABLE public.treasuries ADD CONSTRAINT treasuries_sales_rep_id_fkey FOREIGN KEY (sales_rep_id) REFERENCES sales_reps(id) ON DELETE SET NULL;
alter table public.warehouses drop constraint if exists warehouses_branch_company_fk;
ALTER TABLE public.warehouses ADD CONSTRAINT warehouses_branch_company_fk FOREIGN KEY (branch_id, company_id) REFERENCES branches(id, company_id) ON DELETE SET NULL;
alter table public.warehouses drop constraint if exists warehouses_company_id_fkey;
ALTER TABLE public.warehouses ADD CONSTRAINT warehouses_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
alter table public.warehouses drop constraint if exists warehouses_sales_rep_id_fkey;
ALTER TABLE public.warehouses ADD CONSTRAINT warehouses_sales_rep_id_fkey FOREIGN KEY (sales_rep_id) REFERENCES sales_reps(id) ON DELETE SET NULL;
alter table public.cash_accounts drop constraint if exists cash_accounts_company_id_fkey;
ALTER TABLE public.cash_accounts ADD CONSTRAINT cash_accounts_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
alter table public.cash_categories drop constraint if exists cash_categories_company_id_fkey;
ALTER TABLE public.cash_categories ADD CONSTRAINT cash_categories_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
alter table public.cash_transactions drop constraint if exists cash_transactions_account_id_fkey;
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_account_id_fkey FOREIGN KEY (account_id) REFERENCES cash_accounts(id) ON DELETE RESTRICT;
alter table public.cash_transactions drop constraint if exists cash_transactions_branch_id_fkey;
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES branches(id) ON DELETE SET NULL;
alter table public.cash_transactions drop constraint if exists cash_transactions_category_id_fkey;
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_category_id_fkey FOREIGN KEY (category_id) REFERENCES cash_categories(id) ON DELETE RESTRICT;
alter table public.cash_transactions drop constraint if exists cash_transactions_company_id_fkey;
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
alter table public.cash_transactions drop constraint if exists cash_transactions_recorded_by_fkey;
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_recorded_by_fkey FOREIGN KEY (recorded_by) REFERENCES auth.users(id) ON DELETE SET NULL;
alter table public.cash_transactions drop constraint if exists cash_transactions_reversal_of_fkey;
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_reversal_of_fkey FOREIGN KEY (reversal_of) REFERENCES cash_transactions(id) ON DELETE SET NULL;
alter table public.cash_transactions drop constraint if exists cash_transactions_reversed_by_fkey;
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_reversed_by_fkey FOREIGN KEY (reversed_by) REFERENCES cash_transactions(id) ON DELETE SET NULL;
alter table public.cash_transactions drop constraint if exists cash_transactions_sale_payment_id_fkey;
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_sale_payment_id_fkey FOREIGN KEY (sale_payment_id) REFERENCES sale_payments(id) ON DELETE SET NULL;
alter table public.cash_transactions drop constraint if exists cash_transactions_sale_return_id_fkey;
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_sale_return_id_fkey FOREIGN KEY (sale_return_id) REFERENCES sale_returns(id) ON DELETE SET NULL;
alter table public.cash_transactions drop constraint if exists cash_transactions_shift_id_fkey;
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_shift_id_fkey FOREIGN KEY (shift_id) REFERENCES shifts(id) ON DELETE SET NULL;
alter table public.cash_transactions drop constraint if exists cash_transactions_treasury_id_fkey;
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_treasury_id_fkey FOREIGN KEY (treasury_id) REFERENCES treasuries(id) ON DELETE SET NULL;

-- ---------------------------------------------------------------------------
-- 4) الفهارس
-- ---------------------------------------------------------------------------
create unique index if not exists uniq_shifts_company_client_uuid ON public.shifts USING btree (company_id, client_uuid) WHERE (client_uuid IS NOT NULL);
create unique index if not exists uniq_shifts_one_open_per_user ON public.shifts USING btree (company_id, user_id) WHERE ((status = 'open'::text) AND (user_id IS NOT NULL));
create unique index if not exists uniq_shifts_open_per_user ON public.shifts USING btree (company_id, user_id) WHERE ((status = 'open'::text) AND (user_id IS NOT NULL));
create index if not exists idx_supplier_payments_company_date ON public.supplier_payments USING btree (company_id, payment_date DESC);
create index if not exists idx_supplier_payments_company_supplier ON public.supplier_payments USING btree (company_id, supplier_id);
create index if not exists idx_supplier_payments_purchase ON public.supplier_payments USING btree (purchase_id) WHERE (purchase_id IS NOT NULL);
create unique index if not exists supplier_payments_company_client_uuid_uk ON public.supplier_payments USING btree (company_id, client_uuid) WHERE (client_uuid IS NOT NULL);
create unique index if not exists uniq_supplier_payments_company_client_uuid ON public.supplier_payments USING btree (company_id, client_uuid) WHERE (client_uuid IS NOT NULL);
create unique index if not exists ux_supplier_payments_company_client_uuid ON public.supplier_payments USING btree (company_id, client_uuid) WHERE (client_uuid IS NOT NULL);
create index if not exists idx_sale_returns_company_date ON public.sale_returns USING btree (company_id, return_date DESC);
create index if not exists idx_sale_returns_rep_date ON public.sale_returns USING btree (company_id, sales_rep_id, return_date DESC);
create index if not exists idx_sale_returns_sale ON public.sale_returns USING btree (sale_id, created_at DESC);
create index if not exists idx_sale_returns_sales_rep ON public.sale_returns USING btree (company_id, sales_rep_id, return_date DESC);
create unique index if not exists uq_sale_returns_client_uuid ON public.sale_returns USING btree (company_id, client_uuid) WHERE (client_uuid IS NOT NULL);
create index if not exists idx_sale_return_items_return ON public.sale_return_items USING btree (return_id);
create index if not exists idx_sale_return_items_sale_item ON public.sale_return_items USING btree (sale_item_id);
create index if not exists idx_sales_reps_treasury ON public.sales_reps USING btree (company_id, treasury_id) WHERE (treasury_id IS NOT NULL);
create index if not exists idx_sales_reps_user_company ON public.sales_reps USING btree (user_id, company_id, is_active);
create index if not exists idx_sales_reps_warehouse ON public.sales_reps USING btree (company_id, warehouse_id) WHERE (warehouse_id IS NOT NULL);
create index if not exists idx_treasuries_branch ON public.treasuries USING btree (company_id, branch_id) WHERE (branch_id IS NOT NULL);
create index if not exists idx_treasuries_company_kind ON public.treasuries USING btree (company_id, kind, is_active);
create index if not exists idx_treasuries_rep ON public.treasuries USING btree (sales_rep_id) WHERE (sales_rep_id IS NOT NULL);
create unique index if not exists uq_treasuries_one_per_rep_custody ON public.treasuries USING btree (sales_rep_id) WHERE ((kind = 'rep_custody'::text) AND (sales_rep_id IS NOT NULL));
create index if not exists idx_warehouses_branch ON public.warehouses USING btree (company_id, branch_id) WHERE (branch_id IS NOT NULL);
create index if not exists idx_warehouses_company_kind ON public.warehouses USING btree (company_id, kind, is_active);
create index if not exists idx_warehouses_rep ON public.warehouses USING btree (sales_rep_id) WHERE (sales_rep_id IS NOT NULL);
create unique index if not exists uq_warehouses_one_per_rep_custody ON public.warehouses USING btree (sales_rep_id) WHERE ((kind = 'rep_custody'::text) AND (sales_rep_id IS NOT NULL));
create index if not exists idx_cash_accounts_company ON public.cash_accounts USING btree (company_id);
create index if not exists idx_cash_categories_company ON public.cash_categories USING btree (company_id);
create index if not exists idx_cash_transactions_account_date ON public.cash_transactions USING btree (account_id, transaction_date DESC);
create index if not exists idx_cash_transactions_company_date ON public.cash_transactions USING btree (company_id, transaction_date DESC);
create index if not exists idx_cash_transactions_source ON public.cash_transactions USING btree (source_type, source_id);
create index if not exists idx_cash_transactions_treasury ON public.cash_transactions USING btree (company_id, treasury_id, transaction_date DESC) WHERE (treasury_id IS NOT NULL);
create unique index if not exists uniq_cash_transactions_sale_payment ON public.cash_transactions USING btree (sale_payment_id);
create unique index if not exists uniq_cash_transactions_sale_return ON public.cash_transactions USING btree (sale_return_id);

-- ---------------------------------------------------------------------------
-- 5) التريجرز
-- ---------------------------------------------------------------------------
drop trigger if exists trg_cash_supplier_payment_insert on public.supplier_payments;
create trigger trg_cash_supplier_payment_insert AFTER INSERT ON public.supplier_payments FOR EACH ROW EXECUTE FUNCTION trg_cash_from_supplier_payment();
drop trigger if exists trg_supplier_payments_set_updated_at on public.supplier_payments;
create trigger trg_supplier_payments_set_updated_at BEFORE UPDATE ON public.supplier_payments FOR EACH ROW EXECUTE FUNCTION set_updated_at();
drop trigger if exists trg_cash_sale_return_cancel on public.sale_returns;
create trigger trg_cash_sale_return_cancel AFTER UPDATE ON public.sale_returns FOR EACH ROW WHEN (((old.status = 'confirmed'::text) AND (new.status = 'cancelled'::text))) EXECUTE FUNCTION trg_cash_reverse_return_cancel();
drop trigger if exists trg_cash_sale_return_card_confirm on public.sale_returns;
create trigger trg_cash_sale_return_card_confirm AFTER UPDATE ON public.sale_returns FOR EACH ROW WHEN (((old.status IS DISTINCT FROM 'confirmed'::text) AND (new.status = 'confirmed'::text))) EXECUTE FUNCTION trg_cash_from_sale_return_card();
drop trigger if exists trg_cash_sale_return_card_insert on public.sale_returns;
create trigger trg_cash_sale_return_card_insert AFTER INSERT ON public.sale_returns FOR EACH ROW WHEN ((new.status = 'confirmed'::text)) EXECUTE FUNCTION trg_cash_from_sale_return_card();
drop trigger if exists trg_cash_sale_return_confirm on public.sale_returns;
create trigger trg_cash_sale_return_confirm AFTER UPDATE ON public.sale_returns FOR EACH ROW WHEN (((old.status IS DISTINCT FROM 'confirmed'::text) AND (new.status = 'confirmed'::text))) EXECUTE FUNCTION trg_cash_from_sale_return();
drop trigger if exists trg_cash_sale_return_insert on public.sale_returns;
create trigger trg_cash_sale_return_insert AFTER INSERT ON public.sale_returns FOR EACH ROW WHEN ((new.status = 'confirmed'::text)) EXECUTE FUNCTION trg_cash_from_sale_return();
drop trigger if exists trg_sale_return_ceiling on public.sale_returns;
create trigger trg_sale_return_ceiling BEFORE UPDATE ON public.sale_returns FOR EACH ROW WHEN (((old.status IS DISTINCT FROM 'confirmed'::text) AND (new.status = 'confirmed'::text))) EXECUTE FUNCTION trg_sale_return_check_ceiling();
drop trigger if exists trg_sale_returns_apply_status_change on public.sale_returns;
create trigger trg_sale_returns_apply_status_change BEFORE UPDATE ON public.sale_returns FOR EACH ROW EXECUTE FUNCTION apply_sale_return_status_change();
drop trigger if exists trg_sale_returns_assign_number on public.sale_returns;
create trigger trg_sale_returns_assign_number BEFORE INSERT ON public.sale_returns FOR EACH ROW EXECUTE FUNCTION assign_sale_return_number();
drop trigger if exists trg_sale_returns_balance_on_insert on public.sale_returns;
create trigger trg_sale_returns_balance_on_insert AFTER INSERT ON public.sale_returns FOR EACH ROW EXECUTE FUNCTION apply_sale_return_balance_on_insert();
drop trigger if exists trg_sale_returns_block_delete on public.sale_returns;
create trigger trg_sale_returns_block_delete BEFORE DELETE ON public.sale_returns FOR EACH ROW EXECUTE FUNCTION block_sale_return_delete();
drop trigger if exists trg_sale_returns_set_updated_at on public.sale_returns;
create trigger trg_sale_returns_set_updated_at BEFORE UPDATE ON public.sale_returns FOR EACH ROW EXECUTE FUNCTION set_updated_at();
drop trigger if exists trg_sale_return_items_guard_mutation on public.sale_return_items;
create trigger trg_sale_return_items_guard_mutation BEFORE INSERT OR DELETE OR UPDATE ON public.sale_return_items FOR EACH ROW EXECUTE FUNCTION guard_sale_return_items_mutation();
drop trigger if exists trg_sale_return_items_recompute_totals on public.sale_return_items;
create trigger trg_sale_return_items_recompute_totals AFTER INSERT OR DELETE OR UPDATE ON public.sale_return_items FOR EACH ROW EXECUTE FUNCTION recompute_sale_return_totals();
drop trigger if exists trg_sale_return_items_set_updated_at on public.sale_return_items;
create trigger trg_sale_return_items_set_updated_at BEFORE UPDATE ON public.sale_return_items FOR EACH ROW EXECUTE FUNCTION set_updated_at();
drop trigger if exists trg_sale_return_items_validate_quantity on public.sale_return_items;
create trigger trg_sale_return_items_validate_quantity BEFORE INSERT OR UPDATE ON public.sale_return_items FOR EACH ROW EXECUTE FUNCTION validate_sale_return_item_quantity();
drop trigger if exists trg_sales_reps_set_updated_at on public.sales_reps;
create trigger trg_sales_reps_set_updated_at BEFORE UPDATE ON public.sales_reps FOR EACH ROW EXECUTE FUNCTION trg_sales_reps_set_updated_at();
drop trigger if exists trg_treasuries_set_updated_at on public.treasuries;
create trigger trg_treasuries_set_updated_at BEFORE UPDATE ON public.treasuries FOR EACH ROW EXECUTE FUNCTION set_warehouses_treasuries_updated_at();
drop trigger if exists trg_warehouses_set_updated_at on public.warehouses;
create trigger trg_warehouses_set_updated_at BEFORE UPDATE ON public.warehouses FOR EACH ROW EXECUTE FUNCTION set_warehouses_treasuries_updated_at();
drop trigger if exists trg_cash_transactions_require_open_shift on public.cash_transactions;
create trigger trg_cash_transactions_require_open_shift BEFORE INSERT ON public.cash_transactions FOR EACH ROW EXECUTE FUNCTION trg_cash_transactions_require_open_shift();

-- ---------------------------------------------------------------------------
-- 6) RLS
-- ---------------------------------------------------------------------------
ALTER TABLE public.shifts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.supplier_payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sale_returns ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sale_return_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sales_reps ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reps ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.treasuries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.warehouses ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cash_accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cash_categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cash_transactions ENABLE ROW LEVEL SECURITY;

-- ---------------------------------------------------------------------------
-- 7) السياسات
-- ---------------------------------------------------------------------------
-- ملاحظة: سياستين على `reps` ("Tenant isolation for reps" و`tenant_isolation`)
-- متشالين من الملف عن قصد. الاتنين بينادوا `get_my_tenant()` / `get_my_tenant_id()`،
-- والدالتين دول بيقروا `profiles.tenant_id` و`profiles.deleted_at` — العمودين مش
-- موجودين في `public.profiles` على الإنتاج (baseline 12 ديسمبر)، فالدالتين
-- معطوبتين وأي سياسة بتناديهم بترجع خطأ. `reps` جدول قديم مش مستخدم في التطبيق
-- (الحي هو `sales_reps`)، وRLS عليه متفعّل من غير سياسات = مقفول.
-- لو الاتنين اتحلّوا بعدين، السياستين بيتضافوا في ملف لوحدهم.
drop policy if exists "shifts_insert_company" on public.shifts;
create policy shifts_insert_company ON public.shifts AS PERMISSIVE FOR INSERT TO public WITH CHECK ((company_id IN ( SELECT company_members.company_id
   FROM company_members
  WHERE (company_members.user_id = auth.uid()))));
drop policy if exists "shifts_select_company" on public.shifts;
create policy shifts_select_company ON public.shifts AS PERMISSIVE FOR SELECT TO public USING ((company_id IN ( SELECT company_members.company_id
   FROM company_members
  WHERE (company_members.user_id = auth.uid()))));
drop policy if exists "shifts_update_company" on public.shifts;
create policy shifts_update_company ON public.shifts AS PERMISSIVE FOR UPDATE TO public USING ((company_id IN ( SELECT company_members.company_id
   FROM company_members
  WHERE (company_members.user_id = auth.uid()))));
drop policy if exists "supplier_payments_delete_company_manager" on public.supplier_payments;
create policy supplier_payments_delete_company_manager ON public.supplier_payments AS PERMISSIVE FOR DELETE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
drop policy if exists "supplier_payments_insert_company_manager" on public.supplier_payments;
create policy supplier_payments_insert_company_manager ON public.supplier_payments AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
drop policy if exists "supplier_payments_select_company_member" on public.supplier_payments;
create policy supplier_payments_select_company_member ON public.supplier_payments AS PERMISSIVE FOR SELECT TO authenticated USING (is_company_member(company_id));
drop policy if exists "supplier_payments_update_company_manager" on public.supplier_payments;
create policy supplier_payments_update_company_manager ON public.supplier_payments AS PERMISSIVE FOR UPDATE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text])) WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
drop policy if exists "sale_returns_delete_company_staff" on public.sale_returns;
create policy sale_returns_delete_company_staff ON public.sale_returns AS PERMISSIVE FOR DELETE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text, 'cashier'::text]));
drop policy if exists "sale_returns_insert_company_staff" on public.sale_returns;
create policy sale_returns_insert_company_staff ON public.sale_returns AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text, 'cashier'::text]));
drop policy if exists "sale_returns_select_company_member" on public.sale_returns;
create policy sale_returns_select_company_member ON public.sale_returns AS PERMISSIVE FOR SELECT TO authenticated USING (is_company_member(company_id));
drop policy if exists "sale_returns_update_company_staff" on public.sale_returns;
create policy sale_returns_update_company_staff ON public.sale_returns AS PERMISSIVE FOR UPDATE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text, 'cashier'::text])) WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text, 'cashier'::text]));
drop policy if exists "sale_return_items_modify_company_staff" on public.sale_return_items;
create policy sale_return_items_modify_company_staff ON public.sale_return_items AS PERMISSIVE FOR ALL TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text, 'cashier'::text])) WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text, 'cashier'::text]));
drop policy if exists "sale_return_items_select_company_member" on public.sale_return_items;
create policy sale_return_items_select_company_member ON public.sale_return_items AS PERMISSIVE FOR SELECT TO authenticated USING (is_company_member(company_id));
drop policy if exists "sales_reps_manage_by_manager" on public.sales_reps;
create policy sales_reps_manage_by_manager ON public.sales_reps AS PERMISSIVE FOR ALL TO public USING (has_company_role(company_id, ARRAY['owner'::text, 'manager'::text, 'admin'::text])) WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'manager'::text, 'admin'::text]));
drop policy if exists "sales_reps_select_self_or_manager" on public.sales_reps;
create policy sales_reps_select_self_or_manager ON public.sales_reps AS PERMISSIVE FOR SELECT TO public USING (((user_id = auth.uid()) OR has_company_role(company_id, ARRAY['owner'::text, 'manager'::text, 'admin'::text])));
drop policy if exists "Admins have full access to reps" on public.reps;
create policy "Admins have full access to reps" ON public.reps AS PERMISSIVE FOR ALL TO public USING ((current_user_role() = 'admin'::text));
drop policy if exists "Reps can read reps" on public.reps;
create policy "Reps can read reps" ON public.reps AS PERMISSIVE FOR SELECT TO public USING ((current_user_role() = 'rep'::text));
drop policy if exists "treasuries_select" on public.treasuries;
create policy treasuries_select ON public.treasuries AS PERMISSIVE FOR SELECT TO public USING (((company_id IN ( SELECT company_members.company_id
   FROM company_members
  WHERE (company_members.user_id = auth.uid()))) OR (sales_rep_id IN ( SELECT sales_reps.id
   FROM sales_reps
  WHERE (sales_reps.user_id = auth.uid())))));
drop policy if exists "treasuries_write" on public.treasuries;
create policy treasuries_write ON public.treasuries AS PERMISSIVE FOR ALL TO public USING ((company_id IN ( SELECT company_members.company_id
   FROM company_members
  WHERE (company_members.user_id = auth.uid())))) WITH CHECK ((company_id IN ( SELECT company_members.company_id
   FROM company_members
  WHERE (company_members.user_id = auth.uid()))));
drop policy if exists "warehouses_select" on public.warehouses;
create policy warehouses_select ON public.warehouses AS PERMISSIVE FOR SELECT TO public USING (((company_id IN ( SELECT company_members.company_id
   FROM company_members
  WHERE (company_members.user_id = auth.uid()))) OR (sales_rep_id IN ( SELECT sales_reps.id
   FROM sales_reps
  WHERE (sales_reps.user_id = auth.uid())))));
drop policy if exists "warehouses_write" on public.warehouses;
create policy warehouses_write ON public.warehouses AS PERMISSIVE FOR ALL TO public USING ((company_id IN ( SELECT company_members.company_id
   FROM company_members
  WHERE (company_members.user_id = auth.uid())))) WITH CHECK ((company_id IN ( SELECT company_members.company_id
   FROM company_members
  WHERE (company_members.user_id = auth.uid()))));
drop policy if exists "cash_accounts_delete" on public.cash_accounts;
create policy cash_accounts_delete ON public.cash_accounts AS PERMISSIVE FOR DELETE TO authenticated USING (has_permission(company_id, 'cash.manage_accounts'::text));
drop policy if exists "cash_accounts_insert" on public.cash_accounts;
create policy cash_accounts_insert ON public.cash_accounts AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_permission(company_id, 'cash.manage_accounts'::text));
drop policy if exists "cash_accounts_platform_admin_select" on public.cash_accounts;
create policy cash_accounts_platform_admin_select ON public.cash_accounts AS PERMISSIVE FOR SELECT TO authenticated USING (is_platform_admin());
drop policy if exists "cash_accounts_select" on public.cash_accounts;
create policy cash_accounts_select ON public.cash_accounts AS PERMISSIVE FOR SELECT TO authenticated USING (has_permission(company_id, 'cash.view'::text));
drop policy if exists "cash_accounts_update" on public.cash_accounts;
create policy cash_accounts_update ON public.cash_accounts AS PERMISSIVE FOR UPDATE TO authenticated USING (has_permission(company_id, 'cash.manage_accounts'::text)) WITH CHECK (has_permission(company_id, 'cash.manage_accounts'::text));
drop policy if exists "cash_categories_delete" on public.cash_categories;
create policy cash_categories_delete ON public.cash_categories AS PERMISSIVE FOR DELETE TO authenticated USING ((has_permission(company_id, 'cash.manage_categories'::text) AND (NOT is_system)));
drop policy if exists "cash_categories_insert" on public.cash_categories;
create policy cash_categories_insert ON public.cash_categories AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_permission(company_id, 'cash.manage_categories'::text));
drop policy if exists "cash_categories_platform_admin_select" on public.cash_categories;
create policy cash_categories_platform_admin_select ON public.cash_categories AS PERMISSIVE FOR SELECT TO authenticated USING (is_platform_admin());
drop policy if exists "cash_categories_select" on public.cash_categories;
create policy cash_categories_select ON public.cash_categories AS PERMISSIVE FOR SELECT TO authenticated USING (has_permission(company_id, 'cash.view'::text));
drop policy if exists "cash_categories_update" on public.cash_categories;
create policy cash_categories_update ON public.cash_categories AS PERMISSIVE FOR UPDATE TO authenticated USING (has_permission(company_id, 'cash.manage_categories'::text)) WITH CHECK (has_permission(company_id, 'cash.manage_categories'::text));
drop policy if exists "cash_transactions_insert" on public.cash_transactions;
create policy cash_transactions_insert ON public.cash_transactions AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_permission(company_id, 'cash.write'::text));
drop policy if exists "cash_transactions_platform_admin_select" on public.cash_transactions;
create policy cash_transactions_platform_admin_select ON public.cash_transactions AS PERMISSIVE FOR SELECT TO authenticated USING (is_platform_admin());
drop policy if exists "cash_transactions_select" on public.cash_transactions;
create policy cash_transactions_select ON public.cash_transactions AS PERMISSIVE FOR SELECT TO authenticated USING (has_permission(company_id, 'cash.view'::text));
drop policy if exists "cash_transactions_update" on public.cash_transactions;
create policy cash_transactions_update ON public.cash_transactions AS PERMISSIVE FOR UPDATE TO authenticated USING (has_permission(company_id, 'cash.write'::text)) WITH CHECK (has_permission(company_id, 'cash.write'::text));
drop policy if exists "cash_tx_rep_read_own_treasury" on public.cash_transactions;
create policy cash_tx_rep_read_own_treasury ON public.cash_transactions AS PERMISSIVE FOR SELECT TO authenticated USING (((treasury_id IS NOT NULL) AND (treasury_id IN ( SELECT sr.treasury_id
   FROM sales_reps sr
  WHERE ((sr.user_id = auth.uid()) AND (sr.treasury_id IS NOT NULL) AND (sr.is_active = true))))));

-- ---------------------------------------------------------------------------
-- تحقق داخل نفس المعاملة
-- ---------------------------------------------------------------------------
do $$
declare
  v_missing text;
begin
  select string_agg(t, ', ') into v_missing from unnest(array['shifts','supplier_payments','sale_returns','sale_return_items','sales_reps','reps','treasuries','warehouses','cash_accounts','cash_categories','cash_transactions']) t
   where to_regclass('public.' || t) is null;
  if v_missing is not null then
    raise exception 'tables missing after migration: %', v_missing;
  end if;

  raise notice '11 table(s) in place';
end $$;

commit;
