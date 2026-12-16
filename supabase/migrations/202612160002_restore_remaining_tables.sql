-- ============================================================================
-- 202612160002_restore_remaining_tables.sql
--
-- بند (10) من مراجعة الأمان — الدفعة التانية: جداول المنصة والموارد البشرية
-- والمرتبات والمصروفات والسجلات، بعد ما الدفعة الأولى (النواة المالية) غطّت
-- الورديات والمرتجعات والخزينة والكاش.
--
-- المصدر: baseline الإنتاج (2026-12-12)، قراءة كتالوج مباشرة. التعريفات منقولة
-- بالحرف: أعمدة وأنواع وdefaults، قيود، مفاتيح أجنبية، فهارس، تريجرز، RLS
-- وسياسات، وأجسام الدوال اللي الجداول دي بتعتمد عليها.
--
-- الملف idempotent: كل خطوة بتتخطى لو موجودة.
-- الترتيب: دوال ← جداول ← قيود ← مفاتيح أجنبية ← فهارس ← تريجرز ← RLS ← سياسات.
--
-- اللي مش بيمسّه: أي بيانات. مفيش أي أمر كتابة داتا على مستوى الملف؛ أجسام
-- الدوال فيها DML زي الإنتاج بالحرف، وبتشتغل بس لما الدالة نفسها تتنادى.
--
-- التشغيل: مرجعي — محمد / الـDB agent هو اللي بينفذ.
-- ============================================================================


begin;

-- ---------------------------------------------------------------------------
-- 0) دوال مساعدة الجداول بتعتمد عليها (سياسات وتريجرز)
-- ---------------------------------------------------------------------------

-- block_duplicate_stock_request
CREATE OR REPLACE FUNCTION public.block_duplicate_stock_request()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
    declare
      v_duplicate uuid;
    begin
      if coalesce(lower(new.status), 'pending') <> 'pending' then
        return new;
      end if;

      select r.id
        into v_duplicate
        from public.custody_stock_requests r
       where r.company_id = new.company_id
         and r.sales_rep_id = new.sales_rep_id
         and coalesce(lower(r.status), 'pending') = 'pending'
         and r.created_at > now() - interval '10 minutes'
         and md5(coalesce(r.items, 'null'::jsonb)::text)
             = md5(coalesce(new.items, 'null'::jsonb)::text)
       limit 1;

      if v_duplicate is not null then
        raise exception 'duplicate of stock request %', v_duplicate
          using errcode = '23505';
      end if;

      return new;
    end;
$function$;
revoke all on function public.block_duplicate_stock_request() from public, anon;
grant execute on function public.block_duplicate_stock_request() to authenticated, service_role;

-- set_client_uuid_from_context
CREATE OR REPLACE FUNCTION public.set_client_uuid_from_context()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_context text;
begin
  if new.client_uuid is not null then
    return new;
  end if;

  v_context := nullif(current_setting('app.client_uuid', true), '');
  if v_context is not null then
    new.client_uuid := v_context::uuid;
  end if;
  return new;
end;
$function$;
revoke all on function public.set_client_uuid_from_context() from public, anon;
grant execute on function public.set_client_uuid_from_context() to authenticated, service_role;

-- trg_cash_from_advance
CREATE OR REPLACE FUNCTION public.trg_cash_from_advance()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_account_id  uuid;
  v_category_id uuid;
begin
  v_account_id := public.cash_default_account_id(new.company_id, 'cash');
  if v_account_id is null then
    return new;
  end if;

  v_category_id := public.cash_category_id(new.company_id, 'سلف موظفين');

  insert into public.cash_transactions (
    company_id, account_id, category_id, direction, amount,
    source_type, source_id, reference, notes, recorded_by
  ) values (
    new.company_id, v_account_id, v_category_id, 'out', new.amount,
    'advance', new.id,
    coalesce(new.reason, 'سلفة موظف'),
    new.notes,
    coalesce(new.created_by, auth.uid())
  );

  return new;
end;
$function$;
revoke all on function public.trg_cash_from_advance() from public, anon;
grant execute on function public.trg_cash_from_advance() to authenticated, service_role;

-- trg_cash_from_expense
CREATE OR REPLACE FUNCTION public.trg_cash_from_expense()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_type        text;
  v_account_id  uuid;
begin
  v_type := public.cash_method_to_account_type(new.payment_method);
  v_account_id := public.cash_default_account_id(new.company_id, v_type);
  if v_account_id is null then
    v_account_id := public.cash_default_account_id(new.company_id, 'cash');
  end if;
  if v_account_id is null then
    return new;
  end if;

  insert into public.cash_transactions (
    company_id, branch_id, account_id, category_id, direction, amount,
    source_type, source_id, reference, notes, recorded_by
  ) values (
    new.company_id, new.branch_id, v_account_id, new.category_id,
    'out', new.amount,
    'expense', new.id,
    coalesce(new.reference, new.description),
    new.notes,
    coalesce(new.created_by, auth.uid())
  );

  return new;
end;
$function$;
revoke all on function public.trg_cash_from_expense() from public, anon;
grant execute on function public.trg_cash_from_expense() to authenticated, service_role;

-- trg_cash_from_salary
CREATE OR REPLACE FUNCTION public.trg_cash_from_salary()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_type        text;
  v_account_id  uuid;
  v_category_id uuid;
begin
  -- Only on transition to "paid" (paid_at just set).
  if (tg_op = 'UPDATE') then
    if old.paid_at is not null then
      return new;
    end if;
    if new.paid_at is null then
      return new;
    end if;
  elsif (tg_op = 'INSERT') then
    if new.paid_at is null then
      return new;
    end if;
  end if;

  if new.net_amount <= 0 then
    return new;
  end if;

  v_type := public.cash_method_to_account_type(new.payment_method);
  v_account_id := public.cash_default_account_id(new.company_id, v_type);
  if v_account_id is null then
    v_account_id := public.cash_default_account_id(new.company_id, 'cash');
  end if;
  if v_account_id is null then
    return new;
  end if;

  v_category_id := public.cash_category_id(new.company_id, 'رواتب');

  insert into public.cash_transactions (
    company_id, account_id, category_id, direction, amount,
    source_type, source_id, reference, notes, recorded_by
  ) values (
    new.company_id, v_account_id, v_category_id, 'out', new.net_amount,
    'salary', new.id,
    'راتب شهر ' || to_char(new.salary_month, 'YYYY-MM'),
    new.notes,
    coalesce(new.created_by, auth.uid())
  );

  return new;
end;
$function$;
revoke all on function public.trg_cash_from_salary() from public, anon;
grant execute on function public.trg_cash_from_salary() to authenticated, service_role;

-- trigger_new_support_ticket
CREATE OR REPLACE FUNCTION public.trigger_new_support_ticket()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
DECLARE
    v_company_name text;
BEGIN
    SELECT name INTO v_company_name FROM public.companies WHERE id = NEW.company_id;
    PERFORM public.create_admin_notification(
        'تذكرة دعم جديدة',
        'شركة ' || COALESCE(v_company_name, 'غير معروفة') || ' أرسلت تذكرة: ' || NEW.subject,
        'support',
        '/admin/dashboard'
    );
    RETURN NEW;
END;
$function$;
revoke all on function public.trigger_new_support_ticket() from public, anon;
grant execute on function public.trigger_new_support_ticket() to authenticated, service_role;

-- create_admin_notification
CREATE OR REPLACE FUNCTION public.create_admin_notification(p_title text, p_message text, p_type text, p_action_url text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
BEGIN
    INSERT INTO public.admin_notifications (title, message, type, action_url)
    VALUES (p_title, p_message, p_type, p_action_url);
END;
$function$;
revoke all on function public.create_admin_notification(text, text, text, text) from public, anon;
grant execute on function public.create_admin_notification(text, text, text, text) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 1) الجداول
-- ---------------------------------------------------------------------------

-- tenants
create table if not exists public.tenants (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    name text NOT NULL,
    plan text DEFAULT 'free'::text,
    phone text,
    email text,
    address text,
    settings jsonb DEFAULT '{}'::jsonb,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    deleted_at timestamp with time zone
);

-- settings
create table if not exists public.settings (
    tenant_id uuid NOT NULL,
    data jsonb DEFAULT '{}'::jsonb NOT NULL,
    updated_at timestamp with time zone DEFAULT now()
);

-- accounts
-- ==========================================================================
-- enum types
-- ==========================================================================

-- (none)

-- ==========================================================================
-- sequences
-- ==========================================================================

-- (none)

-- ==========================================================================
-- tables
-- ==========================================================================

create table if not exists public.accounts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid,
    name text NOT NULL,
    code text,
    type text NOT NULL,
    parent_id uuid,
    balance numeric DEFAULT 0,
    is_active boolean DEFAULT true,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    deleted_at timestamp with time zone
);

-- journal_entries
create table if not exists public.journal_entries (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid,
    entry_number text,
    date date DEFAULT CURRENT_DATE,
    description text,
    lines jsonb DEFAULT '[]'::jsonb,
    total_debit numeric DEFAULT 0,
    total_credit numeric DEFAULT 0,
    reference_type text,
    reference_id uuid,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    deleted_at timestamp with time zone,
    created_by uuid
);

-- expenses
create table if not exists public.expenses (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid,
    category_id uuid,
    description text NOT NULL,
    amount numeric(14,2) NOT NULL,
    expense_date date DEFAULT CURRENT_DATE NOT NULL,
    payment_method text DEFAULT 'cash'::text NOT NULL,
    reference text,
    notes text,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    client_uuid uuid
);

-- employee_salaries
create table if not exists public.employee_salaries (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    employee_id uuid NOT NULL,
    salary_month date NOT NULL,
    base_amount numeric(14,2) DEFAULT 0 NOT NULL,
    bonuses numeric(14,2) DEFAULT 0 NOT NULL,
    deductions numeric(14,2) DEFAULT 0 NOT NULL,
    advances_deducted numeric(14,2) DEFAULT 0 NOT NULL,
    net_amount numeric(14,2) DEFAULT 0 NOT NULL,
    payment_method text DEFAULT 'cash'::text NOT NULL,
    paid_at timestamp with time zone,
    notes text,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);

-- employee_advances
create table if not exists public.employee_advances (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    employee_id uuid NOT NULL,
    amount numeric(14,2) NOT NULL,
    remaining_amount numeric(14,2) NOT NULL,
    advance_date date DEFAULT CURRENT_DATE NOT NULL,
    reason text,
    status text DEFAULT 'open'::text NOT NULL,
    notes text,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);

-- loans
create table if not exists public.loans (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    employee_id text NOT NULL,
    amount numeric NOT NULL,
    installment numeric NOT NULL,
    date date NOT NULL,
    paid numeric DEFAULT 0,
    notes text,
    created_at timestamp with time zone DEFAULT now(),
    tenant_id uuid NOT NULL
);

-- payroll
create table if not exists public.payroll (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    employee_id text NOT NULL,
    name text NOT NULL,
    month text NOT NULL,
    salary numeric NOT NULL,
    allowances numeric DEFAULT 0,
    loan_deduction numeric DEFAULT 0,
    net numeric NOT NULL,
    paid boolean DEFAULT false,
    created_at timestamp with time zone DEFAULT now(),
    tenant_id uuid NOT NULL
);

-- subscription_plans
create table if not exists public.subscription_plans (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    name text NOT NULL,
    label text NOT NULL,
    price numeric DEFAULT 0 NOT NULL,
    duration_days integer
);

-- subscription_payments
create table if not exists public.subscription_payments (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    amount numeric(14,2) NOT NULL,
    payment_method text DEFAULT 'cash'::text NOT NULL,
    notes text,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

-- admin_notifications
create table if not exists public.admin_notifications (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    title text NOT NULL,
    message text NOT NULL,
    type text NOT NULL,
    is_read boolean DEFAULT false,
    action_url text,
    created_at timestamp with time zone DEFAULT now()
);

-- app_config
create table if not exists public.app_config (
    id text DEFAULT 'singleton'::text NOT NULL,
    maintenance_mode boolean DEFAULT false NOT NULL,
    maintenance_message text DEFAULT 'التطبيق تحت الصيانة. سنعود قريباً.'::text NOT NULL,
    announcement_text text DEFAULT ''::text NOT NULL,
    announcement_visible boolean DEFAULT false NOT NULL,
    announcement_severity text DEFAULT 'info'::text NOT NULL,
    feature_flags jsonb DEFAULT '{}'::jsonb NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_by uuid
);

-- app_releases
create table if not exists public.app_releases (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    version_name text NOT NULL,
    build_number integer NOT NULL,
    release_notes text,
    is_mandatory boolean DEFAULT false,
    created_at timestamp with time zone DEFAULT now(),
    download_url text
);

-- support_tickets
create table if not exists public.support_tickets (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid,
    user_id uuid,
    subject text NOT NULL,
    description text NOT NULL,
    status text DEFAULT 'new'::text NOT NULL,
    priority text DEFAULT 'medium'::text NOT NULL,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now()
);

-- ticket_replies
create table if not exists public.ticket_replies (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    ticket_id uuid,
    sender_id uuid,
    message text NOT NULL,
    is_admin_reply boolean DEFAULT false,
    created_at timestamp with time zone DEFAULT now()
);

-- system_logs
create table if not exists public.system_logs (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid,
    user_id uuid,
    level text DEFAULT 'error'::text NOT NULL,
    message text,
    stack text,
    metadata jsonb DEFAULT '{}'::jsonb,
    created_at timestamp with time zone DEFAULT now()
);

-- customer_balance_adjustments
create table if not exists public.customer_balance_adjustments (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    customer_id uuid NOT NULL,
    amount numeric(15,4) NOT NULL,
    reason text NOT NULL,
    notes text,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

-- offline_review_items
create table if not exists public.offline_review_items (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    kind text NOT NULL,
    ref_id uuid,
    client_uuid uuid,
    reason text NOT NULL,
    payload jsonb,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    resolved_at timestamp with time zone,
    resolved_by uuid,
    resolution text
);

-- stock_negative_review
create table if not exists public.stock_negative_review (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid,
    warehouse_id uuid,
    product_id uuid NOT NULL,
    sale_id uuid,
    movement_id uuid NOT NULL,
    shortfall numeric(15,4) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

-- company_invoice_counters
create table if not exists public.company_invoice_counters (
    company_id uuid NOT NULL,
    year integer NOT NULL,
    last_sale_number bigint DEFAULT 0 NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    last_return_number bigint DEFAULT 0 NOT NULL,
    last_purchase_number integer DEFAULT 0 NOT NULL
);

-- sequence_counters
create table if not exists public.sequence_counters (
    name text NOT NULL,
    counter integer DEFAULT 0 NOT NULL
);

-- custody_stock_requests
create table if not exists public.custody_stock_requests (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    sales_rep_id uuid NOT NULL,
    items jsonb NOT NULL,
    status text DEFAULT 'pending'::text NOT NULL,
    admin_notes text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    client_uuid uuid
);

-- sales_rep_visits
create table if not exists public.sales_rep_visits (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    sales_rep_id uuid NOT NULL,
    customer_id uuid,
    visit_date timestamp with time zone DEFAULT now() NOT NULL,
    latitude numeric(10,7),
    longitude numeric(10,7),
    purpose text DEFAULT 'general'::text NOT NULL,
    notes text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    client_uuid uuid
);

-- rep_target_settings
create table if not exists public.rep_target_settings (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    sales_rep_id uuid,
    rep_id uuid,
    effective_from date NOT NULL,
    kind text NOT NULL,
    amount numeric(15,4),
    rate numeric(6,4),
    params jsonb DEFAULT '{}'::jsonb NOT NULL,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

-- ---------------------------------------------------------------------------
-- 2) المفاتيح والقيود
-- ---------------------------------------------------------------------------
alter table public.tenants drop constraint if exists tenants_name_check;
ALTER TABLE public.tenants ADD CONSTRAINT tenants_name_check CHECK (((length(TRIM(BOTH FROM name)) >= 1) AND (length(TRIM(BOTH FROM name)) <= 200)));
alter table public.tenants drop constraint if exists tenants_pkey;
ALTER TABLE public.tenants ADD CONSTRAINT tenants_pkey PRIMARY KEY (id);
alter table public.tenants drop constraint if exists tenants_plan_check;
ALTER TABLE public.tenants ADD CONSTRAINT tenants_plan_check CHECK ((plan = ANY (ARRAY['free'::text, 'pro'::text, 'enterprise'::text, 'expired'::text])));
alter table public.settings drop constraint if exists settings_pkey;
ALTER TABLE public.settings ADD CONSTRAINT settings_pkey PRIMARY KEY (tenant_id);
alter table public.accounts drop constraint if exists accounts_pkey;
-- ==========================================================================
-- primary keys, unique and check constraints
-- ==========================================================================

ALTER TABLE public.accounts ADD CONSTRAINT accounts_pkey PRIMARY KEY (id);
alter table public.accounts drop constraint if exists accounts_type_check;
ALTER TABLE public.accounts ADD CONSTRAINT accounts_type_check CHECK ((type = ANY (ARRAY['asset'::text, 'liability'::text, 'equity'::text, 'revenue'::text, 'expense'::text])));
alter table public.journal_entries drop constraint if exists journal_entries_pkey;
ALTER TABLE public.journal_entries ADD CONSTRAINT journal_entries_pkey PRIMARY KEY (id);
alter table public.expenses drop constraint if exists expenses_amount_positive;
ALTER TABLE public.expenses ADD CONSTRAINT expenses_amount_positive CHECK ((amount > (0)::numeric));
alter table public.expenses drop constraint if exists expenses_description_length;
ALTER TABLE public.expenses ADD CONSTRAINT expenses_description_length CHECK (((char_length(TRIM(BOTH FROM description)) >= 1) AND (char_length(TRIM(BOTH FROM description)) <= 300)));
alter table public.expenses drop constraint if exists expenses_payment_method_valid;
ALTER TABLE public.expenses ADD CONSTRAINT expenses_payment_method_valid CHECK ((payment_method = ANY (ARRAY['cash'::text, 'card'::text, 'instapay'::text, 'bank_transfer'::text, 'other'::text])));
alter table public.expenses drop constraint if exists expenses_pkey;
ALTER TABLE public.expenses ADD CONSTRAINT expenses_pkey PRIMARY KEY (id);
alter table public.employee_salaries drop constraint if exists employee_salaries_amounts_non_negative;
ALTER TABLE public.employee_salaries ADD CONSTRAINT employee_salaries_amounts_non_negative CHECK (((base_amount >= (0)::numeric) AND (bonuses >= (0)::numeric) AND (deductions >= (0)::numeric) AND (advances_deducted >= (0)::numeric) AND (net_amount >= (0)::numeric)));
alter table public.employee_salaries drop constraint if exists employee_salaries_month_first_day;
ALTER TABLE public.employee_salaries ADD CONSTRAINT employee_salaries_month_first_day CHECK ((EXTRACT(day FROM salary_month) = (1)::numeric));
alter table public.employee_salaries drop constraint if exists employee_salaries_notes_length;
ALTER TABLE public.employee_salaries ADD CONSTRAINT employee_salaries_notes_length CHECK (((notes IS NULL) OR (char_length(notes) <= 1000)));
alter table public.employee_salaries drop constraint if exists employee_salaries_payment_method_valid;
ALTER TABLE public.employee_salaries ADD CONSTRAINT employee_salaries_payment_method_valid CHECK ((payment_method = ANY (ARRAY['cash'::text, 'card'::text, 'instapay'::text, 'bank_transfer'::text, 'other'::text])));
alter table public.employee_salaries drop constraint if exists employee_salaries_pkey;
ALTER TABLE public.employee_salaries ADD CONSTRAINT employee_salaries_pkey PRIMARY KEY (id);
alter table public.employee_salaries drop constraint if exists employee_salaries_unique_per_month;
ALTER TABLE public.employee_salaries ADD CONSTRAINT employee_salaries_unique_per_month UNIQUE (company_id, employee_id, salary_month);
alter table public.employee_advances drop constraint if exists employee_advances_amount_positive;
ALTER TABLE public.employee_advances ADD CONSTRAINT employee_advances_amount_positive CHECK ((amount > (0)::numeric));
alter table public.employee_advances drop constraint if exists employee_advances_notes_length;
ALTER TABLE public.employee_advances ADD CONSTRAINT employee_advances_notes_length CHECK (((notes IS NULL) OR (char_length(notes) <= 1000)));
alter table public.employee_advances drop constraint if exists employee_advances_pkey;
ALTER TABLE public.employee_advances ADD CONSTRAINT employee_advances_pkey PRIMARY KEY (id);
alter table public.employee_advances drop constraint if exists employee_advances_reason_length;
ALTER TABLE public.employee_advances ADD CONSTRAINT employee_advances_reason_length CHECK (((reason IS NULL) OR (char_length(reason) <= 300)));
alter table public.employee_advances drop constraint if exists employee_advances_remaining_valid;
ALTER TABLE public.employee_advances ADD CONSTRAINT employee_advances_remaining_valid CHECK (((remaining_amount >= (0)::numeric) AND (remaining_amount <= amount)));
alter table public.employee_advances drop constraint if exists employee_advances_status_valid;
ALTER TABLE public.employee_advances ADD CONSTRAINT employee_advances_status_valid CHECK ((status = ANY (ARRAY['open'::text, 'partially_deducted'::text, 'deducted'::text])));
alter table public.loans drop constraint if exists loans_pkey;
ALTER TABLE public.loans ADD CONSTRAINT loans_pkey PRIMARY KEY (id);
alter table public.payroll drop constraint if exists payroll_pkey;
ALTER TABLE public.payroll ADD CONSTRAINT payroll_pkey PRIMARY KEY (id);
alter table public.subscription_plans drop constraint if exists subscription_plans_name_key;
ALTER TABLE public.subscription_plans ADD CONSTRAINT subscription_plans_name_key UNIQUE (name);
alter table public.subscription_plans drop constraint if exists subscription_plans_pkey;
ALTER TABLE public.subscription_plans ADD CONSTRAINT subscription_plans_pkey PRIMARY KEY (id);
alter table public.subscription_payments drop constraint if exists sub_payments_amount_positive;
ALTER TABLE public.subscription_payments ADD CONSTRAINT sub_payments_amount_positive CHECK ((amount >= (0)::numeric));
alter table public.subscription_payments drop constraint if exists subscription_payments_pkey;
ALTER TABLE public.subscription_payments ADD CONSTRAINT subscription_payments_pkey PRIMARY KEY (id);
alter table public.admin_notifications drop constraint if exists admin_notifications_pkey;
ALTER TABLE public.admin_notifications ADD CONSTRAINT admin_notifications_pkey PRIMARY KEY (id);
alter table public.app_config drop constraint if exists app_config_announcement_length;
ALTER TABLE public.app_config ADD CONSTRAINT app_config_announcement_length CHECK ((char_length(announcement_text) <= 500));
alter table public.app_config drop constraint if exists app_config_message_length;
ALTER TABLE public.app_config ADD CONSTRAINT app_config_message_length CHECK ((char_length(maintenance_message) <= 500));
alter table public.app_config drop constraint if exists app_config_pkey;
ALTER TABLE public.app_config ADD CONSTRAINT app_config_pkey PRIMARY KEY (id);
alter table public.app_config drop constraint if exists app_config_severity_valid;
ALTER TABLE public.app_config ADD CONSTRAINT app_config_severity_valid CHECK ((announcement_severity = ANY (ARRAY['info'::text, 'warning'::text, 'critical'::text])));
alter table public.app_config drop constraint if exists app_config_singleton;
ALTER TABLE public.app_config ADD CONSTRAINT app_config_singleton CHECK ((id = 'singleton'::text));
alter table public.app_releases drop constraint if exists app_releases_pkey;
ALTER TABLE public.app_releases ADD CONSTRAINT app_releases_pkey PRIMARY KEY (id);
alter table public.app_releases drop constraint if exists app_releases_version_name_build_number_key;
ALTER TABLE public.app_releases ADD CONSTRAINT app_releases_version_name_build_number_key UNIQUE (version_name, build_number);
alter table public.support_tickets drop constraint if exists support_tickets_pkey;
ALTER TABLE public.support_tickets ADD CONSTRAINT support_tickets_pkey PRIMARY KEY (id);
alter table public.ticket_replies drop constraint if exists ticket_replies_pkey;
ALTER TABLE public.ticket_replies ADD CONSTRAINT ticket_replies_pkey PRIMARY KEY (id);
alter table public.system_logs drop constraint if exists system_logs_level_check;
ALTER TABLE public.system_logs ADD CONSTRAINT system_logs_level_check CHECK ((level = ANY (ARRAY['info'::text, 'warn'::text, 'error'::text, 'fatal'::text])));
alter table public.system_logs drop constraint if exists system_logs_pkey;
ALTER TABLE public.system_logs ADD CONSTRAINT system_logs_pkey PRIMARY KEY (id);
alter table public.customer_balance_adjustments drop constraint if exists customer_balance_adjustments_amount_non_zero;
ALTER TABLE public.customer_balance_adjustments ADD CONSTRAINT customer_balance_adjustments_amount_non_zero CHECK ((amount <> (0)::numeric));
alter table public.customer_balance_adjustments drop constraint if exists customer_balance_adjustments_notes_length;
ALTER TABLE public.customer_balance_adjustments ADD CONSTRAINT customer_balance_adjustments_notes_length CHECK (((notes IS NULL) OR (char_length(notes) <= 1000)));
alter table public.customer_balance_adjustments drop constraint if exists customer_balance_adjustments_pkey;
ALTER TABLE public.customer_balance_adjustments ADD CONSTRAINT customer_balance_adjustments_pkey PRIMARY KEY (id);
alter table public.customer_balance_adjustments drop constraint if exists customer_balance_adjustments_reason_valid;
ALTER TABLE public.customer_balance_adjustments ADD CONSTRAINT customer_balance_adjustments_reason_valid CHECK ((reason = ANY (ARRAY['opening_balance'::text, 'correction'::text, 'discount'::text, 'penalty'::text, 'other'::text])));
alter table public.offline_review_items drop constraint if exists offline_review_items_pkey;
ALTER TABLE public.offline_review_items ADD CONSTRAINT offline_review_items_pkey PRIMARY KEY (id);
alter table public.stock_negative_review drop constraint if exists stock_negative_review_movement_unique;
ALTER TABLE public.stock_negative_review ADD CONSTRAINT stock_negative_review_movement_unique UNIQUE (movement_id);
alter table public.stock_negative_review drop constraint if exists stock_negative_review_pkey;
ALTER TABLE public.stock_negative_review ADD CONSTRAINT stock_negative_review_pkey PRIMARY KEY (id);
alter table public.company_invoice_counters drop constraint if exists company_invoice_counters_pkey;
ALTER TABLE public.company_invoice_counters ADD CONSTRAINT company_invoice_counters_pkey PRIMARY KEY (company_id, year);
alter table public.sequence_counters drop constraint if exists sequence_counters_pkey;
ALTER TABLE public.sequence_counters ADD CONSTRAINT sequence_counters_pkey PRIMARY KEY (name);
alter table public.custody_stock_requests drop constraint if exists custody_stock_requests_pkey;
ALTER TABLE public.custody_stock_requests ADD CONSTRAINT custody_stock_requests_pkey PRIMARY KEY (id);
alter table public.custody_stock_requests drop constraint if exists custody_stock_requests_status_check;
ALTER TABLE public.custody_stock_requests ADD CONSTRAINT custody_stock_requests_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text])));
alter table public.sales_rep_visits drop constraint if exists sales_rep_visits_pkey;
ALTER TABLE public.sales_rep_visits ADD CONSTRAINT sales_rep_visits_pkey PRIMARY KEY (id);
alter table public.rep_target_settings drop constraint if exists rep_target_settings_kind_valid;
ALTER TABLE public.rep_target_settings ADD CONSTRAINT rep_target_settings_kind_valid CHECK ((kind = ANY (ARRAY['monthly_target'::text, 'net_sales_commission'::text])));
alter table public.rep_target_settings drop constraint if exists rep_target_settings_month_start;
ALTER TABLE public.rep_target_settings ADD CONSTRAINT rep_target_settings_month_start CHECK ((effective_from = (date_trunc('month'::text, (effective_from)::timestamp with time zone))::date));
alter table public.rep_target_settings drop constraint if exists rep_target_settings_pkey;
ALTER TABLE public.rep_target_settings ADD CONSTRAINT rep_target_settings_pkey PRIMARY KEY (id);
alter table public.rep_target_settings drop constraint if exists rep_target_settings_value_present;
ALTER TABLE public.rep_target_settings ADD CONSTRAINT rep_target_settings_value_present CHECK ((((kind = 'monthly_target'::text) AND (amount IS NOT NULL) AND (amount >= (0)::numeric) AND (rate IS NULL)) OR ((kind = 'net_sales_commission'::text) AND (rate IS NOT NULL) AND (rate >= (0)::numeric) AND (rate <= (100)::numeric) AND (amount IS NULL))));

-- ---------------------------------------------------------------------------
-- 3) المفاتيح الأجنبية (بعد كل الجداول — فيه مراجع متبادلة)
-- ---------------------------------------------------------------------------
alter table public.settings drop constraint if exists settings_tenant_id_fkey;
ALTER TABLE public.settings ADD CONSTRAINT settings_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES tenants(id) ON DELETE CASCADE;
alter table public.accounts drop constraint if exists accounts_parent_id_fkey;
-- ==========================================================================
-- foreign keys
-- ==========================================================================

ALTER TABLE public.accounts ADD CONSTRAINT accounts_parent_id_fkey FOREIGN KEY (parent_id) REFERENCES accounts(id) ON DELETE SET NULL;
alter table public.expenses drop constraint if exists expenses_branch_id_fkey;
ALTER TABLE public.expenses ADD CONSTRAINT expenses_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES branches(id) ON DELETE SET NULL;
alter table public.expenses drop constraint if exists expenses_category_id_fkey;
ALTER TABLE public.expenses ADD CONSTRAINT expenses_category_id_fkey FOREIGN KEY (category_id) REFERENCES cash_categories(id) ON DELETE SET NULL;
alter table public.expenses drop constraint if exists expenses_company_id_fkey;
ALTER TABLE public.expenses ADD CONSTRAINT expenses_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
alter table public.expenses drop constraint if exists expenses_created_by_fkey;
ALTER TABLE public.expenses ADD CONSTRAINT expenses_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
alter table public.employee_salaries drop constraint if exists employee_salaries_company_id_fkey;
ALTER TABLE public.employee_salaries ADD CONSTRAINT employee_salaries_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
alter table public.employee_salaries drop constraint if exists employee_salaries_created_by_fkey;
ALTER TABLE public.employee_salaries ADD CONSTRAINT employee_salaries_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
alter table public.employee_salaries drop constraint if exists employee_salaries_employee_id_fkey;
ALTER TABLE public.employee_salaries ADD CONSTRAINT employee_salaries_employee_id_fkey FOREIGN KEY (employee_id) REFERENCES employees(id) ON DELETE RESTRICT;
alter table public.employee_advances drop constraint if exists employee_advances_company_id_fkey;
ALTER TABLE public.employee_advances ADD CONSTRAINT employee_advances_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
alter table public.employee_advances drop constraint if exists employee_advances_created_by_fkey;
ALTER TABLE public.employee_advances ADD CONSTRAINT employee_advances_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
alter table public.employee_advances drop constraint if exists employee_advances_employee_id_fkey;
ALTER TABLE public.employee_advances ADD CONSTRAINT employee_advances_employee_id_fkey FOREIGN KEY (employee_id) REFERENCES employees(id) ON DELETE RESTRICT;
alter table public.subscription_payments drop constraint if exists subscription_payments_company_id_fkey;
ALTER TABLE public.subscription_payments ADD CONSTRAINT subscription_payments_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
alter table public.subscription_payments drop constraint if exists subscription_payments_created_by_fkey;
ALTER TABLE public.subscription_payments ADD CONSTRAINT subscription_payments_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
alter table public.app_config drop constraint if exists app_config_updated_by_fkey;
ALTER TABLE public.app_config ADD CONSTRAINT app_config_updated_by_fkey FOREIGN KEY (updated_by) REFERENCES auth.users(id) ON DELETE SET NULL;
alter table public.support_tickets drop constraint if exists support_tickets_company_id_fkey;
ALTER TABLE public.support_tickets ADD CONSTRAINT support_tickets_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
alter table public.support_tickets drop constraint if exists support_tickets_user_id_fkey;
ALTER TABLE public.support_tickets ADD CONSTRAINT support_tickets_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id);
alter table public.ticket_replies drop constraint if exists ticket_replies_sender_id_fkey;
ALTER TABLE public.ticket_replies ADD CONSTRAINT ticket_replies_sender_id_fkey FOREIGN KEY (sender_id) REFERENCES auth.users(id);
alter table public.ticket_replies drop constraint if exists ticket_replies_ticket_id_fkey;
ALTER TABLE public.ticket_replies ADD CONSTRAINT ticket_replies_ticket_id_fkey FOREIGN KEY (ticket_id) REFERENCES support_tickets(id) ON DELETE CASCADE;
alter table public.system_logs drop constraint if exists system_logs_tenant_id_fkey;
ALTER TABLE public.system_logs ADD CONSTRAINT system_logs_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES tenants(id) ON DELETE CASCADE;
alter table public.system_logs drop constraint if exists system_logs_user_id_fkey;
ALTER TABLE public.system_logs ADD CONSTRAINT system_logs_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE SET NULL;
alter table public.customer_balance_adjustments drop constraint if exists customer_balance_adjustments_company_id_fkey;
ALTER TABLE public.customer_balance_adjustments ADD CONSTRAINT customer_balance_adjustments_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
alter table public.customer_balance_adjustments drop constraint if exists customer_balance_adjustments_created_by_fkey;
ALTER TABLE public.customer_balance_adjustments ADD CONSTRAINT customer_balance_adjustments_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
alter table public.customer_balance_adjustments drop constraint if exists customer_balance_adjustments_customer_company_fk;
ALTER TABLE public.customer_balance_adjustments ADD CONSTRAINT customer_balance_adjustments_customer_company_fk FOREIGN KEY (customer_id, company_id) REFERENCES customers(id, company_id) ON DELETE RESTRICT;
alter table public.offline_review_items drop constraint if exists offline_review_items_company_id_fkey;
ALTER TABLE public.offline_review_items ADD CONSTRAINT offline_review_items_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
alter table public.offline_review_items drop constraint if exists offline_review_items_resolved_by_fkey;
ALTER TABLE public.offline_review_items ADD CONSTRAINT offline_review_items_resolved_by_fkey FOREIGN KEY (resolved_by) REFERENCES auth.users(id) ON DELETE SET NULL;
alter table public.stock_negative_review drop constraint if exists stock_negative_review_company_id_fkey;
ALTER TABLE public.stock_negative_review ADD CONSTRAINT stock_negative_review_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
alter table public.company_invoice_counters drop constraint if exists company_invoice_counters_company_id_fkey;
ALTER TABLE public.company_invoice_counters ADD CONSTRAINT company_invoice_counters_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
alter table public.custody_stock_requests drop constraint if exists custody_stock_requests_company_id_fkey;
ALTER TABLE public.custody_stock_requests ADD CONSTRAINT custody_stock_requests_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
alter table public.custody_stock_requests drop constraint if exists custody_stock_requests_sales_rep_id_fkey;
ALTER TABLE public.custody_stock_requests ADD CONSTRAINT custody_stock_requests_sales_rep_id_fkey FOREIGN KEY (sales_rep_id) REFERENCES sales_reps(id) ON DELETE CASCADE;
alter table public.sales_rep_visits drop constraint if exists sales_rep_visits_customer_id_fkey;
ALTER TABLE public.sales_rep_visits ADD CONSTRAINT sales_rep_visits_customer_id_fkey FOREIGN KEY (customer_id) REFERENCES customers(id) ON DELETE SET NULL;
alter table public.sales_rep_visits drop constraint if exists sales_rep_visits_sales_rep_id_fkey;
ALTER TABLE public.sales_rep_visits ADD CONSTRAINT sales_rep_visits_sales_rep_id_fkey FOREIGN KEY (sales_rep_id) REFERENCES sales_reps(id) ON DELETE CASCADE;
alter table public.rep_target_settings drop constraint if exists rep_target_settings_company_id_fkey;
ALTER TABLE public.rep_target_settings ADD CONSTRAINT rep_target_settings_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
alter table public.rep_target_settings drop constraint if exists rep_target_settings_created_by_fkey;
ALTER TABLE public.rep_target_settings ADD CONSTRAINT rep_target_settings_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
alter table public.rep_target_settings drop constraint if exists rep_target_settings_rep_id_fkey;
ALTER TABLE public.rep_target_settings ADD CONSTRAINT rep_target_settings_rep_id_fkey FOREIGN KEY (rep_id) REFERENCES reps(id) ON DELETE SET NULL;
alter table public.rep_target_settings drop constraint if exists rep_target_settings_sales_rep_id_fkey;
ALTER TABLE public.rep_target_settings ADD CONSTRAINT rep_target_settings_sales_rep_id_fkey FOREIGN KEY (sales_rep_id) REFERENCES sales_reps(id) ON DELETE CASCADE;

-- ---------------------------------------------------------------------------
-- 4) الفهارس
-- ---------------------------------------------------------------------------
-- ==========================================================================
-- indexes (not backing a constraint)
-- ==========================================================================

CREATE INDEX idx_accounts_deleted_at ON public.accounts USING btree (deleted_at);
create index if not exists idx_accounts_tenant_id ON public.accounts USING btree (tenant_id);
create index if not exists idx_accounts_type ON public.accounts USING btree (type);
create index if not exists idx_journal_entries_date ON public.journal_entries USING btree (date);
create index if not exists idx_journal_entries_deleted_at ON public.journal_entries USING btree (deleted_at);
create index if not exists idx_journal_entries_tenant_id ON public.journal_entries USING btree (tenant_id);
create index if not exists idx_expenses_company_category ON public.expenses USING btree (company_id, category_id);
create index if not exists idx_expenses_company_date ON public.expenses USING btree (company_id, expense_date DESC);
create unique index if not exists expenses_company_client_uuid_uk ON public.expenses USING btree (company_id, client_uuid) WHERE (client_uuid IS NOT NULL);
create unique index if not exists uniq_expenses_company_client_uuid ON public.expenses USING btree (company_id, client_uuid) WHERE (client_uuid IS NOT NULL);
create unique index if not exists ux_expenses_company_client_uuid ON public.expenses USING btree (company_id, client_uuid) WHERE (client_uuid IS NOT NULL);
create index if not exists idx_employee_salaries_company_month ON public.employee_salaries USING btree (company_id, salary_month DESC);
create index if not exists idx_employee_salaries_employee_month ON public.employee_salaries USING btree (employee_id, salary_month DESC);
create index if not exists idx_employee_advances_company_date ON public.employee_advances USING btree (company_id, advance_date DESC);
create index if not exists idx_employee_advances_employee_status ON public.employee_advances USING btree (employee_id, status);
create index if not exists idx_system_logs_tenant ON public.system_logs USING btree (tenant_id, created_at DESC);
create index if not exists idx_system_logs_user ON public.system_logs USING btree (user_id) WHERE (user_id IS NOT NULL);
create index if not exists idx_customer_balance_adjustments_company_customer ON public.customer_balance_adjustments USING btree (company_id, customer_id, created_at DESC);
create index if not exists idx_offline_review_items_open ON public.offline_review_items USING btree (company_id, created_at DESC) WHERE (resolved_at IS NULL);
create index if not exists idx_stock_negative_review_company_created ON public.stock_negative_review USING btree (company_id, created_at DESC);
create unique index if not exists uniq_custody_stock_requests_company_client_uuid ON public.custody_stock_requests USING btree (company_id, client_uuid) WHERE (client_uuid IS NOT NULL);
create index if not exists idx_visits_customer ON public.sales_rep_visits USING btree (customer_id, visit_date DESC);
create index if not exists idx_visits_rep ON public.sales_rep_visits USING btree (company_id, sales_rep_id, visit_date DESC);
create index if not exists idx_visits_rep_date ON public.sales_rep_visits USING btree (company_id, sales_rep_id, visit_date DESC);
create unique index if not exists uniq_sales_rep_visits_company_client_uuid ON public.sales_rep_visits USING btree (company_id, client_uuid) WHERE (client_uuid IS NOT NULL);
create index if not exists idx_rep_target_settings_lookup ON public.rep_target_settings USING btree (company_id, sales_rep_id, kind, effective_from DESC);
create unique index if not exists uniq_rep_target_settings_effective ON public.rep_target_settings USING btree (company_id, COALESCE(sales_rep_id, '00000000-0000-0000-0000-000000000000'::uuid), effective_from, kind);

-- ---------------------------------------------------------------------------
-- 5) التريجرز
-- ---------------------------------------------------------------------------
drop trigger if exists trg_tenants_updated on public.tenants;
create trigger trg_tenants_updated BEFORE UPDATE ON public.tenants FOR EACH ROW EXECUTE FUNCTION set_updated_at();
drop trigger if exists trg_settings_updated on public.settings;
create trigger trg_settings_updated BEFORE UPDATE ON public.settings FOR EACH ROW EXECUTE FUNCTION set_updated_at();
drop trigger if exists trg_set_updated_at on public.accounts;
-- ==========================================================================
-- triggers
-- ==========================================================================

CREATE TRIGGER trg_set_updated_at BEFORE UPDATE ON public.accounts FOR EACH ROW EXECUTE FUNCTION set_updated_at();
drop trigger if exists trg_set_updated_at on public.journal_entries;
create trigger trg_set_updated_at BEFORE UPDATE ON public.journal_entries FOR EACH ROW EXECUTE FUNCTION set_updated_at();
drop trigger if exists trg_cash_expense_insert on public.expenses;
create trigger trg_cash_expense_insert AFTER INSERT ON public.expenses FOR EACH ROW EXECUTE FUNCTION trg_cash_from_expense();
drop trigger if exists trg_expenses_set_updated_at on public.expenses;
create trigger trg_expenses_set_updated_at BEFORE UPDATE ON public.expenses FOR EACH ROW EXECUTE FUNCTION set_updated_at();
drop trigger if exists trg_apply_advance_deduction on public.employee_salaries;
create trigger trg_apply_advance_deduction AFTER INSERT OR UPDATE ON public.employee_salaries FOR EACH ROW EXECUTE FUNCTION apply_advance_deduction();
drop trigger if exists trg_cash_salary_paid on public.employee_salaries;
create trigger trg_cash_salary_paid AFTER INSERT OR UPDATE ON public.employee_salaries FOR EACH ROW EXECUTE FUNCTION trg_cash_from_salary();
drop trigger if exists trg_employee_salaries_set_updated_at on public.employee_salaries;
create trigger trg_employee_salaries_set_updated_at BEFORE UPDATE ON public.employee_salaries FOR EACH ROW EXECUTE FUNCTION set_updated_at();
drop trigger if exists trg_prevent_unpay_paid_salary on public.employee_salaries;
create trigger trg_prevent_unpay_paid_salary BEFORE DELETE OR UPDATE ON public.employee_salaries FOR EACH ROW EXECUTE FUNCTION prevent_unpay_paid_salary();
drop trigger if exists trg_cash_advance_insert on public.employee_advances;
create trigger trg_cash_advance_insert AFTER INSERT ON public.employee_advances FOR EACH ROW EXECUTE FUNCTION trg_cash_from_advance();
drop trigger if exists trg_employee_advances_set_updated_at on public.employee_advances;
create trigger trg_employee_advances_set_updated_at BEFORE UPDATE ON public.employee_advances FOR EACH ROW EXECUTE FUNCTION set_updated_at();
drop trigger if exists trg_app_config_set_updated_at on public.app_config;
create trigger trg_app_config_set_updated_at BEFORE UPDATE ON public.app_config FOR EACH ROW EXECUTE FUNCTION set_updated_at();
drop trigger if exists trg_new_support_ticket on public.support_tickets;
create trigger trg_new_support_ticket AFTER INSERT ON public.support_tickets FOR EACH ROW EXECUTE FUNCTION trigger_new_support_ticket();
drop trigger if exists trg_customer_balance_adjustments_apply on public.customer_balance_adjustments;
create trigger trg_customer_balance_adjustments_apply AFTER INSERT ON public.customer_balance_adjustments FOR EACH ROW EXECUTE FUNCTION apply_customer_balance_adjustment();
drop trigger if exists trg_block_duplicate_stock_request on public.custody_stock_requests;
create trigger trg_block_duplicate_stock_request BEFORE INSERT ON public.custody_stock_requests FOR EACH ROW EXECUTE FUNCTION block_duplicate_stock_request();
drop trigger if exists trg_notify_stock_request_created on public.custody_stock_requests;
create trigger trg_notify_stock_request_created AFTER INSERT ON public.custody_stock_requests FOR EACH ROW EXECUTE FUNCTION notify_stock_request_created();
drop trigger if exists trg_notify_stock_request_status on public.custody_stock_requests;
create trigger trg_notify_stock_request_status AFTER UPDATE OF status ON public.custody_stock_requests FOR EACH ROW EXECUTE FUNCTION notify_stock_request_status();
drop trigger if exists set_client_uuid_before_insert on public.sales_rep_visits;
create trigger set_client_uuid_before_insert BEFORE INSERT ON public.sales_rep_visits FOR EACH ROW EXECUTE FUNCTION set_client_uuid_from_context();

-- ---------------------------------------------------------------------------
-- 6) RLS
-- ---------------------------------------------------------------------------
ALTER TABLE public.tenants ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.settings ENABLE ROW LEVEL SECURITY;
-- ==========================================================================
-- row level security
-- ==========================================================================

ALTER TABLE public.accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.journal_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.expenses ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.employee_salaries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.employee_advances ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.loans ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payroll ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.subscription_plans ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.subscription_payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.admin_notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.app_config ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.app_releases ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.support_tickets ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ticket_replies ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.system_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.customer_balance_adjustments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.offline_review_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.stock_negative_review ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.company_invoice_counters ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sequence_counters ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.custody_stock_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sales_rep_visits ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.rep_target_settings ENABLE ROW LEVEL SECURITY;

-- ---------------------------------------------------------------------------
-- 7) السياسات
-- ---------------------------------------------------------------------------
-- ---------------------------------------------------------------------------
-- سياسات متشالة عن قصد: أي سياسة بتنادي `get_my_tenant()` أو `get_my_tenant_id()`
-- اتشالت من الملف. الدالتين دول بيقروا `profiles.tenant_id` و`profiles.deleted_at`،
-- والعمودين مش موجودين في `public.profiles` على الإنتاج (baseline 12 ديسمبر)،
-- فالدالتين معطوبتين وأي سياسة بتناديهم بترجع خطأ بدل ما تحمي.
-- الجداول المتأثرة: tenants، settings، loans، payroll، system_logs، invoice_counters
-- (وغيرهم من عيلة tenant_id القديمة). RLS عليهم متفعّل من غير سياسات = مقفول
-- للجميع، وده أأمن من سياسة بتفشل. لو الـtenant_id رجع يوم من الأيام، السياسات
-- دي بترجع من الـbaseline في ملف لوحدها.
-- ---------------------------------------------------------------------------
drop policy if exists "expenses_delete" on public.expenses;
create policy expenses_delete ON public.expenses AS PERMISSIVE FOR DELETE TO authenticated USING (has_permission(company_id, 'expenses.manage'::text));
drop policy if exists "expenses_insert" on public.expenses;
create policy expenses_insert ON public.expenses AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_permission(company_id, 'expenses.manage'::text));
drop policy if exists "expenses_platform_admin_select" on public.expenses;
create policy expenses_platform_admin_select ON public.expenses AS PERMISSIVE FOR SELECT TO authenticated USING (is_platform_admin());
drop policy if exists "expenses_select" on public.expenses;
create policy expenses_select ON public.expenses AS PERMISSIVE FOR SELECT TO authenticated USING (has_permission(company_id, 'expenses.view'::text));
drop policy if exists "expenses_update" on public.expenses;
create policy expenses_update ON public.expenses AS PERMISSIVE FOR UPDATE TO authenticated USING (has_permission(company_id, 'expenses.manage'::text)) WITH CHECK (has_permission(company_id, 'expenses.manage'::text));
drop policy if exists "employee_salaries_delete" on public.employee_salaries;
create policy employee_salaries_delete ON public.employee_salaries AS PERMISSIVE FOR DELETE TO authenticated USING (has_permission(company_id, 'payroll.manage'::text));
drop policy if exists "employee_salaries_insert" on public.employee_salaries;
create policy employee_salaries_insert ON public.employee_salaries AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_permission(company_id, 'payroll.manage'::text));
drop policy if exists "employee_salaries_platform_admin_select" on public.employee_salaries;
create policy employee_salaries_platform_admin_select ON public.employee_salaries AS PERMISSIVE FOR SELECT TO authenticated USING (is_platform_admin());
drop policy if exists "employee_salaries_select" on public.employee_salaries;
create policy employee_salaries_select ON public.employee_salaries AS PERMISSIVE FOR SELECT TO authenticated USING (has_permission(company_id, 'payroll.view'::text));
drop policy if exists "employee_salaries_update" on public.employee_salaries;
create policy employee_salaries_update ON public.employee_salaries AS PERMISSIVE FOR UPDATE TO authenticated USING (has_permission(company_id, 'payroll.manage'::text)) WITH CHECK (has_permission(company_id, 'payroll.manage'::text));
drop policy if exists "employee_advances_delete" on public.employee_advances;
create policy employee_advances_delete ON public.employee_advances AS PERMISSIVE FOR DELETE TO authenticated USING (has_permission(company_id, 'payroll.manage'::text));
drop policy if exists "employee_advances_insert" on public.employee_advances;
create policy employee_advances_insert ON public.employee_advances AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_permission(company_id, 'payroll.manage'::text));
drop policy if exists "employee_advances_platform_admin_select" on public.employee_advances;
create policy employee_advances_platform_admin_select ON public.employee_advances AS PERMISSIVE FOR SELECT TO authenticated USING (is_platform_admin());
drop policy if exists "employee_advances_select" on public.employee_advances;
create policy employee_advances_select ON public.employee_advances AS PERMISSIVE FOR SELECT TO authenticated USING (has_permission(company_id, 'payroll.view'::text));
drop policy if exists "employee_advances_update" on public.employee_advances;
create policy employee_advances_update ON public.employee_advances AS PERMISSIVE FOR UPDATE TO authenticated USING (has_permission(company_id, 'payroll.manage'::text)) WITH CHECK (has_permission(company_id, 'payroll.manage'::text));
drop policy if exists "Admins have full access to loans" on public.loans;
create policy "Admins have full access to loans" ON public.loans AS PERMISSIVE FOR ALL TO public USING ((current_user_role() = 'admin'::text));
drop policy if exists "Allow all" on public.loans;
create policy "Allow all" ON public.loans AS PERMISSIVE FOR ALL TO public USING (true) WITH CHECK (true);
drop policy if exists "Admins have full access to payroll" on public.payroll;
create policy "Admins have full access to payroll" ON public.payroll AS PERMISSIVE FOR ALL TO public USING ((current_user_role() = 'admin'::text));
drop policy if exists "Allow all" on public.payroll;
create policy "Allow all" ON public.payroll AS PERMISSIVE FOR ALL TO public USING (true) WITH CHECK (true);
drop policy if exists "Admin can read plans" on public.subscription_plans;
create policy "Admin can read plans" ON public.subscription_plans AS PERMISSIVE FOR SELECT TO public USING ((EXISTS ( SELECT 1
   FROM profiles
  WHERE ((profiles.user_id = auth.uid()) AND (profiles.is_platform_admin = true)))));
drop policy if exists "Admin can insert payments" on public.subscription_payments;
create policy "Admin can insert payments" ON public.subscription_payments AS PERMISSIVE FOR INSERT TO public WITH CHECK ((EXISTS ( SELECT 1
   FROM profiles
  WHERE ((profiles.user_id = auth.uid()) AND (profiles.is_platform_admin = true)))));
drop policy if exists "Admin can read payments" on public.subscription_payments;
create policy "Admin can read payments" ON public.subscription_payments AS PERMISSIVE FOR SELECT TO public USING ((EXISTS ( SELECT 1
   FROM profiles
  WHERE ((profiles.user_id = auth.uid()) AND (profiles.is_platform_admin = true)))));
drop policy if exists "sub_payments_delete" on public.subscription_payments;
create policy sub_payments_delete ON public.subscription_payments AS PERMISSIVE FOR DELETE TO authenticated USING (is_platform_admin());
drop policy if exists "sub_payments_insert" on public.subscription_payments;
create policy sub_payments_insert ON public.subscription_payments AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (is_platform_admin());
drop policy if exists "sub_payments_select" on public.subscription_payments;
create policy sub_payments_select ON public.subscription_payments AS PERMISSIVE FOR SELECT TO authenticated USING ((is_platform_admin() OR is_company_member(company_id)));
drop policy if exists "Admin can read notifications" on public.admin_notifications;
-- ==========================================================================
-- policies
-- ==========================================================================

CREATE POLICY "Admin can read notifications" ON public.admin_notifications AS PERMISSIVE FOR SELECT TO public USING ((EXISTS ( SELECT 1
   FROM profiles
  WHERE ((profiles.user_id = auth.uid()) AND (profiles.is_platform_admin = true)))));
drop policy if exists "Admin can update notifications" on public.admin_notifications;
create policy "Admin can update notifications" ON public.admin_notifications AS PERMISSIVE FOR UPDATE TO public USING ((EXISTS ( SELECT 1
   FROM profiles
  WHERE ((profiles.user_id = auth.uid()) AND (profiles.is_platform_admin = true)))));
drop policy if exists "app_config_delete_nobody" on public.app_config;
create policy app_config_delete_nobody ON public.app_config AS PERMISSIVE FOR DELETE TO authenticated USING (false);
drop policy if exists "app_config_insert_platform_admin" on public.app_config;
create policy app_config_insert_platform_admin ON public.app_config AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (is_platform_admin());
drop policy if exists "app_config_select_authenticated" on public.app_config;
create policy app_config_select_authenticated ON public.app_config AS PERMISSIVE FOR SELECT TO authenticated USING (true);
drop policy if exists "app_config_update_platform_admin" on public.app_config;
create policy app_config_update_platform_admin ON public.app_config AS PERMISSIVE FOR UPDATE TO authenticated USING (is_platform_admin()) WITH CHECK (is_platform_admin());
drop policy if exists "Admin can insert/update releases" on public.app_releases;
create policy "Admin can insert/update releases" ON public.app_releases AS PERMISSIVE FOR ALL TO public USING ((EXISTS ( SELECT 1
   FROM profiles
  WHERE ((profiles.user_id = auth.uid()) AND (profiles.is_platform_admin = true)))));
drop policy if exists "Anyone can read app releases" on public.app_releases;
create policy "Anyone can read app releases" ON public.app_releases AS PERMISSIVE FOR SELECT TO public USING (true);
drop policy if exists "Admin can update tickets" on public.support_tickets;
create policy "Admin can update tickets" ON public.support_tickets AS PERMISSIVE FOR UPDATE TO public USING ((EXISTS ( SELECT 1
   FROM profiles
  WHERE ((profiles.user_id = auth.uid()) AND (profiles.is_platform_admin = true)))));
drop policy if exists "Users can insert their own tickets" on public.support_tickets;
create policy "Users can insert their own tickets" ON public.support_tickets AS PERMISSIVE FOR INSERT TO public WITH CHECK ((auth.uid() = user_id));
drop policy if exists "Users can view own company tickets" on public.support_tickets;
create policy "Users can view own company tickets" ON public.support_tickets AS PERMISSIVE FOR SELECT TO public USING (((auth.uid() = user_id) OR (EXISTS ( SELECT 1
   FROM profiles
  WHERE ((profiles.user_id = auth.uid()) AND (profiles.is_platform_admin = true))))));
drop policy if exists "Users can insert replies" on public.ticket_replies;
create policy "Users can insert replies" ON public.ticket_replies AS PERMISSIVE FOR INSERT TO public WITH CHECK ((auth.uid() = sender_id));
drop policy if exists "Users can view replies" on public.ticket_replies;
create policy "Users can view replies" ON public.ticket_replies AS PERMISSIVE FOR SELECT TO public USING ((EXISTS ( SELECT 1
   FROM support_tickets t
  WHERE ((t.id = ticket_replies.ticket_id) AND ((t.user_id = auth.uid()) OR (EXISTS ( SELECT 1
           FROM profiles
          WHERE ((profiles.user_id = auth.uid()) AND (profiles.is_platform_admin = true)))))))));
drop policy if exists "customer_balance_adjustments_insert_company_managers" on public.customer_balance_adjustments;
create policy customer_balance_adjustments_insert_company_managers ON public.customer_balance_adjustments AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
drop policy if exists "customer_balance_adjustments_select_company_member" on public.customer_balance_adjustments;
create policy customer_balance_adjustments_select_company_member ON public.customer_balance_adjustments AS PERMISSIVE FOR SELECT TO authenticated USING (is_company_member(company_id));
drop policy if exists "offline_review_items_select_members" on public.offline_review_items;
create policy offline_review_items_select_members ON public.offline_review_items AS PERMISSIVE FOR SELECT TO authenticated USING ((EXISTS ( SELECT 1
   FROM company_members m
  WHERE ((m.company_id = offline_review_items.company_id) AND (m.user_id = auth.uid()) AND (m.is_active = true)))));
drop policy if exists "stock_negative_review_select_company_member" on public.stock_negative_review;
create policy stock_negative_review_select_company_member ON public.stock_negative_review AS PERMISSIVE FOR SELECT TO authenticated USING (is_company_member(company_id));
drop policy if exists "Company members can update requests" on public.custody_stock_requests;
create policy "Company members can update requests" ON public.custody_stock_requests AS PERMISSIVE FOR UPDATE TO public USING ((company_id IN ( SELECT company_members.company_id
   FROM company_members
  WHERE (company_members.user_id = auth.uid()))));
drop policy if exists "Company members can view stock requests" on public.custody_stock_requests;
create policy "Company members can view stock requests" ON public.custody_stock_requests AS PERMISSIVE FOR SELECT TO public USING ((company_id IN ( SELECT company_members.company_id
   FROM company_members
  WHERE (company_members.user_id = auth.uid()))));
drop policy if exists "Reps can create requests" on public.custody_stock_requests;
create policy "Reps can create requests" ON public.custody_stock_requests AS PERMISSIVE FOR INSERT TO public WITH CHECK ((sales_rep_id IN ( SELECT sales_reps.id
   FROM sales_reps
  WHERE (sales_reps.user_id = auth.uid()))));
drop policy if exists "Reps can view their own stock requests" on public.custody_stock_requests;
create policy "Reps can view their own stock requests" ON public.custody_stock_requests AS PERMISSIVE FOR SELECT TO public USING ((sales_rep_id IN ( SELECT sales_reps.id
   FROM sales_reps
  WHERE (sales_reps.user_id = auth.uid()))));
drop policy if exists "rep_deletes_own_visits" on public.sales_rep_visits;
create policy rep_deletes_own_visits ON public.sales_rep_visits AS PERMISSIVE FOR DELETE TO public USING ((EXISTS ( SELECT 1
   FROM sales_reps sr
  WHERE ((sr.id = sales_rep_visits.sales_rep_id) AND (sr.user_id = auth.uid()) AND (sr.company_id = sales_rep_visits.company_id)))));
drop policy if exists "rep_inserts_own_visits" on public.sales_rep_visits;
create policy rep_inserts_own_visits ON public.sales_rep_visits AS PERMISSIVE FOR INSERT TO public WITH CHECK ((EXISTS ( SELECT 1
   FROM sales_reps sr
  WHERE ((sr.id = sales_rep_visits.sales_rep_id) AND (sr.user_id = auth.uid()) AND (sr.company_id = sales_rep_visits.company_id)))));
drop policy if exists "rep_sees_own_visits" on public.sales_rep_visits;
create policy rep_sees_own_visits ON public.sales_rep_visits AS PERMISSIVE FOR SELECT TO public USING ((EXISTS ( SELECT 1
   FROM sales_reps sr
  WHERE ((sr.id = sales_rep_visits.sales_rep_id) AND (sr.user_id = auth.uid()) AND (sr.company_id = sales_rep_visits.company_id)))));
drop policy if exists "rep_updates_own_visits" on public.sales_rep_visits;
create policy rep_updates_own_visits ON public.sales_rep_visits AS PERMISSIVE FOR UPDATE TO public USING ((EXISTS ( SELECT 1
   FROM sales_reps sr
  WHERE ((sr.id = sales_rep_visits.sales_rep_id) AND (sr.user_id = auth.uid()) AND (sr.company_id = sales_rep_visits.company_id)))));
drop policy if exists "rep_target_settings_select_company_member" on public.rep_target_settings;
create policy rep_target_settings_select_company_member ON public.rep_target_settings AS PERMISSIVE FOR SELECT TO authenticated USING (is_company_member(company_id));

-- ---------------------------------------------------------------------------
-- تحقق داخل نفس المعاملة
-- ---------------------------------------------------------------------------
do $$
declare
  v_missing text;
begin
  select string_agg(t, ', ') into v_missing from unnest(array['tenants','settings','accounts','journal_entries','expenses','employee_salaries','employee_advances','loans','payroll','subscription_plans','subscription_payments','admin_notifications','app_config','app_releases','support_tickets','ticket_replies','system_logs','customer_balance_adjustments','offline_review_items','stock_negative_review','company_invoice_counters','sequence_counters','custody_stock_requests','sales_rep_visits','rep_target_settings']) t
   where to_regclass('public.' || t) is null;
  if v_missing is not null then
    raise exception 'tables missing after migration: %', v_missing;
  end if;

  raise notice '25 table(s) in place';
end $$;

commit;
