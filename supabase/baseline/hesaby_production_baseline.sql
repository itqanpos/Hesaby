-- ============================================================================
-- Hesaby — production baseline schema (public schema only)
-- Generated from the live database (PostgreSQL 17.6, Supabase project
-- emvqitmpdkkuyjzegyxf) on 2026-12-12 by reading the catalog, because the
-- pg_dump client available to the agent is 14.x and refuses a 17.6 server.
--
-- THIS IS A REFERENCE / EMERGENCY BASELINE. It is NOT applied to production.
-- It is meant to rebuild an empty database from scratch, in this order:
--   extensions -> enums -> sequences -> tables -> constraints -> indexes ->
--   functions -> views -> triggers -> RLS + policies -> foreign keys -> grants
--
-- Deliberate simplifications, stated so nobody trusts it blindly:
--   * privileges are granted in bulk the Supabase way, not object by object
--     (the equivalent of pg_dump --no-privileges, then the Supabase defaults);
--   * data, ownership, tablespaces, comments on tables and storage objects are
--     not included;
--   * the auth/storage/realtime schemas are Supabase's own and are not dumped.
-- ============================================================================


-- ==========================================================================
-- extensions
-- ==========================================================================

CREATE EXTENSION IF NOT EXISTS hypopg WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS index_advisor WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS pg_net WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS pg_stat_statements WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS pgrouting WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS postgis WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS supabase_vault WITH SCHEMA vault;
CREATE EXTENSION IF NOT EXISTS "uuid-ossp" WITH SCHEMA extensions;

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

CREATE TABLE public.accounts (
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
CREATE TABLE public.admin_notifications (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    title text NOT NULL,
    message text NOT NULL,
    type text NOT NULL,
    is_read boolean DEFAULT false,
    action_url text,
    created_at timestamp with time zone DEFAULT now()
);
CREATE TABLE public.app_config (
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
CREATE TABLE public.app_releases (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    version_name text NOT NULL,
    build_number integer NOT NULL,
    release_notes text,
    is_mandatory boolean DEFAULT false,
    created_at timestamp with time zone DEFAULT now(),
    download_url text
);
CREATE TABLE public.attendance_records (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    employee_id uuid NOT NULL,
    date date NOT NULL,
    status text DEFAULT 'present'::text NOT NULL,
    check_in_time timestamp with time zone,
    check_out_time timestamp with time zone,
    notes text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE public.audit_logs (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    actor_user_id uuid,
    actor_email text,
    action text NOT NULL,
    entity_type text NOT NULL,
    entity_id uuid,
    entity_label text,
    reason text,
    before_state jsonb,
    after_state jsonb,
    metadata jsonb
);
CREATE TABLE public.backup_registry (
    table_name text NOT NULL,
    role text NOT NULL,
    tenant_column text,
    order_by text,
    role_gate text DEFAULT 'admin'::text NOT NULL,
    derived_columns text[] DEFAULT '{}'::text[] NOT NULL,
    reason text,
    registry_version integer DEFAULT 1 NOT NULL
);
CREATE TABLE public.branch_members (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    user_id uuid NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE public.branches (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    name text NOT NULL,
    code text,
    address text,
    phone text,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE public.cash_accounts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    name text NOT NULL,
    type text NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    notes text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE public.cash_categories (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    name text NOT NULL,
    kind text NOT NULL,
    is_system boolean DEFAULT false NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE public.cash_transactions (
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
CREATE TABLE public.categories (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    name text NOT NULL,
    description text,
    sort_order integer DEFAULT 0 NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE public.companies (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    name text NOT NULL,
    legal_name text,
    phone text,
    email text,
    address text,
    currency text DEFAULT 'EGP'::text NOT NULL,
    timezone text DEFAULT 'Africa/Cairo'::text NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    subscription_status text DEFAULT 'trial'::text NOT NULL,
    trial_ends_at timestamp with time zone DEFAULT (now() + '7 days'::interval) NOT NULL,
    subscription_started_at timestamp with time zone DEFAULT now() NOT NULL,
    plan_id text,
    billing_cycle text,
    subscribed_until timestamp with time zone,
    tax_number text,
    commercial_register text,
    is_suspended boolean DEFAULT false NOT NULL,
    suspension_reason text,
    max_users integer DEFAULT 5 NOT NULL,
    max_branches integer DEFAULT 1 NOT NULL,
    is_lifetime boolean DEFAULT false NOT NULL,
    subscription_start timestamp with time zone,
    subscription_end timestamp with time zone,
    logo_url text
);
CREATE TABLE public.company_invoice_counters (
    company_id uuid NOT NULL,
    year integer NOT NULL,
    last_sale_number bigint DEFAULT 0 NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    last_return_number bigint DEFAULT 0 NOT NULL,
    last_purchase_number integer DEFAULT 0 NOT NULL
);
CREATE TABLE public.company_members (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    user_id uuid NOT NULL,
    role text NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    denied_permissions text[] DEFAULT '{}'::text[] NOT NULL
);
CREATE TABLE public.company_settings (
    company_id uuid NOT NULL,
    default_tax_rate numeric(5,2) DEFAULT 0 NOT NULL,
    max_discount_percent numeric(5,2) DEFAULT 100 NOT NULL,
    allow_sale_without_stock boolean DEFAULT false NOT NULL,
    allow_credit_sale boolean DEFAULT true NOT NULL,
    receipt_footer text DEFAULT 'شكرًا لتعاملكم معنا'::text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    logo_url text,
    print_font_scale numeric(3,2) DEFAULT 1.0 NOT NULL,
    print_font_weight text DEFAULT 'normal'::text NOT NULL,
    print_font_scale_a4 numeric(3,2) DEFAULT 1.0 NOT NULL,
    print_direct_enabled boolean DEFAULT false NOT NULL,
    show_tax_number_on_print boolean DEFAULT false NOT NULL,
    show_commercial_register_on_print boolean DEFAULT false NOT NULL,
    show_currency_symbol boolean DEFAULT true NOT NULL,
    paper_width text DEFAULT '80mm'::text NOT NULL,
    show_qr_on_print boolean DEFAULT true NOT NULL
);
CREATE TABLE public.custody_stock_requests (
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
CREATE TABLE public.customer_balance_adjustments (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    customer_id uuid NOT NULL,
    amount numeric(15,4) NOT NULL,
    reason text NOT NULL,
    notes text,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE public.customer_payments (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    customer_id uuid NOT NULL,
    amount numeric(15,4) NOT NULL,
    method text NOT NULL,
    reference text,
    notes text,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    client_uuid uuid,
    sales_rep_id uuid,
    shift_id uuid
);
CREATE TABLE public.customers (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    name text NOT NULL,
    code text,
    phone text,
    email text,
    address text,
    notes text,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    balance numeric(15,4) DEFAULT 0 NOT NULL,
    client_uuid uuid
);
CREATE TABLE public.device_tokens (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    token text NOT NULL,
    platform text NOT NULL,
    app text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    last_seen_at timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE public.employee_advances (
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
CREATE TABLE public.employee_salaries (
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
CREATE TABLE public.employees (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    full_name text NOT NULL,
    phone text,
    email text,
    national_id text,
    "position" text,
    hire_date date,
    base_salary numeric(14,2) DEFAULT 0 NOT NULL,
    notes text,
    is_active boolean DEFAULT true NOT NULL,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    company_member_id uuid,
    login_code text
);
CREATE TABLE public.expenses (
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
CREATE TABLE public.inventory_balances (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    product_id uuid NOT NULL,
    quantity_on_hand numeric(15,4) DEFAULT 0 NOT NULL,
    average_cost numeric(15,4) DEFAULT 0 NOT NULL,
    last_movement_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE public.invoice_counters (
    tenant_id uuid NOT NULL,
    year text NOT NULL,
    device_id text NOT NULL,
    last_number bigint DEFAULT 0 NOT NULL,
    updated_at timestamp with time zone DEFAULT now()
);
CREATE TABLE public.invoices (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    invoice_number text NOT NULL,
    type text DEFAULT 'sale'::text NOT NULL,
    date date DEFAULT CURRENT_DATE NOT NULL,
    customer_id uuid,
    customer_name text,
    supplier_id uuid,
    supplier_name text,
    items jsonb DEFAULT '[]'::jsonb NOT NULL,
    subtotal numeric DEFAULT 0 NOT NULL,
    discount numeric DEFAULT 0 NOT NULL,
    total numeric DEFAULT 0 NOT NULL,
    cash_paid numeric DEFAULT 0 NOT NULL,
    transfer_paid numeric DEFAULT 0 NOT NULL,
    card_paid numeric DEFAULT 0 NOT NULL,
    used_balance numeric DEFAULT 0 NOT NULL,
    paid numeric DEFAULT 0 NOT NULL,
    remaining numeric DEFAULT 0 NOT NULL,
    change_amount numeric DEFAULT 0 NOT NULL,
    payment_method text DEFAULT 'cash'::text NOT NULL,
    status text DEFAULT 'paid'::text NOT NULL,
    notes text,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    deleted_at timestamp with time zone,
    created_by uuid,
    device_id text,
    idempotency_key text,
    synced_at timestamp with time zone,
    voided_at timestamp with time zone,
    voided_by uuid
);
CREATE TABLE public.journal_entries (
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
CREATE TABLE public.loans (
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
CREATE TABLE public.notification_reads (
    notification_id uuid NOT NULL,
    user_id uuid NOT NULL,
    read_at timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE public.notifications (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    type text NOT NULL,
    severity text DEFAULT 'info'::text NOT NULL,
    title text NOT NULL,
    body text,
    route text,
    entity_id uuid,
    dedupe_key text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    user_id uuid
);
CREATE TABLE public.offline_review_items (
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
CREATE TABLE public.operating_expenses (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    title text NOT NULL,
    amount numeric NOT NULL,
    category text NOT NULL,
    expense_date date DEFAULT CURRENT_DATE,
    notes text,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now()
);
CREATE TABLE public.parties (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    name text NOT NULL,
    type text DEFAULT 'customer'::text NOT NULL,
    phone text,
    email text,
    address text,
    balance numeric DEFAULT 0 NOT NULL,
    credit_limit numeric DEFAULT 0 NOT NULL,
    notes text,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    deleted_at timestamp with time zone
);
CREATE TABLE public.payroll (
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
CREATE TABLE public.product_units (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    product_id uuid NOT NULL,
    unit_id uuid NOT NULL,
    conversion_factor numeric(15,6) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    selling_price numeric(15,4),
    min_selling_price numeric(15,4),
    max_selling_price numeric(15,4)
);
CREATE TABLE public.products (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    category_id uuid,
    default_unit_id uuid NOT NULL,
    name text NOT NULL,
    sku text,
    barcode text,
    description text,
    cost_price numeric(15,4) DEFAULT 0 NOT NULL,
    selling_price numeric(15,4) DEFAULT 0 NOT NULL,
    min_selling_price numeric(15,4),
    tax_rate numeric(5,2),
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    max_selling_price numeric(15,4),
    min_stock numeric(15,4)
);
CREATE TABLE public.profiles (
    user_id uuid NOT NULL,
    full_name text,
    phone text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    is_platform_admin boolean DEFAULT false NOT NULL,
    is_platform_staff boolean DEFAULT false NOT NULL
);
CREATE TABLE public.purchase_items (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    purchase_id uuid NOT NULL,
    product_id uuid NOT NULL,
    unit_id uuid NOT NULL,
    quantity numeric(15,4) NOT NULL,
    unit_cost numeric(15,4) NOT NULL,
    line_total numeric(15,4) NOT NULL,
    notes text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE public.purchases (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    supplier_id uuid NOT NULL,
    invoice_number text,
    purchase_date date DEFAULT CURRENT_DATE NOT NULL,
    status text DEFAULT 'draft'::text NOT NULL,
    subtotal numeric(15,4) DEFAULT 0 NOT NULL,
    discount numeric(15,4) DEFAULT 0 NOT NULL,
    tax_amount numeric(15,4) DEFAULT 0 NOT NULL,
    total numeric(15,4) DEFAULT 0 NOT NULL,
    notes text,
    created_by uuid,
    confirmed_at timestamp with time zone,
    cancelled_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    paid_amount numeric(14,2) DEFAULT 0 NOT NULL,
    payment_method text DEFAULT 'cash'::text NOT NULL
);
CREATE TABLE public.rep_target_settings (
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
CREATE TABLE public.reps (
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
CREATE TABLE public.returns (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid,
    original_invoice_id uuid,
    type text NOT NULL,
    date date DEFAULT CURRENT_DATE,
    party_id uuid,
    items jsonb DEFAULT '[]'::jsonb,
    total numeric DEFAULT 0,
    reason text,
    status text DEFAULT 'completed'::text,
    notes text,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    deleted_at timestamp with time zone,
    created_by uuid
);
CREATE TABLE public.sale_items (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    sale_id uuid NOT NULL,
    product_id uuid NOT NULL,
    unit_id uuid NOT NULL,
    quantity numeric(15,4) NOT NULL,
    unit_price numeric(15,4) NOT NULL,
    line_total numeric(15,4) NOT NULL,
    notes text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    unit_cost numeric(15,4)
);
CREATE TABLE public.sale_payments (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    sale_id uuid NOT NULL,
    amount numeric(14,2) NOT NULL,
    payment_method text NOT NULL,
    reference text,
    notes text,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    shift_id uuid
);
CREATE TABLE public.sale_return_items (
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
CREATE TABLE public.sale_returns (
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
CREATE TABLE public.sales (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    customer_id uuid,
    invoice_number text,
    sale_date timestamp with time zone DEFAULT now() NOT NULL,
    status text DEFAULT 'draft'::text NOT NULL,
    subtotal numeric(15,4) DEFAULT 0 NOT NULL,
    discount numeric(15,4) DEFAULT 0 NOT NULL,
    tax_amount numeric(15,4) DEFAULT 0 NOT NULL,
    total numeric(15,4) DEFAULT 0 NOT NULL,
    paid_amount numeric(15,4) DEFAULT 0 NOT NULL,
    payment_status text DEFAULT 'unpaid'::text NOT NULL,
    notes text,
    created_by uuid,
    confirmed_at timestamp with time zone,
    cancelled_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    client_uuid uuid,
    sales_rep_id uuid,
    previous_balance numeric(15,4),
    total_required numeric(15,4),
    paid_at_sale numeric(15,4),
    new_balance numeric(15,4),
    balance_snapshot_at timestamp with time zone
);
CREATE TABLE public.sales_rep_visits (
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
CREATE TABLE public.sales_reps (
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
CREATE TABLE public.sequence_counters (
    name text NOT NULL,
    counter integer DEFAULT 0 NOT NULL
);
CREATE TABLE public.sequences (
    tenant_id uuid NOT NULL,
    name text NOT NULL,
    current_value bigint DEFAULT 0 NOT NULL,
    updated_at timestamp with time zone DEFAULT now()
);
CREATE TABLE public.settings (
    tenant_id uuid NOT NULL,
    data jsonb DEFAULT '{}'::jsonb NOT NULL,
    updated_at timestamp with time zone DEFAULT now()
);
CREATE TABLE public.shifts (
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
CREATE TABLE public.stock_count_items (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    session_id uuid NOT NULL,
    product_id uuid NOT NULL,
    unit_id uuid,
    expected_quantity numeric(15,4) DEFAULT 0 NOT NULL,
    actual_quantity numeric(15,4),
    notes text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE public.stock_count_sessions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    status text DEFAULT 'draft'::text NOT NULL,
    notes text,
    started_at timestamp with time zone DEFAULT now() NOT NULL,
    confirmed_at timestamp with time zone,
    cancelled_at timestamp with time zone,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE public.stock_movements (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    product_id uuid NOT NULL,
    movement_type text NOT NULL,
    quantity numeric(15,4) NOT NULL,
    unit_cost numeric(15,4),
    reference_type text,
    reference_id uuid,
    notes text,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    unit_id uuid,
    warehouse_id uuid
);
CREATE TABLE public.stock_negative_review (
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
CREATE TABLE public.subscription_payments (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    amount numeric(14,2) NOT NULL,
    payment_method text DEFAULT 'cash'::text NOT NULL,
    notes text,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE public.subscription_plans (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    name text NOT NULL,
    label text NOT NULL,
    price numeric DEFAULT 0 NOT NULL,
    duration_days integer
);
CREATE TABLE public.supplier_payments (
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
CREATE TABLE public.suppliers (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    name text NOT NULL,
    code text,
    phone text,
    email text,
    address text,
    notes text,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE public.support_tickets (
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
CREATE TABLE public.system_logs (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid,
    user_id uuid,
    level text DEFAULT 'error'::text NOT NULL,
    message text,
    stack text,
    metadata jsonb DEFAULT '{}'::jsonb,
    created_at timestamp with time zone DEFAULT now()
);
CREATE TABLE public.tenants (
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
CREATE TABLE public.ticket_replies (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    ticket_id uuid,
    sender_id uuid,
    message text NOT NULL,
    is_admin_reply boolean DEFAULT false,
    created_at timestamp with time zone DEFAULT now()
);
CREATE TABLE public.transactions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    type text NOT NULL,
    amount numeric NOT NULL,
    party_id uuid,
    invoice_id uuid,
    payment_method text DEFAULT 'cash'::text NOT NULL,
    reference text,
    notes text,
    date date DEFAULT CURRENT_DATE NOT NULL,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now(),
    device_id text,
    idempotency_key text
);
CREATE TABLE public.treasuries (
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
CREATE TABLE public.units (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    company_id uuid NOT NULL,
    name text NOT NULL,
    symbol text,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE public.warehouses (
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

-- ==========================================================================
-- primary keys, unique and check constraints
-- ==========================================================================

ALTER TABLE public.accounts ADD CONSTRAINT accounts_pkey PRIMARY KEY (id);
ALTER TABLE public.accounts ADD CONSTRAINT accounts_type_check CHECK ((type = ANY (ARRAY['asset'::text, 'liability'::text, 'equity'::text, 'revenue'::text, 'expense'::text])));
ALTER TABLE public.admin_notifications ADD CONSTRAINT admin_notifications_pkey PRIMARY KEY (id);
ALTER TABLE public.app_config ADD CONSTRAINT app_config_announcement_length CHECK ((char_length(announcement_text) <= 500));
ALTER TABLE public.app_config ADD CONSTRAINT app_config_message_length CHECK ((char_length(maintenance_message) <= 500));
ALTER TABLE public.app_config ADD CONSTRAINT app_config_pkey PRIMARY KEY (id);
ALTER TABLE public.app_config ADD CONSTRAINT app_config_severity_valid CHECK ((announcement_severity = ANY (ARRAY['info'::text, 'warning'::text, 'critical'::text])));
ALTER TABLE public.app_config ADD CONSTRAINT app_config_singleton CHECK ((id = 'singleton'::text));
ALTER TABLE public.app_releases ADD CONSTRAINT app_releases_pkey PRIMARY KEY (id);
ALTER TABLE public.app_releases ADD CONSTRAINT app_releases_version_name_build_number_key UNIQUE (version_name, build_number);
ALTER TABLE public.attendance_records ADD CONSTRAINT attendance_records_company_id_employee_id_date_key UNIQUE (company_id, employee_id, date);
ALTER TABLE public.attendance_records ADD CONSTRAINT attendance_records_pkey PRIMARY KEY (id);
ALTER TABLE public.attendance_records ADD CONSTRAINT attendance_records_status_check CHECK ((status = ANY (ARRAY['present'::text, 'absent'::text, 'late'::text, 'leave'::text])));
ALTER TABLE public.audit_logs ADD CONSTRAINT audit_logs_pkey PRIMARY KEY (id);
ALTER TABLE public.backup_registry ADD CONSTRAINT backup_registry_pkey PRIMARY KEY (table_name);
ALTER TABLE public.backup_registry ADD CONSTRAINT backup_registry_role_check CHECK ((role = ANY (ARRAY['source'::text, 'derived'::text, 'excluded'::text])));
ALTER TABLE public.backup_registry ADD CONSTRAINT backup_registry_role_gate_check CHECK ((role_gate = ANY (ARRAY['owner'::text, 'admin'::text])));
ALTER TABLE public.branch_members ADD CONSTRAINT branch_members_pkey PRIMARY KEY (id);
ALTER TABLE public.branch_members ADD CONSTRAINT branch_members_unique_assignment UNIQUE (branch_id, user_id);
ALTER TABLE public.branches ADD CONSTRAINT branches_address_length CHECK (((address IS NULL) OR (char_length(address) <= 500)));
ALTER TABLE public.branches ADD CONSTRAINT branches_code_format CHECK (((code IS NULL) OR (((char_length(code) >= 1) AND (char_length(code) <= 32)) AND (TRIM(BOTH FROM code) <> ''::text))));
ALTER TABLE public.branches ADD CONSTRAINT branches_company_id_id_unique UNIQUE (company_id, id);
ALTER TABLE public.branches ADD CONSTRAINT branches_company_name_unique UNIQUE (company_id, name);
ALTER TABLE public.branches ADD CONSTRAINT branches_name_length CHECK (((char_length(TRIM(BOTH FROM name)) >= 1) AND (char_length(TRIM(BOTH FROM name)) <= 200)));
ALTER TABLE public.branches ADD CONSTRAINT branches_phone_length CHECK (((phone IS NULL) OR (char_length(phone) <= 30)));
ALTER TABLE public.branches ADD CONSTRAINT branches_pkey PRIMARY KEY (id);
ALTER TABLE public.cash_accounts ADD CONSTRAINT cash_accounts_name_length CHECK (((char_length(TRIM(BOTH FROM name)) >= 1) AND (char_length(TRIM(BOTH FROM name)) <= 100)));
ALTER TABLE public.cash_accounts ADD CONSTRAINT cash_accounts_pkey PRIMARY KEY (id);
ALTER TABLE public.cash_accounts ADD CONSTRAINT cash_accounts_type_valid CHECK ((type = ANY (ARRAY['cash'::text, 'card'::text, 'bank'::text, 'instapay'::text, 'other'::text])));
ALTER TABLE public.cash_accounts ADD CONSTRAINT cash_accounts_unique_name_per_company UNIQUE (company_id, name);
ALTER TABLE public.cash_categories ADD CONSTRAINT cash_categories_kind_valid CHECK ((kind = ANY (ARRAY['income'::text, 'expense'::text, 'transfer'::text])));
ALTER TABLE public.cash_categories ADD CONSTRAINT cash_categories_name_length CHECK (((char_length(TRIM(BOTH FROM name)) >= 1) AND (char_length(TRIM(BOTH FROM name)) <= 100)));
ALTER TABLE public.cash_categories ADD CONSTRAINT cash_categories_pkey PRIMARY KEY (id);
ALTER TABLE public.cash_categories ADD CONSTRAINT cash_categories_unique_name_per_company UNIQUE (company_id, name);
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_amount_positive CHECK ((amount > (0)::numeric));
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_custody_requires_treasury CHECK (((source_type <> ALL (ARRAY['custody_transfer_in'::text, 'custody_transfer_out'::text])) OR (treasury_id IS NOT NULL) OR (source_type = 'sale_return'::text)));
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_direction_valid CHECK ((direction = ANY (ARRAY['in'::text, 'out'::text])));
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_pkey PRIMARY KEY (id);
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_source_type_valid CHECK ((source_type = ANY (ARRAY['sale'::text, 'sale_return'::text, 'purchase'::text, 'purchase_return'::text, 'customer_payment'::text, 'customer_refund'::text, 'supplier_payment'::text, 'supplier_refund'::text, 'expense'::text, 'salary'::text, 'advance'::text, 'transfer'::text, 'opening'::text, 'manual'::text, 'custody_transfer_in'::text, 'custody_transfer_out'::text])));
ALTER TABLE public.categories ADD CONSTRAINT categories_company_name_unique UNIQUE (company_id, name);
ALTER TABLE public.categories ADD CONSTRAINT categories_description_length CHECK (((description IS NULL) OR (char_length(description) <= 500)));
ALTER TABLE public.categories ADD CONSTRAINT categories_id_company_unique UNIQUE (id, company_id);
ALTER TABLE public.categories ADD CONSTRAINT categories_name_length CHECK (((char_length(TRIM(BOTH FROM name)) >= 1) AND (char_length(TRIM(BOTH FROM name)) <= 200)));
ALTER TABLE public.categories ADD CONSTRAINT categories_pkey PRIMARY KEY (id);
ALTER TABLE public.categories ADD CONSTRAINT categories_sort_order_range CHECK (((sort_order >= '-1000000'::integer) AND (sort_order <= 1000000)));
ALTER TABLE public.companies ADD CONSTRAINT companies_address_length CHECK (((address IS NULL) OR (char_length(address) <= 500)));
ALTER TABLE public.companies ADD CONSTRAINT companies_billing_cycle_valid CHECK (((billing_cycle IS NULL) OR (billing_cycle = ANY (ARRAY['monthly'::text, 'yearly'::text]))));
ALTER TABLE public.companies ADD CONSTRAINT companies_currency_format CHECK ((currency ~ '^[A-Z]{3}$'::text));
ALTER TABLE public.companies ADD CONSTRAINT companies_email_format CHECK (((email IS NULL) OR (email ~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$'::text)));
ALTER TABLE public.companies ADD CONSTRAINT companies_legal_name_length CHECK (((legal_name IS NULL) OR (char_length(legal_name) <= 300)));
ALTER TABLE public.companies ADD CONSTRAINT companies_max_branches_positive CHECK ((max_branches >= 1));
ALTER TABLE public.companies ADD CONSTRAINT companies_max_users_positive CHECK ((max_users >= 1));
ALTER TABLE public.companies ADD CONSTRAINT companies_name_length CHECK (((char_length(TRIM(BOTH FROM name)) >= 1) AND (char_length(TRIM(BOTH FROM name)) <= 200)));
ALTER TABLE public.companies ADD CONSTRAINT companies_phone_length CHECK (((phone IS NULL) OR (char_length(phone) <= 30)));
ALTER TABLE public.companies ADD CONSTRAINT companies_pkey PRIMARY KEY (id);
ALTER TABLE public.companies ADD CONSTRAINT companies_plan_id_valid CHECK (((plan_id IS NULL) OR (plan_id = ANY (ARRAY['basic'::text, 'pro'::text]))));
ALTER TABLE public.companies ADD CONSTRAINT companies_subscription_status_valid CHECK ((subscription_status = ANY (ARRAY['trial'::text, 'active'::text, 'expired'::text, 'cancelled'::text])));
ALTER TABLE public.companies ADD CONSTRAINT companies_timezone_length CHECK (((char_length(timezone) >= 1) AND (char_length(timezone) <= 64)));
ALTER TABLE public.company_invoice_counters ADD CONSTRAINT company_invoice_counters_pkey PRIMARY KEY (company_id, year);
ALTER TABLE public.company_members ADD CONSTRAINT company_members_pkey PRIMARY KEY (id);
ALTER TABLE public.company_members ADD CONSTRAINT company_members_role_valid CHECK ((role = ANY (ARRAY['owner'::text, 'admin'::text, 'manager'::text, 'cashier'::text, 'inventory_clerk'::text])));
ALTER TABLE public.company_members ADD CONSTRAINT company_members_unique_membership UNIQUE (company_id, user_id);
ALTER TABLE public.company_settings ADD CONSTRAINT company_settings_font_scale_a4_range CHECK (((print_font_scale_a4 >= 0.8) AND (print_font_scale_a4 <= 1.6)));
ALTER TABLE public.company_settings ADD CONSTRAINT company_settings_font_scale_range CHECK (((print_font_scale >= 0.8) AND (print_font_scale <= 1.6)));
ALTER TABLE public.company_settings ADD CONSTRAINT company_settings_font_weight_valid CHECK ((print_font_weight = ANY (ARRAY['normal'::text, 'medium'::text, 'bold'::text])));
ALTER TABLE public.company_settings ADD CONSTRAINT company_settings_footer_length CHECK ((char_length(receipt_footer) <= 200));
ALTER TABLE public.company_settings ADD CONSTRAINT company_settings_logo_url_length CHECK (((logo_url IS NULL) OR (char_length(logo_url) <= 500)));
ALTER TABLE public.company_settings ADD CONSTRAINT company_settings_max_discount_valid CHECK (((max_discount_percent >= (0)::numeric) AND (max_discount_percent <= (100)::numeric)));
ALTER TABLE public.company_settings ADD CONSTRAINT company_settings_paper_width_valid CHECK ((paper_width = ANY (ARRAY['58mm'::text, '80mm'::text])));
ALTER TABLE public.company_settings ADD CONSTRAINT company_settings_pkey PRIMARY KEY (company_id);
ALTER TABLE public.company_settings ADD CONSTRAINT company_settings_print_font_weight_check CHECK ((print_font_weight = ANY (ARRAY['normal'::text, 'medium'::text, 'bold'::text])));
ALTER TABLE public.company_settings ADD CONSTRAINT company_settings_tax_rate_valid CHECK (((default_tax_rate >= (0)::numeric) AND (default_tax_rate <= (100)::numeric)));
ALTER TABLE public.custody_stock_requests ADD CONSTRAINT custody_stock_requests_pkey PRIMARY KEY (id);
ALTER TABLE public.custody_stock_requests ADD CONSTRAINT custody_stock_requests_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text])));
ALTER TABLE public.customer_balance_adjustments ADD CONSTRAINT customer_balance_adjustments_amount_non_zero CHECK ((amount <> (0)::numeric));
ALTER TABLE public.customer_balance_adjustments ADD CONSTRAINT customer_balance_adjustments_notes_length CHECK (((notes IS NULL) OR (char_length(notes) <= 1000)));
ALTER TABLE public.customer_balance_adjustments ADD CONSTRAINT customer_balance_adjustments_pkey PRIMARY KEY (id);
ALTER TABLE public.customer_balance_adjustments ADD CONSTRAINT customer_balance_adjustments_reason_valid CHECK ((reason = ANY (ARRAY['opening_balance'::text, 'correction'::text, 'discount'::text, 'penalty'::text, 'other'::text])));
ALTER TABLE public.customer_payments ADD CONSTRAINT customer_payments_amount_positive CHECK ((amount > (0)::numeric));
ALTER TABLE public.customer_payments ADD CONSTRAINT customer_payments_method_valid CHECK ((method = ANY (ARRAY['cash'::text, 'card'::text, 'transfer'::text])));
ALTER TABLE public.customer_payments ADD CONSTRAINT customer_payments_notes_length CHECK (((notes IS NULL) OR (char_length(notes) <= 1000)));
ALTER TABLE public.customer_payments ADD CONSTRAINT customer_payments_pkey PRIMARY KEY (id);
ALTER TABLE public.customer_payments ADD CONSTRAINT customer_payments_reference_length CHECK (((reference IS NULL) OR (char_length(reference) <= 100)));
ALTER TABLE public.customers ADD CONSTRAINT customers_address_length CHECK (((address IS NULL) OR (char_length(address) <= 500)));
ALTER TABLE public.customers ADD CONSTRAINT customers_code_length CHECK (((code IS NULL) OR ((char_length(TRIM(BOTH FROM code)) >= 1) AND (char_length(TRIM(BOTH FROM code)) <= 64))));
ALTER TABLE public.customers ADD CONSTRAINT customers_company_name_unique UNIQUE (company_id, name);
ALTER TABLE public.customers ADD CONSTRAINT customers_email_length CHECK (((email IS NULL) OR ((char_length(TRIM(BOTH FROM email)) >= 1) AND (char_length(TRIM(BOTH FROM email)) <= 255))));
ALTER TABLE public.customers ADD CONSTRAINT customers_id_company_unique UNIQUE (id, company_id);
ALTER TABLE public.customers ADD CONSTRAINT customers_name_length CHECK (((char_length(TRIM(BOTH FROM name)) >= 1) AND (char_length(TRIM(BOTH FROM name)) <= 200)));
ALTER TABLE public.customers ADD CONSTRAINT customers_notes_length CHECK (((notes IS NULL) OR (char_length(notes) <= 2000)));
ALTER TABLE public.customers ADD CONSTRAINT customers_phone_length CHECK (((phone IS NULL) OR ((char_length(TRIM(BOTH FROM phone)) >= 1) AND (char_length(TRIM(BOTH FROM phone)) <= 30))));
ALTER TABLE public.customers ADD CONSTRAINT customers_pkey PRIMARY KEY (id);
ALTER TABLE public.device_tokens ADD CONSTRAINT device_tokens_app_check CHECK ((app = ANY (ARRAY['hesaby'::text, 'rep'::text])));
ALTER TABLE public.device_tokens ADD CONSTRAINT device_tokens_pkey PRIMARY KEY (id);
ALTER TABLE public.device_tokens ADD CONSTRAINT device_tokens_platform_check CHECK ((platform = ANY (ARRAY['web'::text, 'android'::text])));
ALTER TABLE public.employee_advances ADD CONSTRAINT employee_advances_amount_positive CHECK ((amount > (0)::numeric));
ALTER TABLE public.employee_advances ADD CONSTRAINT employee_advances_notes_length CHECK (((notes IS NULL) OR (char_length(notes) <= 1000)));
ALTER TABLE public.employee_advances ADD CONSTRAINT employee_advances_pkey PRIMARY KEY (id);
ALTER TABLE public.employee_advances ADD CONSTRAINT employee_advances_reason_length CHECK (((reason IS NULL) OR (char_length(reason) <= 300)));
ALTER TABLE public.employee_advances ADD CONSTRAINT employee_advances_remaining_valid CHECK (((remaining_amount >= (0)::numeric) AND (remaining_amount <= amount)));
ALTER TABLE public.employee_advances ADD CONSTRAINT employee_advances_status_valid CHECK ((status = ANY (ARRAY['open'::text, 'partially_deducted'::text, 'deducted'::text])));
ALTER TABLE public.employee_salaries ADD CONSTRAINT employee_salaries_amounts_non_negative CHECK (((base_amount >= (0)::numeric) AND (bonuses >= (0)::numeric) AND (deductions >= (0)::numeric) AND (advances_deducted >= (0)::numeric) AND (net_amount >= (0)::numeric)));
ALTER TABLE public.employee_salaries ADD CONSTRAINT employee_salaries_month_first_day CHECK ((EXTRACT(day FROM salary_month) = (1)::numeric));
ALTER TABLE public.employee_salaries ADD CONSTRAINT employee_salaries_notes_length CHECK (((notes IS NULL) OR (char_length(notes) <= 1000)));
ALTER TABLE public.employee_salaries ADD CONSTRAINT employee_salaries_payment_method_valid CHECK ((payment_method = ANY (ARRAY['cash'::text, 'card'::text, 'instapay'::text, 'bank_transfer'::text, 'other'::text])));
ALTER TABLE public.employee_salaries ADD CONSTRAINT employee_salaries_pkey PRIMARY KEY (id);
ALTER TABLE public.employee_salaries ADD CONSTRAINT employee_salaries_unique_per_month UNIQUE (company_id, employee_id, salary_month);
ALTER TABLE public.employees ADD CONSTRAINT employees_base_salary_positive CHECK ((base_salary >= (0)::numeric));
ALTER TABLE public.employees ADD CONSTRAINT employees_email_format CHECK (((email IS NULL) OR (email ~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$'::text)));
ALTER TABLE public.employees ADD CONSTRAINT employees_full_name_length CHECK (((char_length(TRIM(BOTH FROM full_name)) >= 1) AND (char_length(TRIM(BOTH FROM full_name)) <= 200)));
ALTER TABLE public.employees ADD CONSTRAINT employees_national_id_length CHECK (((national_id IS NULL) OR (char_length(national_id) <= 30)));
ALTER TABLE public.employees ADD CONSTRAINT employees_notes_length CHECK (((notes IS NULL) OR (char_length(notes) <= 1000)));
ALTER TABLE public.employees ADD CONSTRAINT employees_phone_length CHECK (((phone IS NULL) OR (char_length(phone) <= 30)));
ALTER TABLE public.employees ADD CONSTRAINT employees_pkey PRIMARY KEY (id);
ALTER TABLE public.employees ADD CONSTRAINT employees_position_length CHECK ((("position" IS NULL) OR (char_length("position") <= 100)));
ALTER TABLE public.expenses ADD CONSTRAINT expenses_amount_positive CHECK ((amount > (0)::numeric));
ALTER TABLE public.expenses ADD CONSTRAINT expenses_description_length CHECK (((char_length(TRIM(BOTH FROM description)) >= 1) AND (char_length(TRIM(BOTH FROM description)) <= 300)));
ALTER TABLE public.expenses ADD CONSTRAINT expenses_payment_method_valid CHECK ((payment_method = ANY (ARRAY['cash'::text, 'card'::text, 'instapay'::text, 'bank_transfer'::text, 'other'::text])));
ALTER TABLE public.expenses ADD CONSTRAINT expenses_pkey PRIMARY KEY (id);
ALTER TABLE public.inventory_balances ADD CONSTRAINT inventory_balances_average_cost_not_negative CHECK ((average_cost >= (0)::numeric));
ALTER TABLE public.inventory_balances ADD CONSTRAINT inventory_balances_branch_product_unique UNIQUE (branch_id, product_id);
ALTER TABLE public.inventory_balances ADD CONSTRAINT inventory_balances_pkey PRIMARY KEY (id);
ALTER TABLE public.inventory_balances ADD CONSTRAINT inventory_balances_quantity_not_negative CHECK ((quantity_on_hand >= (0)::numeric));
ALTER TABLE public.invoice_counters ADD CONSTRAINT invoice_counters_pkey PRIMARY KEY (tenant_id, year, device_id);
ALTER TABLE public.invoices ADD CONSTRAINT invoices_card_paid_check CHECK ((card_paid >= (0)::numeric));
ALTER TABLE public.invoices ADD CONSTRAINT invoices_cash_paid_check CHECK ((cash_paid >= (0)::numeric));
ALTER TABLE public.invoices ADD CONSTRAINT invoices_change_amount_check CHECK ((change_amount >= (0)::numeric));
ALTER TABLE public.invoices ADD CONSTRAINT invoices_discount_check CHECK (((discount >= (0)::numeric) AND (discount <> 'NaN'::numeric)));
ALTER TABLE public.invoices ADD CONSTRAINT invoices_invoice_number_check CHECK ((length(TRIM(BOTH FROM invoice_number)) > 0));
ALTER TABLE public.invoices ADD CONSTRAINT invoices_items_check CHECK ((jsonb_typeof(items) = 'array'::text));
ALTER TABLE public.invoices ADD CONSTRAINT invoices_paid_check CHECK ((paid >= (0)::numeric));
ALTER TABLE public.invoices ADD CONSTRAINT invoices_payment_method_check CHECK ((payment_method = ANY (ARRAY['cash'::text, 'card'::text, 'transfer'::text, 'credit'::text, 'mixed'::text])));
ALTER TABLE public.invoices ADD CONSTRAINT invoices_pkey PRIMARY KEY (id);
ALTER TABLE public.invoices ADD CONSTRAINT invoices_remaining_check CHECK ((remaining >= (0)::numeric));
ALTER TABLE public.invoices ADD CONSTRAINT invoices_status_check CHECK ((status = ANY (ARRAY['paid'::text, 'partial'::text, 'credit'::text, 'held'::text, 'voided'::text])));
ALTER TABLE public.invoices ADD CONSTRAINT invoices_subtotal_check CHECK ((subtotal <> 'NaN'::numeric));
ALTER TABLE public.invoices ADD CONSTRAINT invoices_total_check CHECK ((total <> 'NaN'::numeric));
ALTER TABLE public.invoices ADD CONSTRAINT invoices_transfer_paid_check CHECK ((transfer_paid >= (0)::numeric));
ALTER TABLE public.invoices ADD CONSTRAINT invoices_type_check CHECK ((type = ANY (ARRAY['sale'::text, 'purchase'::text, 'return_sale'::text, 'return_purchase'::text, 'adjustment'::text])));
ALTER TABLE public.invoices ADD CONSTRAINT invoices_used_balance_check CHECK ((used_balance >= (0)::numeric));
ALTER TABLE public.invoices ADD CONSTRAINT uq_invoice_number UNIQUE (tenant_id, invoice_number);
ALTER TABLE public.journal_entries ADD CONSTRAINT journal_entries_pkey PRIMARY KEY (id);
ALTER TABLE public.loans ADD CONSTRAINT loans_pkey PRIMARY KEY (id);
ALTER TABLE public.notification_reads ADD CONSTRAINT notification_reads_pkey PRIMARY KEY (notification_id, user_id);
ALTER TABLE public.notifications ADD CONSTRAINT notifications_body_length CHECK (((body IS NULL) OR (char_length(body) <= 1000)));
ALTER TABLE public.notifications ADD CONSTRAINT notifications_dedupe_key_length CHECK (((dedupe_key IS NULL) OR (char_length(dedupe_key) <= 200)));
ALTER TABLE public.notifications ADD CONSTRAINT notifications_pkey PRIMARY KEY (id);
ALTER TABLE public.notifications ADD CONSTRAINT notifications_route_length CHECK (((route IS NULL) OR (char_length(route) <= 200)));
ALTER TABLE public.notifications ADD CONSTRAINT notifications_severity_valid CHECK ((severity = ANY (ARRAY['info'::text, 'warning'::text, 'critical'::text])));
ALTER TABLE public.notifications ADD CONSTRAINT notifications_title_length CHECK (((char_length(TRIM(BOTH FROM title)) >= 1) AND (char_length(TRIM(BOTH FROM title)) <= 200)));
ALTER TABLE public.notifications ADD CONSTRAINT notifications_type_length CHECK (((char_length(TRIM(BOTH FROM type)) >= 1) AND (char_length(TRIM(BOTH FROM type)) <= 64)));
ALTER TABLE public.offline_review_items ADD CONSTRAINT offline_review_items_pkey PRIMARY KEY (id);
ALTER TABLE public.operating_expenses ADD CONSTRAINT operating_expenses_pkey PRIMARY KEY (id);
ALTER TABLE public.parties ADD CONSTRAINT parties_balance_check CHECK ((balance <> 'NaN'::numeric));
ALTER TABLE public.parties ADD CONSTRAINT parties_credit_limit_check CHECK ((credit_limit >= (0)::numeric));
ALTER TABLE public.parties ADD CONSTRAINT parties_name_check CHECK ((length(TRIM(BOTH FROM name)) > 0));
ALTER TABLE public.parties ADD CONSTRAINT parties_pkey PRIMARY KEY (id);
ALTER TABLE public.parties ADD CONSTRAINT parties_type_check CHECK ((type = ANY (ARRAY['customer'::text, 'supplier'::text, 'both'::text])));
ALTER TABLE public.payroll ADD CONSTRAINT payroll_pkey PRIMARY KEY (id);
ALTER TABLE public.product_units ADD CONSTRAINT product_units_conversion_factor_positive CHECK ((conversion_factor > (0)::numeric));
ALTER TABLE public.product_units ADD CONSTRAINT product_units_max_selling_price_non_negative CHECK (((max_selling_price IS NULL) OR (max_selling_price >= (0)::numeric)));
ALTER TABLE public.product_units ADD CONSTRAINT product_units_min_selling_price_non_negative CHECK (((min_selling_price IS NULL) OR (min_selling_price >= (0)::numeric)));
ALTER TABLE public.product_units ADD CONSTRAINT product_units_pkey PRIMARY KEY (id);
ALTER TABLE public.product_units ADD CONSTRAINT product_units_price_range_valid CHECK (((min_selling_price IS NULL) OR (max_selling_price IS NULL) OR (min_selling_price <= max_selling_price)));
ALTER TABLE public.product_units ADD CONSTRAINT product_units_product_unit_unique UNIQUE (product_id, unit_id);
ALTER TABLE public.product_units ADD CONSTRAINT product_units_selling_price_non_negative CHECK (((selling_price IS NULL) OR (selling_price >= (0)::numeric)));
ALTER TABLE public.products ADD CONSTRAINT products_barcode_length CHECK (((barcode IS NULL) OR ((char_length(TRIM(BOTH FROM barcode)) >= 1) AND (char_length(TRIM(BOTH FROM barcode)) <= 64))));
ALTER TABLE public.products ADD CONSTRAINT products_cost_price_non_negative CHECK ((cost_price >= (0)::numeric));
ALTER TABLE public.products ADD CONSTRAINT products_description_length CHECK (((description IS NULL) OR (char_length(description) <= 2000)));
ALTER TABLE public.products ADD CONSTRAINT products_id_company_unique UNIQUE (id, company_id);
ALTER TABLE public.products ADD CONSTRAINT products_max_selling_price_non_negative CHECK (((max_selling_price IS NULL) OR (max_selling_price >= (0)::numeric)));
ALTER TABLE public.products ADD CONSTRAINT products_min_selling_price_non_negative CHECK (((min_selling_price IS NULL) OR (min_selling_price >= (0)::numeric)));
ALTER TABLE public.products ADD CONSTRAINT products_min_stock_non_negative CHECK (((min_stock IS NULL) OR (min_stock >= (0)::numeric)));
ALTER TABLE public.products ADD CONSTRAINT products_name_length CHECK (((char_length(TRIM(BOTH FROM name)) >= 1) AND (char_length(TRIM(BOTH FROM name)) <= 200)));
ALTER TABLE public.products ADD CONSTRAINT products_pkey PRIMARY KEY (id);
ALTER TABLE public.products ADD CONSTRAINT products_price_range_valid CHECK (((min_selling_price IS NULL) OR (max_selling_price IS NULL) OR (min_selling_price <= max_selling_price)));
ALTER TABLE public.products ADD CONSTRAINT products_selling_price_non_negative CHECK ((selling_price >= (0)::numeric));
ALTER TABLE public.products ADD CONSTRAINT products_sku_length CHECK (((sku IS NULL) OR ((char_length(TRIM(BOTH FROM sku)) >= 1) AND (char_length(TRIM(BOTH FROM sku)) <= 64))));
ALTER TABLE public.products ADD CONSTRAINT products_tax_rate_range CHECK (((tax_rate IS NULL) OR ((tax_rate >= (0)::numeric) AND (tax_rate <= (100)::numeric))));
ALTER TABLE public.profiles ADD CONSTRAINT profiles_full_name_length CHECK (((full_name IS NULL) OR (char_length(full_name) <= 200)));
ALTER TABLE public.profiles ADD CONSTRAINT profiles_phone_length CHECK (((phone IS NULL) OR (char_length(phone) <= 30)));
ALTER TABLE public.profiles ADD CONSTRAINT profiles_pkey PRIMARY KEY (user_id);
ALTER TABLE public.purchase_items ADD CONSTRAINT purchase_items_line_total_non_negative CHECK ((line_total >= (0)::numeric));
ALTER TABLE public.purchase_items ADD CONSTRAINT purchase_items_notes_length CHECK (((notes IS NULL) OR (char_length(notes) <= 1000)));
ALTER TABLE public.purchase_items ADD CONSTRAINT purchase_items_pkey PRIMARY KEY (id);
ALTER TABLE public.purchase_items ADD CONSTRAINT purchase_items_quantity_positive CHECK ((quantity > (0)::numeric));
ALTER TABLE public.purchase_items ADD CONSTRAINT purchase_items_unit_cost_non_negative CHECK ((unit_cost >= (0)::numeric));
ALTER TABLE public.purchases ADD CONSTRAINT purchases_discount_non_negative CHECK ((discount >= (0)::numeric));
ALTER TABLE public.purchases ADD CONSTRAINT purchases_id_company_unique UNIQUE (id, company_id);
ALTER TABLE public.purchases ADD CONSTRAINT purchases_invoice_number_length CHECK (((invoice_number IS NULL) OR ((char_length(TRIM(BOTH FROM invoice_number)) >= 1) AND (char_length(TRIM(BOTH FROM invoice_number)) <= 64))));
ALTER TABLE public.purchases ADD CONSTRAINT purchases_notes_length CHECK (((notes IS NULL) OR (char_length(notes) <= 2000)));
ALTER TABLE public.purchases ADD CONSTRAINT purchases_paid_amount_valid CHECK (((paid_amount >= (0)::numeric) AND (paid_amount <= total)));
ALTER TABLE public.purchases ADD CONSTRAINT purchases_pkey PRIMARY KEY (id);
ALTER TABLE public.purchases ADD CONSTRAINT purchases_status_valid CHECK ((status = ANY (ARRAY['draft'::text, 'confirmed'::text, 'cancelled'::text])));
ALTER TABLE public.purchases ADD CONSTRAINT purchases_subtotal_non_negative CHECK ((subtotal >= (0)::numeric));
ALTER TABLE public.purchases ADD CONSTRAINT purchases_tax_non_negative CHECK ((tax_amount >= (0)::numeric));
ALTER TABLE public.purchases ADD CONSTRAINT purchases_total_non_negative CHECK ((total >= (0)::numeric));
ALTER TABLE public.rep_target_settings ADD CONSTRAINT rep_target_settings_kind_valid CHECK ((kind = ANY (ARRAY['monthly_target'::text, 'net_sales_commission'::text])));
ALTER TABLE public.rep_target_settings ADD CONSTRAINT rep_target_settings_month_start CHECK ((effective_from = (date_trunc('month'::text, (effective_from)::timestamp with time zone))::date));
ALTER TABLE public.rep_target_settings ADD CONSTRAINT rep_target_settings_pkey PRIMARY KEY (id);
ALTER TABLE public.rep_target_settings ADD CONSTRAINT rep_target_settings_value_present CHECK ((((kind = 'monthly_target'::text) AND (amount IS NOT NULL) AND (amount >= (0)::numeric) AND (rate IS NULL)) OR ((kind = 'net_sales_commission'::text) AND (rate IS NOT NULL) AND (rate >= (0)::numeric) AND (rate <= (100)::numeric) AND (amount IS NULL))));
ALTER TABLE public.reps ADD CONSTRAINT reps_pkey PRIMARY KEY (id);
ALTER TABLE public.returns ADD CONSTRAINT returns_pkey PRIMARY KEY (id);
ALTER TABLE public.returns ADD CONSTRAINT returns_type_check CHECK ((type = ANY (ARRAY['sale'::text, 'purchase'::text])));
ALTER TABLE public.sale_items ADD CONSTRAINT sale_items_id_company_unique UNIQUE (id, company_id);
ALTER TABLE public.sale_items ADD CONSTRAINT sale_items_line_total_non_negative CHECK ((line_total >= (0)::numeric));
ALTER TABLE public.sale_items ADD CONSTRAINT sale_items_notes_length CHECK (((notes IS NULL) OR (char_length(notes) <= 1000)));
ALTER TABLE public.sale_items ADD CONSTRAINT sale_items_pkey PRIMARY KEY (id);
ALTER TABLE public.sale_items ADD CONSTRAINT sale_items_quantity_positive CHECK ((quantity > (0)::numeric));
ALTER TABLE public.sale_items ADD CONSTRAINT sale_items_unit_price_non_negative CHECK ((unit_price >= (0)::numeric));
ALTER TABLE public.sale_payments ADD CONSTRAINT sale_payments_amount_positive CHECK ((amount > (0)::numeric));
ALTER TABLE public.sale_payments ADD CONSTRAINT sale_payments_method_valid CHECK ((payment_method = ANY (ARRAY['cash'::text, 'card'::text, 'instapay'::text, 'bank_transfer'::text, 'other'::text])));
ALTER TABLE public.sale_payments ADD CONSTRAINT sale_payments_notes_length CHECK (((notes IS NULL) OR (char_length(notes) <= 500)));
ALTER TABLE public.sale_payments ADD CONSTRAINT sale_payments_pkey PRIMARY KEY (id);
ALTER TABLE public.sale_payments ADD CONSTRAINT sale_payments_reference_length CHECK (((reference IS NULL) OR (char_length(reference) <= 200)));
ALTER TABLE public.sale_return_items ADD CONSTRAINT sale_return_items_line_total_non_negative CHECK ((line_total >= (0)::numeric));
ALTER TABLE public.sale_return_items ADD CONSTRAINT sale_return_items_pkey PRIMARY KEY (id);
ALTER TABLE public.sale_return_items ADD CONSTRAINT sale_return_items_quantity_positive CHECK ((quantity > (0)::numeric));
ALTER TABLE public.sale_return_items ADD CONSTRAINT sale_return_items_unit_price_non_negative CHECK ((unit_price >= (0)::numeric));
ALTER TABLE public.sale_returns ADD CONSTRAINT sale_returns_company_number_unique UNIQUE (company_id, return_number);
ALTER TABLE public.sale_returns ADD CONSTRAINT sale_returns_id_company_unique UNIQUE (id, company_id);
ALTER TABLE public.sale_returns ADD CONSTRAINT sale_returns_notes_length CHECK (((notes IS NULL) OR (char_length(notes) <= 1000)));
ALTER TABLE public.sale_returns ADD CONSTRAINT sale_returns_pkey PRIMARY KEY (id);
ALTER TABLE public.sale_returns ADD CONSTRAINT sale_returns_refund_method_valid CHECK ((refund_method = ANY (ARRAY['cash'::text, 'card'::text, 'credit_note'::text, 'none'::text])));
ALTER TABLE public.sale_returns ADD CONSTRAINT sale_returns_status_valid CHECK ((status = ANY (ARRAY['draft'::text, 'confirmed'::text, 'cancelled'::text])));
ALTER TABLE public.sale_returns ADD CONSTRAINT sale_returns_totals_non_negative CHECK (((subtotal >= (0)::numeric) AND (discount >= (0)::numeric) AND (tax_amount >= (0)::numeric) AND (total >= (0)::numeric)));
ALTER TABLE public.sales ADD CONSTRAINT sales_discount_non_negative CHECK ((discount >= (0)::numeric));
ALTER TABLE public.sales ADD CONSTRAINT sales_id_company_unique UNIQUE (id, company_id);
ALTER TABLE public.sales ADD CONSTRAINT sales_invoice_number_length CHECK (((invoice_number IS NULL) OR ((char_length(TRIM(BOTH FROM invoice_number)) >= 1) AND (char_length(TRIM(BOTH FROM invoice_number)) <= 64))));
ALTER TABLE public.sales ADD CONSTRAINT sales_notes_length CHECK (((notes IS NULL) OR (char_length(notes) <= 2000)));
ALTER TABLE public.sales ADD CONSTRAINT sales_paid_amount_non_negative CHECK ((paid_amount >= (0)::numeric));
ALTER TABLE public.sales ADD CONSTRAINT sales_paid_amount_not_exceeding_total CHECK ((paid_amount <= total));
ALTER TABLE public.sales ADD CONSTRAINT sales_payment_status_valid CHECK ((payment_status = ANY (ARRAY['unpaid'::text, 'partial'::text, 'paid'::text])));
ALTER TABLE public.sales ADD CONSTRAINT sales_pkey PRIMARY KEY (id);
ALTER TABLE public.sales ADD CONSTRAINT sales_status_valid CHECK ((status = ANY (ARRAY['draft'::text, 'confirmed'::text, 'cancelled'::text])));
ALTER TABLE public.sales ADD CONSTRAINT sales_subtotal_non_negative CHECK ((subtotal >= (0)::numeric));
ALTER TABLE public.sales ADD CONSTRAINT sales_tax_non_negative CHECK ((tax_amount >= (0)::numeric));
ALTER TABLE public.sales ADD CONSTRAINT sales_total_non_negative CHECK ((total >= (0)::numeric));
ALTER TABLE public.sales_rep_visits ADD CONSTRAINT sales_rep_visits_pkey PRIMARY KEY (id);
ALTER TABLE public.sales_reps ADD CONSTRAINT sales_reps_company_id_user_id_key UNIQUE (company_id, user_id);
ALTER TABLE public.sales_reps ADD CONSTRAINT sales_reps_pkey PRIMARY KEY (id);
ALTER TABLE public.sales_reps ADD CONSTRAINT sales_reps_rep_type_check CHECK ((rep_type = ANY (ARRAY['custody'::text, 'no_custody'::text])));
ALTER TABLE public.sequence_counters ADD CONSTRAINT sequence_counters_pkey PRIMARY KEY (name);
ALTER TABLE public.sequences ADD CONSTRAINT sequences_pkey PRIMARY KEY (tenant_id, name);
ALTER TABLE public.settings ADD CONSTRAINT settings_pkey PRIMARY KEY (tenant_id);
ALTER TABLE public.shifts ADD CONSTRAINT shifts_pkey PRIMARY KEY (id);
ALTER TABLE public.shifts ADD CONSTRAINT shifts_status_check CHECK ((status = ANY (ARRAY['open'::text, 'closed'::text])));
ALTER TABLE public.stock_count_items ADD CONSTRAINT stock_count_items_pkey PRIMARY KEY (id);
ALTER TABLE public.stock_count_items ADD CONSTRAINT stock_count_items_session_id_product_id_key UNIQUE (session_id, product_id);
ALTER TABLE public.stock_count_sessions ADD CONSTRAINT stock_count_sessions_pkey PRIMARY KEY (id);
ALTER TABLE public.stock_count_sessions ADD CONSTRAINT stock_count_sessions_status_check CHECK ((status = ANY (ARRAY['draft'::text, 'confirmed'::text, 'cancelled'::text])));
ALTER TABLE public.stock_movements ADD CONSTRAINT stock_movements_custody_requires_warehouse CHECK (((movement_type <> ALL (ARRAY['custody_in'::text, 'custody_out'::text])) OR (warehouse_id IS NOT NULL)));
ALTER TABLE public.stock_movements ADD CONSTRAINT stock_movements_notes_length CHECK (((notes IS NULL) OR (char_length(notes) <= 1000)));
ALTER TABLE public.stock_movements ADD CONSTRAINT stock_movements_pkey PRIMARY KEY (id);
ALTER TABLE public.stock_movements ADD CONSTRAINT stock_movements_quantity_not_zero CHECK ((quantity <> (0)::numeric));
ALTER TABLE public.stock_movements ADD CONSTRAINT stock_movements_reference_pair CHECK ((((reference_type IS NULL) AND (reference_id IS NULL)) OR ((reference_type IS NOT NULL) AND (reference_id IS NOT NULL))));
ALTER TABLE public.stock_movements ADD CONSTRAINT stock_movements_reference_type_length CHECK (((reference_type IS NULL) OR ((char_length(reference_type) >= 1) AND (char_length(reference_type) <= 64))));
ALTER TABLE public.stock_movements ADD CONSTRAINT stock_movements_type_valid CHECK ((movement_type = ANY (ARRAY['adjustment_in'::text, 'adjustment_out'::text, 'purchase_in'::text, 'sale_out'::text, 'transfer_in'::text, 'transfer_out'::text, 'return_in'::text, 'return_out'::text, 'opening_balance'::text, 'custody_in'::text, 'custody_out'::text])));
ALTER TABLE public.stock_movements ADD CONSTRAINT stock_movements_unit_cost_not_negative CHECK (((unit_cost IS NULL) OR (unit_cost >= (0)::numeric)));
ALTER TABLE public.stock_negative_review ADD CONSTRAINT stock_negative_review_movement_unique UNIQUE (movement_id);
ALTER TABLE public.stock_negative_review ADD CONSTRAINT stock_negative_review_pkey PRIMARY KEY (id);
ALTER TABLE public.subscription_payments ADD CONSTRAINT sub_payments_amount_positive CHECK ((amount >= (0)::numeric));
ALTER TABLE public.subscription_payments ADD CONSTRAINT subscription_payments_pkey PRIMARY KEY (id);
ALTER TABLE public.subscription_plans ADD CONSTRAINT subscription_plans_name_key UNIQUE (name);
ALTER TABLE public.subscription_plans ADD CONSTRAINT subscription_plans_pkey PRIMARY KEY (id);
ALTER TABLE public.supplier_payments ADD CONSTRAINT supplier_payments_amount_positive CHECK ((amount > (0)::numeric));
ALTER TABLE public.supplier_payments ADD CONSTRAINT supplier_payments_method_valid CHECK ((payment_method = ANY (ARRAY['cash'::text, 'card'::text, 'transfer'::text, 'cheque'::text, 'other'::text])));
ALTER TABLE public.supplier_payments ADD CONSTRAINT supplier_payments_notes_length CHECK (((notes IS NULL) OR (char_length(notes) <= 2000)));
ALTER TABLE public.supplier_payments ADD CONSTRAINT supplier_payments_pkey PRIMARY KEY (id);
ALTER TABLE public.supplier_payments ADD CONSTRAINT supplier_payments_reference_length CHECK (((reference IS NULL) OR (char_length(reference) <= 64)));
ALTER TABLE public.suppliers ADD CONSTRAINT suppliers_address_length CHECK (((address IS NULL) OR (char_length(address) <= 500)));
ALTER TABLE public.suppliers ADD CONSTRAINT suppliers_code_length CHECK (((code IS NULL) OR ((char_length(TRIM(BOTH FROM code)) >= 1) AND (char_length(TRIM(BOTH FROM code)) <= 64))));
ALTER TABLE public.suppliers ADD CONSTRAINT suppliers_company_name_unique UNIQUE (company_id, name);
ALTER TABLE public.suppliers ADD CONSTRAINT suppliers_email_length CHECK (((email IS NULL) OR ((char_length(TRIM(BOTH FROM email)) >= 1) AND (char_length(TRIM(BOTH FROM email)) <= 255))));
ALTER TABLE public.suppliers ADD CONSTRAINT suppliers_id_company_unique UNIQUE (id, company_id);
ALTER TABLE public.suppliers ADD CONSTRAINT suppliers_name_length CHECK (((char_length(TRIM(BOTH FROM name)) >= 1) AND (char_length(TRIM(BOTH FROM name)) <= 200)));
ALTER TABLE public.suppliers ADD CONSTRAINT suppliers_notes_length CHECK (((notes IS NULL) OR (char_length(notes) <= 2000)));
ALTER TABLE public.suppliers ADD CONSTRAINT suppliers_phone_length CHECK (((phone IS NULL) OR ((char_length(TRIM(BOTH FROM phone)) >= 1) AND (char_length(TRIM(BOTH FROM phone)) <= 30))));
ALTER TABLE public.suppliers ADD CONSTRAINT suppliers_pkey PRIMARY KEY (id);
ALTER TABLE public.support_tickets ADD CONSTRAINT support_tickets_pkey PRIMARY KEY (id);
ALTER TABLE public.system_logs ADD CONSTRAINT system_logs_level_check CHECK ((level = ANY (ARRAY['info'::text, 'warn'::text, 'error'::text, 'fatal'::text])));
ALTER TABLE public.system_logs ADD CONSTRAINT system_logs_pkey PRIMARY KEY (id);
ALTER TABLE public.tenants ADD CONSTRAINT tenants_name_check CHECK (((length(TRIM(BOTH FROM name)) >= 1) AND (length(TRIM(BOTH FROM name)) <= 200)));
ALTER TABLE public.tenants ADD CONSTRAINT tenants_pkey PRIMARY KEY (id);
ALTER TABLE public.tenants ADD CONSTRAINT tenants_plan_check CHECK ((plan = ANY (ARRAY['free'::text, 'pro'::text, 'enterprise'::text, 'expired'::text])));
ALTER TABLE public.ticket_replies ADD CONSTRAINT ticket_replies_pkey PRIMARY KEY (id);
ALTER TABLE public.transactions ADD CONSTRAINT transactions_amount_check CHECK (((amount > (0)::numeric) AND (amount <> 'NaN'::numeric)));
ALTER TABLE public.transactions ADD CONSTRAINT transactions_payment_method_check CHECK ((payment_method = ANY (ARRAY['cash'::text, 'card'::text, 'transfer'::text, 'credit'::text, 'mixed'::text])));
ALTER TABLE public.transactions ADD CONSTRAINT transactions_pkey PRIMARY KEY (id);
ALTER TABLE public.transactions ADD CONSTRAINT transactions_type_check CHECK ((type = ANY (ARRAY['payment_in'::text, 'payment_out'::text, 'adjustment'::text])));
ALTER TABLE public.treasuries ADD CONSTRAINT treasuries_cash_account_unique UNIQUE (cash_account_id);
ALTER TABLE public.treasuries ADD CONSTRAINT treasuries_kind_check CHECK ((kind = ANY (ARRAY['main'::text, 'branch'::text, 'rep_custody'::text, 'other'::text])));
ALTER TABLE public.treasuries ADD CONSTRAINT treasuries_name_length CHECK (((char_length(TRIM(BOTH FROM name)) >= 1) AND (char_length(TRIM(BOTH FROM name)) <= 100)));
ALTER TABLE public.treasuries ADD CONSTRAINT treasuries_notes_length CHECK (((notes IS NULL) OR (char_length(notes) <= 1000)));
ALTER TABLE public.treasuries ADD CONSTRAINT treasuries_pkey PRIMARY KEY (id);
ALTER TABLE public.treasuries ADD CONSTRAINT treasuries_rep_custody_requires_rep CHECK (((kind <> 'rep_custody'::text) OR (sales_rep_id IS NOT NULL)));
ALTER TABLE public.treasuries ADD CONSTRAINT treasuries_unique_name_per_company UNIQUE (company_id, name);
ALTER TABLE public.units ADD CONSTRAINT units_company_name_unique UNIQUE (company_id, name);
ALTER TABLE public.units ADD CONSTRAINT units_id_company_unique UNIQUE (id, company_id);
ALTER TABLE public.units ADD CONSTRAINT units_name_length CHECK (((char_length(TRIM(BOTH FROM name)) >= 1) AND (char_length(TRIM(BOTH FROM name)) <= 100)));
ALTER TABLE public.units ADD CONSTRAINT units_pkey PRIMARY KEY (id);
ALTER TABLE public.units ADD CONSTRAINT units_symbol_length CHECK (((symbol IS NULL) OR ((char_length(TRIM(BOTH FROM symbol)) >= 1) AND (char_length(TRIM(BOTH FROM symbol)) <= 20))));
ALTER TABLE public.warehouses ADD CONSTRAINT warehouses_kind_check CHECK ((kind = ANY (ARRAY['main'::text, 'branch'::text, 'rep_custody'::text, 'other'::text])));
ALTER TABLE public.warehouses ADD CONSTRAINT warehouses_name_length CHECK (((char_length(TRIM(BOTH FROM name)) >= 1) AND (char_length(TRIM(BOTH FROM name)) <= 100)));
ALTER TABLE public.warehouses ADD CONSTRAINT warehouses_notes_length CHECK (((notes IS NULL) OR (char_length(notes) <= 1000)));
ALTER TABLE public.warehouses ADD CONSTRAINT warehouses_pkey PRIMARY KEY (id);
ALTER TABLE public.warehouses ADD CONSTRAINT warehouses_rep_custody_requires_rep CHECK (((kind <> 'rep_custody'::text) OR (sales_rep_id IS NOT NULL)));
ALTER TABLE public.warehouses ADD CONSTRAINT warehouses_unique_name_per_company UNIQUE (company_id, name);

-- ==========================================================================
-- indexes (not backing a constraint)
-- ==========================================================================

CREATE INDEX idx_accounts_deleted_at ON public.accounts USING btree (deleted_at);
CREATE INDEX idx_accounts_tenant_id ON public.accounts USING btree (tenant_id);
CREATE INDEX idx_accounts_type ON public.accounts USING btree (type);
CREATE INDEX idx_audit_logs_action ON public.audit_logs USING btree (action);
CREATE INDEX idx_audit_logs_actor ON public.audit_logs USING btree (actor_user_id);
CREATE INDEX idx_audit_logs_created_at ON public.audit_logs USING btree (created_at DESC);
CREATE INDEX idx_audit_logs_entity ON public.audit_logs USING btree (entity_type, entity_id);
CREATE INDEX idx_branch_members_company_branch ON public.branch_members USING btree (company_id, branch_id);
CREATE INDEX idx_branch_members_company_user ON public.branch_members USING btree (company_id, user_id);
CREATE INDEX idx_branches_company_active ON public.branches USING btree (company_id, is_active);
CREATE INDEX idx_branches_company_id ON public.branches USING btree (company_id);
CREATE UNIQUE INDEX uniq_branches_company_code ON public.branches USING btree (company_id, code) WHERE (code IS NOT NULL);
CREATE INDEX idx_cash_accounts_company ON public.cash_accounts USING btree (company_id);
CREATE INDEX idx_cash_categories_company ON public.cash_categories USING btree (company_id);
CREATE INDEX idx_cash_transactions_account_date ON public.cash_transactions USING btree (account_id, transaction_date DESC);
CREATE INDEX idx_cash_transactions_company_date ON public.cash_transactions USING btree (company_id, transaction_date DESC);
CREATE INDEX idx_cash_transactions_source ON public.cash_transactions USING btree (source_type, source_id);
CREATE INDEX idx_cash_transactions_treasury ON public.cash_transactions USING btree (company_id, treasury_id, transaction_date DESC) WHERE (treasury_id IS NOT NULL);
CREATE UNIQUE INDEX uniq_cash_transactions_sale_payment ON public.cash_transactions USING btree (sale_payment_id);
CREATE UNIQUE INDEX uniq_cash_transactions_sale_return ON public.cash_transactions USING btree (sale_return_id);
CREATE INDEX idx_categories_company_active ON public.categories USING btree (company_id, is_active);
CREATE INDEX idx_categories_company_sort ON public.categories USING btree (company_id, sort_order, name);
CREATE INDEX idx_companies_subscription_status ON public.companies USING btree (subscription_status);
CREATE INDEX idx_company_members_denied ON public.company_members USING gin (denied_permissions);
CREATE INDEX idx_company_members_user_id ON public.company_members USING btree (user_id);
CREATE UNIQUE INDEX uniq_custody_stock_requests_company_client_uuid ON public.custody_stock_requests USING btree (company_id, client_uuid) WHERE (client_uuid IS NOT NULL);
CREATE INDEX idx_customer_balance_adjustments_company_customer ON public.customer_balance_adjustments USING btree (company_id, customer_id, created_at DESC);
CREATE INDEX idx_customer_payments_company_customer ON public.customer_payments USING btree (company_id, customer_id, created_at DESC);
CREATE INDEX idx_customer_payments_rep_date ON public.customer_payments USING btree (company_id, sales_rep_id, created_at DESC);
CREATE INDEX idx_customer_payments_sales_rep ON public.customer_payments USING btree (company_id, sales_rep_id, created_at DESC);
CREATE UNIQUE INDEX customer_payments_company_client_uuid_uk ON public.customer_payments USING btree (company_id, client_uuid) WHERE (client_uuid IS NOT NULL);
CREATE UNIQUE INDEX uniq_customer_payments_company_client_uuid ON public.customer_payments USING btree (company_id, client_uuid) WHERE (client_uuid IS NOT NULL);
CREATE UNIQUE INDEX ux_customer_payments_company_client_uuid ON public.customer_payments USING btree (company_id, client_uuid) WHERE (client_uuid IS NOT NULL);
CREATE INDEX idx_customers_company_active ON public.customers USING btree (company_id, is_active);
CREATE INDEX idx_customers_company_name ON public.customers USING btree (company_id, name);
CREATE UNIQUE INDEX uniq_customers_company_client_uuid ON public.customers USING btree (company_id, client_uuid) WHERE (client_uuid IS NOT NULL);
CREATE UNIQUE INDEX uniq_customers_company_code ON public.customers USING btree (company_id, code) WHERE (code IS NOT NULL);
CREATE UNIQUE INDEX uniq_customers_company_phone ON public.customers USING btree (company_id, phone) WHERE (phone IS NOT NULL);
CREATE INDEX device_tokens_user_idx ON public.device_tokens USING btree (user_id);
CREATE UNIQUE INDEX device_tokens_token_key ON public.device_tokens USING btree (token);
CREATE INDEX idx_employee_advances_company_date ON public.employee_advances USING btree (company_id, advance_date DESC);
CREATE INDEX idx_employee_advances_employee_status ON public.employee_advances USING btree (employee_id, status);
CREATE INDEX idx_employee_salaries_company_month ON public.employee_salaries USING btree (company_id, salary_month DESC);
CREATE INDEX idx_employee_salaries_employee_month ON public.employee_salaries USING btree (employee_id, salary_month DESC);
CREATE INDEX idx_employees_company_active ON public.employees USING btree (company_id, is_active, full_name);
CREATE UNIQUE INDEX employees_company_member_unique ON public.employees USING btree (company_id, company_member_id) WHERE (company_member_id IS NOT NULL);
CREATE UNIQUE INDEX idx_employees_login_code ON public.employees USING btree (company_id, lower(login_code)) WHERE (login_code IS NOT NULL);
CREATE INDEX idx_expenses_company_category ON public.expenses USING btree (company_id, category_id);
CREATE INDEX idx_expenses_company_date ON public.expenses USING btree (company_id, expense_date DESC);
CREATE UNIQUE INDEX expenses_company_client_uuid_uk ON public.expenses USING btree (company_id, client_uuid) WHERE (client_uuid IS NOT NULL);
CREATE UNIQUE INDEX uniq_expenses_company_client_uuid ON public.expenses USING btree (company_id, client_uuid) WHERE (client_uuid IS NOT NULL);
CREATE UNIQUE INDEX ux_expenses_company_client_uuid ON public.expenses USING btree (company_id, client_uuid) WHERE (client_uuid IS NOT NULL);
CREATE INDEX idx_inventory_balances_company_branch ON public.inventory_balances USING btree (company_id, branch_id);
CREATE INDEX idx_inventory_balances_company_product ON public.inventory_balances USING btree (company_id, product_id);
CREATE INDEX idx_inventory_balances_low_stock ON public.inventory_balances USING btree (company_id, branch_id, quantity_on_hand) WHERE (quantity_on_hand > (0)::numeric);
CREATE INDEX idx_invoices_created_by ON public.invoices USING btree (created_by) WHERE (created_by IS NOT NULL);
CREATE INDEX idx_invoices_customer ON public.invoices USING btree (tenant_id, customer_id, date DESC) WHERE (deleted_at IS NULL);
CREATE INDEX idx_invoices_date ON public.invoices USING btree (tenant_id, date DESC) WHERE (deleted_at IS NULL);
CREATE INDEX idx_invoices_number ON public.invoices USING btree (tenant_id, invoice_number);
CREATE INDEX idx_invoices_status ON public.invoices USING btree (tenant_id, status) WHERE (deleted_at IS NULL);
CREATE INDEX idx_invoices_supplier ON public.invoices USING btree (tenant_id, supplier_id, date DESC) WHERE (deleted_at IS NULL);
CREATE INDEX idx_invoices_tenant ON public.invoices USING btree (tenant_id) WHERE (deleted_at IS NULL);
CREATE INDEX idx_invoices_voided ON public.invoices USING btree (tenant_id, voided_at DESC) WHERE (voided_at IS NOT NULL);
CREATE UNIQUE INDEX uq_invoices_idempotency ON public.invoices USING btree (tenant_id, idempotency_key) WHERE (idempotency_key IS NOT NULL);
CREATE INDEX idx_journal_entries_date ON public.journal_entries USING btree (date);
CREATE INDEX idx_journal_entries_deleted_at ON public.journal_entries USING btree (deleted_at);
CREATE INDEX idx_journal_entries_tenant_id ON public.journal_entries USING btree (tenant_id);
CREATE INDEX idx_notification_reads_user ON public.notification_reads USING btree (user_id);
CREATE INDEX idx_notifications_company_created ON public.notifications USING btree (company_id, created_at DESC);
CREATE INDEX idx_notifications_user_created ON public.notifications USING btree (user_id, created_at DESC) WHERE (user_id IS NOT NULL);
CREATE UNIQUE INDEX notifications_company_dedupe_unique ON public.notifications USING btree (company_id, dedupe_key) WHERE (dedupe_key IS NOT NULL);
CREATE INDEX idx_offline_review_items_open ON public.offline_review_items USING btree (company_id, created_at DESC) WHERE (resolved_at IS NULL);
CREATE INDEX idx_parties_phone ON public.parties USING btree (tenant_id, phone) WHERE (phone IS NOT NULL);
CREATE INDEX idx_parties_tenant ON public.parties USING btree (tenant_id) WHERE (deleted_at IS NULL);
CREATE INDEX idx_parties_type ON public.parties USING btree (tenant_id, type) WHERE (deleted_at IS NULL);
CREATE INDEX idx_product_units_company ON public.product_units USING btree (company_id);
CREATE INDEX idx_product_units_product ON public.product_units USING btree (product_id);
CREATE INDEX idx_product_units_unit ON public.product_units USING btree (unit_id);
CREATE INDEX idx_products_barcode ON public.products USING btree (company_id, barcode) WHERE (barcode IS NOT NULL);
CREATE INDEX idx_products_company_active ON public.products USING btree (company_id, is_active);
CREATE INDEX idx_products_company_category ON public.products USING btree (company_id, category_id);
CREATE INDEX idx_products_company_name ON public.products USING btree (company_id, name);
CREATE INDEX idx_products_company_unit ON public.products USING btree (company_id, default_unit_id);
CREATE INDEX idx_products_min_stock ON public.products USING btree (company_id) WHERE ((min_stock IS NOT NULL) AND (min_stock > (0)::numeric));
CREATE INDEX idx_products_sku ON public.products USING btree (company_id, sku) WHERE (sku IS NOT NULL);
CREATE UNIQUE INDEX uniq_products_company_barcode ON public.products USING btree (company_id, barcode) WHERE (barcode IS NOT NULL);
CREATE UNIQUE INDEX uniq_products_company_sku ON public.products USING btree (company_id, sku) WHERE (sku IS NOT NULL);
CREATE INDEX idx_purchase_items_company_product ON public.purchase_items USING btree (company_id, product_id);
CREATE INDEX idx_purchase_items_company_purchase ON public.purchase_items USING btree (company_id, purchase_id);
CREATE INDEX idx_purchases_company_branch ON public.purchases USING btree (company_id, branch_id);
CREATE INDEX idx_purchases_company_date ON public.purchases USING btree (company_id, purchase_date DESC);
CREATE INDEX idx_purchases_company_status ON public.purchases USING btree (company_id, status);
CREATE INDEX idx_purchases_company_supplier ON public.purchases USING btree (company_id, supplier_id);
CREATE UNIQUE INDEX uniq_purchases_company_invoice_number ON public.purchases USING btree (company_id, invoice_number) WHERE (invoice_number IS NOT NULL);
CREATE INDEX idx_rep_target_settings_lookup ON public.rep_target_settings USING btree (company_id, sales_rep_id, kind, effective_from DESC);
CREATE UNIQUE INDEX uniq_rep_target_settings_effective ON public.rep_target_settings USING btree (company_id, COALESCE(sales_rep_id, '00000000-0000-0000-0000-000000000000'::uuid), effective_from, kind);
CREATE INDEX idx_returns_deleted_at ON public.returns USING btree (deleted_at);
CREATE INDEX idx_returns_tenant_id ON public.returns USING btree (tenant_id);
CREATE INDEX idx_returns_type ON public.returns USING btree (type);
CREATE INDEX idx_sale_items_company_product ON public.sale_items USING btree (company_id, product_id);
CREATE INDEX idx_sale_items_company_sale ON public.sale_items USING btree (company_id, sale_id);
CREATE INDEX idx_sale_items_sale ON public.sale_items USING btree (sale_id, company_id);
CREATE INDEX idx_sale_payments_company_created ON public.sale_payments USING btree (company_id, created_at DESC);
CREATE INDEX idx_sale_payments_company_sale ON public.sale_payments USING btree (company_id, sale_id);
CREATE INDEX idx_sale_return_items_return ON public.sale_return_items USING btree (return_id);
CREATE INDEX idx_sale_return_items_sale_item ON public.sale_return_items USING btree (sale_item_id);
CREATE INDEX idx_sale_returns_company_date ON public.sale_returns USING btree (company_id, return_date DESC);
CREATE INDEX idx_sale_returns_rep_date ON public.sale_returns USING btree (company_id, sales_rep_id, return_date DESC);
CREATE INDEX idx_sale_returns_sale ON public.sale_returns USING btree (sale_id, created_at DESC);
CREATE INDEX idx_sale_returns_sales_rep ON public.sale_returns USING btree (company_id, sales_rep_id, return_date DESC);
CREATE UNIQUE INDEX uq_sale_returns_client_uuid ON public.sale_returns USING btree (company_id, client_uuid) WHERE (client_uuid IS NOT NULL);
CREATE INDEX idx_sales_company_branch ON public.sales USING btree (company_id, branch_id);
CREATE INDEX idx_sales_company_branch_date ON public.sales USING btree (company_id, branch_id, sale_date DESC);
CREATE INDEX idx_sales_company_customer ON public.sales USING btree (company_id, customer_id);
CREATE INDEX idx_sales_company_date ON public.sales USING btree (company_id, sale_date DESC);
CREATE INDEX idx_sales_company_status ON public.sales USING btree (company_id, status);
CREATE INDEX idx_sales_customer_date ON public.sales USING btree (company_id, customer_id, sale_date DESC);
CREATE INDEX idx_sales_rep_date ON public.sales USING btree (company_id, sales_rep_id, sale_date DESC) WHERE (status <> 'cancelled'::text);
CREATE INDEX idx_sales_sales_rep_id ON public.sales USING btree (sales_rep_id) WHERE (sales_rep_id IS NOT NULL);
CREATE UNIQUE INDEX sales_company_client_uuid_uk ON public.sales USING btree (company_id, client_uuid) WHERE (client_uuid IS NOT NULL);
CREATE UNIQUE INDEX uniq_sales_company_client_uuid ON public.sales USING btree (company_id, client_uuid) WHERE (client_uuid IS NOT NULL);
CREATE UNIQUE INDEX uniq_sales_company_invoice_number ON public.sales USING btree (company_id, invoice_number) WHERE (invoice_number IS NOT NULL);
CREATE UNIQUE INDEX ux_sales_company_client_uuid ON public.sales USING btree (company_id, client_uuid) WHERE (client_uuid IS NOT NULL);
CREATE INDEX idx_visits_customer ON public.sales_rep_visits USING btree (customer_id, visit_date DESC);
CREATE INDEX idx_visits_rep ON public.sales_rep_visits USING btree (company_id, sales_rep_id, visit_date DESC);
CREATE INDEX idx_visits_rep_date ON public.sales_rep_visits USING btree (company_id, sales_rep_id, visit_date DESC);
CREATE UNIQUE INDEX uniq_sales_rep_visits_company_client_uuid ON public.sales_rep_visits USING btree (company_id, client_uuid) WHERE (client_uuid IS NOT NULL);
CREATE INDEX idx_sales_reps_treasury ON public.sales_reps USING btree (company_id, treasury_id) WHERE (treasury_id IS NOT NULL);
CREATE INDEX idx_sales_reps_user_company ON public.sales_reps USING btree (user_id, company_id, is_active);
CREATE INDEX idx_sales_reps_warehouse ON public.sales_reps USING btree (company_id, warehouse_id) WHERE (warehouse_id IS NOT NULL);
CREATE UNIQUE INDEX uniq_shifts_company_client_uuid ON public.shifts USING btree (company_id, client_uuid) WHERE (client_uuid IS NOT NULL);
CREATE UNIQUE INDEX uniq_shifts_one_open_per_user ON public.shifts USING btree (company_id, user_id) WHERE ((status = 'open'::text) AND (user_id IS NOT NULL));
CREATE UNIQUE INDEX uniq_shifts_open_per_user ON public.shifts USING btree (company_id, user_id) WHERE ((status = 'open'::text) AND (user_id IS NOT NULL));
CREATE INDEX stock_count_items_product_idx ON public.stock_count_items USING btree (product_id);
CREATE INDEX stock_count_items_session_idx ON public.stock_count_items USING btree (session_id);
CREATE INDEX stock_count_sessions_branch_idx ON public.stock_count_sessions USING btree (branch_id, started_at DESC);
CREATE INDEX stock_count_sessions_company_idx ON public.stock_count_sessions USING btree (company_id, status, started_at DESC);
CREATE INDEX idx_stock_movements_branch_product ON public.stock_movements USING btree (company_id, branch_id, product_id, created_at DESC);
CREATE INDEX idx_stock_movements_company_created ON public.stock_movements USING btree (company_id, created_at DESC);
CREATE INDEX idx_stock_movements_product ON public.stock_movements USING btree (company_id, product_id);
CREATE INDEX idx_stock_movements_reference ON public.stock_movements USING btree (reference_type, reference_id) WHERE (reference_id IS NOT NULL);
CREATE INDEX idx_stock_movements_unit ON public.stock_movements USING btree (company_id, unit_id) WHERE (unit_id IS NOT NULL);
CREATE INDEX idx_stock_movements_warehouse ON public.stock_movements USING btree (company_id, warehouse_id, product_id, created_at DESC) WHERE (warehouse_id IS NOT NULL);
CREATE INDEX idx_stock_negative_review_company_created ON public.stock_negative_review USING btree (company_id, created_at DESC);
CREATE INDEX idx_supplier_payments_company_date ON public.supplier_payments USING btree (company_id, payment_date DESC);
CREATE INDEX idx_supplier_payments_company_supplier ON public.supplier_payments USING btree (company_id, supplier_id);
CREATE INDEX idx_supplier_payments_purchase ON public.supplier_payments USING btree (purchase_id) WHERE (purchase_id IS NOT NULL);
CREATE UNIQUE INDEX supplier_payments_company_client_uuid_uk ON public.supplier_payments USING btree (company_id, client_uuid) WHERE (client_uuid IS NOT NULL);
CREATE UNIQUE INDEX uniq_supplier_payments_company_client_uuid ON public.supplier_payments USING btree (company_id, client_uuid) WHERE (client_uuid IS NOT NULL);
CREATE UNIQUE INDEX ux_supplier_payments_company_client_uuid ON public.supplier_payments USING btree (company_id, client_uuid) WHERE (client_uuid IS NOT NULL);
CREATE INDEX idx_suppliers_company_active ON public.suppliers USING btree (company_id, is_active);
CREATE INDEX idx_suppliers_company_name ON public.suppliers USING btree (company_id, name);
CREATE UNIQUE INDEX uniq_suppliers_company_code ON public.suppliers USING btree (company_id, code) WHERE (code IS NOT NULL);
CREATE UNIQUE INDEX uniq_suppliers_company_phone ON public.suppliers USING btree (company_id, phone) WHERE (phone IS NOT NULL);
CREATE INDEX idx_system_logs_tenant ON public.system_logs USING btree (tenant_id, created_at DESC);
CREATE INDEX idx_system_logs_user ON public.system_logs USING btree (user_id) WHERE (user_id IS NOT NULL);
CREATE INDEX idx_transactions_created_by ON public.transactions USING btree (created_by) WHERE (created_by IS NOT NULL);
CREATE INDEX idx_transactions_invoice ON public.transactions USING btree (invoice_id);
CREATE INDEX idx_transactions_party ON public.transactions USING btree (tenant_id, party_id, date DESC);
CREATE INDEX idx_transactions_tenant ON public.transactions USING btree (tenant_id, date DESC);
CREATE UNIQUE INDEX uq_transactions_idempotency ON public.transactions USING btree (tenant_id, idempotency_key) WHERE (idempotency_key IS NOT NULL);
CREATE INDEX idx_treasuries_branch ON public.treasuries USING btree (company_id, branch_id) WHERE (branch_id IS NOT NULL);
CREATE INDEX idx_treasuries_company_kind ON public.treasuries USING btree (company_id, kind, is_active);
CREATE INDEX idx_treasuries_rep ON public.treasuries USING btree (sales_rep_id) WHERE (sales_rep_id IS NOT NULL);
CREATE UNIQUE INDEX uq_treasuries_one_per_rep_custody ON public.treasuries USING btree (sales_rep_id) WHERE ((kind = 'rep_custody'::text) AND (sales_rep_id IS NOT NULL));
CREATE INDEX idx_units_company_active ON public.units USING btree (company_id, is_active);
CREATE INDEX idx_units_company_name ON public.units USING btree (company_id, name);
CREATE UNIQUE INDEX uniq_units_company_symbol ON public.units USING btree (company_id, symbol) WHERE (symbol IS NOT NULL);
CREATE INDEX idx_warehouses_branch ON public.warehouses USING btree (company_id, branch_id) WHERE (branch_id IS NOT NULL);
CREATE INDEX idx_warehouses_company_kind ON public.warehouses USING btree (company_id, kind, is_active);
CREATE INDEX idx_warehouses_rep ON public.warehouses USING btree (sales_rep_id) WHERE (sales_rep_id IS NOT NULL);
CREATE UNIQUE INDEX uq_warehouses_one_per_rep_custody ON public.warehouses USING btree (sales_rep_id) WHERE ((kind = 'rep_custody'::text) AND (sales_rep_id IS NOT NULL));

-- ==========================================================================
-- functions
-- every function in public, exactly as the server stores it
-- ==========================================================================

CREATE OR REPLACE FUNCTION public._custody_main_treasury(p_company_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_id uuid;
begin
  select id into v_id from treasuries where company_id = p_company_id and kind='main' limit 1;
  if v_id is null then raise exception 'No main treasury for company %', p_company_id; end if;
  return v_id;
end $function$
;
CREATE OR REPLACE FUNCTION public._custody_main_warehouse(p_company_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_id uuid;
begin
  select id into v_id from warehouses where company_id = p_company_id and kind='main' limit 1;
  if v_id is null then raise exception 'No main warehouse for company %', p_company_id; end if;
  return v_id;
end $function$
;
CREATE OR REPLACE FUNCTION public._seed_main_treasury(p_company_id uuid, p_amount numeric, p_notes text DEFAULT 'رصيد افتتاحي'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_main uuid;
  v_account uuid;
  v_ref uuid := gen_random_uuid();
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied';
  end if;
  if p_amount is null or p_amount <= 0 then
    raise exception 'Amount must be positive';
  end if;

  v_main := public._custody_main_treasury(p_company_id);

  select id into v_account from cash_accounts
  where company_id = p_company_id and is_active = true
  order by created_at limit 1;
  if v_account is null then
    raise exception 'No active cash_account';
  end if;

  -- The opening balance of the main treasury is seeded once in the life of a
  -- company, before any shift exists to hold it. The guard is stood down for
  -- this transaction only (is_local = true), which is the accountant's rule:
  -- the opening balance is allowed without a shift, everything after it is not.
  perform set_config('hesaby.cash_shift_guard', 'off', true);

  insert into cash_transactions
    (company_id, account_id, treasury_id, direction, amount,
     source_type, reference, notes, recorded_by, transaction_date)
  values
    (p_company_id, v_account, v_main, 'in', p_amount,
     'opening', v_ref::text, p_notes, auth.uid(), now());

  return jsonb_build_object('reference', v_ref, 'amount', p_amount,
                             'treasury_id', v_main);
end $function$
;
CREATE OR REPLACE FUNCTION public.add_payment_atomic(p_payment jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
    v_tenant UUID;
    v_id UUID;
    v_idem TEXT;
    v_existing UUID;
    v_party_id UUID;
    v_amount NUMERIC;
    v_type TEXT;
    v_old_bal NUMERIC;
    v_new_bal NUMERIC;
    v_delta NUMERIC;
BEGIN
    v_tenant := get_my_tenant_id();
    IF v_tenant IS NULL THEN RAISE EXCEPTION 'No tenant' USING errcode='P0001'; END IF;

    v_id       := COALESCE((p_payment->>'id')::uuid, gen_random_uuid());
    v_idem     := NULLIF(p_payment->>'idempotency_key', '');
    v_party_id := NULLIF(p_payment->>'party_id', '')::uuid;
    v_amount   := ABS(COALESCE((p_payment->>'amount')::numeric, 0));
    v_type     := p_payment->>'type';

    IF v_amount <= 0 THEN
        RAISE EXCEPTION 'amount must be > 0' USING errcode='P0006';
    END IF;
    IF v_type NOT IN ('payment_in','payment_out') THEN
        RAISE EXCEPTION 'invalid payment type' USING errcode='P0004';
    END IF;
    IF v_party_id IS NULL THEN
        RAISE EXCEPTION 'party_id required' USING errcode='P0004';
    END IF;

    IF v_idem IS NOT NULL THEN
        SELECT id INTO v_existing FROM transactions
         WHERE tenant_id = v_tenant AND idempotency_key = v_idem LIMIT 1;
        IF FOUND THEN
            RETURN jsonb_build_object('success', true, 'id', v_existing, 'deduplicated', true);
        END IF;
    END IF;
    SELECT id INTO v_existing FROM transactions WHERE id = v_id;
    IF FOUND THEN
        RETURN jsonb_build_object('success', true, 'id', v_id, 'deduplicated', true);
    END IF;

    INSERT INTO transactions (
        id, tenant_id, type, amount, party_id, payment_method,
        reference, notes, date, created_by,
        device_id, idempotency_key
    ) VALUES (
        v_id, v_tenant, v_type, v_amount, v_party_id,
        COALESCE(p_payment->>'payment_method', 'cash'),
        p_payment->>'reference',
        p_payment->>'notes',
        COALESCE((p_payment->>'date')::date, CURRENT_DATE),
        auth.uid(),
        p_payment->>'device_id',
        v_idem
    );

    SELECT balance INTO v_old_bal FROM parties
     WHERE id = v_party_id AND tenant_id = v_tenant FOR UPDATE;

    IF FOUND THEN
        v_delta := CASE WHEN v_type = 'payment_in' THEN v_amount ELSE -v_amount END;
        v_new_bal := COALESCE(v_old_bal, 0) + v_delta;
        UPDATE parties
           SET balance = ROUND(v_new_bal, 3), updated_at = NOW()
         WHERE id = v_party_id;
    ELSE
        RAISE EXCEPTION 'Party not found: %', v_party_id USING errcode='P0001';
    END IF;

    RETURN jsonb_build_object('success', true, 'id', v_id);
END;
$function$
;
CREATE OR REPLACE FUNCTION public.admin_approve_stock_request(p_company_id uuid, p_request_id uuid, p_admin_notes text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_req record;
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then raise exception 'Permission denied'; end if;

  select * into v_req from custody_stock_requests where id = p_request_id and company_id = p_company_id;
  if v_req is null then raise exception 'Request not found'; end if;
  if v_req.status != 'pending' then raise exception 'Request already processed'; end if;

  perform public.custody_transfer_stock(p_company_id, v_req.sales_rep_id, 'assign', v_req.items, 'Approved: ' || p_request_id);

  update custody_stock_requests set status = 'approved', admin_notes = p_admin_notes, updated_at = now() where id = p_request_id;
  return jsonb_build_object('status', 'approved');
end $function$
;
CREATE OR REPLACE FUNCTION public.admin_approve_stock_request(p_request_id uuid, p_admin_notes text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_req record;
begin
  select * into v_req from public.custody_stock_requests where id = p_request_id;
  if v_req is null then raise exception 'Request not found'; end if;
  if v_req.status != 'pending' then raise exception 'Request already processed'; end if;

  -- استدعاء دالة التسليم التي بنيناها سابقاً
  perform public.custody_transfer_stock(
    v_req.company_id, v_req.sales_rep_id, 'assign', v_req.items, 'Approved Request: ' || p_request_id
  );

  update public.custody_stock_requests
  set status = 'approved', admin_notes = p_admin_notes, updated_at = now()
  where id = p_request_id;

  return jsonb_build_object('status', 'approved', 'request_id', p_request_id);
end $function$
;
CREATE OR REPLACE FUNCTION public.admin_get_rep_ledger_cash(p_company_id uuid, p_rep_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(id uuid, transaction_date timestamp with time zone, direction text, amount numeric, source_type text, reference text, notes text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_t uuid;
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then raise exception 'Permission denied'; end if;
  
  -- إصلاح: استخدام sr.id بدلاً من id
  select sr.treasury_id into v_t from sales_reps sr where sr.id = p_rep_id and sr.company_id = p_company_id;
  
  if v_t is null then return; end if;
  
  return query 
    select ct.id, ct.transaction_date, ct.direction, ct.amount,
           ct.source_type, ct.reference, ct.notes
    from cash_transactions ct
    where ct.treasury_id = v_t
      and (p_from is null or ct.transaction_date >= p_from)
      and (p_to is null or ct.transaction_date <= p_to)
    order by ct.transaction_date desc;
end $function$
;
CREATE OR REPLACE FUNCTION public.admin_grant_rep_custody(p_company_id uuid, p_rep_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_treasury_id uuid;
  v_warehouse_id uuid;
  v_rep_name text;
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied';
  end if;
  if not exists (select 1 from sales_reps where id=p_rep_id and company_id=p_company_id) then
    raise exception 'sales_rep % not found for company %', p_rep_id, p_company_id;
  end if;

  select coalesce(p.full_name, 'Rep') into v_rep_name
  from sales_reps sr left join profiles p on p.user_id = sr.user_id
  where sr.id = p_rep_id;

  select id into v_treasury_id from treasuries
  where company_id=p_company_id and kind='rep_custody' and sales_rep_id=p_rep_id;

  if v_treasury_id is null then
    insert into treasuries (company_id, name, kind, sales_rep_id)
    values (p_company_id, 'عهدة ' || v_rep_name, 'rep_custody', p_rep_id)
    returning id into v_treasury_id;
  end if;

  select id into v_warehouse_id from warehouses
  where company_id=p_company_id and kind='rep_custody' and sales_rep_id=p_rep_id;

  if v_warehouse_id is null then
    insert into warehouses (company_id, name, kind, sales_rep_id)
    values (p_company_id, 'مخزن عهدة ' || v_rep_name, 'rep_custody', p_rep_id)
    returning id into v_warehouse_id;
  end if;

  update sales_reps set
    rep_type='custody', treasury_id=v_treasury_id, warehouse_id=v_warehouse_id
  where id=p_rep_id and company_id=p_company_id;

  return jsonb_build_object(
    'sales_rep_id', p_rep_id,
    'treasury_id', v_treasury_id,
    'warehouse_id', v_warehouse_id
  );
end $function$
;
CREATE OR REPLACE FUNCTION public.admin_list_rep_candidates(p_company_id uuid)
 RETURNS TABLE(user_id uuid, full_name text, email text, role text, is_already_rep boolean, sales_rep_id uuid)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  -- التحقق من صلاحية المستخدم
  if public.has_company_role(p_company_id, array['owner','manager','admin']) is not true then
    raise exception 'PERMISSION_DENIED';
  end if;

  return query
  select
    cm.user_id,
    -- جلب الاسم من بيانات المستخدم أو البريد الإلكتروني
    coalesce(u.raw_user_meta_data->>'full_name', u.email, 'بدون اسم')::text as full_name,
    u.email::text,
    cm.role::text,
    (sr.id is not null)::boolean as is_already_rep,
    sr.id as sales_rep_id
  from public.company_members cm
  -- الربط بجدول المستخدمين الأساسي لضمان وجود id و email
  left join auth.users u on u.id = cm.user_id
  left join public.sales_reps sr on sr.company_id = cm.company_id and sr.user_id = cm.user_id
  where cm.company_id = p_company_id and cm.is_active = true
  order by sr.id nulls first, u.email;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.admin_list_rep_custody(p_company_id uuid)
 RETURNS TABLE(sales_rep_id uuid, user_id uuid, full_name text, rep_type text, treasury_id uuid, warehouse_id uuid, is_provisioned boolean, cash_balance numeric, total_stock_qty numeric, distinct_products integer, cash_last_movement timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied';
  end if;
  return query
    select sr.id,
           sr.user_id,
           coalesce(p.full_name, 'بدون اسم'),
           sr.rep_type,
           sr.treasury_id,
           sr.warehouse_id,
           (sr.treasury_id is not null and sr.warehouse_id is not null),
           coalesce(s.cash_balance, 0)::numeric(14,2),
           coalesce(s.total_stock_qty, 0)::numeric(14,3),
           coalesce(s.distinct_products, 0)::int,
           s.cash_last_movement
    from public.sales_reps sr
    left join public.profiles p on p.user_id = sr.user_id
    left join public.rep_custody_summary s on s.sales_rep_id = sr.id
    where sr.company_id = p_company_id and sr.is_active = true
    order by p.full_name nulls last, sr.id;
end $function$
;
CREATE OR REPLACE FUNCTION public.admin_list_stock_requests(p_company_id uuid)
 RETURNS TABLE(id uuid, sales_rep_id uuid, rep_name text, items jsonb, status text, admin_notes text, created_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied';
  end if;
  return query
    select r.id, r.sales_rep_id, coalesce(p.full_name, 'Rep'),
      (select jsonb_agg(jsonb_build_object(
          'product_id', pr.id, 'product_name', pr.name,
          'quantity', (i->>'quantity')::numeric))
       from jsonb_array_elements(r.items) i
       join public.products pr on pr.id = (i->>'product_id')::uuid) as items_list,
      r.status, r.admin_notes, r.created_at
    from public.custody_stock_requests r
    left join public.sales_reps sr on sr.id = r.sales_rep_id
    left join public.profiles p on p.user_id = sr.user_id
    where r.company_id = p_company_id
    order by r.created_at desc;
end $function$
;
CREATE OR REPLACE FUNCTION public.admin_list_treasuries(p_company_id uuid)
 RETURNS TABLE(id uuid, name text, kind text, branch_id uuid, sales_rep_id uuid, cash_account_id uuid, is_active boolean, balance numeric, movements_count bigint, last_movement_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if not has_permission(p_company_id, 'cash.view') then
    raise exception 'Permission denied: cash.view';
  end if;
  return query
    select t.id, t.name, t.kind, t.branch_id, t.sales_rep_id,
           t.cash_account_id, t.is_active,
           coalesce(tb.balance,0), coalesce(tb.movements_count,0), tb.last_movement_at
    from treasuries t
    left join treasury_balances tb on tb.treasury_id = t.id
    where t.company_id = p_company_id
    order by t.kind, t.name;
end $function$
;
CREATE OR REPLACE FUNCTION public.admin_list_warehouse_stock(p_company_id uuid, p_warehouse_id uuid)
 RETURNS TABLE(product_id uuid, product_name text, sku text, unit_id uuid, unit_name text, quantity_on_hand numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_kind text;
  v_branch_id uuid;
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied';
  end if;

  select kind, branch_id into v_kind, v_branch_id
  from warehouses where id = p_warehouse_id and company_id = p_company_id;

  if v_kind = 'rep_custody' then
    return query
      select p.id, p.name, p.sku, p.default_unit_id, u.name, wb.quantity_on_hand
      from warehouse_balances wb
      join products p on p.id = wb.product_id and p.company_id = p_company_id
      left join units u on u.id = p.default_unit_id
      where wb.warehouse_id = p_warehouse_id
        and wb.company_id = p_company_id
        and wb.quantity_on_hand > 0
      order by p.name;
  else
    -- main or branch: use inventory_balances
    return query
      select p.id, p.name, p.sku, p.default_unit_id, u.name, ib.quantity_on_hand
      from inventory_balances ib
      join products p on p.id = ib.product_id and p.company_id = p_company_id
      left join units u on u.id = p.default_unit_id
      where ib.branch_id = v_branch_id
        and ib.company_id = p_company_id
        and ib.quantity_on_hand > 0
      order by p.name;
  end if;
end $function$
;
CREATE OR REPLACE FUNCTION public.admin_list_warehouses(p_company_id uuid)
 RETURNS TABLE(id uuid, name text, kind text, branch_id uuid, sales_rep_id uuid, is_active boolean, distinct_products integer, total_qty numeric, last_movement_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied';
  end if;
  return query
    select w.id, w.name, w.kind, w.branch_id, w.sales_rep_id, w.is_active,
           coalesce((select count(*)::int from warehouse_balances wb where wb.warehouse_id=w.id),0),
           coalesce((select sum(wb.quantity_on_hand) from warehouse_balances wb where wb.warehouse_id=w.id),0),
           (select max(wb.last_movement_at) from warehouse_balances wb where wb.warehouse_id=w.id)
    from warehouses w
    where w.company_id = p_company_id
    order by w.kind, w.name;
end $function$
;
CREATE OR REPLACE FUNCTION public.admin_reject_stock_request(p_company_id uuid, p_request_id uuid, p_admin_notes text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then raise exception 'Permission denied'; end if;

  update custody_stock_requests set status = 'rejected', admin_notes = p_admin_notes, updated_at = now()
  where id = p_request_id and company_id = p_company_id and status = 'pending';

  if not found then raise exception 'Request not found or already processed'; end if;
  return jsonb_build_object('status', 'rejected');
end $function$
;
CREATE OR REPLACE FUNCTION public.admin_renew_subscription(p_company_id uuid, p_plan_id uuid, p_plan_name text, p_amount numeric, p_expiry_date timestamp with time zone, p_tier text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_name        text;
  v_is_lifetime boolean;
  v_until       timestamptz;
  v_cycle       text;
  v_notes       text;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  if not public.is_platform_admin() then
    raise exception 'Only a platform admin can renew a subscription'
      using errcode = '42501';
  end if;

  if not exists (select 1 from public.companies c where c.id = p_company_id) then
    raise exception 'Company % does not exist', p_company_id
      using errcode = '23503';
  end if;

  if p_amount is null or p_amount < 0 then
    raise exception 'A renewal needs a non-negative amount'
      using errcode = '22023';
  end if;

  -- Never let an unexpected value reach companies.plan_id: the CHECK would
  -- reject it with a constraint error the admin cannot act on.
  if p_tier is not null and p_tier not in ('basic', 'pro') then
    raise exception 'Unsupported plan tier: % (allowed: basic, pro, or null)',
      p_tier
      using errcode = '22023';
  end if;

  v_name := coalesce(nullif(trim(p_plan_name), ''), 'باقة');

  -- No end date means a lifetime licence: that is how the client asks for one.
  v_is_lifetime := p_expiry_date is null;
  v_until := case
               when v_is_lifetime then timestamptz '2100-01-30 00:00:00+00'
               else p_expiry_date
             end;

  -- 'lifetime' is not an allowed billing_cycle value, so it stays null and the
  -- existing value is kept (coalesce below).
  v_cycle := case
               when v_is_lifetime then null
               when v_name ilike '%سنو%' or v_name ilike '%سنه%'
                 or v_name ilike '%year%' then 'yearly'
               when v_name ilike '%شهر%' or v_name ilike '%month%' then 'monthly'
               when v_until - now() >= interval '300 days' then 'yearly'
               else 'monthly'
             end;

  update public.companies
     set subscription_status     = 'active',
         plan_id                 = coalesce(p_tier, plan_id),
         subscribed_until        = v_until,
         subscription_end        = v_until,
         billing_cycle           = coalesce(v_cycle, billing_cycle),
         is_lifetime             = v_is_lifetime,
         subscription_started_at = coalesce(subscription_started_at, now()),
         is_active               = true,
         updated_at              = now()
   where id = p_company_id;

  -- subscription_payments has no plan and no expiry column, so the note is the
  -- only place the revenue report can learn what was sold and until when.
  v_notes := 'تجديد — ' || v_name || ' — '
             || case
                  when v_is_lifetime then 'مدى الحياة'
                  else 'ينتهي ' || to_char(v_until, 'YYYY-MM-DD')
                end
             || case
                  when p_tier is null then ''
                  else ' — المستوى: ' || case p_tier
                                           when 'basic' then 'الأساسية'
                                           else 'برو'
                                         end
                end;

  insert into public.subscription_payments (
    company_id, amount, payment_method, notes, created_by
  ) values (
    p_company_id, p_amount, 'cash', v_notes, auth.uid()
  );
end;
$function$
;
CREATE OR REPLACE FUNCTION public.admin_suspend_company(p_company_id uuid, p_suspend boolean, p_reason text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_actor        uuid := auth.uid();
  v_before       jsonb;
  v_after        jsonb;
  v_company_name text;
BEGIN
  IF v_actor IS NULL OR NOT public.is_platform_admin() THEN
    RAISE EXCEPTION 'unauthorized' USING ERRCODE = '42501';
  END IF;

  IF p_suspend AND (p_reason IS NULL OR length(trim(p_reason)) = 0) THEN
    RAISE EXCEPTION 'suspension reason is required' USING ERRCODE = '22023';
  END IF;

  SELECT to_jsonb(c.*), c.name
    INTO v_before, v_company_name
    FROM public.companies c
   WHERE c.id = p_company_id;

  IF v_before IS NULL THEN
    RAISE EXCEPTION 'company not found' USING ERRCODE = 'P0002';
  END IF;

  UPDATE public.companies
     SET is_suspended      = p_suspend,
         suspension_reason = CASE WHEN p_suspend THEN p_reason ELSE NULL END,
         updated_at        = now()
   WHERE id = p_company_id
  RETURNING to_jsonb(companies.*) INTO v_after;

  PERFORM public.audit_log_insert(
    p_actor_user_id => v_actor,
    p_action        => CASE WHEN p_suspend
                            THEN 'company.suspend'
                            ELSE 'company.unsuspend' END,
    p_entity_type   => 'company',
    p_entity_id     => p_company_id,
    p_entity_label  => v_company_name,
    p_reason        => p_reason,
    p_before        => v_before,
    p_after         => v_after
  );
END;
$function$
;
CREATE OR REPLACE FUNCTION public.admin_update_subscription(p_company_id uuid, p_status text, p_plan_id text, p_billing_cycle text, p_subscribed_until timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_actor        uuid := auth.uid();
  v_before       jsonb;
  v_after        jsonb;
  v_company_name text;
  v_is_lifetime  boolean;
  v_until        timestamptz;
BEGIN
  IF v_actor IS NULL OR NOT public.is_platform_admin() THEN
    RAISE EXCEPTION 'unauthorized' USING ERRCODE = '42501';
  END IF;

  -- نمط "مدى الحياة" = active + billing_cycle = 'lifetime'.
  -- عند الإلغاء نُطفئ is_lifetime تلقائيًا (يُحفظ في before_state).
  v_is_lifetime := (p_status = 'active' AND p_billing_cycle = 'lifetime');
  v_until       := CASE WHEN v_is_lifetime THEN NULL ELSE p_subscribed_until END;

  SELECT to_jsonb(c.*), c.name
    INTO v_before, v_company_name
    FROM public.companies c
   WHERE c.id = p_company_id;

  IF v_before IS NULL THEN
    RAISE EXCEPTION 'company not found' USING ERRCODE = 'P0002';
  END IF;

  UPDATE public.companies
     SET subscription_status = p_status,
         plan_id             = p_plan_id,
         billing_cycle       = p_billing_cycle,
         subscribed_until    = v_until,
         is_lifetime         = v_is_lifetime,
         updated_at          = now()
   WHERE id = p_company_id
  RETURNING to_jsonb(companies.*) INTO v_after;

  PERFORM public.audit_log_insert(
    p_actor_user_id => v_actor,
    p_action        => 'company.update_subscription',
    p_entity_type   => 'company',
    p_entity_id     => p_company_id,
    p_entity_label  => v_company_name,
    p_reason        => NULL,
    p_before        => v_before,
    p_after         => v_after
  );
END;
$function$
;
CREATE OR REPLACE FUNCTION public.admin_upsert_sales_rep(p_company_id uuid, p_user_id uuid, p_rep_type text, p_branch_id uuid, p_warehouse_id uuid DEFAULT NULL::uuid, p_treasury_id uuid DEFAULT NULL::uuid, p_employee_code text DEFAULT NULL::text, p_phone text DEFAULT NULL::text, p_region text DEFAULT NULL::text, p_is_active boolean DEFAULT true)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_branch_ok boolean;
  v_rep_id    uuid;
begin
  if public.has_company_role(p_company_id, array['owner','manager','admin']) is not true then
    raise exception 'PERMISSION_DENIED: فقط المدير أو المالك يمكنه إدارة المندوبين' using errcode = '42501';
  end if;

  if p_rep_type not in ('custody','no_custody') then
    raise exception 'VALIDATION_FAILED: rep_type يجب أن يكون custody أو no_custody' using errcode = '22023';
  end if;

  if p_branch_id is null then
    raise exception 'VALIDATION_FAILED: branch_id مطلوب' using errcode = '22023';
  end if;

  select true into v_branch_ok from public.branches where id = p_branch_id and company_id = p_company_id;
  if v_branch_ok is not true then
    raise exception 'VALIDATION_FAILED: الفرع لا ينتمي للشركة' using errcode = '22023';
  end if;

  if not exists (select 1 from public.company_members where company_id = p_company_id and user_id = p_user_id and is_active = true) then
    raise exception 'VALIDATION_FAILED: المستخدم ليس عضوًا نشطًا في الشركة' using errcode = '22023';
  end if;

  insert into public.sales_reps (
    company_id, user_id, rep_type, branch_id, warehouse_id, treasury_id, employee_code, phone, region, is_active
  ) values (
    p_company_id, p_user_id, p_rep_type, p_branch_id, p_warehouse_id, p_treasury_id, p_employee_code, p_phone, p_region, p_is_active
  )
  on conflict (company_id, user_id) do update
    set rep_type = excluded.rep_type, branch_id = excluded.branch_id, warehouse_id = excluded.warehouse_id,
        treasury_id = excluded.treasury_id, employee_code = excluded.employee_code, phone = excluded.phone,
        region = excluded.region, is_active = excluded.is_active, updated_at = now()
  returning id into v_rep_id;

  return v_rep_id;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.admin_upsert_treasury(p_company_id uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_id uuid;
  v_kind text := coalesce(p_payload->>'kind','branch');
  v_name text := p_payload->>'name';
  v_branch_id uuid := nullif(p_payload->>'branch_id','')::uuid;
  v_cash_account_id uuid := nullif(p_payload->>'cash_account_id','')::uuid;
  v_is_active boolean := coalesce((p_payload->>'is_active')::boolean, true);
  v_notes text := p_payload->>'notes';
begin
  if not has_permission(p_company_id, 'cash.write') then
    raise exception 'Permission denied: cash.write';
  end if;
  if v_kind not in ('main','branch','other') then
    raise exception 'Invalid kind. Use custody RPCs for rep_custody.';
  end if;
  if v_name is null or char_length(trim(v_name)) = 0 then
    raise exception 'name is required';
  end if;
  if v_branch_id is not null and not exists (
    select 1 from branches where id = v_branch_id and company_id = p_company_id
  ) then
    raise exception 'branch_id does not belong to company';
  end if;

  v_id := nullif(p_payload->>'id','')::uuid;

  if v_id is null then
    if v_cash_account_id is null then
      insert into cash_accounts (company_id, name, type)
      values (p_company_id, v_name, 'cash') returning id into v_cash_account_id;
    end if;
    insert into treasuries (company_id, branch_id, name, kind, cash_account_id, is_active, notes)
    values (p_company_id, v_branch_id, v_name, v_kind, v_cash_account_id, v_is_active, v_notes)
    returning id into v_id;
  else
    update treasuries set
      branch_id = v_branch_id, name = v_name, kind = v_kind,
      cash_account_id = coalesce(v_cash_account_id, cash_account_id),
      is_active = v_is_active, notes = v_notes
    where id = v_id and company_id = p_company_id;
    if not found then raise exception 'Treasury % not found', v_id; end if;
  end if;
  return v_id;
end $function$
;
CREATE OR REPLACE FUNCTION public.admin_upsert_warehouse(p_company_id uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_id uuid;
  v_kind text := coalesce(p_payload->>'kind','branch');
  v_name text := p_payload->>'name';
  v_branch_id uuid := nullif(p_payload->>'branch_id','')::uuid;
  v_is_active boolean := coalesce((p_payload->>'is_active')::boolean, true);
  v_notes text := p_payload->>'notes';
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied: owner/admin/manager only';
  end if;
  if v_kind not in ('main','branch','other') then
    raise exception 'Invalid kind. Use custody RPCs for rep_custody.';
  end if;
  if v_name is null or char_length(trim(v_name)) = 0 then
    raise exception 'name is required';
  end if;
  if v_branch_id is not null and not exists (
    select 1 from branches where id = v_branch_id and company_id = p_company_id
  ) then
    raise exception 'branch_id does not belong to company';
  end if;

  v_id := nullif(p_payload->>'id','')::uuid;

  if v_id is null then
    insert into warehouses (company_id, branch_id, name, kind, is_active, notes)
    values (p_company_id, v_branch_id, v_name, v_kind, v_is_active, v_notes)
    returning id into v_id;
  else
    update warehouses set
      branch_id = v_branch_id, name = v_name, kind = v_kind,
      is_active = v_is_active, notes = v_notes
    where id = v_id and company_id = p_company_id;
    if not found then raise exception 'Warehouse % not found', v_id; end if;
  end if;
  return v_id;
end $function$
;
CREATE OR REPLACE FUNCTION public.apply_advance_deduction()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_remaining      numeric;
  v_advance        record;
  v_new_remaining  numeric;
  v_new_status     text;
begin
  -- Only fire on the transition into "paid with a positive deduction".
  if tg_op = 'INSERT' then
    if new.paid_at is null or coalesce(new.advances_deducted, 0) <= 0 then
      return new;
    end if;
  elsif tg_op = 'UPDATE' then
    -- Row was already paid → do nothing.
    if old.paid_at is not null then
      return new;
    end if;
    if new.paid_at is null or coalesce(new.advances_deducted, 0) <= 0 then
      return new;
    end if;
  else
    return new;
  end if;

  v_remaining := new.advances_deducted;

  -- Walk the employee's open advances, oldest first (FIFO).
  for v_advance in
    select id, remaining_amount
      from public.employee_advances
     where company_id      = new.company_id
       and employee_id     = new.employee_id
       and remaining_amount > 0
     order by advance_date asc, created_at asc
     for update
  loop
    exit when v_remaining <= 0;

    if v_advance.remaining_amount <= v_remaining then
      -- Fully deduct this advance.
      v_new_remaining := 0;
      v_new_status    := 'deducted';
      v_remaining     := v_remaining - v_advance.remaining_amount;
    else
      -- Partially deduct.
      v_new_remaining := v_advance.remaining_amount - v_remaining;
      v_new_status    := 'partially_deducted';
      v_remaining     := 0;
    end if;

    update public.employee_advances
       set remaining_amount = v_new_remaining,
           status           = v_new_status
     where id = v_advance.id;
  end loop;

  -- If any amount is still left over, the caller tried to deduct more than
  -- the employee owes. Roll back the whole salary transaction.
  if v_remaining > 0 then
    raise exception
      'المبلغ المُخصوم من السلف يتجاوز المتاح (%)', v_remaining
      using errcode = '23514';
  end if;

  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.apply_cashier_permission_defaults()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_defaults text[] := array[
    'payroll.view','payroll.manage','employees.view','employees.manage','members.view','members.manage',
    'settings.company','settings.branches','reports.financial','reports.export',
    'customers.manage','cash.manage_accounts'
  ];
begin
  if new.role <> 'cashier' then
    return new;
  end if;
  if tg_op = 'UPDATE' and new.role is not distinct from old.role then
    return new;
  end if;
  if new.denied_permissions is null or cardinality(new.denied_permissions) = 0 then
    new.denied_permissions := v_defaults;
  end if;
  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.apply_customer_balance_adjustment()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_current_balance numeric(15,4);
  v_new_balance     numeric(15,4);
begin
  select balance
    into v_current_balance
    from public.customers
   where id = new.customer_id
   for update;

  if not found then
    raise exception 'Customer % not found', new.customer_id
      using errcode = '23503';
  end if;

  v_new_balance := v_current_balance + new.amount;

  update public.customers
     set balance = v_new_balance
   where id = new.customer_id;

  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.apply_customer_payment()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  update public.customers
     set balance = balance - new.amount
   where id = new.customer_id;

  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.apply_purchase_status_change()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
declare
  v_item      record;
  v_has_items boolean;
  v_factor    numeric;
  v_account_id uuid;
begin
  if new.status <> old.status then
    -- ⬇️ عند التأكيد (draft -> confirmed)
    if old.status = 'draft' and new.status = 'confirmed' then
      select exists (
        select 1 from public.purchase_items where purchase_id = old.id
      ) into v_has_items;

      if not v_has_items then
        raise exception
          'Cannot confirm purchase % without items', old.id
          using errcode = 'check_violation';
      end if;

      -- 1. إضافة المخزون
      for v_item in
        select product_id, quantity, unit_cost, unit_id
          from public.purchase_items
         where purchase_id = old.id
      loop
        v_factor := public.unit_conversion_factor(
          v_item.product_id, v_item.unit_id
        );

        insert into public.stock_movements (
          company_id, branch_id, product_id,
          movement_type, quantity, unit_cost,
          reference_type, reference_id, created_by
        ) values (
          new.company_id,
          new.branch_id,
          v_item.product_id,
          'purchase_in',
          v_item.quantity * v_factor,
          v_item.unit_cost / v_factor,
          'purchase',
          new.id,
          auth.uid()
        );
      end loop;

      -- 2. خصم المبلغ من الخزنة — إلا لو الفاتورة ليها صف دفعة مورد:
      --    الدفعة نفسها بتكتب حركة كاش من trg_cash_from_supplier_payment،
      --    فكتابة حركة تانية هنا بتخصم نفس الفلوس مرتين.
      if new.paid_amount > 0 and not exists (
        select 1 from public.supplier_payments sp where sp.purchase_id = new.id
      ) then
        -- إيجاد حساب الخزنة المناسب (كاش / بنك / بطاقة ...)
        select id into v_account_id
        from public.cash_accounts
        where company_id = new.company_id
          and type = case 
            when new.payment_method = 'cash' then 'cash'
            when new.payment_method = 'card' then 'card'
            when new.payment_method = 'bank_transfer' then 'bank'
            when new.payment_method = 'instapay' then 'instapay'
            else 'other' end
        limit 1;

        if v_account_id is not null then
          -- ⬇️ تم تصحيح source_id و recorded_by
          insert into public.cash_transactions (
            company_id, branch_id, account_id, direction,
            amount, source_type, source_id, recorded_by, notes
          ) values (
            new.company_id,
            new.branch_id,
            v_account_id,
            'out',  -- صادر
            new.paid_amount,
            'purchase', -- نوع الحركة
            new.id, -- source_id (رقم الفاتورة)
            auth.uid(),
            'دفعة مشتريات - فاتورة ' || coalesce(new.invoice_number, new.id::text)
          );
        end if;
      end if;

      new.confirmed_at := now();
      new.cancelled_at := null;
      return new;
    end if;

    -- ⬇️ عند الإلغاء (draft -> cancelled) - لا يحدث شيء سوى تحديث التاريخ
    if old.status = 'draft' and new.status = 'cancelled' then
      new.cancelled_at := now();
      return new;
    end if;

    -- ⬇️ عند الإلغاء (confirmed -> cancelled) - عكس كل شيء
    if old.status = 'confirmed' and new.status = 'cancelled' then
      -- 1. عكس المخزون (خصم الكميات التي أُضيفت)
      for v_item in
        select product_id, quantity, unit_cost, unit_id
          from public.purchase_items
         where purchase_id = old.id
      loop
        v_factor := public.unit_conversion_factor(
          v_item.product_id, v_item.unit_id
        );

        insert into public.stock_movements (
          company_id, branch_id, product_id,
          movement_type, quantity, unit_cost,
          reference_type, reference_id, created_by
        ) values (
          new.company_id,
          new.branch_id,
          v_item.product_id,
          'sale_out',
          -(v_item.quantity * v_factor),
          v_item.unit_cost / v_factor,
          'purchase',
          new.id,
          auth.uid()
        );
      end loop;

      -- 2. إعادة المبلغ المدفوع للخزنة — بنفس الشرط: لو الفلوس خرجت من
      --    حركة دفعة المورد، إلغاء الدفعة هو اللي بيرجّعها، مش هنا.
      if new.paid_amount > 0 and not exists (
        select 1 from public.supplier_payments sp where sp.purchase_id = new.id
      ) then
        select id into v_account_id
        from public.cash_accounts
        where company_id = new.company_id
          and type = case 
            when new.payment_method = 'cash' then 'cash'
            when new.payment_method = 'card' then 'card'
            when new.payment_method = 'bank_transfer' then 'bank'
            when new.payment_method = 'instapay' then 'instapay'
            else 'other' end
        limit 1;

        if v_account_id is not null then
          -- ⬇️ تم تصحيح source_id و recorded_by
          insert into public.cash_transactions (
            company_id, branch_id, account_id, direction,
            amount, source_type, source_id, recorded_by, notes
          ) values (
            new.company_id,
            new.branch_id,
            v_account_id,
            'in', -- وارد
            new.paid_amount,
            'purchase_return', -- نوع الحركة
            new.id, -- source_id
            auth.uid(),
            'استرداد مشتريات ملغاة - فاتورة ' || coalesce(new.invoice_number, new.id::text)
          );
        end if;
      end if;

      new.cancelled_at := now();
      return new;
    end if;

    raise exception
      'Invalid purchase status transition: % -> %', old.status, new.status
      using errcode = 'check_violation';
  end if;

  -- منع التعديل على الفواتير المؤكدة
  if old.status <> 'draft' then
    if (new.subtotal      is distinct from old.subtotal)
       or (new.discount      is distinct from old.discount)
       or (new.tax_amount    is distinct from old.tax_amount)
       or (new.total         is distinct from old.total)
       or (new.branch_id     is distinct from old.branch_id)
       or (new.supplier_id   is distinct from old.supplier_id)
       or (new.purchase_date is distinct from old.purchase_date)
       or (new.invoice_number is distinct from old.invoice_number)
    then
      raise exception
        'Cannot modify a % purchase except notes', old.status
        using errcode = 'check_violation';
    end if;
    return new;
  end if;

  new.total := new.subtotal - new.discount + new.tax_amount;
  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.apply_sale_balance_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_delta numeric(15,4);
begin
  if new.customer_id is null then
    return new;
  end if;

  -- A sale that is born confirmed: the app inserts the invoice, then confirms
  -- it, but nothing stops a sale from being written straight in as confirmed
  -- (an import, a fix, a future code path). That case used to add nothing.
  if tg_op = 'INSERT' then
    if new.status = 'confirmed' then
      v_delta := new.total - new.paid_amount;
      if v_delta <> 0 then
        update public.customers
           set balance = balance + v_delta
         where id = new.customer_id
           and company_id = new.company_id;
      end if;
    end if;
    return new;
  end if;

  if old.status = 'draft' and new.status = 'confirmed' then
    v_delta := new.total - new.paid_amount;
    if v_delta <> 0 then
      update public.customers
         set balance = balance + v_delta
       where id = new.customer_id
         and company_id = new.company_id;
    end if;
  elsif old.status = 'confirmed' and new.status = 'cancelled' then
    v_delta := old.total - old.paid_amount;
    if v_delta <> 0 then
      update public.customers
         set balance = balance - v_delta
       where id = old.customer_id
         and company_id = old.company_id;
    end if;
  elsif old.status = 'confirmed' and new.status = 'confirmed'
        and new.paid_amount is distinct from old.paid_amount then
    -- The paid amount of a confirmed invoice was edited (the app writes
    -- paid_amount directly). What is owed moves by the opposite amount: paying
    -- more lowers the balance, correcting a payment back up raises it.
    v_delta := old.paid_amount - new.paid_amount;
    if v_delta <> 0 then
      update public.customers
         set balance = balance + v_delta
       where id = new.customer_id
         and company_id = new.company_id;
    end if;
  end if;

  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.apply_sale_return_balance_on_insert()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if new.customer_id is null then
    return new;
  end if;

  if new.status = 'confirmed'
     and new.refund_method = 'credit_note'
     and new.total > 0 then
    update public.customers
       set balance = balance - new.total
     where id = new.customer_id
       and company_id = new.company_id;
  end if;

  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.apply_sale_return_status_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_item           record;
  v_sale_status    text;
  v_factor         numeric;
  v_paid           numeric(15,4);
  v_refunded       numeric(15,4);
  v_available      numeric(15,4);
  v_cash           numeric(15,4) := 0;
  v_credit         numeric(15,4) := 0;
  v_unit_cost      numeric(15,4);
begin
  if old.status = 'cancelled' then
    raise exception 'Cannot modify a cancelled return'
      using errcode = '23514';
  end if;

  if old.status = 'draft' and new.status = 'confirmed' then
    if not exists (
      select 1 from public.sale_return_items where return_id = new.id
    ) then
      raise exception 'Cannot confirm a return without items'
        using errcode = '23514';
    end if;

    if new.refund_method = 'credit_note' and new.customer_id is null then
      raise exception 'credit_note refund requires a customer'
        using errcode = '23514';
    end if;

    -- A return with no invoice has nothing to pay money out of and no invoice
    -- to measure it against: it always lands on a customer's balance, so a
    -- customer is required.
    if new.sale_id is null and new.customer_id is null then
      raise exception 'standalone return requires a customer'
        using errcode = '23514',
              hint = 'اختر عميلًا للمرتجع المستقل.';
    end if;

    if new.sale_id is not null then
      select status into v_sale_status
        from public.sales
       where id = new.sale_id
         and company_id = new.company_id;

      if v_sale_status != 'confirmed' then
        raise exception 'Cannot confirm a return for a non-confirmed sale'
          using errcode = '23514';
      end if;
    end if;

    -- ------------------------------------------------------------------
    -- The split: cash up to what was collected, the rest as credit
    -- ------------------------------------------------------------------
    if new.refund_method in ('cash', 'card') then
      if new.sale_id is not null then
        select coalesce(s.paid_amount, 0)
          into v_paid
          from public.sales s
         where s.id = new.sale_id
           and s.company_id = new.company_id;

        select coalesce(sum(r.cash_refund_amount), 0)
          into v_refunded
          from public.sale_returns r
         where r.sale_id = new.sale_id
           and r.company_id = new.company_id
           and r.status = 'confirmed'
           and r.refund_method in ('cash', 'card')
           and r.id <> new.id;

        v_available := greatest(coalesce(v_paid, 0) - coalesce(v_refunded, 0), 0);
        v_cash := least(coalesce(new.total, 0), v_available);
        v_credit := coalesce(new.total, 0) - v_cash;

        if v_credit > 0 and new.customer_id is null then
          raise exception
            'refund exceeds the amount collected on the invoice (collected %, already refunded %, this return %) and the return has no customer',
            coalesce(v_paid, 0), coalesce(v_refunded, 0), coalesce(new.total, 0)
            using errcode = '23514',
                  hint = 'Register a customer on the invoice so the rest can be credited, or reduce the returned quantity.';
        end if;
      else
        raise exception
          'a standalone return is credited to the customer balance only'
          using errcode = '23514',
                hint = 'المرتجع بدون فاتورة يُضاف رصيدًا فقط.';
      end if;
    elsif new.refund_method = 'credit_note' then
      -- "خصم من الرصيد", which is the only refund a standalone return may
      -- take (the cash and card branch above refuses those).
      v_cash := 0;
      v_credit := coalesce(new.total, 0);
    else
      -- "بدون استرداد": goods come back, no money and no credit move.
      v_cash := 0;
      v_credit := 0;
    end if;

    new.cash_refund_amount := v_cash;
    new.credit_amount := v_credit;

    -- ------------------------------------------------------------------
    -- Stock comes back at the cost it left with
    -- ------------------------------------------------------------------
    for v_item in
      select product_id, unit_id, quantity
        from public.sale_return_items
       where return_id = new.id
    loop
      v_factor := public.unit_conversion_factor(
        v_item.product_id, v_item.unit_id
      );

      v_unit_cost := null;

      -- The weighted cost the goods left with on the original invoice, so the
      -- profit report reverses the same cost it charged.
      if new.sale_id is not null then
        select case
                 when sum(abs(sm.quantity)) > 0
                 then sum(abs(sm.quantity) * coalesce(sm.unit_cost, 0))
                      / sum(abs(sm.quantity))
                 else null
               end
          into v_unit_cost
          from public.stock_movements sm
         where sm.reference_type = 'sale'
           and sm.reference_id = new.sale_id
           and sm.movement_type = 'sale_out'
           and sm.product_id = v_item.product_id;
      end if;

      insert into public.stock_movements (
        company_id, branch_id, product_id, unit_id,
        movement_type, quantity, unit_cost,
        reference_type, reference_id, created_by
      ) values (
        new.company_id, new.branch_id, v_item.product_id, v_item.unit_id,
        'return_in', v_item.quantity * v_factor, v_unit_cost,
        'sale_return', new.id, new.created_by
      );
    end loop;

    -- Only the credited part touches the balance: the cash part already left
    -- the drawer and does not reduce what the customer owes.
    if v_credit > 0 and new.customer_id is not null then
      update public.customers
         set balance = balance - v_credit
       where id = new.customer_id
         and company_id = new.company_id;
    end if;

    new.confirmed_at := coalesce(new.confirmed_at, now());
  end if;

  if old.status = 'confirmed' and new.status = 'cancelled' then
    for v_item in
      select product_id, unit_id, quantity
        from public.sale_return_items
       where return_id = new.id
    loop
      v_factor := public.unit_conversion_factor(
        v_item.product_id, v_item.unit_id
      );

      -- Negative: taking stock back out when the return is cancelled.
      insert into public.stock_movements (
        company_id, branch_id, product_id, unit_id,
        movement_type, quantity,
        reference_type, reference_id, created_by
      ) values (
        new.company_id, new.branch_id, v_item.product_id, v_item.unit_id,
        'sale_out', -(v_item.quantity * v_factor),
        'sale_return_cancel', new.id, new.created_by
      );
    end loop;

    -- The cash part is reversed by trg_cash_reverse_return_cancel; the credited
    -- part goes back on the balance here.
    if coalesce(old.credit_amount, 0) > 0 and old.customer_id is not null then
      update public.customers
         set balance = balance + old.credit_amount
       where id = old.customer_id
         and company_id = old.company_id;
    end if;

    new.cancelled_at := coalesce(new.cancelled_at, now());
  end if;

  if old.status = 'confirmed' and new.status = 'confirmed' then
    if new.total != old.total
       or new.sale_id != old.sale_id
       or new.branch_id != old.branch_id
       or new.refund_method != old.refund_method
       or new.customer_id is distinct from old.customer_id
    then
      raise exception 'Cannot modify a confirmed return except notes'
        using errcode = '23514';
    end if;
  end if;

  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.apply_sale_status_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_item      record;
  v_has_items boolean;
  v_factor    numeric;
  v_unit_cost numeric;
begin
  if new.status <> old.status then
    if old.status = 'draft' and new.status = 'confirmed' then
      select exists (select 1 from public.sale_items where sale_id = old.id) into v_has_items;
      if not v_has_items then
        raise exception 'Cannot confirm sale % without items', old.id using errcode = 'check_violation';
      end if;
      for v_item in select product_id, quantity, unit_price, unit_id from public.sale_items where sale_id = old.id loop
        v_factor := public.unit_conversion_factor(v_item.product_id, v_item.unit_id);
        select coalesce(ib.average_cost, p.cost_price, 0) into v_unit_cost
          from public.products p
          left join public.inventory_balances ib on ib.product_id = p.id and ib.branch_id = new.branch_id
         where p.id = v_item.product_id;
        if v_unit_cost is null then v_unit_cost := 0; end if;
        insert into public.stock_movements (company_id, branch_id, product_id, movement_type, quantity, unit_cost, reference_type, reference_id, created_by)
        values (new.company_id, new.branch_id, v_item.product_id, 'sale_out', -(v_item.quantity * v_factor), v_unit_cost, 'sale', new.id, auth.uid());
      end loop;
      new.confirmed_at := now();
      new.cancelled_at := null;
    elsif old.status = 'draft' and new.status = 'cancelled' then
      new.cancelled_at := now();
    elsif old.status = 'confirmed' and new.status = 'cancelled' then
      for v_item in select product_id, quantity, unit_price, unit_id from public.sale_items where sale_id = old.id loop
        v_factor := public.unit_conversion_factor(v_item.product_id, v_item.unit_id);
        select coalesce(ib.average_cost, p.cost_price, 0) into v_unit_cost
          from public.products p
          left join public.inventory_balances ib on ib.product_id = p.id and ib.branch_id = new.branch_id
         where p.id = v_item.product_id;
        if v_unit_cost is null then v_unit_cost := 0; end if;
        insert into public.stock_movements (company_id, branch_id, product_id, movement_type, quantity, unit_cost, reference_type, reference_id, created_by)
        values (new.company_id, new.branch_id, v_item.product_id, 'return_in', v_item.quantity * v_factor, v_unit_cost, 'sale', new.id, auth.uid());
      end loop;
      new.cancelled_at := now();
    else
      raise exception 'Invalid sale status transition: % -> %', old.status, new.status using errcode = 'check_violation';
    end if;
  else
    if old.status = 'draft' then
      new.total := new.subtotal - new.discount + new.tax_amount;
    elsif old.status = 'confirmed' then
      -- النسخة الأصلية: تمنع أي تعديل بعد التأكيد
      if (new.subtotal        is distinct from old.subtotal)
         or (new.discount      is distinct from old.discount)
         or (new.tax_amount    is distinct from old.tax_amount)
         or (new.total         is distinct from old.total)
         or (new.paid_amount   is distinct from old.paid_amount)
         or (new.branch_id     is distinct from old.branch_id)
         or (new.customer_id   is distinct from old.customer_id)
         or (new.sale_date     is distinct from old.sale_date)
         or (new.invoice_number is distinct from old.invoice_number)
      then
        raise exception 'Cannot modify a % sale except notes', old.status using errcode = 'check_violation';
      end if;
    else
      if (new.subtotal        is distinct from old.subtotal)
         or (new.discount      is distinct from old.discount)
         or (new.tax_amount    is distinct from old.tax_amount)
         or (new.total         is distinct from old.total)
         or (new.paid_amount   is distinct from old.paid_amount)
         or (new.branch_id     is distinct from old.branch_id)
         or (new.customer_id   is distinct from old.customer_id)
         or (new.sale_date     is distinct from old.sale_date)
         or (new.invoice_number is distinct from old.invoice_number)
      then
        raise exception 'Cannot modify a % sale except notes', old.status using errcode = 'check_violation';
      end if;
    end if;
  end if;

  if new.paid_amount <= 0 then
    new.payment_status := 'unpaid';
  elsif new.paid_amount >= new.total then
    new.payment_status := 'paid';
  else
    new.payment_status := 'partial';
  end if;

  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.apply_stock_delta(p_product_id uuid, p_unit_name text, p_delta numeric, p_reason text, p_reference_id uuid DEFAULT NULL::uuid, p_reference_type text DEFAULT NULL::text, p_notes text DEFAULT NULL::text, p_device_id text DEFAULT NULL::text)
 RETURNS TABLE(unit_id uuid, stock_before numeric, stock_after numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
    v_base RECORD;
    v_sold RECORD;
    v_factor NUMERIC;
    v_delta_base NUMERIC;
    v_before NUMERIC;
    v_after NUMERIC;
    v_tenant UUID;
BEGIN
    v_tenant := get_my_tenant_id();
    IF v_tenant IS NULL THEN RAISE EXCEPTION 'No tenant' USING errcode='P0001'; END IF;

    IF p_reason IN ('correction','adjustment','inventory') AND NOT is_my_admin() THEN
        RAISE EXCEPTION 'Only admins can perform % operations', p_reason USING errcode='P0003';
    END IF;

    SELECT id, factor, unit_name, is_base INTO v_sold
      FROM product_units
     WHERE product_id = p_product_id
       AND unit_name = p_unit_name
       AND tenant_id = v_tenant;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Unit not found: % / %', p_product_id, p_unit_name USING errcode='P0001';
    END IF;

    v_factor := CASE WHEN v_sold.is_base THEN 1 ELSE COALESCE(v_sold.factor, 1) END;
    v_delta_base := p_delta * v_factor;

    SELECT id, stock INTO v_base
      FROM product_units
     WHERE product_id = p_product_id AND is_base = TRUE AND tenant_id = v_tenant
     FOR UPDATE;

    IF NOT FOUND THEN
        SELECT id, stock INTO v_base
          FROM product_units
         WHERE product_id = p_product_id AND tenant_id = v_tenant
         ORDER BY created_at LIMIT 1
         FOR UPDATE;
    END IF;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'No units for product %', p_product_id USING errcode='P0001';
    END IF;

    v_before := COALESCE(v_base.stock, 0);
    v_after  := v_before + v_delta_base;

    IF v_after < 0 THEN
        RAISE EXCEPTION 'Insufficient stock for % (%): have %, need %',
            p_product_id, p_unit_name, v_before, ABS(v_delta_base)
            USING errcode='P0002';
    END IF;

    UPDATE product_units
       SET stock = v_after, updated_at = NOW()
     WHERE id = v_base.id;

    INSERT INTO stock_movements (
        tenant_id, product_id, unit_id, unit_name,
        delta, stock_before, stock_after,
        reason, reference_type, reference_id,
        user_id, device_id, notes
    ) VALUES (
        v_tenant, p_product_id, v_sold.id, p_unit_name,
        v_delta_base, v_before, v_after,
        p_reason, p_reference_type, p_reference_id,
        auth.uid(), p_device_id, p_notes
    );

    RETURN QUERY SELECT v_sold.id, v_before, v_after;
END;
$function$
;
CREATE OR REPLACE FUNCTION public.apply_stock_movement()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_qty      numeric(15,4);
  v_avg      numeric(15,4);
  v_new_qty  numeric(15,4);
  v_new_avg  numeric(15,4);
  v_in_cost  numeric(15,4);
  v_is_rep   boolean := false;
  v_rep_id   uuid;
  v_rep_wh   uuid;
  v_avail    numeric;
  v_prod_cost numeric(15,4);
  v_src_branch uuid;
  v_src_avg    numeric(15,4);
begin
  -- 0أ. التحويل بين الفروع: الحركة الواردة بتاخد متوسط تكلفة الفرع المصدر
  --     وقت التحويل، مش متوسط الفرع اللي البضاعة داخلة عليه. من غير كده
  --     التحويل بيمسح قيمة البضاعة من الشركة (أو بيخترع لها قيمة).
  --     لو متوسط المصدر صفر بناخد صفر: التحويل بينقل قيمة، مش بيصنعها.
  if new.movement_type = 'transfer_in' and new.unit_cost is null
     and new.reference_type = 'transfer' and new.reference_id is not null then

    select sm.branch_id into v_src_branch
      from public.stock_movements sm
     where sm.reference_type = 'transfer'
       and sm.reference_id = new.reference_id
       and sm.product_id    = new.product_id
       and sm.movement_type = 'transfer_out'
     order by sm.created_at, sm.id
     limit 1;

    if v_src_branch is not null then
      select average_cost into v_src_avg
        from public.inventory_balances
       where branch_id = v_src_branch and product_id = new.product_id;

      new.unit_cost := coalesce(v_src_avg, 0);
    end if;
  end if;

  -- 0ب. تكلفة الوحدة الواردة: لو الحركة جاية من غير unit_cost (زي تأكيد جرد
  --    افتتاحي)، بناخدها من سعر تكلفة المنتج. من غير كده متوسط التكلفة يفضل
  --    صفر على منتج جديد، فكل تقرير أرباح من أول جرد بيطلع غلط.
  --    بنملأها بس لما تكون موجبة (بضاعة داخلة) ولما سعر التكلفة أكبر من صفر،
  --    عشان الحركات الخارجة وسلوك الـcoalesce القديم يفضلوا زي ما هما.
  if new.unit_cost is null and new.quantity > 0 then
    select nullif(cost_price, 0) into v_prod_cost
      from public.products where id = new.product_id;
    if v_prod_cost is not null then
      new.unit_cost := v_prod_cost;
    end if;
  end if;

  -- 1. المبيعات والمرتجعات
  if new.reference_type in ('sale', 'sale_return') and new.reference_id is not null then
    if new.reference_type = 'sale' then
      select sales_rep_id into v_rep_id from public.sales where id = new.reference_id;
    else
      select sales_rep_id into v_rep_id from public.sale_returns where id = new.reference_id;
    end if;

    if v_rep_id is not null then
      select warehouse_id into v_rep_wh from public.sales_reps where id = v_rep_id;
      if v_rep_wh is not null then
        new.warehouse_id := v_rep_wh; -- توجيه الحركة لمخزن العهدة
      end if;
    end if;
  end if;

  -- 2. منع المساس بالمخزن الرئيسي إذا كانت الحركة من/إلى عهدة
  if new.warehouse_id is not null then
    select (kind = 'rep_custody') into v_is_rep from public.warehouses where id = new.warehouse_id;
    
    if coalesce(v_is_rep, false) then
      if new.quantity < 0 then
        select coalesce(quantity_on_hand, 0) into v_avail
        from public.warehouse_balances
        where warehouse_id = new.warehouse_id and product_id = new.product_id;

        if v_avail + new.quantity < 0 then
          raise exception 'Insufficient custody stock for product %: available %, attempted %',
            new.product_id, v_avail, abs(new.quantity) using errcode = 'check_violation';
        end if;
      end if;
      return new; -- لا نخصم من inventory_balances
    end if;
  end if;

  -- 3. الكود الأصلي للفروع العادية
  insert into public.inventory_balances (company_id, branch_id, product_id, quantity_on_hand, average_cost)
  values (new.company_id, new.branch_id, new.product_id, 0, 0)
  on conflict (branch_id, product_id) do nothing;

  select quantity_on_hand, average_cost into v_qty, v_avg
    from public.inventory_balances where branch_id = new.branch_id and product_id = new.product_id for update;

  if new.quantity < 0 then
    v_new_qty := v_qty + new.quantity;
    if v_new_qty < 0 then
      raise exception 'Insufficient stock for branch %, product %: current %, attempted %', new.branch_id, new.product_id, v_qty, new.quantity using errcode = 'check_violation';
    end if;
    v_new_avg := v_avg;
  else
    v_in_cost := coalesce(new.unit_cost, nullif(v_avg, 0), 0);
    v_new_qty := v_qty + new.quantity;
    if v_new_qty = 0 then v_new_avg := 0; else v_new_avg := (v_qty * v_avg + new.quantity * v_in_cost) / v_new_qty; end if;
  end if;

  update public.inventory_balances
     set quantity_on_hand = v_new_qty, average_cost = v_new_avg, last_movement_at = now()
   where branch_id = new.branch_id and product_id = new.product_id;

  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.assign_sale_invoice_number()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if new.invoice_number is null and new.status = 'confirmed' then
    new.invoice_number := public.next_sale_invoice_number(new.company_id);
  end if;
  return new;
end;
$function$
;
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
$function$
;
CREATE OR REPLACE FUNCTION public.audit_log_insert(p_actor_user_id uuid, p_action text, p_entity_type text, p_entity_id uuid, p_entity_label text DEFAULT NULL::text, p_reason text DEFAULT NULL::text, p_before jsonb DEFAULT NULL::jsonb, p_after jsonb DEFAULT NULL::jsonb, p_metadata jsonb DEFAULT NULL::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_id          uuid;
  v_actor_email text;
BEGIN
  IF p_action IS NULL OR length(trim(p_action)) = 0 THEN
    RAISE EXCEPTION 'audit_log_insert: p_action is required'
      USING ERRCODE = '22023';
  END IF;

  IF p_actor_user_id IS NOT NULL THEN
    SELECT u.email INTO v_actor_email
      FROM auth.users u
     WHERE u.id = p_actor_user_id;
  END IF;

  INSERT INTO public.audit_logs (
    actor_user_id, actor_email, action,
    entity_type, entity_id, entity_label, reason,
    before_state, after_state, metadata
  ) VALUES (
    p_actor_user_id, v_actor_email, p_action,
    p_entity_type, p_entity_id, p_entity_label, p_reason,
    p_before, p_after, p_metadata
  )
  RETURNING id INTO v_id;

  RETURN v_id;
END;
$function$
;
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
    $function$
;
CREATE OR REPLACE FUNCTION public.block_purchase_delete()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  raise exception
    'Purchases cannot be deleted; set status = cancelled instead'
    using errcode = 'check_violation';
end;
$function$
;
CREATE OR REPLACE FUNCTION public.block_sale_delete()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  raise exception
    'Sales cannot be deleted; set status = cancelled instead'
    using errcode = 'check_violation';
end;
$function$
;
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
$function$
;
CREATE OR REPLACE FUNCTION public.cancel_stock_count_session(p_session_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_company_id uuid;
  v_status     text;
begin
  select company_id, status
    into v_company_id, v_status
  from public.stock_count_sessions
  where id = p_session_id;

  if v_company_id is null then
    raise exception 'Not found: stock_count_session %', p_session_id
      using errcode = 'P0002';
  end if;

  if public.is_company_member(v_company_id) is distinct from true then
    raise exception 'Permission denied: not a member'
      using errcode = '42501';
  end if;

  if public.has_permission(v_company_id, 'inventory.adjust') is distinct from true then
    raise exception 'Permission denied: inventory.adjust'
      using errcode = '42501';
  end if;

  if v_status <> 'draft' then
    raise exception 'Validation failed: session is %, not draft', v_status
      using errcode = '22023';
  end if;

  update public.stock_count_sessions
  set status = 'cancelled',
      cancelled_at = now(),
      updated_at = now()
  where id = p_session_id;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.cash_category_id(p_company_id uuid, p_name text)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select id
    from public.cash_categories
   where company_id = p_company_id
     and name       = p_name
   limit 1;
$function$
;
CREATE OR REPLACE FUNCTION public.cash_default_account_id(p_company_id uuid, p_type text)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select id
    from public.cash_accounts
   where company_id = p_company_id
     and type       = p_type
     and is_active  = true
   order by created_at
   limit 1;
$function$
;
CREATE OR REPLACE FUNCTION public.cash_method_to_account_type(p_method text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case
    when p_method in ('card', 'credit_card') then 'card'
    when p_method = 'bank_transfer' then 'bank'
    when p_method = 'instapay' then 'instapay'
    else 'cash'
  end;
$function$
;
CREATE OR REPLACE FUNCTION public.cash_open_shift_id(p_company_id uuid, p_user_id uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select s.id
    from public.shifts s
   where s.company_id = p_company_id
     and s.user_id = p_user_id
     and s.status = 'open'
   order by s.opened_at desc
   limit 1;
$function$
;
CREATE OR REPLACE FUNCTION public.cash_record_sale_payment(p_company_id uuid, p_sale_id uuid, p_sale_payment_id uuid, p_amount numeric, p_method text, p_created_by uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_type          text;
  v_account_id    uuid;
  v_category_id   uuid;
  v_category_name text;
begin
  -- Already recorded for this leg: nothing to do.
  if exists (
    select 1 from public.cash_transactions
     where sale_payment_id = p_sale_payment_id
  ) then
    return;
  end if;

  v_type := public.cash_method_to_account_type(p_method);

  v_account_id := public.cash_default_account_id(p_company_id, v_type);
  if v_account_id is null then
    v_account_id := public.cash_default_account_id(p_company_id, 'cash');
  end if;
  if v_account_id is null then
    -- No cash account at all — skip silently, exactly as the old trigger did.
    return;
  end if;

  v_category_name := case
    when v_type = 'cash' then 'بيع نقدي'
    else 'بيع بطاقة'
  end;
  v_category_id := public.cash_category_id(p_company_id, v_category_name);

  insert into public.cash_transactions (
    company_id,
    account_id,
    category_id,
    direction,
    amount,
    source_type,
    source_id,
    reference,
    recorded_by,
    sale_payment_id
  ) values (
    p_company_id,
    v_account_id,
    v_category_id,
    'in',
    p_amount,
    'sale',
    p_sale_id,
    'دفعة من بيع',
    coalesce(p_created_by, auth.uid()),
    p_sale_payment_id
  );
end;
$function$
;
CREATE OR REPLACE FUNCTION public.cash_reverse_source(p_company_id uuid, p_source_type text, p_source_id uuid, p_reference text, p_actor uuid)
 RETURNS numeric
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row       record;
  v_new_id    uuid;
  v_total     numeric(15,4) := 0;
  v_direction text;
  v_category  uuid;
  v_actor     uuid := coalesce(p_actor, auth.uid());
  v_shift_id  uuid;
begin
  for v_row in
    select id, company_id, account_id, category_id, direction, amount,
           reference, transaction_date
      from public.cash_transactions
     where company_id  = p_company_id
       and source_type = p_source_type
       and source_id   = p_source_id
       and reversed_by is null
       and reversal_of is null
     order by transaction_date, created_at, id
  loop
    -- The shift the person cancelling has open right now. Refused when there
    -- is none, with the same signal a sale gets, so the app shows the same
    -- «افتح وردية» message.
    if v_shift_id is null then
      v_shift_id := public.cash_open_shift_id(p_company_id, v_actor);
    end if;
    if v_shift_id is null then
      raise exception using
        errcode = 'P0001',
        message = 'shift_required',
        detail  = 'A cancellation was refused because the person cancelling has no open shift.',
        hint    = 'Open a shift first, then cancel the invoice.';
    end if;

    v_direction := case when v_row.direction = 'in' then 'out' else 'in' end;

    -- Say what the movement is, not what it undoes.
    v_category := public.cash_category_id(p_company_id, 'استرداد نقدي');
    if v_category is null then
      v_category := v_row.category_id;
    end if;

    insert into public.cash_transactions (
      company_id, account_id, category_id, direction, amount,
      source_type, source_id, reference, notes, recorded_by,
      reversal_of, transaction_date, shift_id
    ) values (
      v_row.company_id,
      v_row.account_id,
      v_category,
      v_direction,
      v_row.amount,
      p_source_type,
      p_source_id,
      p_reference,
      'عكس الحركة: ' || coalesce(v_row.reference, ''),
      v_actor,
      v_row.id,
      now(),
      v_shift_id
    )
    returning id into v_new_id;

    update public.cash_transactions
       set reversed_by = v_new_id
     where id = v_row.id;

    v_total := v_total + v_row.amount;
  end loop;

  return v_total;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.check_product_unit_not_base()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_default_unit_id uuid;
begin
  select default_unit_id into v_default_unit_id
    from public.products
   where id = new.product_id;

  if v_default_unit_id is null then
    return new;
  end if;

  if v_default_unit_id = new.unit_id then
    raise exception
      'The base unit of product % cannot also appear in product_units.',
      new.product_id
      using errcode = 'check_violation';
  end if;

  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.clear_rep_target(p_company_id uuid, p_sales_rep_id uuid, p_kind text, p_effective_from date DEFAULT NULL::date)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_from date := date_trunc('month', coalesce(p_effective_from, current_date))::date;
begin
  if not public.has_company_role(p_company_id, array['owner', 'admin', 'manager']) then
    raise exception 'Permission denied: only an owner, admin or manager can clear a target'
      using errcode = '42501';
  end if;

  if v_from < date_trunc('month', current_date)::date then
    raise exception 'A closed month cannot be changed (% < %)', v_from, date_trunc('month', current_date)::date
      using errcode = '22023';
  end if;

  delete from public.rep_target_settings
  where company_id = p_company_id
    and sales_rep_id is not distinct from p_sales_rep_id
    and kind = p_kind
    and effective_from = v_from;

  return found;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.close_shift_with_count(p_shift_id uuid, p_counted_cash numeric, p_notes text DEFAULT NULL::text)
 RETURNS shifts
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_shift    public.shifts;
  v_movement numeric;
  v_expected numeric;
begin
  select * into v_shift from public.shifts where id = p_shift_id for update;

  if v_shift.id is null then
    raise exception using errcode = 'P0001', message = 'shift_not_found';
  end if;

  if v_shift.status <> 'open' then
    raise exception using errcode = 'P0001', message = 'shift_already_closed';
  end if;

  if p_counted_cash is null or p_counted_cash < 0 then
    raise exception using errcode = 'P0001', message = 'counted_cash_required';
  end if;

  select coalesce(sum(case when ct.direction = 'in' then ct.amount else -ct.amount end), 0)
    into v_movement
    from public.cash_transactions ct
   where ct.shift_id = p_shift_id;

  v_expected := coalesce(v_shift.opening_float, v_shift.opening_balance, 0) + v_movement;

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
$function$
;
CREATE OR REPLACE FUNCTION public.company_backup_export(p_company_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_is_owner   boolean;
  v_name       text;
  v_mode       text := 'single-statement';
  v_fallback   text := null;
  v_tables     text[] := array[]::text[];
  v_counts     text[] := array[]::text[];
  v_fp         text[] := array[]::text[];
  v_fp_keys    text[] := array[]::text[];
  v_fp_sql     text[] := array[]::text[];
  v_names      text[] := array[]::text[];
  v_tenants    text[] := array[]::text[];
  v_orders     text[] := array[]::text[];
  v_skipped    jsonb  := '{}'::jsonb;
  v_gaps       jsonb  := '{}'::jsonb;
  v_rec        record;
  v_tenant     text;
  v_order      text;
  v_tbl        regclass;
  v_result     jsonb;
  v_payload    jsonb;
  v_counts_obj jsonb;
  v_fp_obj     jsonb;
  v_one        jsonb;
  v_n          bigint;
  v_i          integer;
begin
  if not public.has_company_role(p_company_id, array['owner', 'admin']) then
    raise exception 'only an owner or admin can export a company backup'
      using errcode = '42501';
  end if;

  v_is_owner := public.has_company_role(p_company_id, array['owner']);

  select c.name into v_name from public.companies c where c.id = p_company_id;
  if v_name is null then
    raise exception 'company not found' using errcode = '22023';
  end if;

  -- Build one select per source table. Every column name is checked against the
  -- real table first: this database has drifted from the migrations, and a
  -- column the registry names may simply not exist here.
  for v_rec in
    select r.table_name, r.role, r.role_gate, r.tenant_column, r.order_by, r.reason
      from public.backup_registry r
     order by r.table_name
  loop
    if v_rec.role <> 'source' then
      v_skipped := v_skipped || jsonb_build_object(
        v_rec.table_name, coalesce(v_rec.reason, v_rec.role));
      continue;
    end if;

    if v_rec.role_gate = 'owner' and not v_is_owner then
      v_gaps := v_gaps || jsonb_build_object(v_rec.table_name, 'owner only');
      continue;
    end if;

    v_tbl := to_regclass('public.' || quote_ident(v_rec.table_name));
    if v_tbl is null then
      v_gaps := v_gaps || jsonb_build_object(
        v_rec.table_name, 'table not present in this database');
      continue;
    end if;

    -- The tenant column comes from the registry, and is only used if the table
    -- really has it.
    v_tenant := coalesce(v_rec.tenant_column, 'company_id');
    if not exists (
      select 1
        from information_schema.columns c
       where c.table_schema = 'public'
         and c.table_name = v_rec.table_name
         and c.column_name = v_tenant
    ) then
      v_gaps := v_gaps || jsonb_build_object(
        v_rec.table_name, format('no %s column', v_tenant));
      continue;
    end if;

    -- Ordering, in order of preference: the column the registry names if the
    -- table has it, else the table's single-column primary key, else the row
    -- itself. Nothing here assumes an `id` column.
    v_order := null;
    if v_rec.order_by is not null and exists (
      select 1
        from information_schema.columns c
       where c.table_schema = 'public'
         and c.table_name = v_rec.table_name
         and c.column_name = v_rec.order_by
    ) then
      v_order := format(' order by t.%I', v_rec.order_by);
    else
      select format(' order by t.%I', a.attname)
        into v_order
        from pg_index i
        join pg_attribute a
          on a.attrelid = i.indrelid
         and a.attnum = any (i.indkey)
       where i.indrelid = v_tbl
         and i.indisprimary
         and i.indnkeyatts = 1
       limit 1;

      if v_order is null then
        v_order := ' order by to_jsonb(t)::text';
      end if;
    end if;

    v_names   := v_names || v_rec.table_name;
    v_tenants := v_tenants || v_tenant;
    v_orders  := v_orders || v_order;

    v_tables := v_tables || format(
      '%L, coalesce((select jsonb_agg(to_jsonb(t)%s) from public.%I t where t.%I = $1), ''[]''::jsonb)',
      v_rec.table_name, v_order, v_rec.table_name, v_tenant);

    v_counts := v_counts || format(
      '%L, (select count(*) from public.%I t where t.%I = $1)',
      v_rec.table_name, v_rec.table_name, v_tenant);
  end loop;

  -- Reconciliation anchors, computed from the source tables in the same
  -- statement as the payload, so a later import can be checked by
  -- recomputation instead of by trusting copied totals. Each anchor is built
  -- only when every column it sums is really there.
  if not exists (
    select 1
      from (values
        ('stock_movements', 'company_id'),
        ('stock_movements', 'quantity'),
        ('stock_movements', 'branch_id'),
        ('stock_movements', 'product_id')
      ) as need(t, c)
     where not exists (
       select 1 from information_schema.columns ic
        where ic.table_schema = 'public'
          and ic.table_name = need.t
          and ic.column_name = need.c)
  ) then
    v_fp_keys := v_fp_keys || 'stock_movements'::text;
    v_fp_sql  := v_fp_sql || ('select jsonb_build_object(''rows'', count(*), '
      '''quantity'', coalesce(sum(m.quantity), 0), '
      '''pairs'', count(distinct (m.branch_id, m.product_id)))
        from public.stock_movements m where m.company_id = $1')::text;
  end if;

  if not exists (
    select 1
      from (values
        ('sales', 'company_id'),
        ('sales', 'total'),
        ('sales', 'paid_amount')
      ) as need(t, c)
     where not exists (
       select 1 from information_schema.columns ic
        where ic.table_schema = 'public'
          and ic.table_name = need.t
          and ic.column_name = need.c)
  ) then
    v_fp_keys := v_fp_keys || 'sales'::text;
    v_fp_sql  := v_fp_sql || ('select jsonb_build_object(''rows'', count(*), '
      '''total'', coalesce(sum(s.total), 0), '
      '''paid'', coalesce(sum(s.paid_amount), 0))
        from public.sales s where s.company_id = $1')::text;
  end if;

  if not exists (
    select 1
      from (values
        ('customers', 'company_id'),
        ('customers', 'balance')
      ) as need(t, c)
     where not exists (
       select 1 from information_schema.columns ic
        where ic.table_schema = 'public'
          and ic.table_name = need.t
          and ic.column_name = need.c)
  ) then
    v_fp_keys := v_fp_keys || 'customers'::text;
    v_fp_sql  := v_fp_sql || ('select jsonb_build_object(''rows'', count(*), '
      '''balance'', coalesce(sum(c.balance), 0))
        from public.customers c where c.company_id = $1')::text;
  end if;

  for v_i in 1 .. coalesce(array_length(v_fp_keys, 1), 0) loop
    v_fp := v_fp || format('%L, (%s)', v_fp_keys[v_i], v_fp_sql[v_i]);
  end loop;

  -- One statement, one snapshot: the payload, the counts and the anchors all
  -- come from the same point in time.
  begin
    execute format(
      'select jsonb_build_object('
        '''tables'', jsonb_build_object(%s), '
        '''row_counts'', jsonb_build_object(%s), '
        '''fingerprint'', jsonb_build_object(%s))',
      array_to_string(v_tables, ', '),
      array_to_string(v_counts, ', '),
      array_to_string(v_fp, ', '))
      into v_result
      using p_company_id;

    v_payload    := v_result -> 'tables';
    v_counts_obj := v_result -> 'row_counts';
    v_fp_obj     := v_result -> 'fingerprint';
  exception when others then
    -- One drifted table must not cost the owner the whole backup. Read the
    -- tables one at a time instead, leave out the ones that fail, and say in
    -- the manifest that this is not a single snapshot.
    v_mode     := 'per-table-fallback';
    v_fallback := SQLERRM;
    v_payload    := '{}'::jsonb;
    v_counts_obj := '{}'::jsonb;
    v_fp_obj     := '{}'::jsonb;

    for v_i in 1 .. coalesce(array_length(v_names, 1), 0) loop
      begin
        execute format(
          'select coalesce((select jsonb_agg(to_jsonb(t)%s) from public.%I t where t.%I = $1), ''[]''::jsonb)',
          v_orders[v_i], v_names[v_i], v_tenants[v_i])
          into v_one
          using p_company_id;

        execute format(
          'select count(*) from public.%I t where t.%I = $1',
          v_names[v_i], v_tenants[v_i])
          into v_n
          using p_company_id;

        v_payload    := v_payload || jsonb_build_object(v_names[v_i], v_one);
        v_counts_obj := v_counts_obj || jsonb_build_object(v_names[v_i], v_n);
      exception when others then
        v_gaps := v_gaps || jsonb_build_object(v_names[v_i], SQLERRM);
      end;
    end loop;

    for v_i in 1 .. coalesce(array_length(v_fp_keys, 1), 0) loop
      begin
        execute v_fp_sql[v_i] into v_one using p_company_id;
        v_fp_obj := v_fp_obj || jsonb_build_object(v_fp_keys[v_i], v_one);
      exception when others then
        v_fp_obj := v_fp_obj;
      end;
    end loop;
  end;

  return jsonb_build_object(
    'manifest', jsonb_build_object(
      'format_version', 1,
      'registry_version', (select coalesce(max(r.registry_version), 1)
                             from public.backup_registry r),
      'mode', v_mode,
      'fallback_reason', v_fallback,
      'company_id', p_company_id,
      'company_name', v_name,
      'exported_at', now(),
      'row_counts', v_counts_obj,
      'fingerprint', v_fp_obj,
      'skipped_tables', v_skipped,
      'gap_tables', v_gaps,
      'unregistered_tables', (
        select coalesce(jsonb_agg(x.table_name order by x.table_name), '[]'::jsonb)
          from (
            select distinct col.table_name
              from information_schema.columns col
             where col.table_schema = 'public'
               and col.column_name = 'company_id'
               and not exists (select 1 from public.backup_registry r
                                where r.table_name = col.table_name)
          ) x),
      'derived_columns', (
        select coalesce(jsonb_object_agg(r.table_name, to_jsonb(r.derived_columns)), '{}'::jsonb)
          from public.backup_registry r
         where cardinality(r.derived_columns) > 0)
    ),
    'tables', v_payload
  );
end;
$function$
;
CREATE OR REPLACE FUNCTION public.compute_purchase_item_line_total()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  new.line_total := new.quantity * new.unit_cost;
  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.compute_sale_item_line_total()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  new.line_total := new.quantity * new.unit_price;
  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.confirm_stock_count_session(p_session_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_company_id  uuid;
  v_branch_id   uuid;
  v_status      text;
  v_item        record;
  v_variance    numeric;
  v_movement    text;
  v_count       integer := 0;
  v_created_by  uuid := auth.uid();
begin
  -- ✅ الإصلاح: إضافة FOR UPDATE لقفل الصف ومنع التزامن
  select company_id, branch_id, status
    into v_company_id, v_branch_id, v_status
  from public.stock_count_sessions
  where id = p_session_id
  for update;

  if v_company_id is null then
    raise exception 'Not found: stock_count_session %', p_session_id
      using errcode = 'P0002';
  end if;

  if public.is_company_member(v_company_id) is distinct from true then
    raise exception 'Permission denied: not a member'
      using errcode = '42501';
  end if;

  if public.has_permission(v_company_id, 'inventory.adjust') is distinct from true then
    raise exception 'Permission denied: inventory.adjust'
      using errcode = '42501';
  end if;

  if v_status <> 'draft' then
    raise exception 'Validation failed: session is %, not draft', v_status
      using errcode = '22023';
  end if;

  for v_item in
    select
      sci.id,
      sci.product_id,
      sci.unit_id,
      sci.expected_quantity,
      sci.actual_quantity
    from public.stock_count_items sci
    where sci.session_id = p_session_id
      and sci.actual_quantity is not null
  loop
    v_variance := v_item.actual_quantity - v_item.expected_quantity;
    if v_variance = 0 then
      continue;
    end if;

    v_movement := case
      when v_variance > 0 then 'adjustment_in'
      else 'adjustment_out'
    end;

    insert into public.stock_movements (
      company_id, branch_id, product_id,
      movement_type, quantity, unit_id,
      reference_type, reference_id,
      notes, created_by
    ) values (
      v_company_id,
      v_branch_id,
      v_item.product_id,
      v_movement,
      v_variance,
      v_item.unit_id,
      'stock_count',
      p_session_id,
      'تسوية جرد',
      v_created_by
    );

    v_count := v_count + 1;
  end loop;

  update public.stock_count_sessions
  set status = 'confirmed',
      confirmed_at = now(),
      updated_at = now()
  where id = p_session_id;

  return v_count;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.create_admin_notification(p_title text, p_message text, p_type text, p_action_url text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
BEGIN
    INSERT INTO public.admin_notifications (title, message, type, action_url)
    VALUES (p_title, p_message, p_type, p_action_url);
END;
$function$
;
CREATE OR REPLACE FUNCTION public.create_default_company_settings()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  insert into public.company_settings (company_id)
  values (new.id)
  on conflict (company_id) do nothing;
  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.create_employee_user(p_employee_id uuid, p_login_code text, p_password text, p_role text DEFAULT 'cashier'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'extensions'
AS $function$
declare
  v_company_id uuid;
  v_full_name  text;
  v_email      text;
  v_user_id    uuid;
  v_member_id  uuid;
  v_code       text;
begin
  -- Validate role
  if p_role not in ('admin', 'manager', 'cashier', 'inventory_clerk') then
    raise exception 'دور غير صالح: %', p_role using errcode = '22023';
  end if;

  -- Normalize code
  v_code := lower(trim(p_login_code));

  -- Find the employee
  select company_id, full_name
    into v_company_id, v_full_name
    from public.employees
   where id = p_employee_id;

  if v_company_id is null then
    raise exception 'الموظف غير موجود' using errcode = '22023';
  end if;

  -- Authorize: caller must be owner or admin of that company
  if not public.has_company_role(
    v_company_id, array['owner', 'admin']
  ) then
    raise exception 'ليس لديك صلاحية لإنشاء حساب لهذا الموظف'
      using errcode = '42501';
  end if;

  -- Reject if the employee already has an account
  if exists (
    select 1 from public.employees
     where id = p_employee_id
       and company_member_id is not null
  ) then
    raise exception 'هذا الموظف لديه حساب بالفعل' using errcode = '23505';
  end if;

  -- Validate code format
  if v_code !~ '^[a-z0-9_-]{3,30}$' then
    raise exception 'الكود يجب أن يكون 3-30 حرف (a-z، 0-9، _، -)'
      using errcode = '22023';
  end if;

  -- Validate password
  if char_length(p_password) < 6 then
    raise exception 'كلمة السر قصيرة جدًا (6 أحرف على الأقل)'
      using errcode = '22023';
  end if;

  v_email := v_code || '@hesaby.local';

  -- Reject if the code is already taken system-wide
  if exists (select 1 from auth.users where lower(email) = v_email) then
    raise exception 'الكود "%" مستخدم بالفعل. اختر كودًا آخر.', p_login_code
      using errcode = '23505';
  end if;

  -- ---- Create auth.users ----
  v_user_id := gen_random_uuid();

  insert into auth.users (
    id,
    instance_id,
    aud,
    role,
    email,
    encrypted_password,
    email_confirmed_at,
    raw_app_meta_data,
    raw_user_meta_data,
    created_at,
    updated_at,
    confirmation_token,
    email_change,
    email_change_token_new,
    recovery_token
  ) values (
    v_user_id,
    '00000000-0000-0000-0000-000000000000',
    'authenticated',
    'authenticated',
    v_email,
    crypt(p_password, gen_salt('bf')),
    now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    jsonb_build_object('full_name', v_full_name, 'login_code', v_code),
    now(),
    now(),
    '',
    '',
    '',
    ''
  );

  -- ---- Create auth.identities ----
  insert into auth.identities (
    id,
    user_id,
    provider_id,
    identity_data,
    provider,
    last_sign_in_at,
    created_at,
    updated_at
  ) values (
    gen_random_uuid(),
    v_user_id,
    v_user_id::text,
    jsonb_build_object(
      'sub', v_user_id::text,
      'email', v_email,
      'email_verified', true
    ),
    'email',
    now(),
    now(),
    now()
  );

  -- ---- Add company_member ----
  insert into public.company_members (
    company_id, user_id, role, is_active
  ) values (
    v_company_id, v_user_id, p_role, true
  )
  returning id into v_member_id;

  -- ---- Link employee ----
  update public.employees
     set company_member_id = v_member_id,
         login_code        = v_code
   where id = p_employee_id;

  return jsonb_build_object(
    'success', true,
    'user_id', v_user_id,
    'member_id', v_member_id,
    'login_code', v_code
  );
end;
$function$
;
CREATE OR REPLACE FUNCTION public.create_invoice_atomic(p_invoice jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
    v_tenant UUID;
    v_invoice_id UUID;
    v_idempotency TEXT;
    v_existing UUID;
    v_type TEXT;
    v_status TEXT;
    v_customer_id UUID;
    v_supplier_id UUID;
    v_item JSONB;
    v_items JSONB;
    v_sign INTEGER;
    v_old_bal NUMERIC;
    v_new_bal NUMERIC;
    v_remaining NUMERIC;
    v_used_bal NUMERIC;
    v_paid NUMERIC;
    v_change NUMERIC;
    v_cash NUMERIC;
    v_transfer NUMERIC;
    v_card NUMERIC;
    v_computed_subtotal NUMERIC := 0;
    v_subtotal NUMERIC;
    v_discount NUMERIC;
    v_total NUMERIC;
    v_invoice_number TEXT;
    v_qty NUMERIC;
    v_price NUMERIC;
    v_methods_total NUMERIC;
BEGIN
    v_tenant := get_my_tenant_id();
    IF v_tenant IS NULL THEN RAISE EXCEPTION 'No tenant' USING errcode='P0001'; END IF;

    v_invoice_id  := COALESCE((p_invoice->>'id')::uuid, gen_random_uuid());
    v_idempotency := NULLIF(p_invoice->>'idempotency_key', '');
    v_type        := COALESCE(p_invoice->>'type', 'sale');
    v_status      := COALESCE(p_invoice->>'status', 'paid');
    v_customer_id := NULLIF(p_invoice->>'customer_id', '')::uuid;
    v_supplier_id := NULLIF(p_invoice->>'supplier_id', '')::uuid;
    v_items       := COALESCE(p_invoice->'items', '[]'::jsonb);

    IF jsonb_typeof(v_items) <> 'array' THEN
        RAISE EXCEPTION 'items must be array' USING errcode='P0004';
    END IF;

    IF v_idempotency IS NOT NULL THEN
        SELECT id INTO v_existing FROM invoices
         WHERE tenant_id = v_tenant AND idempotency_key = v_idempotency LIMIT 1;
        IF FOUND THEN
            RETURN jsonb_build_object('success', true, 'id', v_existing, 'deduplicated', true);
        END IF;
    END IF;

    SELECT id INTO v_existing FROM invoices WHERE id = v_invoice_id;
    IF FOUND THEN
        RETURN jsonb_build_object('success', true, 'id', v_existing, 'deduplicated', true);
    END IF;

    FOR v_item IN SELECT * FROM jsonb_array_elements(v_items)
    LOOP
        IF COALESCE(v_item->>'productId', v_item->>'product_id') IS NULL THEN
            RAISE EXCEPTION 'item missing productId' USING errcode='P0005';
        END IF;
        v_qty   := COALESCE((v_item->>'quantity')::numeric, 0);
        v_price := COALESCE((v_item->>'price')::numeric, 0);
        IF v_qty <= 0 THEN
            RAISE EXCEPTION 'quantity must be > 0' USING errcode='P0005';
        END IF;
        IF v_price < 0 THEN
            RAISE EXCEPTION 'price must be >= 0' USING errcode='P0005';
        END IF;
        v_computed_subtotal := v_computed_subtotal + (v_qty * v_price);
    END LOOP;
    v_computed_subtotal := ROUND(v_computed_subtotal, 2);

    v_subtotal := COALESCE((p_invoice->>'subtotal')::numeric, 0);
    v_discount := COALESCE((p_invoice->>'discount')::numeric, 0);
    v_total    := COALESCE((p_invoice->>'total')::numeric, 0);

    IF ABS(v_subtotal - v_computed_subtotal) > 0.01 THEN
        RAISE EXCEPTION 'subtotal mismatch: computed %, provided %',
            v_computed_subtotal, v_subtotal USING errcode='P0006';
    END IF;
    IF v_discount < 0 OR v_discount > v_computed_subtotal THEN
        RAISE EXCEPTION 'invalid discount' USING errcode='P0006';
    END IF;
    IF ABS(v_total - (v_computed_subtotal - v_discount)) > 0.01 THEN
        RAISE EXCEPTION 'total mismatch: expected %, provided %',
            (v_computed_subtotal - v_discount), v_total USING errcode='P0006';
    END IF;

    v_cash     := COALESCE((p_invoice->>'cash_paid')::numeric, 0);
    v_transfer := COALESCE((p_invoice->>'transfer_paid')::numeric, 0);
    v_card     := COALESCE((p_invoice->>'card_paid')::numeric, 0);
    v_used_bal := COALESCE((p_invoice->>'used_balance')::numeric, 0);
    v_paid     := COALESCE((p_invoice->>'paid')::numeric, 0);
    v_remaining := COALESCE((p_invoice->>'remaining')::numeric, 0);
    v_change   := COALESCE((p_invoice->>'change_amount')::numeric, 0);

    IF v_remaining > 0 AND v_customer_id IS NULL THEN
        RAISE EXCEPTION 'remaining > 0 requires customer_id' USING errcode='P0006';
    END IF;

    IF v_status NOT IN ('held','voided') THEN
        IF ABS((v_paid + v_remaining) - v_total) > 0.01 THEN
            RAISE EXCEPTION 'paid+remaining mismatch: paid=%, remaining=%, total=%',
                v_paid, v_remaining, v_total USING errcode='P0006';
        END IF;

        v_methods_total := v_cash + v_transfer + v_card + v_used_bal;
        IF ABS(v_methods_total - (v_paid + v_change)) > 0.01 THEN
            RAISE EXCEPTION 'payment methods mismatch: methods=%, paid=%, change=%',
                v_methods_total, v_paid, v_change USING errcode='P0006';
        END IF;
    END IF;

    v_invoice_number := NULLIF(trim(COALESCE(p_invoice->>'invoice_number', '')), '');
    IF v_invoice_number IS NULL THEN
        v_invoice_number := next_invoice_number(p_invoice->>'device_id');
    END IF;

    INSERT INTO invoices (
        id, tenant_id, invoice_number, type, date,
        customer_id, customer_name, supplier_id, supplier_name,
        items, subtotal, discount, total,
        cash_paid, transfer_paid, card_paid, used_balance,
        paid, remaining, change_amount, payment_method, status,
        notes, created_by, device_id, idempotency_key, synced_at
    ) VALUES (
        v_invoice_id, v_tenant, v_invoice_number, v_type,
        COALESCE((p_invoice->>'date')::date, CURRENT_DATE),
        v_customer_id, p_invoice->>'customer_name',
        v_supplier_id, p_invoice->>'supplier_name',
        v_items, v_computed_subtotal, v_discount, v_total,
        v_cash, v_transfer, v_card, v_used_bal,
        v_paid, v_remaining, v_change,
        COALESCE(p_invoice->>'payment_method', 'cash'),
        v_status,
        p_invoice->>'notes',
        auth.uid(),
        p_invoice->>'device_id',
        v_idempotency,
        NOW()
    );

    IF v_status <> 'held' THEN
        v_sign := CASE
            WHEN v_type = 'sale'            THEN -1
            WHEN v_type = 'purchase'        THEN  1
            WHEN v_type = 'return_sale'     THEN  1
            WHEN v_type = 'return_purchase' THEN -1
            ELSE 0
        END;

        IF v_sign <> 0 THEN
            FOR v_item IN
                SELECT * FROM jsonb_array_elements(v_items)
                ORDER BY COALESCE(value->>'productId', value->>'product_id')
            LOOP
                PERFORM apply_stock_delta(
                    (COALESCE(v_item->>'productId', v_item->>'product_id'))::uuid,
                    COALESCE(v_item->>'unitName', v_item->>'unit_name'),
                    v_sign * (COALESCE((v_item->>'quantity')::numeric, 0)),
                    v_type,
                    v_invoice_id, 'invoice', NULL,
                    p_invoice->>'device_id'
                );
            END LOOP;
        END IF;
    END IF;

    IF v_customer_id IS NOT NULL AND v_type IN ('sale','return_sale') THEN
        SELECT balance INTO v_old_bal FROM parties
         WHERE id = v_customer_id AND tenant_id = v_tenant FOR UPDATE;

        IF FOUND THEN
            IF v_type = 'sale' THEN
                v_new_bal := v_old_bal - v_remaining - v_used_bal;
            ELSE
                v_new_bal := v_old_bal + v_total;
            END IF;

            UPDATE parties
               SET balance = ROUND(v_new_bal, 3), updated_at = NOW()
             WHERE id = v_customer_id;
        END IF;
    END IF;

    IF v_supplier_id IS NOT NULL AND v_type IN ('purchase','return_purchase') THEN
        SELECT balance INTO v_old_bal FROM parties
         WHERE id = v_supplier_id AND tenant_id = v_tenant FOR UPDATE;

        IF FOUND THEN
            IF v_type = 'purchase' THEN
                v_new_bal := v_old_bal + (v_total - v_paid);
            ELSE
                v_new_bal := v_old_bal - v_total;
            END IF;

            UPDATE parties
               SET balance = ROUND(v_new_bal, 3), updated_at = NOW()
             WHERE id = v_supplier_id;
        END IF;
    END IF;

    RETURN jsonb_build_object(
        'success', true,
        'id', v_invoice_id,
        'invoice_number', v_invoice_number
    );
END;
$function$
;
CREATE OR REPLACE FUNCTION public.create_my_company(p_name text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_user_id    uuid;
  v_company_id uuid;
begin
  -- ---- 1) Identity ----
  v_user_id := auth.uid();
  if v_user_id is null then
    raise exception 'Not authenticated'
      using errcode = '42501';
  end if;

  -- ---- 2) Input validation ----
  if p_name is null or char_length(trim(p_name)) < 1 then
    raise exception 'Company name is required'
      using errcode = '22023';
  end if;

  if char_length(trim(p_name)) > 200 then
    raise exception 'Company name is too long (max 200 characters)'
      using errcode = '22023';
  end if;

  -- ---- 3) Idempotency guard ----
  -- One owned company per user through this RPC. Team members who join via
  -- an invitation keep using the invite flow, not this function.
  if exists (
    select 1
      from public.company_members
     where user_id    = v_user_id
       and role       = 'owner'
       and is_active  = true
  ) then
    raise exception 'User already owns a company'
      using errcode = '23505';
  end if;

  -- ---- 4) Create the company ----
  insert into public.companies (name)
  values (trim(p_name))
  returning id into v_company_id;

  -- ---- 5) Owner membership ----
  insert into public.company_members (company_id, user_id, role)
  values (v_company_id, v_user_id, 'owner');

  -- ---- 6) Default branch ----
  -- The POS and most flows require at least one active branch. We create a
  -- sensible default so the user is immediately productive.
  insert into public.branches (company_id, name)
  values (v_company_id, 'الفرع الرئيسي');

  return v_company_id;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.create_my_tenant(p_tenant_name text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
    v_tenant_id UUID;
    v_user_id UUID;
    v_existing_tenant UUID;
    v_profile_exists BOOLEAN;
BEGIN
    v_user_id := auth.uid();
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Not authenticated' USING errcode='P0001';
    END IF;

    IF p_tenant_name IS NULL OR length(trim(p_tenant_name)) = 0 THEN
        RAISE EXCEPTION 'Tenant name required' USING errcode='P0004';
    END IF;

    SELECT EXISTS (SELECT 1 FROM profiles WHERE id = v_user_id)
      INTO v_profile_exists;

    IF NOT v_profile_exists THEN
        RAISE EXCEPTION 'User profile not found. Try again in a moment.'
            USING errcode='P0004';
    END IF;

    SELECT tenant_id INTO v_existing_tenant FROM profiles WHERE id = v_user_id;
    IF v_existing_tenant IS NOT NULL THEN
        RAISE EXCEPTION 'User already has a tenant' USING errcode='P0004';
    END IF;

    INSERT INTO tenants (name) VALUES (trim(p_tenant_name))
    RETURNING id INTO v_tenant_id;

    UPDATE profiles
       SET tenant_id = v_tenant_id,
           role = 'admin',
           updated_at = NOW()
     WHERE id = v_user_id;

    INSERT INTO settings (tenant_id, data) VALUES (v_tenant_id, '{}'::jsonb)
    ON CONFLICT (tenant_id) DO NOTHING;

    RETURN v_tenant_id;
END;
$function$
;
CREATE OR REPLACE FUNCTION public.create_offline_customer_payment(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_existing uuid;
  v_id uuid;
  v_amount numeric;
  v_method text;
  v_customer_id uuid;
begin
  -- ---- Membership check ------------------------------------------------
  if not exists (
    select 1 from public.company_members
     where company_id = p_company_id
       and user_id    = auth.uid()
       and is_active  = true
  ) then
    raise exception 'Permission denied: not an active member of company %',
      p_company_id
      using errcode = '42501';
  end if;

  -- ---- Permission check (deny-list aware) ------------------------------
  if not public.has_permission(
    p_company_id,
    'customers.record_payment'
  ) then
    raise exception 'Permission denied: % lacks customers.record_payment',
      auth.uid()
      using errcode = '42501';
  end if;

  -- ---- Idempotency ----------------------------------------------------
  select id into v_existing
    from public.customer_payments
   where company_id  = p_company_id
     and client_uuid = p_client_uuid
   limit 1;

  if v_existing is not null then
    return v_existing;
  end if;

  -- ---- Input validation -----------------------------------------------
  v_customer_id := nullif(p_payload->>'customer_id', '')::uuid;

  if v_customer_id is null then
    raise exception 'customer_id is required'
      using errcode = '22023';
  end if;

  if not exists (
    select 1 from public.customers
     where id = v_customer_id
       and company_id = p_company_id
  ) then
    raise exception 'Customer % not found in company %',
      v_customer_id, p_company_id
      using errcode = '23503';
  end if;

  v_amount := nullif(p_payload->>'amount', '')::numeric;
  if v_amount is null or v_amount <= 0 then
    raise exception 'amount must be a positive number'
      using errcode = '22023';
  end if;

  v_method := nullif(p_payload->>'method', '');
  if v_method is null
     or v_method not in ('cash', 'card', 'transfer', 'instapay',
                         'bank_transfer', 'other') then
    raise exception 'Invalid payment method: %', v_method
      using errcode = '22023';
  end if;

  -- ---- Insert ---------------------------------------------------------
  insert into public.customer_payments (
    company_id, customer_id, amount, method, reference, notes,
    created_by, client_uuid
  )
  values (
    p_company_id,
    v_customer_id,
    v_amount,
    v_method,
    nullif(p_payload->>'reference', ''),
    nullif(p_payload->>'notes', ''),
    auth.uid(),
    p_client_uuid
  )
  returning id into v_id;

  return v_id;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.create_offline_expense(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_existing uuid;
  v_id uuid;
  v_amount numeric;
  v_method text;
  v_branch_id uuid;
  v_category_id uuid;
begin
  -- ---- Membership check ------------------------------------------------
  if not exists (
    select 1 from public.company_members
     where company_id = p_company_id
       and user_id    = auth.uid()
       and is_active  = true
  ) then
    raise exception 'Permission denied: not an active member of company %',
      p_company_id
      using errcode = '42501';
  end if;

  -- ---- Permission check -----------------------------------------------
  if not public.has_permission(p_company_id, 'expenses.manage') then
    raise exception 'Permission denied: % lacks expenses.manage',
      auth.uid()
      using errcode = '42501';
  end if;

  -- ---- Idempotency ----------------------------------------------------
  select id into v_existing
    from public.expenses
   where company_id  = p_company_id
     and client_uuid = p_client_uuid
   limit 1;

  if v_existing is not null then
    return v_existing;
  end if;

  -- ---- Input validation -----------------------------------------------
  v_branch_id := nullif(p_payload->>'branch_id', '')::uuid;
  if v_branch_id is null then
    raise exception 'branch_id is required'
      using errcode = '22023';
  end if;

  if not exists (
    select 1 from public.branches
     where id = v_branch_id
       and company_id = p_company_id
  ) then
    raise exception 'Branch % not found in company %',
      v_branch_id, p_company_id
      using errcode = '23503';
  end if;

  v_category_id := nullif(p_payload->>'category_id', '')::uuid;
  if v_category_id is not null then
    if not exists (
      select 1 from public.cash_categories
       where id = v_category_id
         and company_id = p_company_id
    ) then
      raise exception 'Category % not found in company %',
        v_category_id, p_company_id
        using errcode = '23503';
    end if;
  end if;

  v_amount := nullif(p_payload->>'amount', '')::numeric;
  if v_amount is null or v_amount <= 0 then
    raise exception 'amount must be a positive number'
      using errcode = '22023';
  end if;

  v_method := nullif(p_payload->>'payment_method', '');
  if v_method is null
     or v_method not in ('cash', 'card', 'transfer', 'instapay',
                         'bank_transfer', 'other') then
    raise exception 'Invalid payment method: %', v_method
      using errcode = '22023';
  end if;

  -- ---- Insert ---------------------------------------------------------
  insert into public.expenses (
    company_id, branch_id, category_id, amount, expense_date,
    payment_method, notes, created_by, client_uuid
  )
  values (
    p_company_id,
    v_branch_id,
    v_category_id,
    v_amount,
    coalesce((p_payload->>'expense_date')::timestamptz, now()),
    v_method,
    nullif(p_payload->>'notes', ''),
    auth.uid(),
    p_client_uuid
  )
  returning id into v_id;

  return v_id;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.create_offline_sale(p_company_id uuid, p_branch_id uuid, p_customer_id uuid, p_items jsonb, p_payment_method text, p_paid_amount numeric, p_discount numeric, p_notes text, p_client_uuid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member_id     uuid;
  v_is_active     boolean;
  v_can_create    boolean;
  v_branch_ok     boolean;
  v_customer_ok   boolean;
  v_existing_id   uuid;
  v_item          jsonb;
  v_product_id    uuid;
  v_quantity      numeric;
  v_unit_price    numeric;
  v_subtotal      numeric := 0;
  v_total         numeric;
  v_paid          numeric;
  v_discount      numeric;
  v_sale_id       uuid;
begin
  -- =========================================================================
  -- (a) العضوية النشطة
  -- =========================================================================
  select m.id, m.is_active
    into v_member_id, v_is_active
  from public.members m
  where m.company_id = p_company_id
    and m.user_id    = auth.uid()
  limit 1;

  if v_member_id is null then
    raise exception 'PERMISSION_DENIED: العضو غير موجود في هذه الشركة';
  end if;

  if v_is_active is distinct from true then
    raise exception 'PERMISSION_DENIED: العضوية غير نشطة';
  end if;

  -- =========================================================================
  -- (b) الصلاحية — الأولوية #7
  -- =========================================================================
  v_can_create := public.has_permission(p_company_id, 'sales.create');
  if v_can_create is distinct from true then
    raise exception 'PERMISSION_DENIED: لا تملك صلاحية sales.create';
  end if;

  -- =========================================================================
  -- (c) الفرع من نفس الشركة
  -- =========================================================================
  if p_branch_id is null then
    raise exception 'VALIDATION_FAILED: branch_id مطلوب';
  end if;

  select true into v_branch_ok
  from public.branches b
  where b.id = p_branch_id
    and b.company_id = p_company_id
  limit 1;

  if v_branch_ok is distinct from true then
    raise exception 'VALIDATION_FAILED: الفرع لا ينتمي للشركة';
  end if;

  -- =========================================================================
  -- (d) العميل من نفس الشركة (اختياري)
  -- =========================================================================
  if p_customer_id is not null then
    select true into v_customer_ok
    from public.customers c
    where c.id = p_customer_id
      and c.company_id = p_company_id
    limit 1;

    if v_customer_ok is distinct from true then
      raise exception 'VALIDATION_FAILED: العميل لا ينتمي للشركة';
    end if;
  end if;

  -- =========================================================================
  -- (e) Idempotency عبر client_uuid
  -- =========================================================================
  if p_client_uuid is not null then
    select s.id into v_existing_id
    from public.sales s
    where s.company_id  = p_company_id
      and s.client_uuid = p_client_uuid
    limit 1;

    if v_existing_id is not null then
      return jsonb_build_object(
        'sale_id',   v_existing_id,
        'duplicate', true
      );
    end if;
  end if;

  -- =========================================================================
  -- (f) المبالغ
  -- =========================================================================
  v_paid     := coalesce(p_paid_amount, 0);
  v_discount := coalesce(p_discount, 0);

  if v_paid < 0 then
    raise exception 'VALIDATION_FAILED: المبلغ المدفوع لا يمكن أن يكون سالبًا';
  end if;

  if v_discount < 0 then
    raise exception 'VALIDATION_FAILED: الخصم لا يمكن أن يكون سالبًا';
  end if;

  -- =========================================================================
  -- (g) whitelist لطريقة الدفع
  -- =========================================================================
  if p_payment_method is null
     or p_payment_method not in ('cash', 'card', 'wallet', 'credit', 'mixed') then
    raise exception 'VALIDATION_FAILED: طريقة دفع غير مدعومة: %', p_payment_method;
  end if;

  -- =========================================================================
  -- (h) العناصر — الفحص الكامل
  -- =========================================================================
  if p_items is null
     or jsonb_typeof(p_items) <> 'array'
     or jsonb_array_length(p_items) = 0 then
    raise exception 'VALIDATION_FAILED: قائمة العناصر فارغة';
  end if;

  for v_item in select * from jsonb_array_elements(p_items)
  loop
    v_product_id := nullif(v_item->>'product_id', '')::uuid;
    v_quantity   := nullif(v_item->>'quantity',   '')::numeric;
    v_unit_price := nullif(v_item->>'unit_price', '')::numeric;

    if v_product_id is null then
      raise exception 'VALIDATION_FAILED: product_id مفقود في أحد العناصر';
    end if;

    if v_quantity is null or v_quantity <= 0 then
      raise exception 'VALIDATION_FAILED: الكمية يجب أن تكون أكبر من صفر (product=%)', v_product_id;
    end if;

    if v_unit_price is null or v_unit_price < 0 then
      raise exception 'VALIDATION_FAILED: سعر الوحدة لا يمكن أن يكون سالبًا (product=%)', v_product_id;
    end if;

    if not exists (
      select 1 from public.products p
      where p.id = v_product_id
        and p.company_id = p_company_id
    ) then
      raise exception 'VALIDATION_FAILED: المنتج % لا ينتمي للشركة', v_product_id;
    end if;

    v_subtotal := v_subtotal + (v_quantity * v_unit_price);
  end loop;

  v_total := v_subtotal - v_discount;

  if v_total < 0 then
    raise exception 'VALIDATION_FAILED: الإجمالي بعد الخصم سالب';
  end if;

  if v_paid > v_total then
    raise exception 'VALIDATION_FAILED: المدفوع أكبر من الإجمالي';
  end if;

  -- =========================================================================
  -- (i) إنشاء الفاتورة
  --     ملاحظة: assign_sale_invoice_number يُسند الرقم عند status = 'confirmed'
  -- =========================================================================
  insert into public.sales (
    company_id, branch_id, customer_id,
    status, payment_method,
    subtotal, discount, total,
    paid_amount, notes,
    client_uuid, created_by
  ) values (
    p_company_id, p_branch_id, p_customer_id,
    'confirmed', p_payment_method,
    v_subtotal, v_discount, v_total,
    v_paid, p_notes,
    p_client_uuid, auth.uid()
  )
  returning id into v_sale_id;

  -- =========================================================================
  -- (j) العناصر — triggers ستتولى stock_movements و inventory_balances
  -- =========================================================================
  insert into public.sale_items (
    sale_id, product_id, quantity, unit_price, line_total
  )
  select
    v_sale_id,
    (i->>'product_id')::uuid,
    (i->>'quantity')::numeric,
    (i->>'unit_price')::numeric,
    ((i->>'quantity')::numeric * (i->>'unit_price')::numeric)
  from jsonb_array_elements(p_items) i;

  return jsonb_build_object(
    'sale_id',    v_sale_id,
    'total',      v_total,
    'paid_amount', v_paid,
    'duplicate',  false
  );
end;
$function$
;
CREATE OR REPLACE FUNCTION public.create_offline_sale(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_existing uuid;
  v_sale_id uuid;
  v_subtotal numeric(15,4) := 0;
  v_discount numeric(15,4);
  v_tax numeric(15,4);
  v_paid numeric(15,4);
  v_total numeric(15,4);
  v_payment_status text;
  v_payment_method text;
  v_item jsonb;
  v_pay jsonb;
  v_leg numeric(15,4);
  v_qty numeric(15,4);
  v_price numeric(15,4);
begin
  -- Membership check.
  if not exists (
    select 1 from public.company_members
    where company_id = p_company_id
      and user_id = auth.uid()
  ) then
    raise exception 'Permission denied: not a member of company %',
      p_company_id
      using errcode = '42501';
  end if;

  -- Idempotency.
  select id into v_existing
  from public.sales
  where company_id = p_company_id
    and client_uuid = p_client_uuid
  limit 1;

  if v_existing is not null then
    return v_existing;
  end if;

  -- Extract header values.
  v_discount := coalesce((p_payload->>'discount')::numeric, 0);
  v_tax      := coalesce((p_payload->>'tax_amount')::numeric, 0);
  v_paid     := coalesce((p_payload->>'paid_amount')::numeric, 0);
  v_payment_method := nullif(p_payload->>'payment_method', '');

  -- Compute subtotal.
  for v_item in
    select * from jsonb_array_elements(
      coalesce(p_payload->'items', '[]'::jsonb)
    )
  loop
    v_qty   := coalesce((v_item->>'quantity')::numeric, 0);
    v_price := coalesce((v_item->>'unit_price')::numeric, 0);
    v_subtotal := v_subtotal + (v_qty * v_price);
  end loop;

  v_total := v_subtotal - v_discount + v_tax;

  if v_paid <= 0 then
    v_payment_status := 'unpaid';
  elsif v_paid >= v_total then
    v_payment_status := 'paid';
  else
    v_payment_status := 'partial';
  end if;

  -- Insert sale as draft (client_uuid marks it as offline-origin).
  insert into public.sales (
    company_id, branch_id, customer_id, sale_date, status,
    subtotal, discount, tax_amount, total, paid_amount,
    payment_status, notes, created_by, client_uuid
  )
  values (
    p_company_id,
    (p_payload->>'branch_id')::uuid,
    nullif(p_payload->>'customer_id', '')::uuid,
    coalesce((p_payload->>'sale_date')::timestamptz, now()),
    'draft',
    v_subtotal, v_discount, v_tax, v_total, v_paid,
    v_payment_status,
    nullif(p_payload->>'notes', ''),
    auth.uid(),
    p_client_uuid
  )
  returning id into v_sale_id;

  -- Insert items.
  for v_item in
    select * from jsonb_array_elements(
      coalesce(p_payload->'items', '[]'::jsonb)
    )
  loop
    v_qty   := coalesce((v_item->>'quantity')::numeric, 0);
    v_price := coalesce((v_item->>'unit_price')::numeric, 0);

    insert into public.sale_items (
      company_id, sale_id, product_id, unit_id,
      quantity, unit_price, line_total, notes
    )
    values (
      p_company_id,
      v_sale_id,
      (v_item->>'product_id')::uuid,
      (v_item->>'unit_id')::uuid,
      v_qty, v_price, (v_qty * v_price),
      nullif(v_item->>'notes', '')
    );
  end loop;

  -- Payment legs, still on the draft: the confirmation below records them.
  for v_pay in
    select * from jsonb_array_elements(
      coalesce(p_payload->'payments', '[]'::jsonb)
    )
  loop
    v_leg := coalesce((v_pay->>'amount')::numeric, 0);
    continue when v_leg <= 0;

    insert into public.sale_payments (
      company_id, sale_id, amount, payment_method, created_by
    )
    values (
      p_company_id,
      v_sale_id,
      v_leg,
      coalesce(nullif(v_pay->>'payment_method', ''), 'cash'),
      auth.uid()
    );
  end loop;

  if v_paid > 0 and v_payment_method is not null
     and jsonb_array_length(coalesce(p_payload->'payments', '[]'::jsonb)) = 0 then
    insert into public.sale_payments (
      company_id, sale_id, amount, payment_method, created_by
    )
    values (
      p_company_id,
      v_sale_id,
      v_paid,
      v_payment_method,
      auth.uid()
    );
  end if;

  -- Confirm — fires stock, cash, and customer-balance triggers.
  update public.sales
  set status = 'confirmed',
      confirmed_at = now()
  where id = v_sale_id;

  return v_sale_id;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.create_offline_supplier_payment(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_existing uuid;
  v_id uuid;
  v_amount numeric;
  v_method text;
  v_supplier_id uuid;
begin
  -- ---- Membership check ------------------------------------------------
  if not exists (
    select 1 from public.company_members
     where company_id = p_company_id
       and user_id    = auth.uid()
       and is_active  = true
  ) then
    raise exception 'Permission denied: not an active member of company %',
      p_company_id
      using errcode = '42501';
  end if;

  -- ---- Permission check -----------------------------------------------
  if not public.has_permission(p_company_id, 'payments.record') then
    raise exception 'Permission denied: % lacks payments.record',
      auth.uid()
      using errcode = '42501';
  end if;

  -- ---- Idempotency ----------------------------------------------------
  select id into v_existing
    from public.supplier_payments
   where company_id  = p_company_id
     and client_uuid = p_client_uuid
   limit 1;

  if v_existing is not null then
    return v_existing;
  end if;

  -- ---- Input validation -----------------------------------------------
  v_supplier_id := nullif(p_payload->>'supplier_id', '')::uuid;

  if v_supplier_id is null then
    raise exception 'supplier_id is required'
      using errcode = '22023';
  end if;

  if not exists (
    select 1 from public.suppliers
     where id = v_supplier_id
       and company_id = p_company_id
  ) then
    raise exception 'Supplier % not found in company %',
      v_supplier_id, p_company_id
      using errcode = '23503';
  end if;

  v_amount := nullif(p_payload->>'amount', '')::numeric;
  if v_amount is null or v_amount <= 0 then
    raise exception 'amount must be a positive number'
      using errcode = '22023';
  end if;

  v_method := nullif(p_payload->>'method', '');
  if v_method is null
     or v_method not in ('cash', 'card', 'transfer', 'instapay',
                         'bank_transfer', 'other') then
    raise exception 'Invalid payment method: %', v_method
      using errcode = '22023';
  end if;

  -- ---- Insert ---------------------------------------------------------
  insert into public.supplier_payments (
    company_id, supplier_id, amount, method, reference, notes,
    created_by, client_uuid
  )
  values (
    p_company_id,
    v_supplier_id,
    v_amount,
    v_method,
    nullif(p_payload->>'reference', ''),
    nullif(p_payload->>'notes', ''),
    auth.uid(),
    p_client_uuid
  )
  returning id into v_id;

  return v_id;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.create_purchase_invoice(p_data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
DECLARE
    v_invoice_id UUID;
BEGIN
    v_invoice_id := COALESCE((p_data->>'id')::UUID, gen_random_uuid());

    INSERT INTO invoices (
        id, tenant_id, invoice_number, type, date,
        "supplierId", items,
        subtotal, discount, total,
        cash_paid, transfer_paid, paid, remaining,
        status, notes, created_by
    ) VALUES (
        v_invoice_id,
        (p_data->>'tenant_id')::UUID,
        p_data->>'invoice_number',
        'purchase',
        COALESCE((p_data->>'date')::DATE, CURRENT_DATE),
        NULLIF(p_data->>'supplierId', '')::UUID,
        COALESCE(p_data->'items', '[]'::jsonb),
        COALESCE((p_data->>'subtotal')::NUMERIC, 0),
        COALESCE((p_data->>'discount')::NUMERIC, 0),
        COALESCE((p_data->>'total')::NUMERIC, 0),
        COALESCE((p_data->>'cash_paid')::NUMERIC, 0),
        COALESCE((p_data->>'transfer_paid')::NUMERIC, 0),
        COALESCE((p_data->>'paid')::NUMERIC, 0),
        COALESCE((p_data->>'remaining')::NUMERIC, 0),
        COALESCE(p_data->>'status', 'paid'),
        p_data->>'notes',
        (p_data->>'created_by')::UUID
    );

    RETURN jsonb_build_object('success', true, 'id', v_invoice_id, 'invoice_number', p_data->>'invoice_number');
EXCEPTION WHEN OTHERS THEN
    RETURN jsonb_build_object('success', false, 'error', SQLERRM);
END;
$function$
;
CREATE OR REPLACE FUNCTION public.create_rep_customer(p_company_id uuid, p_name text, p_phone text DEFAULT NULL::text, p_address text DEFAULT NULL::text, p_client_uuid uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_existing uuid;
  v_id uuid;
begin
  -- نفس فحص العضوية اللي الدوال التانية بتعمله: الغلاف security definer
  -- عشان يقدر يبص على الصف الموجود حتى لو RLS مخبية عن المستخدم، فمينفعش
  -- يبقى باب خلفي.
  if not exists (
    select 1 from public.company_members
    where company_id = p_company_id
      and user_id = auth.uid()
      and is_active = true
  ) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  if p_client_uuid is not null then
    select id into v_existing
    from public.customers
    where company_id = p_company_id
      and client_uuid = p_client_uuid
    limit 1;

    if v_existing is not null then
      return v_existing;
    end if;
  end if;

  begin
    perform set_config('app.client_uuid', coalesce(p_client_uuid::text, ''), true);
    v_id := public.create_rep_customer_inner(
      p_company_id, p_name, p_phone, p_address
    );
    perform set_config('app.client_uuid', '', true);

    return v_id;
  exception
    -- طلبين بنفس المفتاح في نفس اللحظة: واحد فيهم كسب، والتاني بياخد صفه.
    when unique_violation then
      perform set_config('app.client_uuid', '', true);
      if p_client_uuid is null then
        raise;
      end if;
      select id into v_existing
      from public.customers
      where company_id = p_company_id
        and client_uuid = p_client_uuid
      limit 1;
      if v_existing is null then
        raise;
      end if;
      return v_existing;
  end;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.create_rep_customer_inner(p_company_id uuid, p_name text, p_phone text DEFAULT NULL::text, p_address text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_customer_id uuid;
begin
  -- 1. Security check
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  -- 2. Validate name
  if p_name is null or trim(p_name) = '' then
    raise exception 'Customer name cannot be empty' using errcode = '22023';
  end if;

  -- 3. Insert
  insert into public.customers (
    company_id, name, phone, address, balance, is_active, created_at, updated_at
  ) values (
    p_company_id, trim(p_name), nullif(trim(p_phone), ''), nullif(trim(p_address), ''), 0, true, now(), now()
  )
  returning id into v_customer_id;

  return v_customer_id;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.create_rep_customer_payment(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_sales_rep_id uuid;
  v_payment_id   uuid;
begin
  -- Resolve current user's active sales_rep in this company (if any)
  select sr.id into v_sales_rep_id
    from public.sales_reps sr
   where sr.company_id = p_company_id
     and sr.user_id    = auth.uid()
     and sr.is_active  = true
   limit 1;

  -- Delegate to the canonical function (all checks live there)
  v_payment_id := public.create_offline_customer_payment(
    p_company_id, p_client_uuid, p_payload
  );

  -- Tag with sales_rep_id (no-op if already tagged by a previous call)
  if v_sales_rep_id is not null then
    update public.customer_payments
       set sales_rep_id = v_sales_rep_id
     where id = v_payment_id
       and sales_rep_id is null;
  end if;

  return v_payment_id;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.create_rep_sale(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_rep_id uuid; v_rep_branch uuid; v_rep_active boolean; v_sale_id uuid; v_payload jsonb := p_payload;
begin
  select sr.id, sr.branch_id, sr.is_active into v_rep_id, v_rep_branch, v_rep_active
  from public.sales_reps sr where sr.company_id = p_company_id and sr.user_id = auth.uid() limit 1;

  if v_rep_id is null or v_rep_active is distinct from true then
    raise exception 'PERMISSION_DENIED: حساب مندوب غير صالح' using errcode = '42501';
  end if;

  if (v_payload->>'branch_id') is null or (v_payload->>'branch_id') = '' then
    v_payload := jsonb_set(v_payload, '{branch_id}', to_jsonb(v_rep_branch::text));
  end if;

  v_payload := jsonb_set(v_payload, '{sales_rep_id}', to_jsonb(v_rep_id::text));
  v_sale_id := public.create_offline_sale(p_company_id, p_client_uuid, v_payload);

  update public.sales set sales_rep_id = v_rep_id where id = v_sale_id and sales_rep_id is null;
  return v_sale_id;
end $function$
;
CREATE OR REPLACE FUNCTION public.create_rep_sale_return(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_sales_rep_id uuid;
  v_existing     uuid;
  v_return_id    uuid;
  v_sale_id      uuid;
  v_customer_id  uuid;
  v_refund       text;
  v_notes        text;
  v_branch_id    uuid;
  v_item         jsonb;
  v_status       text;
  v_items_count  int;
begin
  if not exists (
    select 1 from public.company_members
     where company_id = p_company_id
       and user_id    = auth.uid()
       and is_active  = true
  ) then
    raise exception 'Permission denied: not an active member of company %', p_company_id
      using errcode = '42501';
  end if;

  if not public.has_permission(p_company_id, 'sales.create') then
    raise exception 'Permission denied: % lacks sales.create', auth.uid()
      using errcode = '42501';
  end if;

  select sr.id into v_sales_rep_id
    from public.sales_reps sr
   where sr.company_id = p_company_id
     and sr.user_id    = auth.uid()
     and sr.is_active  = true
   limit 1;

  if v_sales_rep_id is null then
    raise exception 'Not an active sales rep for company %', p_company_id
      using errcode = '42501';
  end if;

  select id into v_existing
    from public.sale_returns
   where company_id  = p_company_id
     and client_uuid = p_client_uuid
   limit 1;
  if v_existing is not null then
    return v_existing;
  end if;

  v_sale_id     := nullif(p_payload->>'sale_id', '')::uuid;
  v_customer_id := nullif(p_payload->>'customer_id', '')::uuid;
  v_refund      := coalesce(p_payload->>'refund_method', 'credit_note');
  v_notes       := nullif(p_payload->>'notes', '');

  if v_refund not in ('credit_note', 'cash') then
    raise exception 'Invalid refund_method: %', v_refund
      using errcode = '22023';
  end if;

  if v_sale_id is not null then
    select s.branch_id, s.customer_id
      into v_branch_id, v_customer_id
      from public.sales s
     where s.id = v_sale_id
       and s.company_id = p_company_id;
    if v_branch_id is null then
      raise exception 'Sale % not found in company %', v_sale_id, p_company_id
        using errcode = '23503';
    end if;
  else
    select sr.branch_id into v_branch_id
      from public.sales_reps sr
     where sr.id = v_sales_rep_id;
    if v_branch_id is null then
      raise exception 'Rep has no branch assigned'
        using errcode = '23503';
    end if;
  end if;

  if v_refund = 'credit_note' and v_customer_id is null then
    raise exception 'credit_note refund requires a customer'
      using errcode = '23514';
  end if;

  select jsonb_array_length(coalesce(p_payload->'items', '[]'::jsonb))
    into v_items_count;
  if v_items_count = 0 then
    raise exception 'Return must contain at least one item'
      using errcode = '22023';
  end if;

  insert into public.sale_returns (
    company_id, branch_id, sale_id, customer_id,
    status, refund_method, notes,
    created_by, sales_rep_id, client_uuid
  ) values (
    p_company_id, v_branch_id, v_sale_id, v_customer_id,
    'draft', v_refund, v_notes,
    auth.uid(), v_sales_rep_id, p_client_uuid
  )
  returning id into v_return_id;

  for v_item in select * from jsonb_array_elements(p_payload->'items')
  loop
    insert into public.sale_return_items (
      company_id, return_id,
      sale_item_id, product_id, unit_id,
      quantity, unit_price, line_total,
      notes
    ) values (
      p_company_id, v_return_id,
      nullif(v_item->>'sale_item_id', '')::uuid,
      (v_item->>'product_id')::uuid,
      (v_item->>'unit_id')::uuid,
      (v_item->>'quantity')::numeric,
      (v_item->>'unit_price')::numeric,
      (v_item->>'quantity')::numeric * (v_item->>'unit_price')::numeric,
      nullif(v_item->>'notes', '')
    );
  end loop;

  update public.sale_returns
     set status = 'confirmed'
   where id = v_return_id;

  select status into v_status
    from public.sale_returns
   where id = v_return_id;
  if v_status != 'confirmed' then
    raise exception 'Failed to confirm return % (status: %)', v_return_id, v_status
      using errcode = '23514';
  end if;

  return v_return_id;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.create_rep_sale_return_v2(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_existing_id  uuid;
  v_return_id    uuid;
  v_customer_id  uuid;
  v_refund       text;
  v_total        numeric;
  v_old_balance  numeric;
  v_new_balance  numeric;
begin
  -- ── 0) Idempotency: لو الـ uuid مستخدم، ارجع فورًا بلا تصحيح ──
  select id into v_existing_id
    from public.sale_returns
   where company_id  = p_company_id
     and client_uuid = p_client_uuid
   limit 1;

  if v_existing_id is not null then
    return v_existing_id;
  end if;

  -- ── 1) صلاحيات (نفس منطق create_rep_sale_return) ──
  if not exists (
    select 1 from public.company_members
     where company_id = p_company_id
       and user_id    = auth.uid()
       and is_active  = true
  ) then
    raise exception 'Permission denied: not an active member of company %', p_company_id
      using errcode = '42501';
  end if;

  if not public.has_permission(p_company_id, 'sales.create') then
    raise exception 'Permission denied: % lacks sales.create', auth.uid()
      using errcode = '42501';
  end if;

  -- ── 2) اقرأ البيانات المطلوبة من الـ payload ──
  v_customer_id := nullif(p_payload->>'customer_id', '')::uuid;
  v_refund      := coalesce(p_payload->>'refund_method', 'credit_note');

  -- ── 3) اقرأ الرصيد القديم (فقط credit_note + عميل) ──
  if v_refund = 'credit_note' and v_customer_id is not null then
    select balance into v_old_balance
      from public.customers
     where id = v_customer_id
       and company_id = p_company_id;

    if v_old_balance is null then
      raise exception 'Customer % not found in company %', v_customer_id, p_company_id
        using errcode = '23503';
    end if;
  end if;

  -- ── 4) استدعِ الدالة القديمة كما هي ──
  v_return_id := public.create_rep_sale_return(
    p_company_id  => p_company_id,
    p_client_uuid => p_client_uuid,
    p_payload     => p_payload
  );

  -- ── 5) اقرأ الإجمالي الفعلي بعد الـ triggers ──
  select total into v_total
    from public.sale_returns
   where id = v_return_id
     and company_id = p_company_id;

  -- ── 6) تصحيح جراحي للرصيد لو الـ trigger قيّده ──
  if v_refund = 'credit_note'
     and v_customer_id is not null
     and v_total is not null
     and v_total > 0 then
    v_new_balance := v_old_balance - v_total;

    if v_new_balance < 0 then
      -- الشرط balance > v_new_balance: لا يرفع رصيدًا أبدًا
      update public.customers
         set balance = v_new_balance
       where id = v_customer_id
         and company_id = p_company_id
         and balance > v_new_balance;
    end if;
  end if;

  return v_return_id;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.create_rep_visit(p_company_id uuid, p_sales_rep_id uuid, p_customer_id uuid DEFAULT NULL::uuid, p_purpose text DEFAULT NULL::text, p_notes text DEFAULT NULL::text, p_latitude numeric DEFAULT NULL::numeric, p_longitude numeric DEFAULT NULL::numeric, p_client_uuid uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_existing uuid;
  v_id uuid;
begin
  if not exists (
    select 1 from public.company_members
    where company_id = p_company_id
      and user_id = auth.uid()
      and is_active = true
  ) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  if p_client_uuid is not null then
    select id into v_existing
    from public.sales_rep_visits
    where company_id = p_company_id
      and client_uuid = p_client_uuid
    limit 1;

    if v_existing is not null then
      return v_existing;
    end if;
  end if;

  begin
    perform set_config('app.client_uuid', coalesce(p_client_uuid::text, ''), true);
    v_id := public.create_rep_visit_inner(
      p_company_id, p_sales_rep_id, p_customer_id, p_purpose, p_notes,
      p_latitude, p_longitude
    );
    perform set_config('app.client_uuid', '', true);

    return v_id;
  exception
    when unique_violation then
      perform set_config('app.client_uuid', '', true);
      if p_client_uuid is null then
        raise;
      end if;
      select id into v_existing
      from public.sales_rep_visits
      where company_id = p_company_id
        and client_uuid = p_client_uuid
      limit 1;
      if v_existing is null then
        raise;
      end if;
      return v_existing;
  end;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.create_rep_visit_inner(p_company_id uuid, p_sales_rep_id uuid, p_customer_id uuid, p_purpose text, p_notes text DEFAULT NULL::text, p_latitude numeric DEFAULT NULL::numeric, p_longitude numeric DEFAULT NULL::numeric)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_id uuid;
begin
  if not exists (
    select 1 from public.sales_reps sr
     where sr.id        = p_sales_rep_id
       and sr.company_id = p_company_id
       and sr.user_id   = auth.uid()
       and sr.is_active = true
  ) then
    raise exception 'Not an active sales rep for company %', p_company_id
      using errcode = '42501';
  end if;

  insert into public.sales_rep_visits (
    company_id, sales_rep_id, customer_id,
    purpose, notes, latitude, longitude
  ) values (
    p_company_id, p_sales_rep_id, p_customer_id,
    p_purpose, p_notes, p_latitude, p_longitude
  )
  returning id into v_id;

  return v_id;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.create_sale_draft(p_company_id uuid, p_branch_id uuid, p_customer_id uuid, p_sale_date timestamp with time zone, p_discount numeric, p_tax_amount numeric, p_paid_amount numeric, p_invoice_number text, p_notes text, p_items jsonb, p_payments jsonb DEFAULT '[]'::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_sale_id uuid;
  v_item    jsonb;
  v_pay     jsonb;
  v_qty     numeric(15,4);
  v_price   numeric(15,4);
  v_leg     numeric(15,4);
  v_sum     numeric(15,4) := 0;
  v_paid    numeric(15,4);
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  insert into public.sales (
    company_id, branch_id, customer_id, sale_date,
    discount, tax_amount, paid_amount,
    invoice_number, notes, created_by
  )
  values (
    p_company_id,
    p_branch_id,
    p_customer_id,
    coalesce(p_sale_date, now()),
    coalesce(p_discount, 0),
    coalesce(p_tax_amount, 0),
    0,
    nullif(btrim(coalesce(p_invoice_number, '')), ''),
    nullif(btrim(coalesce(p_notes, '')), ''),
    auth.uid()
  )
  returning id into v_sale_id;

  for v_item in
    select * from jsonb_array_elements(coalesce(p_items, '[]'::jsonb))
  loop
    v_qty   := (v_item->>'quantity')::numeric;
    v_price := (v_item->>'unit_price')::numeric;

    insert into public.sale_items (
      company_id, sale_id, product_id, unit_id,
      quantity, unit_price, line_total, notes
    )
    values (
      p_company_id,
      v_sale_id,
      (v_item->>'product_id')::uuid,
      (v_item->>'unit_id')::uuid,
      v_qty,
      v_price,
      v_qty * v_price,
      nullif(btrim(coalesce(v_item->>'notes', '')), '')
    );
  end loop;

  -- Payment legs, in the same transaction as the invoice they belong to.
  -- The cash movement waits for the confirmation (section 4).
  for v_pay in
    select * from jsonb_array_elements(coalesce(p_payments, '[]'::jsonb))
  loop
    v_leg := coalesce((v_pay->>'amount')::numeric, 0);
    -- sale_payments rejects amount <= 0; a zero leg means "nothing paid".
    continue when v_leg <= 0;

    insert into public.sale_payments (
      company_id, sale_id, amount, payment_method, reference, notes, created_by,
      shift_id
    )
    values (
      p_company_id,
      v_sale_id,
      v_leg,
      v_pay->>'payment_method',
      nullif(btrim(coalesce(v_pay->>'reference', '')), ''),
      nullif(btrim(coalesce(v_pay->>'notes', '')), ''),
      auth.uid(),
      -- The shift the client says the money belongs to. The guard on
      -- cash_transactions checks it before it is used.
      nullif(btrim(coalesce(v_pay->>'shift_id', '')), '')::uuid
    );

    v_sum := v_sum + v_leg;
  end loop;

  -- With legs, the money that moved is their sum. Without legs, the caller's
  -- paid amount is all there is (paid_amount <= total needs the item total
  -- first, so this update comes last).
  v_paid := case
    when jsonb_array_length(coalesce(p_payments, '[]'::jsonb)) > 0 then v_sum
    else coalesce(p_paid_amount, 0)
  end;

  if v_paid > 0 then
    update public.sales
       set paid_amount = v_paid
     where id = v_sale_id;
  end if;

  return v_sale_id;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.create_sale_return_draft(p_company_id uuid, p_branch_id uuid, p_sale_id uuid, p_customer_id uuid, p_return_date date, p_refund_method text, p_notes text, p_items jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_return_id uuid;
  v_item      jsonb;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  insert into public.sale_returns (
    company_id, branch_id, sale_id, customer_id,
    return_date, refund_method, notes, created_by
  )
  values (
    p_company_id, p_branch_id, p_sale_id, p_customer_id,
    p_return_date, p_refund_method,
    nullif(btrim(coalesce(p_notes, '')), ''),
    auth.uid()
  )
  returning id into v_return_id;

  for v_item in
    select * from jsonb_array_elements(coalesce(p_items, '[]'::jsonb))
  loop
    insert into public.sale_return_items (
      company_id, return_id, sale_item_id, product_id, unit_id,
      quantity, unit_price, line_total, notes
    )
    values (
      p_company_id,
      v_return_id,
      nullif(v_item->>'sale_item_id', '')::uuid,
      (v_item->>'product_id')::uuid,
      (v_item->>'unit_id')::uuid,
      (v_item->>'quantity')::numeric,
      (v_item->>'unit_price')::numeric,
      (v_item->>'line_total')::numeric,
      nullif(btrim(coalesce(v_item->>'notes', '')), '')
    );
  end loop;

  return v_return_id;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.create_stock_count_session(p_company_id uuid, p_branch_id uuid, p_notes text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_session_id uuid;
  v_is_member  boolean;
  v_has_perm   boolean;
begin
  -- (a) فحص العضوية
  v_is_member := public.is_company_member(p_company_id);
  if v_is_member is distinct from true then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  -- (b) فحص الصلاحية
  v_has_perm := public.has_permission(p_company_id, 'inventory.adjust');
  if v_has_perm is distinct from true then
    raise exception 'Permission denied: inventory.adjust'
      using errcode = '42501';
  end if;

  -- (c) فحص الفرع
  if not exists (
    select 1 from public.branches b
    where b.id = p_branch_id and b.company_id = p_company_id
  ) then
    raise exception 'Validation failed: branch not in company'
      using errcode = '22023';
  end if;

  -- (d) إنشاء الجلسة
  insert into public.stock_count_sessions (
    company_id, branch_id, status, notes, created_by
  ) values (
    p_company_id, p_branch_id, 'draft',
    nullif(p_notes, ''), auth.uid()
  )
  returning id into v_session_id;

  -- (e) إنشاء البنود من inventory_balances الحالية
  --     كل منتج له رصيد > 0، أو موجود في الأرصدة (حتى لو = 0).
  --     لالتقاط المنتجات التي نفدت (quantity_on_hand = 0)، نضمّن كل الأرصدة.
  insert into public.stock_count_items (
    company_id, session_id, product_id, unit_id, expected_quantity
  )
  select
    p_company_id,
    v_session_id,
    ib.product_id,
    p.default_unit_id,
    ib.quantity_on_hand
  from public.inventory_balances ib
  join public.products p
    on p.id = ib.product_id
   and p.company_id = p_company_id
  where ib.company_id = p_company_id
    and ib.branch_id  = p_branch_id;

  -- (f) ضمّن أيضًا المنتجات النشطة التي ليس لها صف في inventory_balances
  --     (لم تُسجَّل لها أي حركة بعد).
  insert into public.stock_count_items (
    company_id, session_id, product_id, unit_id, expected_quantity
  )
  select
    p_company_id,
    v_session_id,
    p.id,
    p.default_unit_id,
    0
  from public.products p
  where p.company_id = p_company_id
    and p.is_active = true
    and not exists (
      select 1 from public.stock_count_items sci
      where sci.session_id = v_session_id
        and sci.product_id = p.id
    );

  return v_session_id;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.create_stock_request(p_company_id uuid, p_items jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_rep_id uuid; v_req_id uuid;
begin
  select id into v_rep_id from sales_reps where user_id = auth.uid() and company_id = p_company_id and is_active = true;
  if v_rep_id is null then raise exception 'Not an active rep'; end if;
  if p_items is null or jsonb_array_length(p_items) = 0 then raise exception 'Empty items'; end if;

  insert into custody_stock_requests (company_id, sales_rep_id, items)
  values (p_company_id, v_rep_id, p_items) returning id into v_req_id;

  return jsonb_build_object('request_id', v_req_id, 'status', 'pending');
end $function$
;
CREATE OR REPLACE FUNCTION public.create_warehouse(p_company_id uuid, p_branch_id uuid, p_name text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_name        text := btrim(regexp_replace(coalesce(p_name, ''), '\s+', ' ', 'g'));
  v_branch_name text;
  v_dup         text;
  v_id          uuid;
begin
  if not public.has_permission(p_company_id, 'inventory.adjust') then
    raise exception 'مش مسموح لك تضيف مخزن' using errcode = '42501';
  end if;

  if v_name = '' then
    raise exception 'اسم المخزن مطلوب' using errcode = '22023';
  end if;

  if char_length(v_name) > 60 then
    raise exception 'اسم المخزن أطول من 60 حرف' using errcode = '22023';
  end if;

  select b.name into v_branch_name
  from public.branches b
  where b.id = p_branch_id
    and b.company_id = p_company_id;

  if v_branch_name is null then
    raise exception 'الفرع مش تابع للشركة دي' using errcode = '22023';
  end if;

  select w.name into v_dup
  from public.warehouses w
  where w.company_id = p_company_id
    and w.branch_id = p_branch_id
    and w.kind = 'main'
    and lower(btrim(w.name)) = lower(v_name)
  limit 1;

  if v_dup is not null then
    raise exception 'فيه مخزن في الفرع ده بنفس الاسم: %', v_dup using errcode = '23505';
  end if;

  insert into public.warehouses (company_id, branch_id, name, kind, is_active)
  values (p_company_id, p_branch_id, v_name, 'main', true)
  returning id into v_id;

  return jsonb_build_object(
    'warehouse_id', v_id,
    'name',         v_name,
    'branch_id',    p_branch_id,
    'branch_name',  v_branch_name,
    'kind',         'main'
  );
end;
$function$
;
CREATE OR REPLACE FUNCTION public.current_sales_rep_id(p_company_id uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  select id from public.sales_reps
  where company_id = p_company_id
    and user_id = auth.uid()
    and is_active = true
  limit 1;
$function$
;
CREATE OR REPLACE FUNCTION public.current_user_company_ids()
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
AS $function$
  SELECT company_id FROM public.company_members 
  WHERE user_id = auth.uid() AND is_active = true;
$function$
;
CREATE OR REPLACE FUNCTION public.current_user_is_admin()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
AS $function$
  SELECT COALESCE(
    (SELECT is_platform_admin FROM public.profiles WHERE user_id = auth.uid()),
    false
  );
$function$
;
CREATE OR REPLACE FUNCTION public.current_user_role()
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
BEGIN
  RETURN (SELECT role FROM profiles WHERE id = auth.uid());
END;
$function$
;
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
  v_account uuid;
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

  select id into v_account
  from cash_accounts
  where company_id = p_company_id and is_active = true
  order by created_at limit 1;
  if v_account is null then
    raise exception 'No active cash_account for company';
  end if;

  -- The drawer legs of a custody transfer are ordinary cash movements: they
  -- need an open shift for whoever records them, and the guard says so. The
  -- refusal is re-worded here so the app shows a message about the transfer.
  begin
  insert into cash_transactions
    (company_id, account_id, treasury_id, direction, amount,
     source_type, reference, notes, recorded_by, transaction_date)
  values
    (p_company_id, v_account, v_from, 'out', p_amount,
     'custody_transfer_out', v_ref::text, p_notes, auth.uid(), now());

  insert into cash_transactions
    (company_id, account_id, treasury_id, direction, amount,
     source_type, reference, notes, recorded_by, transaction_date)
  values
    (p_company_id, v_account, v_to, 'in', p_amount,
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
end $function$
;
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
  if v_rep_wh is null then raise exception 'Rep % has no custody warehouse', p_rep_id; end if;

  select w.id into v_main_wh from public.warehouses w where w.company_id = p_company_id and w.kind = 'main' limit 1;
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
    
    if v_from_kind = 'rep_custody' then
      select coalesce(quantity_on_hand, 0) into v_available from public.warehouse_balances where warehouse_id = v_from_wh and product_id = v_product_id;
    else
      select coalesce(quantity_on_hand, 0) into v_available from public.inventory_balances where branch_id = v_from_branch and product_id = v_product_id;
    end if;

    if coalesce(v_available, 0) < v_quantity then
      raise exception 'Insufficient stock for product %: available %, requested %', v_product_id, coalesce(v_available, 0), v_quantity;
    end if;

    insert into public.stock_movements (
      company_id, branch_id, product_id, warehouse_id, unit_id,
      movement_type, quantity, unit_cost,
      reference_type, reference_id, notes, created_by
    ) values (
      p_company_id, v_from_branch, v_product_id, v_from_wh, v_unit_id,
      'custody_out', -v_quantity, null,
      'custody_transfer', v_ref, p_notes, auth.uid() -- إصلاح: v_ref بدلاً من v_ref::text
    );

    insert into public.stock_movements (
      company_id, branch_id, product_id, warehouse_id, unit_id,
      movement_type, quantity, unit_cost,
      reference_type, reference_id, notes, created_by
    ) values (
      p_company_id, v_to_branch, v_product_id, v_to_wh, v_unit_id,
      'custody_in', v_quantity, null,
      'custody_transfer', v_ref, p_notes, auth.uid() -- إصلاح: v_ref بدلاً من v_ref::text
    );

    v_processed := v_processed || jsonb_build_object('product_id', v_product_id, 'quantity', v_quantity);
  end loop;

  return jsonb_build_object(
    'reference', v_ref, 'direction', p_direction,
    'from_warehouse', v_from_wh, 'to_warehouse', v_to_wh,
    'items_count', jsonb_array_length(v_processed), 'items', v_processed
  );
end $function$
;
CREATE OR REPLACE FUNCTION public.customer_balance_expected(p_customer_id uuid)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with v as (
    select c.company_id
      from public.customers c
     where c.id = p_customer_id
  )
  select coalesce((select sum(s.total - s.paid_amount)
                     from public.sales s
                    where s.customer_id = p_customer_id
                      and s.company_id = (select company_id from v)
                      and s.status = 'confirmed'), 0)
       - coalesce((select sum(r.total)
                     from public.sale_returns r
                    where r.customer_id = p_customer_id
                      and r.company_id = (select company_id from v)
                      and r.status = 'confirmed'
                      and r.refund_method = 'credit_note'), 0)
       - coalesce((select sum(cp.amount)
                     from public.customer_payments cp
                    where cp.customer_id = p_customer_id
                      and cp.company_id = (select company_id from v)), 0)
       + coalesce((select sum(a.amount)
                     from public.customer_balance_adjustments a
                    where a.customer_id = p_customer_id
                      and a.company_id = (select company_id from v)), 0);
$function$
;
CREATE OR REPLACE FUNCTION public.dashboard_totals(p_company_id uuid, p_branch_id uuid DEFAULT NULL::uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
with tz as (
  select coalesce(c.timezone, 'Africa/Cairo') as name
    from public.companies c
   where c.id = p_company_id
),
bounds as (
  select (date_trunc('day', now() at time zone tz.name) at time zone tz.name) as today_start,
         (date_trunc('month', now() at time zone tz.name) at time zone tz.name) as month_start,
         case when p_from is null or p_to is null then null
              else p_from - (p_to - p_from) end as prev_from,
         p_from as prev_to
    from tz
),
confirmed_sales as (
  select s.id, s.total, s.paid_amount, s.sale_date,
         greatest(s.total - s.paid_amount, 0) as due
    from public.sales s
   where s.company_id = p_company_id
     and s.status = 'confirmed'
     and (p_branch_id is null or s.branch_id = p_branch_id)
),
cur as (
  select * from confirmed_sales
   where (p_from is null or sale_date >= p_from)
     and (p_to is null or sale_date <= p_to)
),
prev as (
  select cs.* from confirmed_sales cs, bounds b
   where b.prev_from is not null
     and cs.sale_date >= b.prev_from
     and cs.sale_date < b.prev_to
),
tday as (
  select cs.* from confirmed_sales cs, bounds b
   where cs.sale_date >= b.today_start
),
mth as (
  select cs.* from confirmed_sales cs, bounds b
   where cs.sale_date >= b.month_start
),
pay as (
  select sp.payment_method as method, sum(sp.amount) as amount
    from public.sale_payments sp
    join cur on cur.id = sp.sale_id
   group by sp.payment_method
),
prod as (
  select si.product_id, sum(si.quantity) as quantity, sum(si.line_total) as revenue
    from public.sale_items si
    join cur on cur.id = si.sale_id
   group by si.product_id
),
top_products as (
  select p.product_id, pr.name, p.quantity, p.revenue
    from prod p
    left join public.products pr on pr.id = p.product_id
   order by p.revenue desc
   limit 5
),
days as (
  select gs::date as day_local
    from tz, generate_series(
           (date_trunc('day', now() at time zone tz.name) - interval '6 days'),
           date_trunc('day', now() at time zone tz.name),
           interval '1 day') gs
),
daily as (
  select d.day_local,
         coalesce(sum(cs.total), 0) as sales_total,
         count(cs.id) as invoices
    from days d
    cross join tz
    left join confirmed_sales cs
      on (cs.sale_date at time zone tz.name)::date = d.day_local
   group by d.day_local
)
select jsonb_build_object(
  'period', jsonb_build_object(
    'invoices',    (select count(*) from cur),
    'sales_total', coalesce((select sum(total) from cur), 0),
    'paid_total',  coalesce((select sum(paid_amount) from cur), 0),
    'due_total',   coalesce((select sum(due) from cur), 0)
  ),
  'previous', jsonb_build_object(
    'invoices',    (select count(*) from prev),
    'sales_total', coalesce((select sum(total) from prev), 0),
    'paid_total',  coalesce((select sum(paid_amount) from prev), 0),
    'due_total',   coalesce((select sum(due) from prev), 0)
  ),
  'today', jsonb_build_object(
    'invoices',    (select count(*) from tday),
    'sales_total', coalesce((select sum(total) from tday), 0),
    'paid_total',  coalesce((select sum(paid_amount) from tday), 0),
    'due_total',   coalesce((select sum(due) from tday), 0)
  ),
  'month', jsonb_build_object(
    'invoices',    (select count(*) from mth),
    'sales_total', coalesce((select sum(total) from mth), 0),
    'paid_total',  coalesce((select sum(paid_amount) from mth), 0),
    'due_total',   coalesce((select sum(due) from mth), 0)
  ),
  'payments', coalesce((
    select jsonb_agg(jsonb_build_object('method', method, 'amount', amount) order by amount desc)
      from pay), '[]'::jsonb),
  'top_products', coalesce((
    select jsonb_agg(jsonb_build_object(
             'product_id', product_id,
             'name', coalesce(name, 'صنف محذوف'),
             'quantity', quantity,
             'revenue', revenue) order by revenue desc)
      from top_products), '[]'::jsonb),
  'daily', coalesce((
    select jsonb_agg(jsonb_build_object(
             'day', day_local,
             'sales_total', sales_total,
             'invoices', invoices) order by day_local)
      from daily), '[]'::jsonb)
)
$function$
;
CREATE OR REPLACE FUNCTION public.delete_tenant(p_tenant_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
begin
    delete from public.tenants where id = p_tenant_id;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.generate_company_alerts(p_company_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_created   integer := 0;
  v_id        uuid;
  v_key       text;
  v_today     text := to_char(current_date, 'YYYY-MM-DD');
  v_count     integer := 0;
  v_amount    numeric(15,4) := 0;
  v_name      text;
  v_until     timestamptz;
  v_lifetime  boolean := false;
  r           record;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  if not public.is_company_member(p_company_id) then
    raise exception 'Only a company member can refresh its notifications'
      using errcode = '42501';
  end if;

  -- (a) Products at or below their minimum, summed over every branch.
  for r in
    select p.id,
           p.name,
           p.min_stock,
           coalesce(sum(b.quantity_on_hand), 0) as qty
      from public.products p
      left join public.inventory_balances b
        on b.product_id = p.id
       and b.company_id = p.company_id
     where p.company_id = p_company_id
       and p.is_active = true
       and coalesce(p.min_stock, 0) > 0
     group by p.id, p.name, p.min_stock
    having coalesce(sum(b.quantity_on_hand), 0) <= p.min_stock
     order by coalesce(sum(b.quantity_on_hand), 0) asc
     limit 100
  loop
    if r.qty <= 0 then
      v_key := 'out_of_stock:' || r.id::text || ':' || v_today;
      v_id := public.notify_company(
        p_company_id,
        'out_of_stock',
        'critical',
        'نفد من المخزون: ' || r.name,
        'الرصيد صفر — الحد الأدنى ' || to_char(r.min_stock, 'FM999,999,990.####'),
        'inventory',
        r.id,
        v_key
      );
    else
      v_key := 'low_stock:' || r.id::text || ':' || v_today;
      v_id := public.notify_company(
        p_company_id,
        'low_stock',
        'warning',
        'مخزون منخفض: ' || r.name,
        'المتبقي ' || to_char(r.qty, 'FM999,999,990.####') ||
          ' — الحد الأدنى ' || to_char(r.min_stock, 'FM999,999,990.####'),
        'inventory',
        r.id,
        v_key
      );
    end if;

    if v_id is not null then
      v_created := v_created + 1;
    end if;
  end loop;

  -- (b) Confirmed invoices still unpaid after 30 days.
  select count(*), coalesce(sum(s.total - s.paid_amount), 0)
    into v_count, v_amount
    from public.sales s
   where s.company_id = p_company_id
     and s.status = 'confirmed'
     and s.payment_status <> 'paid'
     and s.total > s.paid_amount
     and s.sale_date < now() - interval '30 days';

  if v_count > 0 then
    v_key := 'unpaid_sales:' || v_today;
    v_id := public.notify_company(
      p_company_id,
      'unpaid_sales',
      'warning',
      'فواتير آجلة متأخرة',
      v_count::text || ' فاتورة بإجمالي ' ||
        to_char(v_amount, 'FM999,999,990.00') ||
        ' ج.م متأخرة أكثر من 30 يوم.',
      'sales',
      null,
      v_key
    );
    if v_id is not null then
      v_created := v_created + 1;
    end if;
  end if;

  -- (c) Subscription ending within a week (a lifetime licence never expires).
  select c.name, c.subscribed_until, coalesce(c.is_lifetime, false)
    into v_name, v_until, v_lifetime
    from public.companies c
   where c.id = p_company_id;

  if not v_lifetime
     and v_until is not null
     and v_until <= now() + interval '7 days' then
    v_key := 'subscription_expiring:' || to_char(v_until, 'YYYY-MM-DD');
    v_id := public.notify_company(
      p_company_id,
      'subscription_expiring',
      'critical',
      'الاشتراك ينتهي قريباً',
      'ينتهي اشتراك ' || coalesce(v_name, 'الشركة') || ' في ' ||
        to_char(v_until at time zone 'Africa/Cairo', 'YYYY-MM-DD') || '.',
      'subscription',
      null,
      v_key
    );
    if v_id is not null then
      v_created := v_created + 1;
    end if;
  end if;

  return v_created;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.get_admin_users()
 RETURNS TABLE(user_id uuid, full_name text, email text, is_platform_admin boolean, is_platform_staff boolean, created_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if not public.is_platform_admin() then
    raise exception 'Access denied: platform admin only';
  end if;

  return query
  select 
    p.user_id, 
    p.full_name, 
    u.email::text, 
    p.is_platform_admin, 
    p.is_platform_staff,
    p.created_at
  from public.profiles p
  join auth.users u on u.id = p.user_id
  order by p.created_at desc;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.get_all_tenants_data()
 RETURNS TABLE(id uuid, name text, email text, plan text, expires_at date, created_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
begin
    return query
    select t.id, t.name, p.email, t.plan, t.expires_at, t.created_at
    from public.tenants t
    left join public.profiles p on p.tenant_id = t.id and p.role = 'admin'
    order by t.created_at desc;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.get_audit_logs(p_action_prefix text DEFAULT NULL::text, p_entity_type text DEFAULT NULL::text, p_search text DEFAULT NULL::text, p_limit integer DEFAULT 100, p_offset integer DEFAULT 0)
 RETURNS TABLE(id uuid, created_at timestamp with time zone, actor_user_id uuid, actor_email text, action text, entity_type text, entity_id uuid, entity_label text, reason text, before_state jsonb, after_state jsonb, metadata jsonb)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_platform_admin() THEN
    RAISE EXCEPTION 'unauthorized' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT al.id, al.created_at, al.actor_user_id, al.actor_email,
         al.action, al.entity_type, al.entity_id, al.entity_label,
         al.reason, al.before_state, al.after_state, al.metadata
    FROM public.audit_logs al
   WHERE (p_action_prefix IS NULL
          OR al.action LIKE p_action_prefix || '%')
     AND (p_entity_type IS NULL
          OR al.entity_type = p_entity_type)
     AND (p_search IS NULL OR length(trim(p_search)) = 0
          OR al.entity_label ILIKE '%' || p_search || '%'
          OR al.actor_email  ILIKE '%' || p_search || '%'
          OR al.reason       ILIKE '%' || p_search || '%')
   ORDER BY al.created_at DESC
   LIMIT  GREATEST(1, LEAST(COALESCE(p_limit, 100), 500))
   OFFSET GREATEST(0, COALESCE(p_offset, 0));
END;
$function$
;
CREATE OR REPLACE FUNCTION public.get_customer_invoices(p_company_id uuid, p_customer_id uuid, p_limit integer DEFAULT 20)
 RETURNS TABLE(id uuid, invoice_number text, sale_date timestamp with time zone, total numeric, paid_at_sale numeric, payment_status text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select
      s.id, s.invoice_number, s.sale_date::timestamptz,
      s.total, s.paid_amount as paid_at_sale, s.payment_status
    from public.sales s
    where s.company_id   = p_company_id
      and s.customer_id  = p_customer_id
      and s.status       = 'confirmed'
    order by s.sale_date desc
    limit coalesce(p_limit, 20);
end;
$function$
;
CREATE OR REPLACE FUNCTION public.get_customer_statement(p_company_id uuid, p_customer_id uuid, p_from_date date DEFAULT NULL::date, p_to_date date DEFAULT NULL::date)
 RETURNS TABLE(entry_type text, entry_id uuid, entry_date timestamp with time zone, ref_number text, method text, amount numeric, paid_amount numeric, remaining numeric, notes text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select
      'sale'::text as entry_type, s.id as entry_id,
      s.sale_date::timestamptz as entry_date,
      s.invoice_number as ref_number, null::text as method,
      s.total as amount, s.paid_amount as paid_amount,
      (s.total - s.paid_amount) as remaining, s.notes as notes
    from public.sales s
    where s.company_id  = p_company_id
      and s.customer_id = p_customer_id
      and s.status      = 'confirmed'
      and (p_from_date is null or s.sale_date::date >= p_from_date)
      and (p_to_date   is null or s.sale_date::date <= p_to_date)

    union all

    select
      'payment'::text as entry_type, cp.id as entry_id,
      cp.created_at as entry_date, null::text as ref_number,
      cp.method as method, cp.amount as amount,
      null::numeric as paid_amount, null::numeric as remaining,
      cp.notes as notes
    from public.customer_payments cp
    where cp.company_id  = p_company_id
      and cp.customer_id = p_customer_id
      and (p_from_date is null or cp.created_at::date >= p_from_date)
      and (p_to_date   is null or cp.created_at::date <= p_to_date)

    order by entry_date asc;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.get_customer_unpaid_invoices(p_company_id uuid, p_customer_id uuid)
 RETURNS TABLE(id uuid, invoice_number text, sale_date timestamp with time zone, total numeric, paid_amount numeric, remaining numeric, payment_status text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select
      s.id, s.invoice_number, s.sale_date::timestamptz,
      s.total, s.paid_amount,
      (s.total - s.paid_amount) as remaining,
      s.payment_status
    from public.sales s
    where s.company_id    = p_company_id
      and s.customer_id   = p_customer_id
      and s.status        = 'confirmed'
      and s.paid_amount   < s.total
    order by s.sale_date asc;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.get_database_usage()
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
DECLARE
  v_total_size text;
  v_total_bytes bigint;
  -- افتراضي: حد الخطة المجانية 500 ميجا. يمكنك تعديل هذا الرقم إذا رقيت لخطة Pro (8 جيجا = 8192)
  v_limit_mb int := 500; 
  v_limit_bytes bigint;
  v_usage_percent numeric;
BEGIN
  -- التحقق من صلاحية الأدمن
  IF NOT EXISTS (SELECT 1 FROM public.profiles WHERE user_id = auth.uid() AND is_platform_admin = true) THEN
    RAISE EXCEPTION 'Access denied. Platform admin only.';
  END IF;

  -- جلب حجم قاعدة البيانات
  SELECT pg_size_pretty(pg_database_size(current_database())) INTO v_total_size;
  SELECT pg_database_size(current_database()) INTO v_total_bytes;
  
  v_limit_bytes := v_limit_mb * 1024 * 1024;
  v_usage_percent := (v_total_bytes::numeric / v_limit_bytes) * 100;

  RETURN json_build_object(
    'db_size_pretty', v_total_size,
    'db_size_bytes', v_total_bytes,
    'limit_mb', v_limit_mb,
    'usage_percent', round(v_usage_percent, 2)
  );
END;
$function$
;
CREATE OR REPLACE FUNCTION public.get_main_warehouse_stock_for_rep(p_company_id uuid)
 RETURNS TABLE(product_id uuid, product_name text, sku text, unit_id uuid, unit_name text, quantity_on_hand numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_main_wh uuid; v_branch_id uuid;
begin
  if not exists (select 1 from sales_reps where user_id = auth.uid() and company_id = p_company_id and is_active = true) then raise exception 'Permission denied'; end if;
  
  select id, branch_id into v_main_wh, v_branch_id from warehouses where company_id = p_company_id and kind = 'main' limit 1;
  if v_main_wh is null then return; end if;

  return query
    select p.id, p.name, p.sku, p.default_unit_id, u.name, ib.quantity_on_hand
    from inventory_balances ib
    join products p on p.id = ib.product_id and p.company_id = p_company_id
    left join units u on u.id = p.default_unit_id
    where ib.branch_id = v_branch_id and ib.company_id = p_company_id and ib.quantity_on_hand > 0
    order by p.name;
end $function$
;
CREATE OR REPLACE FUNCTION public.get_my_companies()
 RETURNS SETOF companies
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select c.*
    from public.companies c
    join public.company_members m
      on m.company_id = c.id
   where m.user_id = auth.uid()
     and m.is_active
   order by c.name;
$function$
;
CREATE OR REPLACE FUNCTION public.get_my_role()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
    SELECT role FROM public.profiles WHERE id = auth.uid();
$function$
;
CREATE OR REPLACE FUNCTION public.get_my_tenant()
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  SELECT tenant_id FROM public.profiles WHERE id = auth.uid();
$function$
;
CREATE OR REPLACE FUNCTION public.get_my_tenant_id()
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
    SELECT COALESCE(
        NULLIF(current_setting('request.jwt.claims', true)::jsonb
               -> 'app_metadata' ->> 'tenant_id', '')::uuid,
        (SELECT tenant_id FROM profiles
          WHERE id = auth.uid() AND deleted_at IS NULL LIMIT 1)
    );
$function$
;
CREATE OR REPLACE FUNCTION public.get_platform_overview()
 RETURNS TABLE(companies_total integer, companies_active integer, companies_trial integer, companies_suspended integer, companies_lifetime integer, companies_new_today integer, companies_new_this_month integer, companies_new_this_year integer, companies_active_last_7d integer, users_total integer, branches_total integer, sales_total bigint, sales_today bigint, sales_this_month bigint, products_total bigint, customers_total bigint, revenue_total numeric, revenue_this_month numeric, computed_at timestamp with time zone, recent_companies jsonb)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_now          timestamptz := now();
  v_today_start  timestamptz :=
    date_trunc('day',   v_now AT TIME ZONE 'Africa/Cairo') AT TIME ZONE 'Africa/Cairo';
  v_month_start  timestamptz :=
    date_trunc('month', v_now AT TIME ZONE 'Africa/Cairo') AT TIME ZONE 'Africa/Cairo';
  v_year_start   timestamptz :=
    date_trunc('year',  v_now AT TIME ZONE 'Africa/Cairo') AT TIME ZONE 'Africa/Cairo';
  v_7d_ago       timestamptz := v_now - interval '7 days';
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_platform_admin() THEN
    RAISE EXCEPTION 'unauthorized' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT
    (SELECT COUNT(*)::int FROM public.companies),
    (SELECT COUNT(*)::int FROM public.companies
      WHERE subscription_status = 'active'
        AND NOT is_suspended AND NOT is_lifetime),
    (SELECT COUNT(*)::int FROM public.companies
      WHERE subscription_status = 'trial' AND NOT is_suspended),
    (SELECT COUNT(*)::int FROM public.companies WHERE is_suspended = true),
    (SELECT COUNT(*)::int FROM public.companies
      WHERE is_lifetime = true AND NOT is_suspended),
    (SELECT COUNT(*)::int FROM public.companies WHERE created_at >= v_today_start),
    (SELECT COUNT(*)::int FROM public.companies WHERE created_at >= v_month_start),
    (SELECT COUNT(*)::int FROM public.companies WHERE created_at >= v_year_start),
    (SELECT COUNT(*)::int FROM public.companies WHERE updated_at >= v_7d_ago),
    (SELECT COUNT(*)::int FROM public.profiles),
    (SELECT COUNT(*)::int FROM public.branches),
    (SELECT COUNT(*)::bigint FROM public.sales
      WHERE status IS DISTINCT FROM 'voided'),
    (SELECT COUNT(*)::bigint FROM public.sales
      WHERE status IS DISTINCT FROM 'voided' AND sale_date >= v_today_start),
    (SELECT COUNT(*)::bigint FROM public.sales
      WHERE status IS DISTINCT FROM 'voided' AND sale_date >= v_month_start),
    (SELECT COUNT(*)::bigint FROM public.products),
    (SELECT COUNT(*)::bigint FROM public.customers),
    (SELECT COALESCE(SUM(amount), 0)::numeric FROM public.subscription_payments),
    (SELECT COALESCE(SUM(amount), 0)::numeric FROM public.subscription_payments
      WHERE created_at >= v_month_start),
    v_now,
    (SELECT COALESCE(
              jsonb_agg(to_jsonb(t) ORDER BY t.created_at DESC),
              '[]'::jsonb)
       FROM (
         SELECT id, name, subscription_status, is_suspended, is_lifetime, created_at
           FROM public.companies
          ORDER BY created_at DESC
          LIMIT 5
       ) AS t
    );
END;
$function$
;
CREATE OR REPLACE FUNCTION public.get_platform_team()
 RETURNS TABLE(user_id uuid, full_name text, email text, is_platform_admin boolean, is_platform_staff boolean, created_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if not public.is_platform_admin() then
    raise exception 'Access denied: platform admin only';
  end if;

  return query
  select 
    p.user_id, 
    p.full_name, 
    u.email::text, 
    p.is_platform_admin, 
    p.is_platform_staff,
    p.created_at
  from public.profiles p
  join auth.users u on u.id = p.user_id
  where p.is_platform_admin = true OR p.is_platform_staff = true -- ✅ الفلتر هنا فقط
  order by p.created_at desc;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.get_pos_catalogue(p_company_id uuid, p_branch_id uuid)
 RETURNS TABLE(product_id uuid, product_name text, default_unit_id uuid, default_unit_name text, default_price numeric, min_price numeric, max_price numeric, barcode text, sku text, stock_qty numeric, extra_units jsonb)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select
      p.id, p.name, p.default_unit_id,
      coalesce(du.name, 'قطعة'),
      coalesce(p.selling_price, 0),
      p.min_selling_price, p.max_selling_price,
      p.barcode, p.sku,
      coalesce((
        select ib.quantity_on_hand from inventory_balances ib
        where ib.product_id = p.id and ib.branch_id = p_branch_id limit 1
      ), 0),
      coalesce((
        select jsonb_agg(jsonb_build_object(
          'id', pu.id, 'unit_id', pu.unit_id, 'unit_name', u.name,
          'conversion_factor', pu.conversion_factor,
          'selling_price', pu.selling_price,
          'min_selling_price', pu.min_selling_price,
          'max_selling_price', pu.max_selling_price
        ) order by u.name)
        from product_units pu
        join units u on u.id = pu.unit_id
        where pu.product_id = p.id
      ), '[]'::jsonb)
    from products p
    left join units du on du.id = p.default_unit_id
    where p.company_id = p_company_id and p.is_active = true
    order by p.name;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.get_pos_customers(p_company_id uuid)
 RETURNS TABLE(id uuid, name text, phone text, balance numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select c.id, c.name, c.phone, coalesce(c.balance, 0)
    from customers c
    where c.company_id = p_company_id and c.is_active = true
    order by c.name;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.get_rep_collections(p_company_id uuid, p_sales_rep_id uuid, p_from_date date DEFAULT NULL::date, p_to_date date DEFAULT NULL::date)
 RETURNS TABLE(id uuid, customer_id uuid, customer_name text, amount numeric, method text, reference text, notes text, created_at timestamp with time zone)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select
      cp.id, cp.customer_id, c.name as customer_name,
      cp.amount, cp.method, cp.reference, cp.notes, cp.created_at
    from public.customer_payments cp
    left join public.customers c
      on c.id = cp.customer_id and c.company_id = cp.company_id
    where cp.company_id    = p_company_id
      and cp.sales_rep_id  = p_sales_rep_id
      and (p_from_date is null or cp.created_at::date >= p_from_date)
      and (p_to_date   is null or cp.created_at::date <= p_to_date)
    order by cp.created_at desc;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.get_rep_custody_dashboard(p_company_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_rep_id uuid;
begin
  select id into v_rep_id
  from sales_reps
  where user_id = auth.uid()
    and company_id = p_company_id
    and is_active = true;
  if v_rep_id is null then
    raise exception 'Not an active rep in this company';
  end if;

  return (
    select to_jsonb(s)
    from rep_custody_summary s
    where s.sales_rep_id = v_rep_id
  );
end $function$
;
CREATE OR REPLACE FUNCTION public.get_rep_custody_ledger_cash(p_company_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(id uuid, transaction_date timestamp with time zone, direction text, amount numeric, source_type text, reference text, notes text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_t uuid;
begin
  -- إصلاح: استخدام sr.id
  select sr.treasury_id into v_t from sales_reps sr
  where sr.user_id = auth.uid() and sr.company_id = p_company_id and sr.is_active = true;
  
  if v_t is null then raise exception 'No active custody treasury'; end if;
  
  return query select ct.id, ct.transaction_date, ct.direction, ct.amount,
    ct.source_type, ct.reference, ct.notes
    from cash_transactions ct
    where ct.treasury_id = v_t
      and (p_from is null or ct.transaction_date >= p_from)
      and (p_to is null or ct.transaction_date <= p_to)
    order by ct.transaction_date desc;
end $function$
;
CREATE OR REPLACE FUNCTION public.get_rep_dashboard(p_company_id uuid, p_sales_rep_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return (
    with
      v_today as (select date_trunc('day',   now()) as ts),
      v_month as (select date_trunc('month', now()) as ts)
    select jsonb_build_object(
      'today_sales', coalesce((
        select sum(total) from public.sales
        where company_id   = p_company_id
          and sales_rep_id = p_sales_rep_id
          and status      <> 'cancelled'
          and sale_date   >= (select ts from v_today)
      ), 0),
      'today_invoices', coalesce((
        select count(*) from public.sales
        where company_id   = p_company_id
          and sales_rep_id = p_sales_rep_id
          and status      <> 'cancelled'
          and sale_date   >= (select ts from v_today)
      ), 0),
      'today_collections', coalesce((
        select sum(amount) from public.customer_payments
        where company_id   = p_company_id
          and sales_rep_id = p_sales_rep_id
          and created_at  >= (select ts from v_today)
      ), 0),
      'month_sales', coalesce((
        select sum(total) from public.sales
        where company_id   = p_company_id
          and sales_rep_id = p_sales_rep_id
          and status      <> 'cancelled'
          and sale_date   >= (select ts from v_month)
      ), 0),
      'customers_count', coalesce((
        select count(*) from public.customers
        where company_id = p_company_id
      ), 0),
      'monthly_target', coalesce((
        select r.target
        from public.sales_reps sr
        join public.reps r on r.id = sr.rep_id
        where sr.id = p_sales_rep_id
        limit 1
      ), 0),
      'recent_sales', coalesce((
        select jsonb_agg(row_to_json(x)) from (
          select invoice_number as title, total as amount, sale_date as date
          from public.sales
          where company_id   = p_company_id
            and sales_rep_id = p_sales_rep_id
            and status      <> 'cancelled'
          order by sale_date desc limit 3
        ) x
      ), '[]'::jsonb),
      'recent_payments', coalesce((
        select jsonb_agg(row_to_json(x)) from (
          select amount, created_at as date
          from public.customer_payments
          where company_id   = p_company_id
            and sales_rep_id = p_sales_rep_id
          order by created_at desc limit 3
        ) x
      ), '[]'::jsonb)
    )
  );
end;
$function$
;
CREATE OR REPLACE FUNCTION public.get_rep_own_stock(p_company_id uuid)
 RETURNS TABLE(product_id uuid, product_name text, sku text, unit_name text, quantity_on_hand numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_wh uuid;
begin
  select warehouse_id into v_wh
  from public.sales_reps
  where user_id = auth.uid()
    and company_id = p_company_id
    and is_active = true;

  if v_wh is null then
    return;
  end if;

  return query
    select p.id, p.name, p.sku,
           u.name,
           wb.quantity_on_hand
    from public.warehouse_balances wb
    join public.products p
      on p.id = wb.product_id and p.company_id = p_company_id
    left join public.units u on u.id = p.default_unit_id
    where wb.warehouse_id = v_wh
      and wb.company_id = p_company_id
      and wb.quantity_on_hand > 0
    order by p.name;
end $function$
;
CREATE OR REPLACE FUNCTION public.get_rep_reports(p_company_id uuid, p_sales_rep_id uuid, p_from_date date, p_to_date date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return (
    with
      v_sales as (
        select s.id, s.total, s.sale_date, s.customer_id
        from public.sales s
        where s.company_id   = p_company_id
          and s.sales_rep_id = p_sales_rep_id
          and s.status      <> 'cancelled'
          and s.sale_date::date between p_from_date and p_to_date
      ),
      v_payments as (
        select cp.id, cp.amount, cp.method, cp.created_at, cp.customer_id
        from public.customer_payments cp
        where cp.company_id   = p_company_id
          and cp.sales_rep_id = p_sales_rep_id
          and cp.created_at::date between p_from_date and p_to_date
      ),
      v_returns as (
        select sr.id, sr.total
        from public.sale_returns sr
        where sr.company_id   = p_company_id
          and sr.sales_rep_id = p_sales_rep_id
          and sr.status       = 'confirmed'
          and sr.return_date  between p_from_date and p_to_date
      )
    select jsonb_build_object(
      'sales_total',       coalesce((select sum(total)   from v_sales), 0),
      'sales_count',       coalesce((select count(*)     from v_sales), 0),
      'collections_total', coalesce((select sum(amount)  from v_payments), 0),
      'collections_count', coalesce((select count(*)     from v_payments), 0),
      'returns_total',     coalesce((select sum(total)   from v_returns), 0),
      'returns_count',     coalesce((select count(*)     from v_returns), 0),
      'net_total',
        coalesce((select sum(total)  from v_sales), 0)
        - coalesce((select sum(total) from v_returns), 0),
      'daily_sales', coalesce((
        select jsonb_agg(row_to_json(d) order by d.day) from (
          select sale_date::date as day, sum(total) as total, count(*) as invoices
          from v_sales group by sale_date::date
        ) d
      ), '[]'::jsonb),
      'by_method', coalesce((
        select jsonb_agg(row_to_json(m) order by m.total desc) from (
          select method, sum(amount) as total, count(*) as count
          from v_payments group by method
        ) m
      ), '[]'::jsonb),
      'top_products', coalesce((
        select jsonb_agg(row_to_json(p) order by p.total desc) from (
          select si.product_id, pr.name as product_name,
                 sum(si.quantity) as qty, sum(si.line_total) as total
          from public.sale_items si
          join v_sales v on v.id = si.sale_id
          join public.products pr on pr.id = si.product_id
          group by si.product_id, pr.name limit 5
        ) p
      ), '[]'::jsonb),
      'top_customers', coalesce((
        select jsonb_agg(row_to_json(c) order by c.total desc) from (
          select s.customer_id, cu.name as customer_name,
                 sum(s.total) as total, count(*) as invoices
          from v_sales s
          join public.customers cu on cu.id = s.customer_id
          where s.customer_id is not null
          group by s.customer_id, cu.name limit 5
        ) c
      ), '[]'::jsonb),
      'debts_total', coalesce((
        select sum(balance) from public.customers
        where company_id = p_company_id and is_active = true and balance > 0
      ), 0),
      'debts', coalesce((
        select jsonb_agg(row_to_json(dd) order by dd.balance desc) from (
          select c.id as customer_id, c.name as customer_name, c.balance, c.phone
          from public.customers c
          where c.company_id = p_company_id and c.is_active = true and c.balance > 0
          order by c.balance desc limit 20
        ) dd
      ), '[]'::jsonb)
    )
  );
end;
$function$
;
CREATE OR REPLACE FUNCTION public.get_rep_returns(p_company_id uuid, p_sales_rep_id uuid, p_from_date date DEFAULT NULL::date, p_to_date date DEFAULT NULL::date)
 RETURNS TABLE(id uuid, return_number text, return_date timestamp with time zone, total numeric, status text, refund_method text, customer_id uuid, customer_name text, sale_id uuid, invoice_number text, notes text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select
      sr.id, sr.return_number, sr.return_date::timestamptz, sr.total,
      sr.status, sr.refund_method, sr.customer_id,
      c.name as customer_name, sr.sale_id, s.invoice_number, sr.notes
    from public.sale_returns sr
    left join public.customers c
      on c.id = sr.customer_id and c.company_id = sr.company_id
    left join public.sales s
      on s.id = sr.sale_id and s.company_id = sr.company_id
    where sr.company_id    = p_company_id
      and sr.sales_rep_id  = p_sales_rep_id
      and (p_from_date is null or sr.return_date >= p_from_date)
      and (p_to_date   is null or sr.return_date <= p_to_date)
    order by sr.return_date desc, sr.created_at desc;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.get_rep_sale_detail(p_sale_id uuid, p_company_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_result jsonb;
begin
  select jsonb_build_object(
    'id', s.id,
    'invoice_number', s.invoice_number,
    'customer_id', s.customer_id,
    'customer_name', coalesce(c.name, 'عميل نقدي'),
    'customer_phone', c.phone,
    'sale_date', s.sale_date,
    'status', s.status,
    'payment_status', s.payment_status,
    'subtotal', s.subtotal,
    'discount', s.discount,
    'tax_amount', s.tax_amount,
    'total', s.total,
    'paid_amount', s.paid_amount,
    'notes', s.notes,
    'confirmed_at', s.confirmed_at,
    'items', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', si.id,
        'product_id', si.product_id,
        'product_name', coalesce(p.name, 'منتج محذوف'),
        'unit_id', si.unit_id,
        'unit_name', coalesce(u.name, 'قطعة'),
        'quantity', si.quantity,
        'unit_price', si.unit_price,
        'line_total', si.line_total
      ) order by si.id)
      from sale_items si
      left join products p on p.id = si.product_id
      left join units u on u.id = si.unit_id
      where si.sale_id = s.id
    ), '[]'::jsonb)
  ) into v_result
  from sales s
  left join customers c on c.id = s.customer_id
  where s.id = p_sale_id and s.company_id = p_company_id;

  return v_result;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.get_rep_sales(p_company_id uuid, p_sales_rep_id uuid, p_from_date timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to_date timestamp with time zone DEFAULT NULL::timestamp with time zone, p_search text DEFAULT NULL::text, p_limit integer DEFAULT 100)
 RETURNS TABLE(id uuid, invoice_number text, customer_id uuid, customer_name text, sale_date timestamp with time zone, subtotal numeric, discount numeric, total numeric, paid_amount numeric, payment_status text, status text, item_count integer, confirmed_at timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select
    s.id,
    s.invoice_number,
    s.customer_id,
    coalesce(c.name, 'عميل نقدي'),
    s.sale_date,
    coalesce(s.subtotal, 0),
    coalesce(s.discount, 0),
    coalesce(s.total, 0),
    coalesce(s.paid_amount, 0),
    s.payment_status,
    s.status,
    coalesce((select count(*) from sale_items si where si.sale_id = s.id), 0)::integer,
    s.confirmed_at
  from sales s
  left join customers c on c.id = s.customer_id
  where s.company_id = p_company_id
    and s.sales_rep_id = p_sales_rep_id
    and s.status <> 'draft'
    and (p_from_date is null or s.sale_date >= p_from_date)
    and (p_to_date is null or s.sale_date <= p_to_date)
    and (
      p_search is null or p_search = ''
      or s.invoice_number ilike '%' || p_search || '%'
      or coalesce(c.name, '') ilike '%' || p_search || '%'
    )
  order by s.sale_date desc
  limit p_limit;
$function$
;
CREATE OR REPLACE FUNCTION public.get_rep_stock_requests(p_company_id uuid)
 RETURNS TABLE(id uuid, items jsonb, status text, admin_notes text, created_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_rep_id uuid;
begin
  select sr.id into v_rep_id from public.sales_reps sr
  where sr.user_id = auth.uid() and sr.company_id = p_company_id and sr.is_active = true;
  if v_rep_id is null then raise exception 'Not an active rep'; end if;

  return query
    select r.id,
      (select jsonb_agg(jsonb_build_object(
          'product_id', p.id, 'product_name', p.name,
          'quantity', (i->>'quantity')::numeric))
       from jsonb_array_elements(r.items) i
       join public.products p on p.id = (i->>'product_id')::uuid) as items_list,
      r.status, r.admin_notes, r.created_at
    from public.custody_stock_requests r
    where r.sales_rep_id = v_rep_id
    order by r.created_at desc;
end $function$
;
CREATE OR REPLACE FUNCTION public.get_rep_targets_commissions(p_company_id uuid, p_sales_rep_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_base    jsonb;
  v_rep_id  uuid;
  v_month   date := date_trunc('month', current_date)::date;
  v_target  numeric;
  v_rate    numeric;
  v_history jsonb;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  v_base := public.get_rep_targets_commissions_base(p_company_id, p_sales_rep_id);

  select rep_id into v_rep_id
  from public.sales_reps
  where id = p_sales_rep_id and company_id = p_company_id;

  v_target := coalesce(
    public.rep_target_value(
      p_company_id, p_sales_rep_id, v_rep_id, 'monthly_target', v_month),
    (v_base->>'target')::numeric,
    0);
  v_rate := coalesce(
    public.rep_target_value(
      p_company_id, p_sales_rep_id, v_rep_id, 'net_sales_commission', v_month),
    (v_base->>'commission_rate')::numeric,
    0);

  -- كل شهر في السجل بياخد هدفه ونسبته هو، مش هدف النهاردة
  select coalesce(
           jsonb_agg(
             elem || jsonb_build_object(
               'target', coalesce(
                 public.rep_target_value(
                   p_company_id, p_sales_rep_id, v_rep_id, 'monthly_target',
                   ((elem->>'month') || '-01')::date),
                 (v_base->>'target')::numeric, 0),
               'commission_rate', coalesce(
                 public.rep_target_value(
                   p_company_id, p_sales_rep_id, v_rep_id,
                   'net_sales_commission',
                   ((elem->>'month') || '-01')::date),
                 (v_base->>'commission_rate')::numeric, 0),
               'commission_due', round(
                 coalesce((elem->>'net_sales')::numeric, 0)
                 * coalesce(
                     public.rep_target_value(
                       p_company_id, p_sales_rep_id, v_rep_id,
                       'net_sales_commission',
                       ((elem->>'month') || '-01')::date),
                     (v_base->>'commission_rate')::numeric, 0)
                 / 100.0, 2)
             )
             order by (elem->>'month') desc
           ),
           '[]'::jsonb
         )
    into v_history
  from jsonb_array_elements(
         coalesce(v_base->'monthly_history', '[]'::jsonb)
       ) as elem;

  return v_base || jsonb_build_object(
    'target',          v_target,
    'commission_rate', v_rate,
    'monthly_history', v_history
  );
end;
$function$
;
CREATE OR REPLACE FUNCTION public.get_rep_targets_commissions_base(p_company_id uuid, p_sales_rep_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return (
    with
      v_period as (
        select
          date_trunc('month', now())::date as month_start,
          (date_trunc('month', now()) + interval '1 month - 1 day')::date as month_end,
          now()::date as today
      ),
      v_rep as (
        select
          sr.id as sales_rep_id,
          coalesce(r.target, 0) as target,
          coalesce(r.commission, 0) as commission_rate
        from public.sales_reps sr
        left join public.reps r on r.id = sr.rep_id
        where sr.id = p_sales_rep_id
          and sr.company_id = p_company_id
        limit 1
      ),
      v_sales as (
        select date_trunc('month', sale_date)::date as month,
               sum(total) as gross_sales, count(*) as invoices
        from public.sales
        where company_id   = p_company_id
          and sales_rep_id = p_sales_rep_id
          and status      <> 'cancelled'
          and sale_date   >= date_trunc('month', now()) - interval '5 months'
        group by date_trunc('month', sale_date)::date
      ),
      v_returns as (
        select date_trunc('month', return_date)::date as month,
               sum(total) as returns
        from public.sale_returns
        where company_id   = p_company_id
          and sales_rep_id = p_sales_rep_id
          and status       = 'confirmed'
          and return_date >= date_trunc('month', now()) - interval '5 months'
        group by date_trunc('month', return_date)::date
      ),
      v_monthly as (
        select
          coalesce(s.month, r.month) as month,
          coalesce(s.gross_sales, 0) as gross_sales,
          coalesce(r.returns, 0) as returns,
          coalesce(s.invoices, 0) as invoices,
          (coalesce(s.gross_sales, 0) - coalesce(r.returns, 0)) as net_sales
        from v_sales s
        full outer join v_returns r on r.month = s.month
      )
    select jsonb_build_object(
      'target',            coalesce((select target          from v_rep), 0),
      'commission_rate',   coalesce((select commission_rate from v_rep), 0),
      'current_month',     (select to_char(month_start, 'YYYY-MM') from v_period),
      'current_gross_sales', coalesce((
        select gross_sales from v_monthly where month = (select month_start from v_period)
      ), 0),
      'current_returns', coalesce((
        select returns from v_monthly where month = (select month_start from v_period)
      ), 0),
      'current_net_sales', coalesce((
        select net_sales from v_monthly where month = (select month_start from v_period)
      ), 0),
      'current_invoices', coalesce((
        select invoices from v_monthly where month = (select month_start from v_period)
      ), 0),
      'days_in_month',     (select extract(day from month_end)::int from v_period),
      'days_elapsed',      (select extract(day from today)::int from v_period),
      'monthly_history', coalesce((
        select jsonb_agg(row_to_json(m) order by m.month desc) from (
          select to_char(month, 'YYYY-MM') as month,
                 gross_sales, returns, net_sales, invoices
          from v_monthly order by month desc limit 6
        ) m
      ), '[]'::jsonb)
    )
  );
end;
$function$
;
CREATE OR REPLACE FUNCTION public.get_rep_visits(p_company_id uuid, p_sales_rep_id uuid, p_from_date date DEFAULT NULL::date, p_to_date date DEFAULT NULL::date)
 RETURNS TABLE(id uuid, customer_id uuid, customer_name text, visit_date timestamp with time zone, latitude numeric, longitude numeric, purpose text, notes text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select
      v.id, v.customer_id, c.name as customer_name, v.visit_date,
      v.latitude, v.longitude, v.purpose, v.notes
    from public.sales_rep_visits v
    left join public.customers c
      on c.id = v.customer_id and c.company_id = v.company_id
    where v.company_id    = p_company_id
      and v.sales_rep_id  = p_sales_rep_id
      and (p_from_date is null or v.visit_date::date >= p_from_date)
      and (p_to_date   is null or v.visit_date::date <= p_to_date)
    order by v.visit_date desc;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.get_returnable_sale_items(p_company_id uuid, p_sale_id uuid)
 RETURNS TABLE(id uuid, product_id uuid, product_name text, unit_id uuid, unit_name text, quantity numeric, already_returned numeric, unit_price numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select
      si.id, si.product_id, p.name as product_name,
      si.unit_id, u.name as unit_name, si.quantity,
      coalesce((
        select sum(sri.quantity)
        from public.sale_return_items sri
        join public.sale_returns sr on sr.id = sri.return_id
        where sri.sale_item_id = si.id and sr.status = 'confirmed'
      ), 0) as already_returned,
      si.unit_price
    from public.sale_items si
    join public.products p on p.id = si.product_id
    left join public.units u on u.id = si.unit_id
    where si.sale_id    = p_sale_id
      and si.company_id = p_company_id;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.get_returnable_sales(p_company_id uuid, p_customer_id uuid, p_limit integer DEFAULT 20)
 RETURNS TABLE(id uuid, invoice_number text, sale_date timestamp with time zone, total numeric, customer_id uuid, customer_name text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  return query
    select
      s.id, s.invoice_number, s.sale_date::timestamptz,
      s.total, s.customer_id, c.name
    from public.sales s
    left join public.customers c
      on c.id = s.customer_id and c.company_id = s.company_id
    where s.company_id  = p_company_id
      and s.customer_id = p_customer_id
      and s.status      = 'confirmed'
    order by s.sale_date desc
    limit coalesce(p_limit, 20);
end;
$function$
;
CREATE OR REPLACE FUNCTION public.get_super_admin_overview()
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
DECLARE
    v_is_admin boolean;
    v_total_companies int;
    v_active_companies int;
    v_suspended_companies int;
    v_total_users int;
    v_total_invoices int;
    v_total_revenue numeric;
    v_total_expenses numeric;
    v_net_profit numeric;
    v_recent_companies json;
BEGIN
    SELECT is_platform_admin INTO v_is_admin FROM public.profiles WHERE user_id = auth.uid();
    IF NOT COALESCE(v_is_admin, false) THEN
        RAISE EXCEPTION 'Access denied. Platform admin only.';
    END IF;

    SELECT count(*) INTO v_total_companies FROM public.companies;
    SELECT count(*) INTO v_active_companies FROM public.companies WHERE is_active = true;
    SELECT count(*) INTO v_suspended_companies FROM public.companies WHERE is_active = false;
    
    SELECT count(*) INTO v_total_users FROM auth.users;
    SELECT count(*) INTO v_total_invoices FROM public.sales;

    -- الإيرادات
    SELECT COALESCE(sum(amount), 0) INTO v_total_revenue FROM public.subscription_payments;
    
    -- المصروفات
    SELECT COALESCE(sum(amount), 0) INTO v_total_expenses FROM public.operating_expenses;
    
    -- صافي الربح
    v_net_profit := v_total_revenue - v_total_expenses;

    SELECT json_agg(t) INTO v_recent_companies
    FROM (
        SELECT id, name, created_at, is_active
        FROM public.companies
        ORDER BY created_at DESC
        LIMIT 5
    ) t;

    RETURN json_build_object(
        'total_companies', v_total_companies,
        'active_companies', v_active_companies,
        'suspended_companies', v_suspended_companies,
        'total_users', v_total_users,
        'total_invoices', v_total_invoices,
        'total_revenue', v_total_revenue,
        'total_expenses', v_total_expenses,
        'net_profit', v_net_profit,
        'recent_companies', COALESCE(v_recent_companies, '[]'::json)
    );
END;
$function$
;
CREATE OR REPLACE FUNCTION public.get_sync_overview()
 RETURNS TABLE(devices_total integer, devices_active_24h integer, devices_active_7d integer, devices_stale_30d integer, devices_never_synced integer, invoices_with_device integer, invoices_synced integer, invoices_pending integer, computed_at timestamp with time zone, devices json)
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
DECLARE
    v_computed_at timestamptz := now();
BEGIN
    -- التحقق من صلاحية أدمن المنصة
    IF NOT EXISTS (
        SELECT 1 FROM public.profiles 
        WHERE user_id = auth.uid() AND is_platform_admin = true
    ) THEN
        RAISE EXCEPTION 'Access denied. Platform admin only.' USING ERRCODE = '42501';
    END IF;

    RETURN QUERY
    WITH device_stats AS (
        -- نستخدم client_uuid كمعرف للجهاز، و updated_at كوقت للمزامنة
        SELECT
            COALESCE(s.client_uuid::text, 'unknown') AS device_id,
            c.name AS company_name,
            count(s.id)::int AS invoices_count,
            max(s.updated_at) AS last_sync_at,
            max(s.created_at) AS last_activity_at
        FROM public.sales s
        LEFT JOIN public.companies c ON c.id = s.company_id
        WHERE s.client_uuid IS NOT NULL
        GROUP BY s.client_uuid, c.name
    ),
    device_list AS (
        SELECT
            ds.device_id,
            ds.company_name,
            ds.invoices_count,
            ds.last_sync_at,
            ds.last_activity_at
        FROM device_stats ds
    )
    SELECT
        -- إحصائيات الأجهزة
        (SELECT count(*)::int FROM device_list) AS devices_total,
        (SELECT count(*)::int FROM device_list WHERE last_sync_at >= v_computed_at - interval '24 hours') AS devices_active_24h,
        (SELECT count(*)::int FROM device_list WHERE last_sync_at >= v_computed_at - interval '7 days') AS devices_active_7d,
        (SELECT count(*)::int FROM device_list WHERE last_sync_at < v_computed_at - interval '30 days') AS devices_stale_30d,
        0 AS devices_never_synced, -- لا يوجد عمود لمعرفة إذا لم يزامن أبداً
        -- إحصائيات الفواتير
        (SELECT count(*)::int FROM public.sales WHERE client_uuid IS NOT NULL) AS invoices_with_device,
        (SELECT count(*)::int FROM public.sales WHERE client_uuid IS NOT NULL AND status = 'confirmed') AS invoices_synced,
        (SELECT count(*)::int FROM public.sales WHERE client_uuid IS NOT NULL AND status != 'confirmed') AS invoices_pending,
        -- وقت الحساب
        v_computed_at AS computed_at,
        -- قائمة الأجهزة
        COALESCE(
            json_agg(
                json_build_object(
                    'device_id', dl.device_id,
                    'company_name', dl.company_name,
                    'invoices_count', dl.invoices_count,
                    'last_sync_at', dl.last_sync_at,
                    'last_activity_at', dl.last_activity_at
                )
            ) FILTER (WHERE dl.device_id IS NOT NULL),
            '[]'::json
        ) AS devices
    FROM device_list dl;
END;
$function$
;
CREATE OR REPLACE FUNCTION public.get_user_tenant_id()
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
declare
    v_tenant_id uuid;
begin
    select tenant_id into v_tenant_id
    from public.profiles
    where id = auth.uid();
    return v_tenant_id;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.guard_company_member_role()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  -- Migrations, service role and SQL editor run without a user session.
  if auth.uid() is null then
    return new;
  end if;

  if public.is_platform_admin() then
    return new;
  end if;

  if tg_op = 'INSERT' then
    if new.role = 'owner' then
      -- Bootstrap: the first member of a brand-new company (signup flow).
      if not exists (
        select 1 from public.company_members cm
         where cm.company_id = new.company_id
      ) then
        return new;
      end if;

      if not public.has_company_role(new.company_id, array['owner']) then
        raise exception 'Only an owner can grant the owner role'
          using errcode = 'insufficient_privilege';
      end if;
    end if;
    return new;
  end if;

  -- UPDATE: moving a member to or from the owner role requires an owner.
  if new.role is distinct from old.role
     and (new.role = 'owner' or old.role = 'owner')
     and not public.has_company_role(new.company_id, array['owner']) then
    raise exception 'Only an owner can change the owner role'
      using errcode = 'insufficient_privilege';
  end if;

  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.guard_company_subscription_columns()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  -- Direct DB access (migrations / service_role / SQL editor): allow.
  if auth.uid() is null then
    return new;
  end if;

  -- Platform admins may change anything on companies.
  if public.is_platform_admin() then
    return new;
  end if;

  -- Guard the *actual* subscription columns on public.companies.
  if new.plan_id                 is distinct from old.plan_id
     or new.subscription_status     is distinct from old.subscription_status
     or new.subscription_started_at is distinct from old.subscription_started_at
     or new.trial_ends_at           is distinct from old.trial_ends_at
     or new.billing_cycle           is distinct from old.billing_cycle
     or new.subscribed_until        is distinct from old.subscribed_until
  then
    raise exception
      'Subscription fields can only be changed by a platform admin'
      using errcode = 'insufficient_privilege';
  end if;

  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.guard_last_active_owner()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_company_id        uuid;
  v_remaining_owners  int;
begin
  -- Only an active owner row can trigger the guard.
  if old.role <> 'owner' or old.is_active = false then
    return coalesce(new, old);
  end if;

  -- UPDATE that leaves the row as an active owner in the same company
  -- cannot orphan the company.
  if tg_op = 'UPDATE'
     and new.role = 'owner'
     and new.is_active = true
     and new.company_id = old.company_id then
    return new;
  end if;

  v_company_id := old.company_id;

  -- Serialise concurrent operations affecting this company's members.
  perform 1
    from public.companies
   where id = v_company_id
     for update;

  select count(*) into v_remaining_owners
    from public.company_members
   where company_id = v_company_id
     and role       = 'owner'
     and is_active  = true
     and id        <> old.id;

  if v_remaining_owners = 0 then
    raise exception
      'Cannot remove or demote the last active owner of company %',
      v_company_id
      using errcode = 'check_violation';
  end if;

  return coalesce(new, old);
end;
$function$
;
CREATE OR REPLACE FUNCTION public.guard_owner_permissions()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if new.role = 'owner'
     and cardinality(new.denied_permissions) > 0 then
    raise exception
      'Cannot revoke permissions from an owner'
      using errcode = 'check_violation';
  end if;
  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.guard_platform_admin_flag()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if new.is_platform_admin is distinct from old.is_platform_admin then
    -- ✅ الإصلاح: الاعتماد على دور قاعدة البيانات بدلاً من auth.uid() فقط
    if current_user in ('postgres', 'supabase_admin', 'service_role') then
      return new;
    end if;

    -- إذا كان المستخدم العادي يحاول التعديل، نتحقق إذا كان أدمن بالفعل
    if not exists (
      select 1
        from public.profiles p
       where p.user_id = auth.uid()
         and p.is_platform_admin = true
    ) then
      raise exception
        'Only an existing platform admin can change is_platform_admin'
        using errcode = 'insufficient_privilege';
    end if;
  end if;

  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.guard_purchase_items_mutation()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_purchase_id uuid;
  v_status      text;
begin
  if tg_op = 'DELETE' then
    v_purchase_id := old.purchase_id;
  else
    v_purchase_id := new.purchase_id;
  end if;

  select status into v_status
    from public.purchases
   where id = v_purchase_id;

  if v_status is null then
    raise exception
      'Parent purchase % not found', v_purchase_id
      using errcode = 'check_violation';
  end if;

  if v_status <> 'draft' then
    raise exception
      'Cannot modify items of a % purchase', v_status
      using errcode = 'check_violation';
  end if;

  return coalesce(new, old);
end;
$function$
;
CREATE OR REPLACE FUNCTION public.guard_purchases_insert()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if new.status <> 'draft' then
    raise exception
      'Purchases must be created with status = draft (got %)', new.status
      using errcode = 'check_violation';
  end if;
  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.guard_role_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  -- Only concern ourselves with changes to the role.
  if new.role is not distinct from old.role then
    return new;
  end if;

  -- Direct DB access is always allowed.
  if auth.uid() is null then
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
$function$
;
CREATE OR REPLACE FUNCTION public.guard_sale_items_mutation()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_sale_id uuid;
  v_status  text;
begin
  if tg_op = 'DELETE' then v_sale_id := old.sale_id; else v_sale_id := new.sale_id; end if;
  select status into v_status from public.sales where id = v_sale_id;
  if v_status is null then
    raise exception 'Parent sale % not found', v_sale_id using errcode = 'check_violation';
  end if;
  if v_status <> 'draft' then
    -- الاستثناء الوحيد: تثبيت التكلفة. كل الأعمدة التانية لازم تفضل زي ما هي.
    if tg_op = 'UPDATE'
       and new.unit_cost is distinct from old.unit_cost
       and row(
             new.sale_id, new.company_id, new.product_id, new.unit_id,
             new.quantity, new.unit_price, new.line_total, new.notes
           ) is not distinct from row(
             old.sale_id, old.company_id, old.product_id, old.unit_id,
             old.quantity, old.unit_price, old.line_total, old.notes
           )
    then
      return new;
    end if;

    raise exception 'Cannot modify items of a % sale', v_status using errcode = 'check_violation';
  end if;
  return coalesce(new, old);
end;
$function$
;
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
$function$
;
CREATE OR REPLACE FUNCTION public.guard_sales_insert()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if new.status <> 'draft' then
    raise exception
      'Sales must be created with status = draft (got %)', new.status
      using errcode = 'check_violation';
  end if;
  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.handle_new_user()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
BEGIN
  INSERT INTO public.profiles (user_id, full_name, is_platform_admin, created_at, updated_at)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'full_name', NEW.email),
    false,
    NOW(),
    NOW()
  )
  ON CONFLICT (user_id) DO NOTHING;
  RETURN NEW;
END;
$function$
;
CREATE OR REPLACE FUNCTION public.has_company_role(p_company_id uuid, p_roles text[])
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  select exists (
    select 1
      from public.company_members cm
     where cm.company_id = p_company_id
       and cm.user_id    = auth.uid()
       and cm.is_active  = true
       and cm.role       = any (p_roles)
  );
$function$
;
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
$function$
;
CREATE OR REPLACE FUNCTION public.is_branch_member(p_branch_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  select exists (
    select 1
      from public.branch_members bm
     where bm.branch_id = p_branch_id
       and bm.user_id   = auth.uid()
       and bm.is_active = true
  );
$function$
;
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
$function$
;
CREATE OR REPLACE FUNCTION public.is_company_member(p_company_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  select exists (
    select 1 from public.company_members
    where company_id = p_company_id
      and user_id = auth.uid()
      and is_active = true
  );
$function$
;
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
$function$
;
CREATE OR REPLACE FUNCTION public.is_platform_admin()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  select coalesce(
    (
      select p.is_platform_admin
        from public.profiles p
       where p.user_id = auth.uid()
    ),
    false
  );
$function$
;
CREATE OR REPLACE FUNCTION public.is_super_admin()
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
declare
    v_role text;
begin
    select role into v_role
    from public.profiles
    where id = auth.uid();
    return v_role = 'super_admin';
end;
$function$
;
CREATE OR REPLACE FUNCTION public.log_audit_event(p_action text, p_entity_type text, p_entity_id uuid, p_entity_label text DEFAULT NULL::text, p_reason text DEFAULT NULL::text, p_before jsonb DEFAULT NULL::jsonb, p_after jsonb DEFAULT NULL::jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
DECLARE
    v_actor_id uuid := auth.uid();
    v_actor_email text;
BEGIN
    SELECT email INTO v_actor_email FROM auth.users WHERE id = v_actor_id;
    
    INSERT INTO public.audit_logs (
        actor_user_id, actor_email, action, entity_type, entity_id, entity_label, reason, before_state, after_state
    )
    VALUES (
        v_actor_id, v_actor_email, p_action, p_entity_type, p_entity_id, p_entity_label, p_reason, p_before, p_after
    );
END;
$function$
;
CREATE OR REPLACE FUNCTION public.log_audit_event(p_action text, p_target_type text, p_target_id uuid, p_details jsonb DEFAULT '{}'::jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
DECLARE
    v_actor_id uuid := auth.uid();
    v_actor_email text;
BEGIN
    SELECT email INTO v_actor_email FROM auth.users WHERE id = v_actor_id;
    
    INSERT INTO public.audit_logs (actor_id, actor_email, action, target_type, target_id, details)
    VALUES (v_actor_id, v_actor_email, p_action, p_target_type, p_target_id, p_details);
END;
$function$
;
CREATE OR REPLACE FUNCTION public.mark_all_notifications_read()
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_count integer := 0;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  with inserted as (
    insert into public.notification_reads (notification_id, user_id)
    select n.id, auth.uid()
      from public.notifications n
     where (n.user_id is null or n.user_id = auth.uid())
       and not exists (
         select 1
           from public.notification_reads r
          where r.notification_id = n.id
            and r.user_id = auth.uid()
       )
    on conflict (notification_id, user_id) do nothing
    returning 1
  )
  select count(*)::integer into v_count from inserted;

  return v_count;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.mark_notification_read(p_notification_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  insert into public.notification_reads (notification_id, user_id)
  select n.id, auth.uid()
    from public.notifications n
   where n.id = p_notification_id
     and public.is_company_member(n.company_id)
     and (n.user_id is null or n.user_id = auth.uid())
  on conflict (notification_id, user_id) do nothing;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.my_notifications(p_company_id uuid DEFAULT NULL::uuid, p_limit integer DEFAULT 50, p_only_unread boolean DEFAULT false)
 RETURNS TABLE(id uuid, company_id uuid, type text, severity text, title text, body text, route text, entity_id uuid, created_at timestamp with time zone, is_read boolean)
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'auth'
AS $function$
  select n.id,
         n.company_id,
         n.type,
         n.severity,
         n.title,
         n.body,
         n.route,
         n.entity_id,
         n.created_at,
         (r.notification_id is not null) as is_read
    from public.notifications n
    left join public.notification_reads r
      on r.notification_id = n.id
     and r.user_id = auth.uid()
   where (p_company_id is null or n.company_id = p_company_id)
     and (n.user_id is null or n.user_id = auth.uid())
     and (p_only_unread is not true or r.notification_id is null)
   order by n.created_at desc
   limit least(greatest(coalesce(p_limit, 50), 1), 200);
$function$
;
CREATE OR REPLACE FUNCTION public.my_unread_notification_count(p_company_id uuid DEFAULT NULL::uuid)
 RETURNS integer
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'auth'
AS $function$
  select count(*)::integer
    from public.notifications n
   where (p_company_id is null or n.company_id = p_company_id)
     and (n.user_id is null or n.user_id = auth.uid())
     and not exists (
       select 1
         from public.notification_reads r
        where r.notification_id = n.id
          and r.user_id = auth.uid()
     );
$function$
;
CREATE OR REPLACE FUNCTION public.next_invoice_number()
 RETURNS text
 LANGUAGE plpgsql
AS $function$
DECLARE
    year_prefix TEXT;
    current_val INTEGER;
BEGIN
    year_prefix := to_char(CURRENT_DATE, 'YY');
    
    -- قفل الصف للعام الحالي لمنع التكرار
    INSERT INTO sequences (name, value)
    VALUES (year_prefix, 1)
    ON CONFLICT (name)
    DO UPDATE SET value = sequences.value + 1
    RETURNING value INTO current_val;
    
    RETURN year_prefix || '-' || LPAD(current_val::TEXT, 4, '0');
END;
$function$
;
CREATE OR REPLACE FUNCTION public.next_invoice_number(p_device_id text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
    v_next BIGINT;
    v_year TEXT;
    v_tenant UUID;
BEGIN
    v_tenant := get_my_tenant_id();
    IF v_tenant IS NULL THEN
        RAISE EXCEPTION 'No tenant' USING errcode='P0001';
    END IF;

    v_year := TO_CHAR(NOW(), 'YY');

    -- عداد واحد لكل مستأجر/سنة (device_id ثابت = 'GLOBAL')
    INSERT INTO invoice_counters (tenant_id, year, device_id, last_number)
    VALUES (v_tenant, v_year, 'GLOBAL', 1)
    ON CONFLICT (tenant_id, year, device_id)
    DO UPDATE SET last_number = invoice_counters.last_number + 1,
                  updated_at = NOW()
    RETURNING last_number INTO v_next;

    RETURN 'INV-' || v_year || '-' || LPAD(v_next::TEXT, 5, '0');
END;
$function$
;
CREATE OR REPLACE FUNCTION public.next_invoice_number(p_tenant_id uuid)
 RETURNS text
 LANGUAGE plpgsql
AS $function$
DECLARE
    year_part TEXT;
    counter INT;
BEGIN
    year_part := TO_CHAR(NOW(), 'YY');
    SELECT COUNT(*) + 1 INTO counter FROM invoices WHERE tenant_id = p_tenant_id;
    RETURN year_part || '-' || LPAD(counter::TEXT, 4, '0');
END;
$function$
;
CREATE OR REPLACE FUNCTION public.next_purchase_invoice_number(p_company_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_year integer;
  v_next integer;
begin
  v_year := extract(year from now())::integer;

  insert into public.company_invoice_counters (
    company_id,
    year,
    last_purchase_number
  )
  values (p_company_id, v_year, 1)
  on conflict (company_id, year) do update
    set last_purchase_number =
          public.company_invoice_counters.last_purchase_number + 1,
        updated_at = now()
  returning last_purchase_number into v_next;

  return format('PUR-%s-%s', v_year, lpad(v_next::text, 4, '0'));
end;
$function$
;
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
  insert into public.company_invoice_counters (company_id, year, last_sale_number)
  values (p_company_id, v_year, 1)
  on conflict (company_id, year) do update
    set last_sale_number = public.company_invoice_counters.last_sale_number + 1,
        updated_at = now()
  returning last_sale_number into v_next;

  return 'INV-' || v_year || '-' || lpad(v_next::text, 4, '0');
end;
$function$
;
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
$function$
;
CREATE OR REPLACE FUNCTION public.next_sequence(p_name text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
    v_next BIGINT; v_year TEXT; v_tenant UUID;
BEGIN
    v_tenant := get_my_tenant_id();
    IF v_tenant IS NULL THEN RAISE EXCEPTION 'No tenant' USING errcode='P0001'; END IF;
    v_year := TO_CHAR(NOW(), 'YY');
    INSERT INTO sequences (tenant_id, name, current_value, updated_at)
    VALUES (v_tenant, p_name, 1, NOW())
    ON CONFLICT (tenant_id, name)
    DO UPDATE SET current_value = sequences.current_value + 1, updated_at = NOW()
    RETURNING current_value INTO v_next;
    RETURN v_year || '-' || LPAD(v_next::TEXT, 4, '0');
END;
$function$
;
CREATE OR REPLACE FUNCTION public.notify_company(p_company_id uuid, p_type text, p_severity text, p_title text, p_body text DEFAULT NULL::text, p_route text DEFAULT NULL::text, p_entity_id uuid DEFAULT NULL::uuid, p_dedupe_key text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_id uuid;
begin
  insert into public.notifications (
    company_id, type, severity, title, body, route, entity_id, dedupe_key
  ) values (
    p_company_id,
    p_type,
    coalesce(nullif(trim(p_severity), ''), 'info'),
    p_title,
    p_body,
    p_route,
    p_entity_id,
    p_dedupe_key
  )
  on conflict (company_id, dedupe_key) where dedupe_key is not null do nothing
  returning id into v_id;

  -- NULL means "already there": the dedupe key was used before.
  return v_id;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.notify_send_push()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'net'
AS $function$
declare v_key text := 'PUT_PUSH_SECRET_HERE';
begin
  if v_key like 'PUT_%' then return new; end if;
  perform net.http_post(
    url := 'https://emvqitmpdkkuyjzegyxf.supabase.co/functions/v1/send-push',
    headers := jsonb_build_object('Content-Type','application/json','Authorization','Bearer '||v_key),
    body := jsonb_build_object('type','INSERT','table','notifications','schema','public','record',to_jsonb(new),'old_record',null),
    timeout_milliseconds := 5000);
  return new;
end; $function$
;
CREATE OR REPLACE FUNCTION public.notify_stock_request_created()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_row     jsonb := to_jsonb(new);
  v_company uuid;
  v_status  text;
  v_items   jsonb;
  v_count   integer;
  v_body    text;
begin
  v_company := nullif(v_row->>'company_id', '')::uuid;
  if v_company is null then
    return new;
  end if;

  -- Only a fresh, still-pending request is news. A row inserted straight into
  -- another status (a backfill, an import) is not something to wake an admin for.
  v_status := coalesce(nullif(v_row->>'status', ''), 'pending');
  if v_status <> 'pending' then
    return new;
  end if;

  v_items := v_row->'items';
  v_count := case
               when v_items is null then 0
               when jsonb_typeof(v_items) = 'array' then jsonb_array_length(v_items)
               else 0
             end;

  v_body := case
              when v_count > 0 then 'طلب المندوب توريد ' || v_count || ' صنف — بانتظار الموافقة.'
              else 'طلب مندوب جديد بانتظار الموافقة.'
            end;

  perform public.notify_company(
    p_company_id => v_company,
    p_type       => 'stock_request',
    p_severity   => 'warning',
    p_title      => 'طلب توريد بضاعة جديد',
    p_body       => v_body,
    p_route      => 'custody-requests',
    p_entity_id  => nullif(v_row->>'id', '')::uuid,
    p_dedupe_key => 'stock_request:' || coalesce(v_row->>'id', '')
  );

  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.notify_stock_request_status()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_company  uuid;
  v_rep_user uuid;
  v_status   text;
  v_items    integer;
  v_title    text;
  v_body     text;
  v_severity text;
  v_notes    text;
  v_key      text;
begin
  if tg_op <> 'UPDATE' then
    return new;
  end if;

  -- مفيش تغيير حقيقي في الحالة
  if new.status is not distinct from old.status then
    return new;
  end if;

  v_company := new.company_id;
  if v_company is null then
    return new;
  end if;

  v_status := lower(btrim(coalesce(new.status, '')));
  if v_status = '' or v_status = 'pending' then
    return new;   -- رجوع لحالة الانتظار مش خبر للمندوب
  end if;

  -- صاحب الطلب: sales_reps.user_id (نفس العمود اللي Hesaby بيقرأه)
  select r.user_id
    into v_rep_user
    from public.sales_reps r
   where r.id = new.sales_rep_id
     and r.company_id = v_company;

  if v_rep_user is null then
    return new;   -- مندوب مش مربوط بمستخدم: مفيش حد نبعتله
  end if;

  v_items := case
               when new.items is null then 0
               when jsonb_typeof(new.items) = 'array' then jsonb_array_length(new.items)
               else 0
             end;

  if v_status in ('approved', 'accepted', 'confirmed', 'fulfilled', 'done') then
    v_title    := 'تم اعتماد طلب التوريد';
    v_severity := 'info';
    v_body     := case
                    when v_items > 0 then 'اتعمد طلبك لـ ' || v_items || ' صنف.'
                    else 'اتعمد طلب التوريد بتاعك.'
                  end;
  elsif v_status in ('rejected', 'declined', 'refused', 'canceled', 'cancelled') then
    v_title    := 'تم رفض طلب التوريد';
    v_severity := 'warning';
    v_body     := case
                    when v_items > 0 then 'طلبك لـ ' || v_items || ' صنف اترفض.'
                    else 'طلب التوريد بتاعك اترفض.'
                  end;
  else
    v_title    := 'تحديث حالة طلب التوريد';
    v_severity := 'info';
    v_body     := 'الحالة الجديدة: ' || new.status;
  end if;

  v_notes := nullif(btrim(coalesce(new.admin_notes, '')), '');
  if v_notes is not null then
    v_body := v_body || ' ملاحظة الإدارة: ' || left(v_notes, 300);
  end if;

  v_key := 'stock_request_status:' || coalesce(new.id::text, '') || ':' || v_status;

  perform public.notify_user(
    p_company_id => v_company,
    p_user_id    => v_rep_user,
    p_type       => 'stock_request_status',
    p_severity   => v_severity,
    p_title      => v_title,
    p_body       => left(v_body, 900),
    p_route      => 'custody',
    p_entity_id  => new.id,
    p_dedupe_key => v_key
  );

  return new;
exception
  when others then
    return new;   -- الإشعار عمره ما يفشّل تحديث الطلب
end;
$function$
;
CREATE OR REPLACE FUNCTION public.notify_stock_threshold()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_name    text;
  v_min     numeric(15,4);
  v_qty     numeric(15,4) := new.quantity_on_hand;
  v_key     text;
begin
  select p.name, p.min_stock
    into v_name, v_min
    from public.products p
   where p.id = new.product_id;

  -- No minimum configured: nothing to warn about.
  if v_min is null or v_min <= 0 then
    return new;
  end if;

  if v_qty > v_min then
    return new;
  end if;

  -- Fire on the crossing only, not on every movement that stays below the
  -- minimum. An UPDATE from 2 to 0 crosses from "low" into "empty" and must
  -- still raise the stronger alert, so the check looks at what the balance was,
  -- not only at whether it was already under the minimum.
  if tg_op = 'UPDATE' then
    if v_qty <= 0 then
      if old.quantity_on_hand <= 0 then
        return new;
      end if;
    elsif old.quantity_on_hand <= v_min then
      return new;
    end if;
  end if;

  if v_qty <= 0 then
    v_key := 'out_of_stock:' || new.product_id::text || ':' || to_char(current_date, 'YYYY-MM-DD');
    perform public.notify_company(
      new.company_id,
      'out_of_stock',
      'critical',
      'نفد من المخزون: ' || coalesce(v_name, 'صنف'),
      'الرصيد صفر — الحد الأدنى ' || to_char(v_min, 'FM999,999,990.####'),
      'inventory',
      new.product_id,
      v_key
    );
  else
    v_key := 'low_stock:' || new.product_id::text || ':' || to_char(current_date, 'YYYY-MM-DD');
    perform public.notify_company(
      new.company_id,
      'low_stock',
      'warning',
      'مخزون منخفض: ' || coalesce(v_name, 'صنف'),
      'المتبقي ' || to_char(v_qty, 'FM999,999,990.####') ||
        ' — الحد الأدنى ' || to_char(v_min, 'FM999,999,990.####'),
      'inventory',
      new.product_id,
      v_key
    );
  end if;

  return new;
exception
  when others then
    -- A notification must never fail the stock movement that caused it.
    return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.notify_user(p_company_id uuid, p_user_id uuid, p_type text, p_severity text, p_title text, p_body text DEFAULT NULL::text, p_route text DEFAULT NULL::text, p_entity_id uuid DEFAULT NULL::uuid, p_dedupe_key text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_id uuid;
begin
  if p_user_id is null then
    return null;
  end if;

  insert into public.notifications (
    company_id, user_id, type, severity, title, body, route, entity_id, dedupe_key
  ) values (
    p_company_id,
    p_user_id,
    p_type,
    coalesce(nullif(trim(p_severity), ''), 'info'),
    p_title,
    p_body,
    p_route,
    p_entity_id,
    p_dedupe_key
  )
  on conflict (company_id, dedupe_key) where dedupe_key is not null do nothing
  returning id into v_id;

  return v_id;   -- NULL معناها: نفس الـdedupe_key موجود بالفعل
end;
$function$
;
CREATE OR REPLACE FUNCTION public.prevent_unpay_paid_salary()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  if tg_op = 'DELETE' then
    if old.paid_at is not null then
      raise exception 'لا يمكن حذف راتب مدفوع. أعد الراتب إلى مسودة أولًا.'
        using errcode = '23514';
    end if;
    return old;
  end if;

  if tg_op = 'UPDATE' then
    if old.paid_at is not null and new.paid_at is null then
      raise exception 'لا يمكن إلغاء دفع راتب. أنشئ سجلًا تصحيحيًا بدلًا من ذلك.'
        using errcode = '23514';
    end if;
    return new;
  end if;

  return coalesce(new, old);
end;
$function$
;
CREATE OR REPLACE FUNCTION public.promote_platform_admin(p_email text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_count int;
begin
  with target as (
    select id
      from auth.users
     where lower(email) = lower(p_email)
     limit 1
  )
  update public.profiles p
     set is_platform_admin = true
    from target t
   where p.user_id = t.id;

  get diagnostics v_count = row_count;

  if v_count = 0 then
    raise notice
      'promote_platform_admin: no user found with email % (has the user signed up yet?)',
      p_email;
  else
    raise notice
      'promote_platform_admin: % profile(s) flagged for email %',
      v_count, p_email;
  end if;

  return v_count;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.push_badge_count(p_user_id uuid, p_company_id uuid DEFAULT NULL::uuid)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select count(*)::integer
    from public.notifications n
   where (p_company_id is null or n.company_id = p_company_id)
     and (n.user_id is null or n.user_id = p_user_id)
     and not exists (
       select 1
         from public.notification_reads r
        where r.notification_id = n.id
          and r.user_id = p_user_id
     );
$function$
;
CREATE OR REPLACE FUNCTION public.recompute_purchase_totals()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_purchase_id uuid;
  v_subtotal    numeric(15,4);
begin
  if tg_op = 'DELETE' then
    v_purchase_id := old.purchase_id;
  else
    v_purchase_id := new.purchase_id;
  end if;

  select coalesce(sum(line_total), 0)
    into v_subtotal
    from public.purchase_items
   where purchase_id = v_purchase_id;

  update public.purchases
     set subtotal = v_subtotal
   where id = v_purchase_id;

  return null;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.recompute_sale_return_totals()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_return_id      uuid;
  v_sale_id        uuid;
  v_subtotal       numeric(15,4);
  v_sale_subtotal  numeric(15,4);
  v_sale_discount  numeric(15,4);
  v_sale_tax       numeric(15,4);
  v_discount       numeric(15,4) := 0;
  v_tax            numeric(15,4) := 0;
begin
  v_return_id := coalesce(new.return_id, old.return_id);

  select coalesce(sum(line_total), 0)
    into v_subtotal
    from public.sale_return_items
   where return_id = v_return_id;

  select sale_id
    into v_sale_id
    from public.sale_returns
   where id = v_return_id;

  -- A standalone return has no invoice to take a share of: discount and VAT
  -- stay zero, exactly as before.
  if v_sale_id is not null then
    select s.subtotal, s.discount, s.tax_amount
      into v_sale_subtotal, v_sale_discount, v_sale_tax
      from public.sales s
     where s.id = v_sale_id;

    if coalesce(v_sale_subtotal, 0) > 0 then
      -- The returned lines' gross value as a fraction of the invoice's gross
      -- subtotal decides the share of both the invoice discount and the
      -- invoice VAT. Line share = line_total / subtotal; net = share x
      -- (subtotal - discount); VAT = net x (tax / (subtotal - discount)),
      -- which is the same as share x tax.
      v_discount := round(
        coalesce(v_sale_discount, 0) * (v_subtotal / v_sale_subtotal), 4
      );
      v_tax := round(
        coalesce(v_sale_tax, 0) * (v_subtotal / v_sale_subtotal), 4
      );
    end if;
  end if;

  update public.sale_returns
     set subtotal   = v_subtotal,
         discount   = v_discount,
         tax_amount = v_tax,
         total      = greatest(v_subtotal - v_discount + v_tax, 0)
   where id = v_return_id;

  return coalesce(new, old);
end;
$function$
;
CREATE OR REPLACE FUNCTION public.recompute_sale_totals()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_sale_id  uuid;
  v_subtotal numeric(15,4);
  v_current  numeric(15,4);
begin
  if tg_op = 'DELETE' then
    v_sale_id := old.sale_id;
  else
    v_sale_id := new.sale_id;
  end if;

  select coalesce(sum(line_total), 0) into v_subtotal
    from public.sale_items
   where sale_id = v_sale_id;

  select subtotal into v_current from public.sales where id = v_sale_id;

  -- نفس القيمة؟ مفيش داعي نكتب على صف الفاتورة (ولا نطلق تريجراتها).
  if v_current is distinct from v_subtotal then
    update public.sales set subtotal = v_subtotal where id = v_sale_id;
  end if;

  return null;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.rep_target_value(p_company_id uuid, p_sales_rep_id uuid, p_rep_id uuid, p_kind text, p_month date)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with own as (
    select amount, rate
    from public.rep_target_settings
    where company_id = p_company_id
      and kind = p_kind
      and sales_rep_id is not distinct from p_sales_rep_id
      and effective_from <= date_trunc('month', p_month)::date
    order by effective_from desc
    limit 1
  ),
  company_default as (
    select amount, rate
    from public.rep_target_settings
    where company_id = p_company_id
      and kind = p_kind
      and sales_rep_id is null
      and effective_from <= date_trunc('month', p_month)::date
    order by effective_from desc
    limit 1
  ),
  legacy as (
    select target, commission from public.reps where id = p_rep_id
  )
  select case p_kind
    when 'monthly_target' then
      coalesce(
        (select amount from own),
        (select amount from company_default),
        (select target from legacy)
      )
    else
      coalesce(
        (select rate from own),
        (select rate from company_default),
        (select commission from legacy)
      )
  end;
$function$
;
CREATE OR REPLACE FUNCTION public.report_dead_stock(p_company_id uuid, p_branch_id uuid DEFAULT NULL::uuid, p_cutoff timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(product_id uuid, quantity_on_hand numeric, stock_value numeric, last_sold_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with b as (
    select x.product_id,
           sum(x.quantity_on_hand)                              as qty,
           sum(x.quantity_on_hand * coalesce(x.average_cost, 0)) as val
      from public.inventory_balances x
     where x.company_id = p_company_id
       and x.quantity_on_hand > 0
       and (p_branch_id is null or x.branch_id = p_branch_id)
     group by x.product_id
  ),
  last_sold as (
    select i.product_id, max(s.sale_date) as sold_at
      from public.sale_items i
      join public.sales s on s.id = i.sale_id
     where s.company_id = p_company_id
       and s.status = 'confirmed'
     group by i.product_id
  )
  select b.product_id,
         b.qty,
         b.val,
         ls.sold_at
    from b
    left join last_sold ls on ls.product_id = b.product_id
   where p_cutoff is null
      or ls.sold_at is null
      or ls.sold_at < p_cutoff
   order by b.val desc;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.report_expenses_summary(p_company_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(expense_month date, total_amount numeric, expense_count integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  select date_trunc('month', x.expense_date)::date,
         sum(x.amount),
         count(*)::integer
    from public.expenses x
   where x.company_id = p_company_id
     and (p_from is null or x.expense_date >= p_from::date)
     and (p_to   is null or x.expense_date <= p_to::date)
   group by 1
   order by 1;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.report_low_stock(p_company_id uuid, p_branch_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(product_id uuid, product_name text, quantity_on_hand numeric, min_stock numeric, deficit numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with b as (
    select x.product_id, sum(x.quantity_on_hand) as qty
      from public.inventory_balances x
     where x.company_id = p_company_id
       and x.quantity_on_hand > 0
       and (p_branch_id is null or x.branch_id = p_branch_id)
     group by x.product_id
  )
  select p.id,
         p.name,
         coalesce(b.qty, 0),
         p.min_stock,
         p.min_stock - coalesce(b.qty, 0)
    from public.products p
    left join b on b.product_id = p.id
   where p.company_id = p_company_id
     and p.min_stock is not null
     and p.min_stock > 0
     and coalesce(b.qty, 0) <= p.min_stock
   order by p.min_stock - coalesce(b.qty, 0) desc;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.report_payables(p_company_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(supplier_id uuid, invoice_count integer, total_purchases numeric, total_paid numeric, total_due numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with pu as (
    select x.supplier_id,
           count(*)     as cnt,
           sum(x.total) as purchases
      from public.purchases x
     where x.company_id = p_company_id
       and x.status = 'confirmed'
       and x.supplier_id is not null
       and (p_from is null or x.purchase_date >= p_from::date)
       and (p_to   is null or x.purchase_date <= p_to::date)
     group by x.supplier_id
  ),
  pa as (
    select x.supplier_id, sum(x.amount) as paid
      from public.supplier_payments x
     where x.company_id = p_company_id
       and x.supplier_id is not null
       and (p_from is null or x.payment_date >= p_from::date)
       and (p_to   is null or x.payment_date <= p_to::date)
     group by x.supplier_id
  )
  select coalesce(pu.supplier_id, pa.supplier_id),
         coalesce(pu.cnt, 0)::integer,
         coalesce(pu.purchases, 0),
         coalesce(pa.paid, 0),
         coalesce(pu.purchases, 0) - coalesce(pa.paid, 0)
    from pu
    full join pa on pa.supplier_id = pu.supplier_id
   order by coalesce(pu.purchases, 0) - coalesce(pa.paid, 0) desc;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.report_product_profit(p_company_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(product_id uuid, quantity_sold numeric, revenue numeric, cost numeric, profit numeric, invoice_count integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with si as (
    -- الإيراد صافي: سطور البيع ناقص سطور المرتجعات المؤكدة في نفس الفترة.
    -- التكلفة تحت بتيجي من حركات المخزون (وفيها return_in بالسالب أصلاً)،
    -- فمفيش خصم مزدوج.
    select u.product_id,
           sum(u.qty)               as qty,
           sum(u.rev)               as rev,
           count(distinct u.sale_id) as inv
      from (
        select i.product_id,
               i.quantity   as qty,
               i.line_total as rev,
               i.sale_id    as sale_id
          from public.sale_items i
          join public.sales s on s.id = i.sale_id
         where s.company_id = p_company_id
           and s.status = 'confirmed'
           and (p_from is null or s.sale_date >= p_from)
           and (p_to   is null or s.sale_date <= p_to)

        union all

        select r.product_id,
               -r.quantity   as qty,
               -r.line_total as rev,
               null::uuid    as sale_id
          from public.sale_return_items r
          join public.sale_returns sr on sr.id = r.return_id
         where sr.company_id = p_company_id
           and sr.status = 'confirmed'
           and (p_from is null or sr.return_date >= p_from::date)
           and (p_to   is null or sr.return_date <= p_to::date)
      ) u
     group by u.product_id
  ),
  mv as (
    -- نفس أساس الإيراد: تاريخ المستند اللي أنتج الحركة.
    select t.product_id, sum(t.c) as c
      from (
        select x.product_id,
               case when x.movement_type = 'return_in'
                    then -(abs(x.quantity) * coalesce(x.unit_cost, 0))
                    else  (abs(x.quantity) * coalesce(x.unit_cost, 0))
               end as c
          from public.stock_movements x
          join public.sales sx
            on sx.company_id = x.company_id
           and sx.id::text = x.reference_id::text
         where x.company_id = p_company_id
           and x.movement_type in ('sale_out', 'return_in')
           and x.reference_type = 'sale'
           and sx.status = 'confirmed'
           and (p_from is null or sx.sale_date >= p_from)
           and (p_to   is null or sx.sale_date <= p_to)

        union all

        select x.product_id,
               -(abs(x.quantity) * coalesce(x.unit_cost, 0)) as c
          from public.stock_movements x
          join public.sale_returns sr
            on sr.company_id = x.company_id
           and sr.id::text = x.reference_id::text
         where x.company_id = p_company_id
           and x.movement_type = 'return_in'
           and x.reference_type = 'sale_return'
           and sr.status = 'confirmed'
           and (p_from is null or sr.return_date >= p_from::date)
           and (p_to   is null or sr.return_date <= p_to::date)
      ) t
     group by t.product_id
  )
  select coalesce(si.product_id, mv.product_id),
         coalesce(si.qty, 0),
         coalesce(si.rev, 0),
         coalesce(mv.c, 0),
         coalesce(si.rev, 0) - coalesce(mv.c, 0),
         coalesce(si.inv, 0)::integer
    from si
    full join mv on mv.product_id = si.product_id
   order by coalesce(si.rev, 0) - coalesce(mv.c, 0) desc;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.report_profit_loss(p_company_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(gross_revenue numeric, return_total numeric, net_revenue numeric, cost_of_goods_sold numeric, gross_profit numeric, operating_expenses numeric, salaries_expense numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with s as (
    select coalesce(sum(x.total), 0) as v
      from public.sales x
     where x.company_id = p_company_id
       and x.status = 'confirmed'
       and (p_from is null or x.sale_date >= p_from)
       and (p_to   is null or x.sale_date <= p_to)
  ),
  r as (
    select coalesce(sum(x.total), 0) as v
      from public.sale_returns x
     where x.company_id = p_company_id
       and x.status = 'confirmed'
       and (p_from is null or x.return_date >= p_from::date)
       and (p_to   is null or x.return_date <= p_to::date)
  ),
  m as (
    -- التكلفة بتتفلتر بتاريخ المستند اللي أنتجها، مش بتاريخ الحركة:
    --   * حركة الفاتورة (بيع أو إلغاء بيع) → sales.sale_date
    --   * حركة مرتجع → sale_returns.return_date
    -- والمرتجع دايمًا بالسالب لأنه بيرجّع تكلفة للبضاعة.
    select coalesce(sum(t.v), 0) as v
      from (
        select case when x.movement_type = 'return_in'
                    then -(abs(x.quantity) * coalesce(x.unit_cost, 0))
                    else  (abs(x.quantity) * coalesce(x.unit_cost, 0))
               end as v
          from public.stock_movements x
          join public.sales sx
            on sx.company_id = x.company_id
           and sx.id::text = x.reference_id::text
         where x.company_id = p_company_id
           and x.movement_type in ('sale_out', 'return_in')
           and x.reference_type = 'sale'
           and sx.status = 'confirmed'
           and (p_from is null or sx.sale_date >= p_from)
           and (p_to   is null or sx.sale_date <= p_to)

        union all

        select -(abs(x.quantity) * coalesce(x.unit_cost, 0)) as v
          from public.stock_movements x
          join public.sale_returns sr
            on sr.company_id = x.company_id
           and sr.id::text = x.reference_id::text
         where x.company_id = p_company_id
           and x.movement_type = 'return_in'
           and x.reference_type = 'sale_return'
           and sr.status = 'confirmed'
           and (p_from is null or sr.return_date >= p_from::date)
           and (p_to   is null or sr.return_date <= p_to::date)
      ) t
  ),
  e as (
    select coalesce(sum(x.amount), 0) as v
      from public.expenses x
     where x.company_id = p_company_id
       and (p_from is null or x.expense_date >= p_from::date)
       and (p_to   is null or x.expense_date <= p_to::date)
  ),
  sal as (
    select coalesce(sum(
             coalesce(x.base_amount, 0)
             + coalesce(x.bonuses, 0)
             - coalesce(x.deductions, 0)
           ), 0) as v
      from public.employee_salaries x
     where x.company_id = p_company_id
       and (p_from is null or x.salary_month >= p_from::date)
       and (p_to   is null or x.salary_month <= p_to::date)
  )
  select s.v,
         r.v,
         s.v - r.v,
         m.v,
         (s.v - r.v) - m.v,
         e.v,
         sal.v
    from s, r, m, e, sal;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.report_receivables(p_company_id uuid)
 RETURNS TABLE(customer_id uuid, customer_name text, phone text, balance numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  select c.id,
         c.name,
         nullif(btrim(coalesce(c.phone, '')), ''),
         c.balance
    from public.customers c
   where c.company_id = p_company_id
     and c.balance > 0
   order by c.balance desc;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.report_stock_valuation(p_company_id uuid, p_branch_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(product_id uuid, quantity_on_hand numeric, average_cost numeric, total_value numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with b as (
    select x.product_id,
           sum(x.quantity_on_hand)                             as qty,
           sum(x.quantity_on_hand * coalesce(x.average_cost, 0)) as val
      from public.inventory_balances x
     where x.company_id = p_company_id
       and x.quantity_on_hand > 0
       and (p_branch_id is null or x.branch_id = p_branch_id)
     group by x.product_id
  )
  select b.product_id,
         b.qty,
         case when b.qty > 0 then b.val / b.qty else 0 end,
         b.val
    from b
   order by b.val desc;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.report_top_customers(p_company_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone, p_limit integer DEFAULT 20)
 RETURNS TABLE(customer_id uuid, invoice_count integer, total_spent numeric, total_paid numeric, total_due numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'not a member of this company' using errcode = '42501';
  end if;

  return query
  with s as (
    select x.customer_id,
           count(*)          as cnt,
           sum(x.total)      as spent,
           sum(x.paid_amount) as paid
      from public.sales x
     where x.company_id = p_company_id
       and x.status = 'confirmed'
       and x.customer_id is not null
       and (p_from is null or x.sale_date >= p_from)
       and (p_to   is null or x.sale_date <= p_to)
     group by x.customer_id
  ),
  p as (
    select x.customer_id, sum(x.amount) as paid
      from public.customer_payments x
     where x.company_id = p_company_id
       and x.customer_id is not null
       and (p_from is null or x.created_at >= p_from)
       and (p_to   is null or x.created_at <= p_to)
     group by x.customer_id
  )
  select coalesce(s.customer_id, p.customer_id),
         coalesce(s.cnt, 0)::integer,
         coalesce(s.spent, 0),
         coalesce(s.paid, 0) + coalesce(p.paid, 0),
         coalesce(s.spent, 0) - (coalesce(s.paid, 0) + coalesce(p.paid, 0))
    from s
    full join p on p.customer_id = s.customer_id
   order by coalesce(s.spent, 0) desc
   limit greatest(coalesce(p_limit, 20), 1);
end;
$function$
;
CREATE OR REPLACE FUNCTION public.rls_auto_enable()
 RETURNS event_trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  cmd record;
BEGIN
  FOR cmd IN
    SELECT *
    FROM pg_event_trigger_ddl_commands()
    WHERE command_tag IN ('CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO')
      AND object_type IN ('table','partitioned table')
  LOOP
     IF cmd.schema_name IS NOT NULL AND cmd.schema_name IN ('public') AND cmd.schema_name NOT IN ('pg_catalog','information_schema') AND cmd.schema_name NOT LIKE 'pg_toast%' AND cmd.schema_name NOT LIKE 'pg_temp%' THEN
      BEGIN
        EXECUTE format('alter table if exists %s enable row level security', cmd.object_identity);
        RAISE LOG 'rls_auto_enable: enabled RLS on %', cmd.object_identity;
      EXCEPTION
        WHEN OTHERS THEN
          RAISE LOG 'rls_auto_enable: failed to enable RLS on %', cmd.object_identity;
      END;
     ELSE
        RAISE LOG 'rls_auto_enable: skip % (either system schema or not in enforced list: %.)', cmd.object_identity, cmd.schema_name;
     END IF;
  END LOOP;
END;
$function$
;
CREATE OR REPLACE FUNCTION public.sales_uncollected_total(p_company_id uuid, p_branch_id uuid DEFAULT NULL::uuid, p_status text DEFAULT NULL::text, p_payment_status text DEFAULT NULL::text, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone, p_customer_id uuid DEFAULT NULL::uuid, p_customer_ids uuid[] DEFAULT NULL::uuid[], p_invoice_search text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  with scope as (
    select s.total, s.paid_amount
      from public.sales s
     where s.company_id = p_company_id
       and s.status = coalesce(p_status, 'confirmed')
       and (p_branch_id is null or s.branch_id = p_branch_id)
       and (p_payment_status is null or s.payment_status = p_payment_status)
       and (p_from is null or s.sale_date >= p_from)
       and (p_to is null or s.sale_date <= p_to)
       and (p_customer_id is null or s.customer_id = p_customer_id)
       and (
             nullif(trim(coalesce(p_invoice_search, '')), '') is null
             or s.invoice_number ilike '%' || trim(p_invoice_search) || '%'
             or (p_customer_ids is not null and s.customer_id = any(p_customer_ids))
           )
  )
  select jsonb_build_object(
           'uncollected_total', coalesce(sum(greatest(total - paid_amount, 0)), 0),
           'invoices_with_due', count(*) filter (where total - paid_amount > 0)
         )
    from scope;
$function$
;
CREATE OR REPLACE FUNCTION public.seed_cash_for_company(p_company_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  insert into public.cash_accounts (company_id, name, type)
  values (p_company_id, 'الخزنة النقدية', 'cash')
  on conflict (company_id, name) do nothing;

  insert into public.cash_accounts (company_id, name, type)
  values (p_company_id, 'حساب البطاقة', 'card')
  on conflict (company_id, name) do nothing;

  insert into public.cash_categories (company_id, name, kind, is_system)
  values
    (p_company_id, 'بيع نقدي',           'income',  true),
    (p_company_id, 'بيع بطاقة',          'income',  true),
    (p_company_id, 'دفعة عميل',          'income',  true),
    (p_company_id, 'إيرادات أخرى',       'income',  true),
    (p_company_id, 'مشتريات',            'expense', true),
    (p_company_id, 'دفعة مورد',          'expense', true),
    (p_company_id, 'إيجار',              'expense', true),
    (p_company_id, 'كهرباء ومياه',       'expense', true),
    (p_company_id, 'إنترنت واتصالات',    'expense', true),
    (p_company_id, 'رواتب',              'expense', true),
    (p_company_id, 'سلف موظفين',         'expense', true),
    (p_company_id, 'صيانة',              'expense', true),
    (p_company_id, 'نقل وشحن',           'expense', true),
    (p_company_id, 'مصاريف أخرى',        'expense', true),
    (p_company_id, 'تحويل بين الحسابات', 'transfer', true)
  on conflict (company_id, name) do nothing;
end;
$function$
;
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
$function$
;
CREATE OR REPLACE FUNCTION public.set_rep_target(p_company_id uuid, p_sales_rep_id uuid, p_kind text, p_amount numeric, p_rate numeric, p_effective_from date DEFAULT NULL::date)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_id     uuid;
  v_rep_id uuid;
  v_from   date;
begin
  if not public.has_company_role(p_company_id, array['owner', 'admin', 'manager']) then
    raise exception 'Permission denied: only an owner, admin or manager can set a target'
      using errcode = '42501';
  end if;

  if p_kind not in ('monthly_target', 'net_sales_commission') then
    raise exception 'Unknown target kind: %', p_kind using errcode = '22023';
  end if;

  v_from := date_trunc('month', coalesce(p_effective_from, current_date))::date;

  if p_sales_rep_id is not null then
    select rep_id into v_rep_id
    from public.sales_reps
    where id = p_sales_rep_id and company_id = p_company_id;
    if not found then
      raise exception 'Rep % is not in company %', p_sales_rep_id, p_company_id
        using errcode = '22023';
    end if;
  end if;

  insert into public.rep_target_settings (
    company_id, sales_rep_id, rep_id, effective_from, kind, amount, rate, created_by
  )
  values (
    p_company_id, p_sales_rep_id, v_rep_id, v_from, p_kind,
    case when p_kind = 'monthly_target' then p_amount end,
    case when p_kind = 'net_sales_commission' then p_rate end,
    auth.uid()
  )
  on conflict (
    company_id,
    coalesce(sales_rep_id, '00000000-0000-0000-0000-000000000000'::uuid),
    effective_from,
    kind
  )
  do update set
    amount     = excluded.amount,
    rate       = excluded.rate,
    rep_id     = excluded.rep_id,
    created_by = excluded.created_by,
    created_at = now()
  returning id into v_id;

  return v_id;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.set_stock_count_item_actual(p_item_id uuid, p_actual_quantity numeric, p_notes text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_company_id uuid;
  v_status     text;
begin
  if p_actual_quantity is null or p_actual_quantity < 0 then
    raise exception 'Validation failed: actual_quantity must be >= 0'
      using errcode = '22023';
  end if;

  select sci.company_id, scs.status
    into v_company_id, v_status
  from public.stock_count_items sci
  join public.stock_count_sessions scs on scs.id = sci.session_id
  where sci.id = p_item_id;

  if v_company_id is null then
    raise exception 'Not found: stock_count_item %', p_item_id
      using errcode = 'P0002';
  end if;

  if public.is_company_member(v_company_id) is distinct from true then
    raise exception 'Permission denied: not a member'
      using errcode = '42501';
  end if;

  if public.has_permission(v_company_id, 'inventory.adjust') is distinct from true then
    raise exception 'Permission denied: inventory.adjust'
      using errcode = '42501';
  end if;

  if v_status <> 'draft' then
    raise exception 'Validation failed: session is %, not draft', v_status
      using errcode = '22023';
  end if;

  update public.stock_count_items
  set actual_quantity = p_actual_quantity,
      notes           = nullif(p_notes, ''),
      updated_at      = now()
  where id = p_item_id;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.set_stock_movement_cost_from_average()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_avg numeric(15,4);
begin
  if new.movement_type = 'sale_out' and new.reference_type = 'sale' then
    null;
  elsif new.movement_type = 'return_in' then
    null;
  else
    return new;
  end if;

  select ib.average_cost into v_avg
    from public.inventory_balances ib
   where ib.branch_id = new.branch_id
     and ib.product_id = new.product_id;

  if v_avg is null or v_avg <= 0 then
    select p.cost_price into v_avg
      from public.products p
     where p.id = new.product_id;
  end if;

  new.unit_cost := coalesce(v_avg, 0);
  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.set_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  new.updated_at := now();
  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.set_warehouses_treasuries_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  new.updated_at = now();
  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.snapshot_sale_line_costs()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_item      record;
  v_factor    numeric;
  v_unit_cost numeric;
begin
  for v_item in
    select id, product_id, unit_id
      from public.sale_items
     where sale_id = new.id
       and unit_cost is null
  loop
    v_factor := public.unit_conversion_factor(v_item.product_id, v_item.unit_id);

    select coalesce(nullif(ib.average_cost, 0), p.cost_price, 0)
      into v_unit_cost
      from public.products p
      left join public.inventory_balances ib
        on ib.product_id = p.id
       and ib.branch_id = new.branch_id
     where p.id = v_item.product_id;

    if v_unit_cost is null then
      v_unit_cost := 0;
    end if;

    update public.sale_items
       set unit_cost = v_unit_cost
     where id = v_item.id
       and unit_cost is null;
  end loop;

  return null;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.stock_breach_is_offline_sale(p_movement stock_movements)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p_movement.movement_type = 'sale_out'
     and p_movement.reference_type = 'sale'
     and p_movement.reference_id is not null
     and exists (
       select 1
       from public.sales s
       where s.id = p_movement.reference_id
         and s.client_uuid is not null
     );
$function$
;
CREATE OR REPLACE FUNCTION public.stock_movements_fill_warehouse()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_sales_rep uuid;
begin
  if new.warehouse_id is not null or new.branch_id is null then
    return new;
  end if;

  -- بيع مرتبط بمندوب؟
  if new.reference_type = 'sale' and new.reference_id is not null then
    select s.sales_rep_id into v_sales_rep
    from public.sales s
    where s.id = new.reference_id
    limit 1;

    if v_sales_rep is not null then
      select w.id into new.warehouse_id
      from public.warehouses w
      where w.company_id = new.company_id
        and w.sales_rep_id = v_sales_rep
        and w.kind = 'rep_custody'
        and w.is_active is not false
      order by w.id
      limit 1;

      if new.warehouse_id is not null then
        return new;
      end if;
    end if;
  end if;

  -- المخزن الرئيسي بتاع الفرع (الأقدم created_at، وبعدها الأقل id).
  select w.id into new.warehouse_id
  from public.warehouses w
  where w.company_id = new.company_id
    and w.branch_id = new.branch_id
    and w.kind = 'main'
    and w.is_active is not false
  order by w.created_at nulls last, w.id
  limit 1;

  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.stock_record_negative(p_movement stock_movements, p_shortfall numeric, p_warehouse_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  insert into public.stock_negative_review (
    company_id, branch_id, warehouse_id, product_id, sale_id, movement_id, shortfall
  ) values (
    p_movement.company_id,
    p_movement.branch_id,
    p_warehouse_id,
    p_movement.product_id,
    p_movement.reference_id,
    p_movement.id,
    p_shortfall
  )
  on conflict (movement_id) do nothing;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.sync_tenant_to_jwt()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
    IF NEW.tenant_id IS NOT NULL THEN
        UPDATE auth.users
           SET raw_app_meta_data = COALESCE(raw_app_meta_data, '{}'::jsonb)
                                 || jsonb_build_object('tenant_id', NEW.tenant_id::text)
         WHERE id = NEW.id;
    END IF;
    RETURN NEW;
END;
$function$
;
CREATE OR REPLACE FUNCTION public.transfer_stock(p_company_id uuid, p_from_warehouse_id uuid, p_to_warehouse_id uuid, p_items jsonb, p_notes text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_from_branch uuid;
  v_to_branch   uuid;
  v_from_kind   text;
  v_to_kind     text;
  v_ref         uuid := gen_random_uuid();
  v_item        jsonb;
  v_pid         uuid;
  v_qty         numeric;
  v_avail       numeric;
  v_name        text;
  v_count       int := 0;
begin
  if not public.has_permission(p_company_id, 'inventory.adjust') then
    raise exception 'Permission denied: inventory.adjust required'
      using errcode = '42501';
  end if;

  if p_from_warehouse_id is null or p_to_warehouse_id is null then
    raise exception 'المخزن المصدر والهدف مطلوبين' using errcode = '22023';
  end if;

  if p_from_warehouse_id = p_to_warehouse_id then
    raise exception 'المخزن المصدر والهدف واحد' using errcode = '22023';
  end if;

  select branch_id, kind into v_from_branch, v_from_kind
  from public.warehouses
  where id = p_from_warehouse_id and company_id = p_company_id;

  if v_from_branch is null then
    raise exception 'المخزن المصدر مش تابع للشركة دي' using errcode = '22023';
  end if;

  select branch_id, kind into v_to_branch, v_to_kind
  from public.warehouses
  where id = p_to_warehouse_id and company_id = p_company_id;

  if v_to_branch is null then
    raise exception 'المخزن الهدف مش تابع للشركة دي' using errcode = '22023';
  end if;

  -- التحويل هنا بين مخزنين رئيسيين. عهدة المندوب بتمر على custody_transfer_stock.
  if v_from_kind <> 'main' or v_to_kind <> 'main' then
    raise exception 'التحويل بين المخازن الرئيسية بس (المصدر % / الهدف %)',
      v_from_kind, v_to_kind using errcode = '22023';
  end if;

  if p_items is null or jsonb_array_length(p_items) = 0 then
    raise exception 'مفيش أصناف في التحويل' using errcode = '22023';
  end if;

  for v_item in select * from jsonb_array_elements(p_items) loop
    v_pid := (v_item->>'product_id')::uuid;
    v_qty := (v_item->>'quantity')::numeric;

    if v_pid is null or v_qty is null or v_qty <= 0 then
      raise exception 'صنف أو كمية غير صحيحة في التحويل: %', v_item
        using errcode = '22023';
    end if;

    if not exists (
      select 1 from public.products
      where id = v_pid and company_id = p_company_id
    ) then
      raise exception 'الصنف % مش تابع للشركة دي', v_pid using errcode = '22023';
    end if;

    select coalesce(quantity_on_hand, 0) into v_avail
    from public.warehouse_balances
    where warehouse_id = p_from_warehouse_id and product_id = v_pid;

    if coalesce(v_avail, 0) < v_qty then
      select name into v_name from public.products where id = v_pid;
      raise exception 'الكمية غير كافية: صنف «%» — المتاح %، المطلوب %',
        coalesce(v_name, v_pid::text), coalesce(v_avail, 0), v_qty
        using errcode = '22023';
    end if;

    insert into public.stock_movements (
      company_id, branch_id, warehouse_id, product_id, movement_type,
      quantity, unit_cost, reference_type, reference_id, notes, created_by
    ) values (
      p_company_id, v_from_branch, p_from_warehouse_id, v_pid, 'transfer_out',
      -v_qty, null, 'transfer', v_ref, p_notes, auth.uid()
    );

    insert into public.stock_movements (
      company_id, branch_id, warehouse_id, product_id, movement_type,
      quantity, unit_cost, reference_type, reference_id, notes, created_by
    ) values (
      p_company_id, v_to_branch, p_to_warehouse_id, v_pid, 'transfer_in',
      v_qty, null, 'transfer', v_ref, p_notes, auth.uid()
    );

    v_count := v_count + 1;
  end loop;

  return jsonb_build_object(
    'reference',   v_ref,
    'from',        p_from_warehouse_id,
    'to',          p_to_warehouse_id,
    'items_count', v_count
  );
end;
$function$
;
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
$function$
;
CREATE OR REPLACE FUNCTION public.trg_cash_from_customer_payment()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_treasury_id uuid;
  v_account_id uuid;
begin
  -- 1. البحث عن خزينة المندوب إذا كان تحصيلاً بواسطة مندوب
  if new.sales_rep_id is not null then
    select treasury_id into v_treasury_id
    from public.sales_reps
    where id = new.sales_rep_id and rep_type = 'custody' and is_active = true;
  end if;

  -- 2. اختيار حساب نقدي نشط للشركة (بدون استدعاء الدالة المعقدة)
  select id into v_account_id
  from public.cash_accounts
  where company_id = new.company_id and is_active = true
  order by (type = 'cash') desc, created_at asc
  limit 1;

  if v_account_id is null then
    raise exception 'No active cash_account for company %', new.company_id;
  end if;

  -- 3. إنشاء حركة الخزينة
  insert into public.cash_transactions (
    company_id, account_id, treasury_id, direction, amount,
    source_type, reference, notes, transaction_date
  ) values (
    new.company_id,
    v_account_id,
    v_treasury_id,  -- NULL = الخزينة الرئيسية، UUID = عهدة المندوب
    'in',
    new.amount,
    'customer_payment',
    coalesce(new.reference, new.id::text),
    'تحصيل من عميل' || case when v_treasury_id is not null then ' (عهدة مندوب)' else '' end,
    now()
  );

  return new;
end;
$function$
;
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
$function$
;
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
$function$
;
CREATE OR REPLACE FUNCTION public.trg_cash_from_sale_payment()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_status text;
begin
  select status into v_status
    from public.sales
   where id = new.sale_id;

  -- A payment recorded on a draft waits for the confirmation. The trigger in
  -- section 4 records it then.
  if v_status is distinct from 'confirmed' then
    return new;
  end if;

  perform public.cash_record_sale_payment(
    new.company_id, new.sale_id, new.id, new.amount, new.payment_method,
    new.created_by
  );

  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.trg_cash_from_sale_return()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_total    numeric(15,4) := 0;
  v_account  uuid;
  v_category uuid;
begin
  -- Only cash leaves the drawer. A card refund, a credit note and "no refund"
  -- are not cash movements.
  if new.refund_method is distinct from 'cash' then
    return null;
  end if;

  -- One refund per return, whatever brings us here.
  if exists (
    select 1 from public.cash_transactions where sale_return_id = new.id
  ) then
    return null;
  end if;

  -- The cash part only: what was collected and not yet given back.
  v_total := coalesce(new.cash_refund_amount, 0);

  if v_total <= 0 then
    return null;
  end if;

  v_account := public.cash_default_account_id(new.company_id, 'cash');
  if v_account is null then
    -- No cash account in this company: nothing to move.
    return null;
  end if;

  v_category := public.cash_category_id(new.company_id, 'استرداد نقدي');

  insert into public.cash_transactions (
    company_id, account_id, category_id, direction, amount,
    source_type, source_id, reference, notes, recorded_by,
    sale_return_id, transaction_date
  ) values (
    new.company_id,
    v_account,
    v_category,
    'out',
    v_total,
    'sale_return',
    new.id,
    'استرداد نقدي لمرتجع',
    'مرتجع نقدي',
    coalesce(new.created_by, auth.uid()),
    new.id,
    now()
  );

  return null;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.trg_cash_from_sale_return_card()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_total    numeric(15,4) := 0;
  v_account  uuid;
  v_category uuid;
begin
  if new.refund_method is distinct from 'card' then
    return null;
  end if;

  if exists (
    select 1 from public.cash_transactions where sale_return_id = new.id
  ) then
    return null;
  end if;

  v_total := coalesce(new.cash_refund_amount, 0);

  if v_total <= 0 then
    return null;
  end if;

  v_account := public.cash_default_account_id(new.company_id, 'card');
  if v_account is null then
    -- No card or bank account in this company: nothing to move.
    return null;
  end if;

  v_category := public.cash_category_id(new.company_id, 'استرداد بالبطاقة');

  insert into public.cash_transactions (
    company_id, account_id, category_id, direction, amount,
    source_type, source_id, reference, notes, recorded_by,
    sale_return_id, transaction_date
  ) values (
    new.company_id,
    v_account,
    v_category,
    'out',
    v_total,
    'sale_return',
    new.id,
    'استرداد بالبطاقة لمرتجع',
    'مرتجع بالبطاقة',
    coalesce(new.created_by, auth.uid()),
    new.id,
    now()
  );

  return null;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.trg_cash_from_supplier_payment()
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
  v_type := public.cash_method_to_account_type(new.payment_method);
  v_account_id := public.cash_default_account_id(new.company_id, v_type);
  if v_account_id is null then
    v_account_id := public.cash_default_account_id(new.company_id, 'cash');
  end if;
  if v_account_id is null then
    return new;
  end if;

  v_category_id := public.cash_category_id(new.company_id, 'دفعة مورد');

  insert into public.cash_transactions (
    company_id, account_id, category_id, direction, amount,
    source_type, source_id, reference, recorded_by
  ) values (
    new.company_id, v_account_id, v_category_id, 'out', new.amount,
    'supplier_payment', new.id,
    coalesce(new.reference, 'دفعة مورد'),
    coalesce(new.created_by, auth.uid())
  );
  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.trg_cash_on_sale_confirm()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_leg     record;
  v_legs    int := 0;
begin
  for v_leg in
    select id, company_id, sale_id, amount, payment_method, created_by
      from public.sale_payments
     where sale_id = new.id
     order by created_at, id
  loop
    perform public.cash_record_sale_payment(
      v_leg.company_id, v_leg.sale_id, v_leg.id, v_leg.amount,
      v_leg.payment_method, v_leg.created_by
    );
    v_legs := v_legs + 1;
  end loop;

  -- No legs at all but money on the invoice: the invoice was paid before the
  -- legs existed (an older client, or a draft edited outside the app). Record
  -- it as one cash leg, the same default the repair migration uses. The insert
  -- fires the trigger in section 3, which sees a confirmed sale and records
  -- the movement.
  if v_legs = 0 and new.paid_amount > 0 then
    insert into public.sale_payments (
      company_id, sale_id, amount, payment_method, notes, created_by
    ) values (
      new.company_id,
      new.id,
      new.paid_amount,
      'cash',
      'دفعة مسجلة عند تأكيد الفاتورة (بدون تفاصيل طريقة الدفع)',
      new.created_by
    );
  end if;

  return null;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.trg_cash_reverse_return_cancel()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.cash_reverse_source(
    new.company_id,
    'sale_return',
    new.id,
    'إلغاء مرتجع — عكس الاسترداد',
    auth.uid()
  );
  return null;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.trg_cash_reverse_sale_cancel()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.cash_reverse_source(
    new.company_id,
    'sale',
    new.id,
    'إلغاء فاتورة — عكس التحصيل',
    auth.uid()
  );
  return null;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.trg_cash_transactions_require_open_shift()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_account_type text;
  v_actor        uuid;
  v_shift_id     uuid;
  v_shift_day    date;
  v_today        date;
begin
  -- A caller that already knows the shift (a sale leg, a cancellation) sends
  -- it, and it is used as sent. The app's own sales and returns do this.
  if new.shift_id is not null then
    return new;
  end if;

  -- A repair or an import stands the guard down for its own transaction.
  if coalesce(current_setting('hesaby.cash_shift_guard', true), 'on') = 'off' then
    return new;
  end if;

  -- Only the drawer. A card, bank or InstaPay movement is recorded on its own
  -- account and is not counted against a shift.
  select a.type into v_account_type
    from public.cash_accounts a
   where a.id = new.account_id;

  if coalesce(v_account_type, 'cash') <> 'cash' then
    return new;
  end if;

  v_actor := coalesce(new.recorded_by, auth.uid());
  v_today := (now() at time zone 'Africa/Cairo')::date;

  select s.id,
         coalesce(s.business_date, (s.opened_at at time zone 'Africa/Cairo')::date)
    into v_shift_id, v_shift_day
    from public.shifts s
   where s.company_id = new.company_id
     and s.user_id = v_actor
     and s.status = 'open'
   order by s.opened_at desc
   limit 1;

  if v_shift_id is null then
    raise exception using
      errcode = 'P0001',
      message = 'shift_required',
      detail  = 'A cash movement was refused because the person recording it has no open shift.',
      hint    = 'Open a shift first, then repeat the operation.';
  end if;

  if v_shift_day is not null and v_shift_day < v_today then
    raise exception using
      errcode = 'P0001',
      message = 'shift_previous_day_open',
      detail  = format('The open shift belongs to %s, which is before today (%s).', v_shift_day, v_today),
      hint    = 'Close the earlier shift first, with counted cash and the variance, then repeat the operation.';
  end if;

  new.shift_id := v_shift_id;
  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.trg_companies_seed_cash()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.seed_cash_for_company(new.id);
  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.trg_sale_return_check_ceiling()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_item      record;
  v_sold      numeric(15,4);
  v_returned  numeric(15,4);
  v_available numeric(15,4);
begin
  for v_item in
    select product_id,
           sum(
             coalesce(quantity, 0)
               * public.unit_conversion_factor(product_id, unit_id)
           ) as quantity
      from public.sale_return_items
     where return_id = new.id
     group by product_id
  loop
    select coalesce(sum(
             si.quantity
               * public.unit_conversion_factor(si.product_id, si.unit_id)
           ), 0)
      into v_sold
      from public.sale_items si
      join public.sales s on s.id = si.sale_id
     where si.company_id  = new.company_id
       and si.product_id  = v_item.product_id
       and s.status       = 'confirmed';

    if v_sold <= 0 then
      continue;
    end if;

    select coalesce(sum(
             sri.quantity
               * public.unit_conversion_factor(sri.product_id, sri.unit_id)
           ), 0)
      into v_returned
      from public.sale_return_items sri
      join public.sale_returns sr on sr.id = sri.return_id
     where sr.company_id  = new.company_id
       and sri.product_id = v_item.product_id
       and sr.status      = 'confirmed'
       and sr.id         <> new.id;

    v_available := v_sold - v_returned;

    if v_item.quantity > v_available then
      raise exception
        'exceeds remaining returnable quantity (product %, available %)',
        v_item.product_id, v_available
        using errcode = 'check_violation';
    end if;
  end loop;

  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.trg_sales_reps_set_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  new.updated_at := now();
  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.trigger_audit_companies()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
BEGIN
    IF (TG_OP = 'UPDATE') THEN
        IF OLD.is_active IS DISTINCT FROM NEW.is_active THEN
            PERFORM public.log_audit_event(
                CASE WHEN NEW.is_active THEN 'تفعيل شركة' ELSE 'إيقاف شركة' END,
                'company', 
                NEW.id, 
                NEW.name, 
                NEW.suspension_reason, -- السبب
                jsonb_build_object('is_active', OLD.is_active),
                jsonb_build_object('is_active', NEW.is_active)
            );
        END IF;
    END IF;
    RETURN NEW;
END;
$function$
;
CREATE OR REPLACE FUNCTION public.trigger_audit_profiles()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
BEGIN
    IF (TG_OP = 'UPDATE') THEN
        IF OLD.is_platform_admin IS DISTINCT FROM NEW.is_platform_admin THEN
            PERFORM public.log_audit_event(
                'تغيير صلاحية أدمن',
                'user', 
                NEW.user_id, 
                NEW.full_name,
                NULL,
                jsonb_build_object('is_platform_admin', OLD.is_platform_admin),
                jsonb_build_object('is_platform_admin', NEW.is_platform_admin)
            );
        END IF;
    END IF;
    RETURN NEW;
END;
$function$
;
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
$function$
;
CREATE OR REPLACE FUNCTION public.unit_conversion_factor(p_product_id uuid, p_unit_id uuid)
 RETURNS numeric
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_base_unit uuid;
  v_factor    numeric;
begin
  if p_product_id is null or p_unit_id is null then
    return 1::numeric;
  end if;

  select default_unit_id into v_base_unit
    from public.products
   where id = p_product_id;

  if v_base_unit is null or p_unit_id = v_base_unit then
    return 1::numeric;
  end if;

  select conversion_factor into v_factor
    from public.product_units
   where product_id = p_product_id
     and unit_id = p_unit_id;

  return coalesce(v_factor, 1::numeric);
end;
$function$
;
CREATE OR REPLACE FUNCTION public.update_sale_draft(p_sale_id uuid, p_company_id uuid, p_branch_id uuid, p_customer_id uuid, p_sale_date timestamp with time zone, p_discount numeric, p_tax_amount numeric, p_paid_amount numeric, p_invoice_number text, p_notes text, p_items jsonb, p_payments jsonb DEFAULT '[]'::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_status text;
  v_item   jsonb;
  v_pay    jsonb;
  v_qty    numeric(15,4);
  v_price  numeric(15,4);
  v_leg    numeric(15,4);
  v_sum    numeric(15,4) := 0;
  v_paid   numeric(15,4);
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  select status into v_status
    from public.sales
   where id = p_sale_id;

  if v_status is null then
    raise exception 'Sale % not found', p_sale_id using errcode = 'P0002';
  end if;
  if v_status <> 'draft' then
    raise exception 'Only a draft sale can be edited (sale % is %)',
      p_sale_id, v_status
      using errcode = 'check_violation';
  end if;

  -- paid_amount, discount and tax_amount go to zero first. The total is
  -- recomputed from the item rows on every statement, and while the items are
  -- being rewritten the subtotal passes through zero: a discount left in place
  -- would make the total negative and fail sales_total_non_negative.
  update public.sales
     set branch_id      = p_branch_id,
         customer_id    = p_customer_id,
         sale_date      = coalesce(p_sale_date, sale_date),
         discount       = 0,
         tax_amount     = 0,
         paid_amount    = 0,
         invoice_number = nullif(btrim(coalesce(p_invoice_number, '')), ''),
         notes          = nullif(btrim(coalesce(p_notes, '')), '')
   where id = p_sale_id;

  delete from public.sale_items where sale_id = p_sale_id;

  for v_item in
    select * from jsonb_array_elements(coalesce(p_items, '[]'::jsonb))
  loop
    v_qty   := (v_item->>'quantity')::numeric;
    v_price := (v_item->>'unit_price')::numeric;

    insert into public.sale_items (
      company_id, sale_id, product_id, unit_id,
      quantity, unit_price, line_total, notes
    )
    values (
      p_company_id,
      p_sale_id,
      (v_item->>'product_id')::uuid,
      (v_item->>'unit_id')::uuid,
      v_qty,
      v_price,
      v_qty * v_price,
      nullif(btrim(coalesce(v_item->>'notes', '')), '')
    );
  end loop;

  -- The discount and the tax come back now that the subtotal is correct.
  update public.sales
     set discount   = coalesce(p_discount, 0),
         tax_amount = coalesce(p_tax_amount, 0)
   where id = p_sale_id;

  -- The legs are rewritten, not appended: the draft has not been confirmed, so
  -- none of them produced a cash movement yet.
  delete from public.sale_payments where sale_id = p_sale_id;

  for v_pay in
    select * from jsonb_array_elements(coalesce(p_payments, '[]'::jsonb))
  loop
    v_leg := coalesce((v_pay->>'amount')::numeric, 0);
    continue when v_leg <= 0;

    insert into public.sale_payments (
      company_id, sale_id, amount, payment_method, reference, notes, created_by,
      shift_id
    )
    values (
      p_company_id,
      p_sale_id,
      v_leg,
      v_pay->>'payment_method',
      nullif(btrim(coalesce(v_pay->>'reference', '')), ''),
      nullif(btrim(coalesce(v_pay->>'notes', '')), ''),
      auth.uid(),
      -- The shift the client says the money belongs to. The guard on
      -- cash_transactions checks it before it is used.
      nullif(btrim(coalesce(v_pay->>'shift_id', '')), '')::uuid
    );

    v_sum := v_sum + v_leg;
  end loop;

  v_paid := case
    when jsonb_array_length(coalesce(p_payments, '[]'::jsonb)) > 0 then v_sum
    else coalesce(p_paid_amount, 0)
  end;

  if v_paid > 0 then
    update public.sales
       set paid_amount = v_paid
     where id = p_sale_id;
  end if;

  return p_sale_id;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.update_updated_at_column()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
BEGIN
    -- التحقق من وجود العمود updated_at في الجدول الحالي
    IF EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_name = TG_TABLE_NAME
        AND column_name = 'updated_at'
    ) THEN
        NEW.updated_at = NOW();
    END IF;
    RETURN NEW;
END;
$function$
;
CREATE OR REPLACE FUNCTION public.validate_sale_return_item_quantity()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_original      numeric(15,4);
  v_original_unit uuid;
  v_original_base numeric(15,4);
  v_returned_base numeric(15,4);
  v_new_base      numeric(15,4);
begin
  -- A standalone return has no original line to compare with (the "return any
  -- product" feature); the company-wide ceiling still covers it.
  if new.sale_item_id is null then
    return new;
  end if;

  select quantity, unit_id
    into v_original, v_original_unit
    from public.sale_items
   where id = new.sale_item_id
     and company_id = new.company_id;

  if not found then
    raise exception 'Original sale item not found'
      using errcode = '23503';
  end if;

  v_original_base := coalesce(v_original, 0)
    * public.unit_conversion_factor(new.product_id, v_original_unit);
  v_new_base := coalesce(new.quantity, 0)
    * public.unit_conversion_factor(new.product_id, new.unit_id);

  select coalesce(sum(
           sri.quantity
             * public.unit_conversion_factor(sri.product_id, sri.unit_id)
         ), 0)
    into v_returned_base
    from public.sale_return_items sri
    join public.sale_returns sr on sr.id = sri.return_id
   where sri.sale_item_id = new.sale_item_id
     and sr.status <> 'cancelled'
     and sri.id <> new.id;

  if v_returned_base + v_new_base > v_original_base + 0.0001 then
    raise exception
      'exceeds remaining returnable quantity (% available, in the product''s base unit)',
      (v_original_base - v_returned_base)
      using errcode = '23514';
  end if;

  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.void_invoice_atomic(p_invoice_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
    v_tenant UUID;
    v_inv RECORD;
    v_item JSONB;
    v_sign INTEGER;
BEGIN
    v_tenant := get_my_tenant_id();
    IF v_tenant IS NULL THEN
        RAISE EXCEPTION 'No tenant' USING errcode='P0001';
    END IF;

    IF NOT is_my_admin() THEN
        RAISE EXCEPTION 'Only admins can void invoices' USING errcode='P0003';
    END IF;

    IF p_invoice_id IS NULL THEN
        RAISE EXCEPTION 'invoice id required' USING errcode='P0004';
    END IF;

    SELECT * INTO v_inv FROM invoices
     WHERE id = p_invoice_id
       AND tenant_id = v_tenant
       AND deleted_at IS NULL
     FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Invoice not found' USING errcode='P0001';
    END IF;

    IF v_inv.status = 'voided' THEN
        RETURN jsonb_build_object('success', true, 'id', p_invoice_id, 'deduplicated', true);
    END IF;

    IF v_inv.status = 'held' THEN
        UPDATE invoices
           SET status = 'voided',
               voided_at = NOW(),
               voided_by = auth.uid(),
               updated_at = NOW()
         WHERE id = p_invoice_id;
        RETURN jsonb_build_object('success', true, 'id', p_invoice_id, 'wasHeld', true);
    END IF;

    v_sign := CASE
        WHEN v_inv.type = 'sale'            THEN  1
        WHEN v_inv.type = 'purchase'        THEN -1
        WHEN v_inv.type = 'return_sale'     THEN -1
        WHEN v_inv.type = 'return_purchase' THEN  1
        ELSE 0
    END;

    IF v_sign <> 0 AND jsonb_typeof(v_inv.items) = 'array' THEN
        FOR v_item IN
            SELECT * FROM jsonb_array_elements(v_inv.items)
            ORDER BY COALESCE(value->>'productId', value->>'product_id')
        LOOP
            PERFORM apply_stock_delta(
                (COALESCE(v_item->>'productId', v_item->>'product_id'))::uuid,
                COALESCE(v_item->>'unitName', v_item->>'unit_name'),
                v_sign * (COALESCE((v_item->>'quantity')::numeric, 0)),
                'correction',
                p_invoice_id, 'invoice_void', 'فاتورة ملغاة',
                v_inv.device_id
            );
        END LOOP;
    END IF;

    IF v_inv.customer_id IS NOT NULL AND v_inv.type IN ('sale','return_sale') THEN
        IF v_inv.type = 'sale' THEN
            UPDATE parties
               SET balance = ROUND(balance + v_inv.remaining + v_inv.used_balance, 3),
                   updated_at = NOW()
             WHERE id = v_inv.customer_id AND tenant_id = v_tenant;
        ELSE
            UPDATE parties
               SET balance = ROUND(balance - v_inv.total, 3),
                   updated_at = NOW()
             WHERE id = v_inv.customer_id AND tenant_id = v_tenant;
        END IF;
    END IF;

    IF v_inv.supplier_id IS NOT NULL AND v_inv.type IN ('purchase','return_purchase') THEN
        IF v_inv.type = 'purchase' THEN
            UPDATE parties
               SET balance = ROUND(balance - (v_inv.total - v_inv.paid), 3),
                   updated_at = NOW()
             WHERE id = v_inv.supplier_id AND tenant_id = v_tenant;
        ELSE
            UPDATE parties
               SET balance = ROUND(balance + v_inv.total, 3),
                   updated_at = NOW()
             WHERE id = v_inv.supplier_id AND tenant_id = v_tenant;
        END IF;
    END IF;

    UPDATE invoices
       SET status = 'voided',
           voided_at = NOW(),
           voided_by = auth.uid(),
           updated_at = NOW()
     WHERE id = p_invoice_id;

    RETURN jsonb_build_object('success', true, 'id', p_invoice_id);
END;
$function$
;
CREATE OR REPLACE FUNCTION public.write_sale_balance_snapshot()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
    declare
      v_prev numeric(15,4);
      v_paid numeric(15,4);
    begin
      if new.status <> 'confirmed'
         or new.customer_id is null
         or new.balance_snapshot_at is not null then
        return new;
      end if;

      begin
        select coalesce(sum(x.effect), 0)
          into v_prev
          from (
            select (s.total - s.paid_amount)::numeric as effect
              from public.sales s
             where s.customer_id = new.customer_id
               and s.status = 'confirmed'
               and s.sale_date < new.sale_date
            union all
            select (-p.amount)::numeric
              from public.customer_payments p
             where p.customer_id = new.customer_id
               and p.created_at < new.sale_date
            union all
            select (-r.total)::numeric
              from public.sale_returns r
             where r.customer_id = new.customer_id
               and r.status = 'confirmed'
               and r.refund_method = 'credit_note'
               and r.return_date::timestamptz < new.sale_date
          ) x;

        select coalesce(sum(sp.amount), 0)
          into v_paid
          from public.sale_payments sp
         where sp.sale_id = new.id;

        if v_paid = 0 then
          v_paid := coalesce(new.paid_amount, 0);
        end if;

        update public.sales
           set previous_balance = v_prev,
               total_required = v_prev + new.total,
               paid_at_sale = v_paid,
               new_balance = v_prev + new.total - v_paid,
               balance_snapshot_at = now()
         where id = new.id;
      exception
        when others then
          return new;
      end;

      return new;
    end;
    $function$
;

-- ==========================================================================
-- views
-- ordered by name; if a view depends on another, re-run the file once more
-- ==========================================================================

CREATE OR REPLACE VIEW public.rep_custody_summary AS  SELECT id AS sales_rep_id,
    company_id,
    rep_type,
    treasury_id,
    warehouse_id,
    (COALESCE(( SELECT tb.balance
           FROM treasury_balances tb
          WHERE (tb.treasury_id = sr.treasury_id)), (0)::numeric))::numeric(14,2) AS cash_balance,
    ( SELECT tb.last_movement_at
           FROM treasury_balances tb
          WHERE (tb.treasury_id = sr.treasury_id)) AS cash_last_movement,
    (COALESCE(( SELECT sum(wb.quantity_on_hand) AS sum
           FROM warehouse_balances wb
          WHERE (wb.warehouse_id = sr.warehouse_id)), (0)::numeric))::numeric(14,3) AS total_stock_qty,
    (COALESCE(( SELECT count(*) AS count
           FROM warehouse_balances wb
          WHERE (wb.warehouse_id = sr.warehouse_id)), (0)::bigint))::integer AS distinct_products,
    ( SELECT max(wb.last_movement_at) AS max
           FROM warehouse_balances wb
          WHERE (wb.warehouse_id = sr.warehouse_id)) AS stock_last_movement
   FROM sales_reps sr;;
CREATE OR REPLACE VIEW public.treasury_balances AS  SELECT t.id AS treasury_id,
    t.company_id,
    t.branch_id,
    t.kind,
    t.sales_rep_id,
    t.name,
    (COALESCE(sum(
        CASE
            WHEN (ct.direction = 'in'::text) THEN ct.amount
            WHEN (ct.direction = 'out'::text) THEN (- ct.amount)
            ELSE (0)::numeric
        END), (0)::numeric))::numeric(14,2) AS balance,
    count(ct.id) AS movements_count,
    max(ct.transaction_date) AS last_movement_at
   FROM (treasuries t
     LEFT JOIN cash_transactions ct ON ((ct.treasury_id = t.id)))
  GROUP BY t.id, t.company_id, t.branch_id, t.kind, t.sales_rep_id, t.name;;
CREATE OR REPLACE VIEW public.warehouse_balances AS  SELECT w.id AS warehouse_id,
    w.company_id,
    w.branch_id,
    w.kind,
    w.sales_rep_id,
    w.name,
    sm.product_id,
    (COALESCE(sum(sm.quantity), (0)::numeric))::numeric(14,3) AS quantity_on_hand,
    count(sm.id) AS movements_count,
    max(sm.created_at) AS last_movement_at
   FROM (warehouses w
     JOIN stock_movements sm ON ((sm.warehouse_id = w.id)))
  GROUP BY w.id, w.company_id, w.branch_id, w.kind, w.sales_rep_id, w.name, sm.product_id
 HAVING (COALESCE(sum(sm.quantity), (0)::numeric) <> (0)::numeric);;

-- ==========================================================================
-- triggers
-- ==========================================================================

CREATE TRIGGER trg_set_updated_at BEFORE UPDATE ON public.accounts FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_app_config_set_updated_at BEFORE UPDATE ON public.app_config FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER set_attendance_updated_at BEFORE UPDATE ON public.attendance_records FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_branch_members_set_updated_at BEFORE UPDATE ON public.branch_members FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_branches_set_updated_at BEFORE UPDATE ON public.branches FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_cash_transactions_require_open_shift BEFORE INSERT ON public.cash_transactions FOR EACH ROW EXECUTE FUNCTION trg_cash_transactions_require_open_shift();
CREATE TRIGGER trg_categories_set_updated_at BEFORE UPDATE ON public.categories FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_audit_companies AFTER UPDATE ON public.companies FOR EACH ROW EXECUTE FUNCTION trigger_audit_companies();
CREATE TRIGGER trg_companies_create_default_settings AFTER INSERT ON public.companies FOR EACH ROW EXECUTE FUNCTION create_default_company_settings();
CREATE TRIGGER trg_companies_seed_cash AFTER INSERT ON public.companies FOR EACH ROW EXECUTE FUNCTION trg_companies_seed_cash();
CREATE TRIGGER trg_companies_set_updated_at BEFORE UPDATE ON public.companies FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_guard_company_subscription BEFORE UPDATE ON public.companies FOR EACH ROW EXECUTE FUNCTION guard_company_subscription_columns();
CREATE TRIGGER trg_company_members_cashier_defaults BEFORE INSERT OR UPDATE ON public.company_members FOR EACH ROW EXECUTE FUNCTION apply_cashier_permission_defaults();
CREATE TRIGGER trg_company_members_guard_owner BEFORE DELETE OR UPDATE ON public.company_members FOR EACH ROW EXECUTE FUNCTION guard_last_active_owner();
CREATE TRIGGER trg_company_members_guard_role BEFORE INSERT OR UPDATE ON public.company_members FOR EACH ROW EXECUTE FUNCTION guard_company_member_role();
CREATE TRIGGER trg_company_members_set_updated_at BEFORE UPDATE ON public.company_members FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_guard_owner_permissions BEFORE UPDATE ON public.company_members FOR EACH ROW EXECUTE FUNCTION guard_owner_permissions();
CREATE TRIGGER trg_guard_role_change BEFORE UPDATE ON public.company_members FOR EACH ROW EXECUTE FUNCTION guard_role_change();
CREATE TRIGGER trg_company_settings_set_updated_at BEFORE UPDATE ON public.company_settings FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_block_duplicate_stock_request BEFORE INSERT ON public.custody_stock_requests FOR EACH ROW EXECUTE FUNCTION block_duplicate_stock_request();
CREATE TRIGGER trg_notify_stock_request_created AFTER INSERT ON public.custody_stock_requests FOR EACH ROW EXECUTE FUNCTION notify_stock_request_created();
CREATE TRIGGER trg_notify_stock_request_status AFTER UPDATE OF status ON public.custody_stock_requests FOR EACH ROW EXECUTE FUNCTION notify_stock_request_status();
CREATE TRIGGER trg_customer_balance_adjustments_apply AFTER INSERT ON public.customer_balance_adjustments FOR EACH ROW EXECUTE FUNCTION apply_customer_balance_adjustment();
CREATE TRIGGER trg_cash_customer_payment_insert AFTER INSERT ON public.customer_payments FOR EACH ROW EXECUTE FUNCTION trg_cash_from_customer_payment();
CREATE TRIGGER trg_customer_payments_apply AFTER INSERT ON public.customer_payments FOR EACH ROW EXECUTE FUNCTION apply_customer_payment();
CREATE TRIGGER set_client_uuid_before_insert BEFORE INSERT ON public.customers FOR EACH ROW EXECUTE FUNCTION set_client_uuid_from_context();
CREATE TRIGGER trg_customers_set_updated_at BEFORE UPDATE ON public.customers FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER device_tokens_set_updated_at BEFORE UPDATE ON public.device_tokens FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_cash_advance_insert AFTER INSERT ON public.employee_advances FOR EACH ROW EXECUTE FUNCTION trg_cash_from_advance();
CREATE TRIGGER trg_employee_advances_set_updated_at BEFORE UPDATE ON public.employee_advances FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_apply_advance_deduction AFTER INSERT OR UPDATE ON public.employee_salaries FOR EACH ROW EXECUTE FUNCTION apply_advance_deduction();
CREATE TRIGGER trg_cash_salary_paid AFTER INSERT OR UPDATE ON public.employee_salaries FOR EACH ROW EXECUTE FUNCTION trg_cash_from_salary();
CREATE TRIGGER trg_employee_salaries_set_updated_at BEFORE UPDATE ON public.employee_salaries FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_prevent_unpay_paid_salary BEFORE DELETE OR UPDATE ON public.employee_salaries FOR EACH ROW EXECUTE FUNCTION prevent_unpay_paid_salary();
CREATE TRIGGER trg_employees_set_updated_at BEFORE UPDATE ON public.employees FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_cash_expense_insert AFTER INSERT ON public.expenses FOR EACH ROW EXECUTE FUNCTION trg_cash_from_expense();
CREATE TRIGGER trg_expenses_set_updated_at BEFORE UPDATE ON public.expenses FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER notify_stock_threshold AFTER INSERT OR UPDATE OF quantity_on_hand ON public.inventory_balances FOR EACH ROW EXECUTE FUNCTION notify_stock_threshold();
CREATE TRIGGER trg_inventory_balances_set_updated_at BEFORE UPDATE ON public.inventory_balances FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_invoices_updated BEFORE UPDATE ON public.invoices FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_set_updated_at BEFORE UPDATE ON public.journal_entries FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_notify_send_push AFTER INSERT ON public.notifications FOR EACH ROW EXECUTE FUNCTION notify_send_push();
CREATE TRIGGER trg_parties_updated BEFORE UPDATE ON public.parties FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_product_units_check_not_base BEFORE INSERT OR UPDATE ON public.product_units FOR EACH ROW EXECUTE FUNCTION check_product_unit_not_base();
CREATE TRIGGER trg_product_units_set_updated_at BEFORE UPDATE ON public.product_units FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_products_set_updated_at BEFORE UPDATE ON public.products FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_audit_profiles AFTER UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION trigger_audit_profiles();
CREATE TRIGGER trg_profiles_guard_platform_admin BEFORE UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION guard_platform_admin_flag();
CREATE TRIGGER trg_profiles_set_updated_at BEFORE UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_purchase_items_compute_line_total BEFORE INSERT OR UPDATE ON public.purchase_items FOR EACH ROW EXECUTE FUNCTION compute_purchase_item_line_total();
CREATE TRIGGER trg_purchase_items_guard_mutation BEFORE INSERT OR DELETE OR UPDATE ON public.purchase_items FOR EACH ROW EXECUTE FUNCTION guard_purchase_items_mutation();
CREATE TRIGGER trg_purchase_items_recompute_totals AFTER INSERT OR DELETE OR UPDATE ON public.purchase_items FOR EACH ROW EXECUTE FUNCTION recompute_purchase_totals();
CREATE TRIGGER trg_purchase_items_set_updated_at BEFORE UPDATE ON public.purchase_items FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_purchases_apply_status_change BEFORE UPDATE ON public.purchases FOR EACH ROW EXECUTE FUNCTION apply_purchase_status_change();
CREATE TRIGGER trg_purchases_block_delete BEFORE DELETE ON public.purchases FOR EACH ROW EXECUTE FUNCTION block_purchase_delete();
CREATE TRIGGER trg_purchases_guard_insert BEFORE INSERT ON public.purchases FOR EACH ROW EXECUTE FUNCTION guard_purchases_insert();
CREATE TRIGGER trg_purchases_set_updated_at BEFORE UPDATE ON public.purchases FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_set_updated_at BEFORE UPDATE ON public.returns FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_sale_items_compute_line_total BEFORE INSERT OR UPDATE ON public.sale_items FOR EACH ROW EXECUTE FUNCTION compute_sale_item_line_total();
CREATE TRIGGER trg_sale_items_guard_mutation BEFORE INSERT OR DELETE OR UPDATE ON public.sale_items FOR EACH ROW EXECUTE FUNCTION guard_sale_items_mutation();
CREATE TRIGGER trg_sale_items_recompute_totals AFTER INSERT OR DELETE OR UPDATE ON public.sale_items FOR EACH ROW EXECUTE FUNCTION recompute_sale_totals();
CREATE TRIGGER trg_sale_items_set_updated_at BEFORE UPDATE ON public.sale_items FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_cash_sale_payment_insert AFTER INSERT ON public.sale_payments FOR EACH ROW EXECUTE FUNCTION trg_cash_from_sale_payment();
CREATE TRIGGER trg_sale_return_items_guard_mutation BEFORE INSERT OR DELETE OR UPDATE ON public.sale_return_items FOR EACH ROW EXECUTE FUNCTION guard_sale_return_items_mutation();
CREATE TRIGGER trg_sale_return_items_recompute_totals AFTER INSERT OR DELETE OR UPDATE ON public.sale_return_items FOR EACH ROW EXECUTE FUNCTION recompute_sale_return_totals();
CREATE TRIGGER trg_sale_return_items_set_updated_at BEFORE UPDATE ON public.sale_return_items FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_sale_return_items_validate_quantity BEFORE INSERT OR UPDATE ON public.sale_return_items FOR EACH ROW EXECUTE FUNCTION validate_sale_return_item_quantity();
CREATE TRIGGER trg_cash_sale_return_cancel AFTER UPDATE ON public.sale_returns FOR EACH ROW WHEN (((old.status = 'confirmed'::text) AND (new.status = 'cancelled'::text))) EXECUTE FUNCTION trg_cash_reverse_return_cancel();
CREATE TRIGGER trg_cash_sale_return_card_confirm AFTER UPDATE ON public.sale_returns FOR EACH ROW WHEN (((old.status IS DISTINCT FROM 'confirmed'::text) AND (new.status = 'confirmed'::text))) EXECUTE FUNCTION trg_cash_from_sale_return_card();
CREATE TRIGGER trg_cash_sale_return_card_insert AFTER INSERT ON public.sale_returns FOR EACH ROW WHEN ((new.status = 'confirmed'::text)) EXECUTE FUNCTION trg_cash_from_sale_return_card();
CREATE TRIGGER trg_cash_sale_return_confirm AFTER UPDATE ON public.sale_returns FOR EACH ROW WHEN (((old.status IS DISTINCT FROM 'confirmed'::text) AND (new.status = 'confirmed'::text))) EXECUTE FUNCTION trg_cash_from_sale_return();
CREATE TRIGGER trg_cash_sale_return_insert AFTER INSERT ON public.sale_returns FOR EACH ROW WHEN ((new.status = 'confirmed'::text)) EXECUTE FUNCTION trg_cash_from_sale_return();
CREATE TRIGGER trg_sale_return_ceiling BEFORE UPDATE ON public.sale_returns FOR EACH ROW WHEN (((old.status IS DISTINCT FROM 'confirmed'::text) AND (new.status = 'confirmed'::text))) EXECUTE FUNCTION trg_sale_return_check_ceiling();
CREATE TRIGGER trg_sale_returns_apply_status_change BEFORE UPDATE ON public.sale_returns FOR EACH ROW EXECUTE FUNCTION apply_sale_return_status_change();
CREATE TRIGGER trg_sale_returns_assign_number BEFORE INSERT ON public.sale_returns FOR EACH ROW EXECUTE FUNCTION assign_sale_return_number();
CREATE TRIGGER trg_sale_returns_balance_on_insert AFTER INSERT ON public.sale_returns FOR EACH ROW EXECUTE FUNCTION apply_sale_return_balance_on_insert();
CREATE TRIGGER trg_sale_returns_block_delete BEFORE DELETE ON public.sale_returns FOR EACH ROW EXECUTE FUNCTION block_sale_return_delete();
CREATE TRIGGER trg_sale_returns_set_updated_at BEFORE UPDATE ON public.sale_returns FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE CONSTRAINT TRIGGER aa_sale_cost_snapshot AFTER UPDATE OF status ON public.sales DEFERRABLE INITIALLY DEFERRED FOR EACH ROW WHEN (((new.status = 'confirmed'::text) AND (old.status = 'draft'::text))) EXECUTE FUNCTION snapshot_sale_line_costs();
CREATE TRIGGER assign_sale_invoice_number_on_confirm BEFORE INSERT OR UPDATE ON public.sales FOR EACH ROW EXECUTE FUNCTION assign_sale_invoice_number();
CREATE TRIGGER trg_cash_sale_cancel AFTER UPDATE ON public.sales FOR EACH ROW WHEN (((old.status = 'confirmed'::text) AND (new.status = 'cancelled'::text))) EXECUTE FUNCTION trg_cash_reverse_sale_cancel();
CREATE TRIGGER trg_cash_sale_confirm AFTER UPDATE ON public.sales FOR EACH ROW WHEN (((old.status = 'draft'::text) AND (new.status = 'confirmed'::text))) EXECUTE FUNCTION trg_cash_on_sale_confirm();
CREATE TRIGGER trg_sales_apply_balance_change AFTER UPDATE ON public.sales FOR EACH ROW WHEN (((old.status IS DISTINCT FROM new.status) OR ((new.status = 'confirmed'::text) AND (old.paid_amount IS DISTINCT FROM new.paid_amount)))) EXECUTE FUNCTION apply_sale_balance_change();
CREATE TRIGGER trg_sales_apply_balance_insert AFTER INSERT ON public.sales FOR EACH ROW WHEN ((new.status = 'confirmed'::text)) EXECUTE FUNCTION apply_sale_balance_change();
CREATE TRIGGER trg_sales_apply_status_change BEFORE UPDATE ON public.sales FOR EACH ROW EXECUTE FUNCTION apply_sale_status_change();
CREATE TRIGGER trg_sales_balance_snapshot AFTER INSERT OR UPDATE OF status ON public.sales FOR EACH ROW EXECUTE FUNCTION write_sale_balance_snapshot();
CREATE TRIGGER trg_sales_block_delete BEFORE DELETE ON public.sales FOR EACH ROW EXECUTE FUNCTION block_sale_delete();
CREATE TRIGGER trg_sales_guard_insert BEFORE INSERT ON public.sales FOR EACH ROW EXECUTE FUNCTION guard_sales_insert();
CREATE TRIGGER trg_sales_set_updated_at BEFORE UPDATE ON public.sales FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER set_client_uuid_before_insert BEFORE INSERT ON public.sales_rep_visits FOR EACH ROW EXECUTE FUNCTION set_client_uuid_from_context();
CREATE TRIGGER trg_sales_reps_set_updated_at BEFORE UPDATE ON public.sales_reps FOR EACH ROW EXECUTE FUNCTION trg_sales_reps_set_updated_at();
CREATE TRIGGER trg_settings_updated BEFORE UPDATE ON public.settings FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER aa_stock_movements_fill_warehouse BEFORE INSERT ON public.stock_movements FOR EACH ROW EXECUTE FUNCTION stock_movements_fill_warehouse();
CREATE TRIGGER trg_stock_movements_apply AFTER INSERT ON public.stock_movements FOR EACH ROW EXECUTE FUNCTION apply_stock_movement();
CREATE TRIGGER trg_stock_movements_cost_from_average BEFORE INSERT ON public.stock_movements FOR EACH ROW EXECUTE FUNCTION set_stock_movement_cost_from_average();
CREATE TRIGGER trg_cash_supplier_payment_insert AFTER INSERT ON public.supplier_payments FOR EACH ROW EXECUTE FUNCTION trg_cash_from_supplier_payment();
CREATE TRIGGER trg_supplier_payments_set_updated_at BEFORE UPDATE ON public.supplier_payments FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_suppliers_set_updated_at BEFORE UPDATE ON public.suppliers FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_new_support_ticket AFTER INSERT ON public.support_tickets FOR EACH ROW EXECUTE FUNCTION trigger_new_support_ticket();
CREATE TRIGGER trg_tenants_updated BEFORE UPDATE ON public.tenants FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_treasuries_set_updated_at BEFORE UPDATE ON public.treasuries FOR EACH ROW EXECUTE FUNCTION set_warehouses_treasuries_updated_at();
CREATE TRIGGER trg_units_set_updated_at BEFORE UPDATE ON public.units FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_warehouses_set_updated_at BEFORE UPDATE ON public.warehouses FOR EACH ROW EXECUTE FUNCTION set_warehouses_treasuries_updated_at();

-- ==========================================================================
-- row level security
-- ==========================================================================

ALTER TABLE public.accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.admin_notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.app_config ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.app_releases ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_records ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.backup_registry ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.branch_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.branches ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cash_accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cash_categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cash_transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.companies ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.company_invoice_counters ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.company_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.company_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.custody_stock_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.customer_balance_adjustments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.customer_payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.customers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.device_tokens ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.employee_advances ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.employee_salaries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.employees ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.expenses ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.inventory_balances ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.invoice_counters ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.invoices ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.journal_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.loans ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notification_reads ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.offline_review_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.operating_expenses ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.parties ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payroll ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.product_units ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.purchase_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.purchases ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.rep_target_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reps ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.returns ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sale_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sale_payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sale_return_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sale_returns ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sales ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sales_rep_visits ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sales_reps ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sequence_counters ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sequences ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shifts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.stock_count_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.stock_count_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.stock_movements ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.stock_negative_review ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.subscription_payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.subscription_plans ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.supplier_payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.suppliers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.support_tickets ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.system_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tenants ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ticket_replies ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.treasuries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.units ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.warehouses ENABLE ROW LEVEL SECURITY;

-- ==========================================================================
-- policies
-- ==========================================================================

CREATE POLICY "Admin can read notifications" ON public.admin_notifications AS PERMISSIVE FOR SELECT TO public USING ((EXISTS ( SELECT 1
   FROM profiles
  WHERE ((profiles.user_id = auth.uid()) AND (profiles.is_platform_admin = true)))));
CREATE POLICY "Admin can update notifications" ON public.admin_notifications AS PERMISSIVE FOR UPDATE TO public USING ((EXISTS ( SELECT 1
   FROM profiles
  WHERE ((profiles.user_id = auth.uid()) AND (profiles.is_platform_admin = true)))));
CREATE POLICY app_config_delete_nobody ON public.app_config AS PERMISSIVE FOR DELETE TO authenticated USING (false);
CREATE POLICY app_config_insert_platform_admin ON public.app_config AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (is_platform_admin());
CREATE POLICY app_config_select_authenticated ON public.app_config AS PERMISSIVE FOR SELECT TO authenticated USING (true);
CREATE POLICY app_config_update_platform_admin ON public.app_config AS PERMISSIVE FOR UPDATE TO authenticated USING (is_platform_admin()) WITH CHECK (is_platform_admin());
CREATE POLICY "Admin can insert/update releases" ON public.app_releases AS PERMISSIVE FOR ALL TO public USING ((EXISTS ( SELECT 1
   FROM profiles
  WHERE ((profiles.user_id = auth.uid()) AND (profiles.is_platform_admin = true)))));
CREATE POLICY "Anyone can read app releases" ON public.app_releases AS PERMISSIVE FOR SELECT TO public USING (true);
CREATE POLICY "Allow read for company members" ON public.attendance_records AS PERMISSIVE FOR SELECT TO public USING ((company_id IN ( SELECT company_members.company_id
   FROM company_members
  WHERE (company_members.user_id = auth.uid()))));
CREATE POLICY "Allow write for company managers" ON public.attendance_records AS PERMISSIVE FOR ALL TO public USING ((company_id IN ( SELECT company_members.company_id
   FROM company_members
  WHERE ((company_members.user_id = auth.uid()) AND (company_members.role = ANY (ARRAY['owner'::text, 'manager'::text]))))));
CREATE POLICY audit_logs_select_admin ON public.audit_logs AS PERMISSIVE FOR SELECT TO public USING ((EXISTS ( SELECT 1
   FROM profiles
  WHERE ((profiles.user_id = auth.uid()) AND (profiles.is_platform_admin = true)))));
CREATE POLICY audit_logs_select_platform_admin ON public.audit_logs AS PERMISSIVE FOR SELECT TO authenticated USING (is_platform_admin());
CREATE POLICY branch_members_delete_company_admin ON public.branch_members AS PERMISSIVE FOR DELETE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text]));
CREATE POLICY branch_members_insert_company_admin ON public.branch_members AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text]));
CREATE POLICY branch_members_select_company_member ON public.branch_members AS PERMISSIVE FOR SELECT TO authenticated USING (is_company_member(company_id));
CREATE POLICY branch_members_update_company_admin ON public.branch_members AS PERMISSIVE FOR UPDATE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text])) WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text]));
CREATE POLICY branches_delete_company_admin ON public.branches AS PERMISSIVE FOR DELETE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text]));
CREATE POLICY branches_insert_company_admin ON public.branches AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text]));
CREATE POLICY branches_select_company_member ON public.branches AS PERMISSIVE FOR SELECT TO authenticated USING (is_company_member(company_id));
CREATE POLICY branches_update_company_admin ON public.branches AS PERMISSIVE FOR UPDATE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text])) WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text]));
CREATE POLICY cash_accounts_delete ON public.cash_accounts AS PERMISSIVE FOR DELETE TO authenticated USING (has_permission(company_id, 'cash.manage_accounts'::text));
CREATE POLICY cash_accounts_insert ON public.cash_accounts AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_permission(company_id, 'cash.manage_accounts'::text));
CREATE POLICY cash_accounts_platform_admin_select ON public.cash_accounts AS PERMISSIVE FOR SELECT TO authenticated USING (is_platform_admin());
CREATE POLICY cash_accounts_select ON public.cash_accounts AS PERMISSIVE FOR SELECT TO authenticated USING (has_permission(company_id, 'cash.view'::text));
CREATE POLICY cash_accounts_update ON public.cash_accounts AS PERMISSIVE FOR UPDATE TO authenticated USING (has_permission(company_id, 'cash.manage_accounts'::text)) WITH CHECK (has_permission(company_id, 'cash.manage_accounts'::text));
CREATE POLICY cash_categories_delete ON public.cash_categories AS PERMISSIVE FOR DELETE TO authenticated USING ((has_permission(company_id, 'cash.manage_categories'::text) AND (NOT is_system)));
CREATE POLICY cash_categories_insert ON public.cash_categories AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_permission(company_id, 'cash.manage_categories'::text));
CREATE POLICY cash_categories_platform_admin_select ON public.cash_categories AS PERMISSIVE FOR SELECT TO authenticated USING (is_platform_admin());
CREATE POLICY cash_categories_select ON public.cash_categories AS PERMISSIVE FOR SELECT TO authenticated USING (has_permission(company_id, 'cash.view'::text));
CREATE POLICY cash_categories_update ON public.cash_categories AS PERMISSIVE FOR UPDATE TO authenticated USING (has_permission(company_id, 'cash.manage_categories'::text)) WITH CHECK (has_permission(company_id, 'cash.manage_categories'::text));
CREATE POLICY cash_transactions_insert ON public.cash_transactions AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_permission(company_id, 'cash.write'::text));
CREATE POLICY cash_transactions_platform_admin_select ON public.cash_transactions AS PERMISSIVE FOR SELECT TO authenticated USING (is_platform_admin());
CREATE POLICY cash_transactions_select ON public.cash_transactions AS PERMISSIVE FOR SELECT TO authenticated USING (has_permission(company_id, 'cash.view'::text));
CREATE POLICY cash_transactions_update ON public.cash_transactions AS PERMISSIVE FOR UPDATE TO authenticated USING (has_permission(company_id, 'cash.write'::text)) WITH CHECK (has_permission(company_id, 'cash.write'::text));
CREATE POLICY cash_tx_rep_read_own_treasury ON public.cash_transactions AS PERMISSIVE FOR SELECT TO authenticated USING (((treasury_id IS NOT NULL) AND (treasury_id IN ( SELECT sr.treasury_id
   FROM sales_reps sr
  WHERE ((sr.user_id = auth.uid()) AND (sr.treasury_id IS NOT NULL) AND (sr.is_active = true))))));
CREATE POLICY categories_delete_company_manager ON public.categories AS PERMISSIVE FOR DELETE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY categories_insert_company_manager ON public.categories AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY categories_select_company_member ON public.categories AS PERMISSIVE FOR SELECT TO authenticated USING (is_company_member(company_id));
CREATE POLICY categories_update_company_manager ON public.categories AS PERMISSIVE FOR UPDATE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text])) WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY companies_platform_admin_select_all ON public.companies AS PERMISSIVE FOR SELECT TO authenticated USING (is_platform_admin());
CREATE POLICY companies_platform_admin_update_all ON public.companies AS PERMISSIVE FOR UPDATE TO authenticated USING (is_platform_admin()) WITH CHECK (is_platform_admin());
CREATE POLICY companies_select_member ON public.companies AS PERMISSIVE FOR SELECT TO authenticated USING (is_company_member(id));
CREATE POLICY companies_update_admin ON public.companies AS PERMISSIVE FOR UPDATE TO authenticated USING (has_company_role(id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY members_select ON public.company_members AS PERMISSIVE FOR SELECT TO public USING ((company_id IN ( SELECT current_user_company_ids() AS current_user_company_ids)));
CREATE POLICY members_update_company ON public.company_members AS PERMISSIVE FOR UPDATE TO authenticated USING (is_company_manager(company_id)) WITH CHECK (is_company_manager(company_id));
CREATE POLICY company_settings_insert_company_managers ON public.company_settings AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY company_settings_select_company_member ON public.company_settings AS PERMISSIVE FOR SELECT TO authenticated USING (is_company_member(company_id));
CREATE POLICY company_settings_update_company_managers ON public.company_settings AS PERMISSIVE FOR UPDATE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text])) WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY "Company members can update requests" ON public.custody_stock_requests AS PERMISSIVE FOR UPDATE TO public USING ((company_id IN ( SELECT company_members.company_id
   FROM company_members
  WHERE (company_members.user_id = auth.uid()))));
CREATE POLICY "Company members can view stock requests" ON public.custody_stock_requests AS PERMISSIVE FOR SELECT TO public USING ((company_id IN ( SELECT company_members.company_id
   FROM company_members
  WHERE (company_members.user_id = auth.uid()))));
CREATE POLICY "Reps can create requests" ON public.custody_stock_requests AS PERMISSIVE FOR INSERT TO public WITH CHECK ((sales_rep_id IN ( SELECT sales_reps.id
   FROM sales_reps
  WHERE (sales_reps.user_id = auth.uid()))));
CREATE POLICY "Reps can view their own stock requests" ON public.custody_stock_requests AS PERMISSIVE FOR SELECT TO public USING ((sales_rep_id IN ( SELECT sales_reps.id
   FROM sales_reps
  WHERE (sales_reps.user_id = auth.uid()))));
CREATE POLICY customer_balance_adjustments_insert_company_managers ON public.customer_balance_adjustments AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY customer_balance_adjustments_select_company_member ON public.customer_balance_adjustments AS PERMISSIVE FOR SELECT TO authenticated USING (is_company_member(company_id));
CREATE POLICY customer_payments_insert_company_staff ON public.customer_payments AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text, 'cashier'::text]));
CREATE POLICY customer_payments_select_company_member ON public.customer_payments AS PERMISSIVE FOR SELECT TO authenticated USING (is_company_member(company_id));
CREATE POLICY customers_delete_company_manager ON public.customers AS PERMISSIVE FOR DELETE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY customers_insert_company_manager ON public.customers AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY customers_select_company_member ON public.customers AS PERMISSIVE FOR SELECT TO authenticated USING (is_company_member(company_id));
CREATE POLICY customers_update_company_manager ON public.customers AS PERMISSIVE FOR UPDATE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text])) WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY device_tokens_delete_own ON public.device_tokens AS PERMISSIVE FOR DELETE TO authenticated USING ((user_id = auth.uid()));
CREATE POLICY device_tokens_insert_own ON public.device_tokens AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK ((user_id = auth.uid()));
CREATE POLICY device_tokens_select_own ON public.device_tokens AS PERMISSIVE FOR SELECT TO authenticated USING ((user_id = auth.uid()));
CREATE POLICY device_tokens_update_own ON public.device_tokens AS PERMISSIVE FOR UPDATE TO authenticated USING ((user_id = auth.uid())) WITH CHECK ((user_id = auth.uid()));
CREATE POLICY employee_advances_delete ON public.employee_advances AS PERMISSIVE FOR DELETE TO authenticated USING (has_permission(company_id, 'payroll.manage'::text));
CREATE POLICY employee_advances_insert ON public.employee_advances AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_permission(company_id, 'payroll.manage'::text));
CREATE POLICY employee_advances_platform_admin_select ON public.employee_advances AS PERMISSIVE FOR SELECT TO authenticated USING (is_platform_admin());
CREATE POLICY employee_advances_select ON public.employee_advances AS PERMISSIVE FOR SELECT TO authenticated USING (has_permission(company_id, 'payroll.view'::text));
CREATE POLICY employee_advances_update ON public.employee_advances AS PERMISSIVE FOR UPDATE TO authenticated USING (has_permission(company_id, 'payroll.manage'::text)) WITH CHECK (has_permission(company_id, 'payroll.manage'::text));
CREATE POLICY employee_salaries_delete ON public.employee_salaries AS PERMISSIVE FOR DELETE TO authenticated USING (has_permission(company_id, 'payroll.manage'::text));
CREATE POLICY employee_salaries_insert ON public.employee_salaries AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_permission(company_id, 'payroll.manage'::text));
CREATE POLICY employee_salaries_platform_admin_select ON public.employee_salaries AS PERMISSIVE FOR SELECT TO authenticated USING (is_platform_admin());
CREATE POLICY employee_salaries_select ON public.employee_salaries AS PERMISSIVE FOR SELECT TO authenticated USING (has_permission(company_id, 'payroll.view'::text));
CREATE POLICY employee_salaries_update ON public.employee_salaries AS PERMISSIVE FOR UPDATE TO authenticated USING (has_permission(company_id, 'payroll.manage'::text)) WITH CHECK (has_permission(company_id, 'payroll.manage'::text));
CREATE POLICY employees_delete ON public.employees AS PERMISSIVE FOR DELETE TO authenticated USING (has_permission(company_id, 'employees.manage'::text));
CREATE POLICY employees_insert ON public.employees AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_permission(company_id, 'employees.manage'::text));
CREATE POLICY employees_platform_admin_select ON public.employees AS PERMISSIVE FOR SELECT TO authenticated USING (is_platform_admin());
CREATE POLICY employees_select ON public.employees AS PERMISSIVE FOR SELECT TO authenticated USING (has_permission(company_id, 'employees.view'::text));
CREATE POLICY employees_update ON public.employees AS PERMISSIVE FOR UPDATE TO authenticated USING (has_permission(company_id, 'employees.manage'::text)) WITH CHECK (has_permission(company_id, 'employees.manage'::text));
CREATE POLICY expenses_delete ON public.expenses AS PERMISSIVE FOR DELETE TO authenticated USING (has_permission(company_id, 'expenses.manage'::text));
CREATE POLICY expenses_insert ON public.expenses AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_permission(company_id, 'expenses.manage'::text));
CREATE POLICY expenses_platform_admin_select ON public.expenses AS PERMISSIVE FOR SELECT TO authenticated USING (is_platform_admin());
CREATE POLICY expenses_select ON public.expenses AS PERMISSIVE FOR SELECT TO authenticated USING (has_permission(company_id, 'expenses.view'::text));
CREATE POLICY expenses_update ON public.expenses AS PERMISSIVE FOR UPDATE TO authenticated USING (has_permission(company_id, 'expenses.manage'::text)) WITH CHECK (has_permission(company_id, 'expenses.manage'::text));
CREATE POLICY inventory_balances_select_company_member ON public.inventory_balances AS PERMISSIVE FOR SELECT TO authenticated USING (is_company_member(company_id));
CREATE POLICY invoice_counters_access ON public.invoice_counters AS PERMISSIVE FOR ALL TO authenticated USING ((tenant_id = get_my_tenant_id())) WITH CHECK ((tenant_id = get_my_tenant_id()));
CREATE POLICY invoices_access ON public.invoices AS PERMISSIVE FOR ALL TO authenticated USING ((tenant_id = get_my_tenant_id())) WITH CHECK ((tenant_id = get_my_tenant_id()));
CREATE POLICY "Admins have full access to loans" ON public.loans AS PERMISSIVE FOR ALL TO public USING ((current_user_role() = 'admin'::text));
CREATE POLICY "Allow all" ON public.loans AS PERMISSIVE FOR ALL TO public USING (true) WITH CHECK (true);
CREATE POLICY "Tenant isolation for loans" ON public.loans AS PERMISSIVE FOR ALL TO public USING ((tenant_id = get_my_tenant())) WITH CHECK ((tenant_id = get_my_tenant()));
CREATE POLICY tenant_isolation ON public.loans AS PERMISSIVE FOR ALL TO public USING ((tenant_id = get_my_tenant_id()));
CREATE POLICY notification_reads_delete_own ON public.notification_reads AS PERMISSIVE FOR DELETE TO authenticated USING ((user_id = auth.uid()));
CREATE POLICY notification_reads_insert_own ON public.notification_reads AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (((user_id = auth.uid()) AND (EXISTS ( SELECT 1
   FROM notifications n
  WHERE ((n.id = notification_reads.notification_id) AND is_company_member(n.company_id) AND ((n.user_id IS NULL) OR (n.user_id = auth.uid())))))));
CREATE POLICY notification_reads_select_own ON public.notification_reads AS PERMISSIVE FOR SELECT TO authenticated USING ((user_id = auth.uid()));
CREATE POLICY notifications_select_company_member ON public.notifications AS PERMISSIVE FOR SELECT TO authenticated USING ((is_company_member(company_id) AND ((user_id IS NULL) OR (user_id = auth.uid()))));
CREATE POLICY offline_review_items_select_members ON public.offline_review_items AS PERMISSIVE FOR SELECT TO authenticated USING ((EXISTS ( SELECT 1
   FROM company_members m
  WHERE ((m.company_id = offline_review_items.company_id) AND (m.user_id = auth.uid()) AND (m.is_active = true)))));
CREATE POLICY "Admin full access on expenses" ON public.operating_expenses AS PERMISSIVE FOR ALL TO public USING ((EXISTS ( SELECT 1
   FROM profiles
  WHERE ((profiles.user_id = auth.uid()) AND (profiles.is_platform_admin = true)))));
CREATE POLICY parties_access ON public.parties AS PERMISSIVE FOR ALL TO authenticated USING ((tenant_id = get_my_tenant_id())) WITH CHECK ((tenant_id = get_my_tenant_id()));
CREATE POLICY "Admins have full access to payroll" ON public.payroll AS PERMISSIVE FOR ALL TO public USING ((current_user_role() = 'admin'::text));
CREATE POLICY "Allow all" ON public.payroll AS PERMISSIVE FOR ALL TO public USING (true) WITH CHECK (true);
CREATE POLICY "Tenant isolation for payroll" ON public.payroll AS PERMISSIVE FOR ALL TO public USING ((tenant_id = get_my_tenant())) WITH CHECK ((tenant_id = get_my_tenant()));
CREATE POLICY tenant_isolation ON public.payroll AS PERMISSIVE FOR ALL TO public USING ((tenant_id = get_my_tenant_id()));
CREATE POLICY product_units_delete_company_manager ON public.product_units AS PERMISSIVE FOR DELETE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY product_units_insert_company_manager ON public.product_units AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY product_units_select_company_member ON public.product_units AS PERMISSIVE FOR SELECT TO authenticated USING (is_company_member(company_id));
CREATE POLICY product_units_update_company_manager ON public.product_units AS PERMISSIVE FOR UPDATE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text])) WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY products_delete_company_manager ON public.products AS PERMISSIVE FOR DELETE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY products_insert_company_manager ON public.products AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY products_select_company_member ON public.products AS PERMISSIVE FOR SELECT TO authenticated USING (is_company_member(company_id));
CREATE POLICY products_update_company_manager ON public.products AS PERMISSIVE FOR UPDATE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text])) WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY profiles_insert ON public.profiles AS PERMISSIVE FOR INSERT TO public WITH CHECK ((auth.uid() = user_id));
CREATE POLICY profiles_select ON public.profiles AS PERMISSIVE FOR SELECT TO public USING (((user_id = auth.uid()) OR (user_id IN ( SELECT company_members.user_id
   FROM company_members
  WHERE (company_members.company_id IN ( SELECT current_user_company_ids() AS current_user_company_ids))))));
CREATE POLICY profiles_update ON public.profiles AS PERMISSIVE FOR UPDATE TO public USING ((auth.uid() = user_id));
CREATE POLICY purchase_items_delete_company_manager ON public.purchase_items AS PERMISSIVE FOR DELETE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY purchase_items_insert_company_manager ON public.purchase_items AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY purchase_items_select_company_member ON public.purchase_items AS PERMISSIVE FOR SELECT TO authenticated USING (is_company_member(company_id));
CREATE POLICY purchase_items_update_company_manager ON public.purchase_items AS PERMISSIVE FOR UPDATE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text])) WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY purchases_delete_company_manager ON public.purchases AS PERMISSIVE FOR DELETE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY purchases_insert_company_manager ON public.purchases AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY purchases_select_company_member ON public.purchases AS PERMISSIVE FOR SELECT TO authenticated USING (is_company_member(company_id));
CREATE POLICY purchases_update_company_manager ON public.purchases AS PERMISSIVE FOR UPDATE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text])) WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY rep_target_settings_select_company_member ON public.rep_target_settings AS PERMISSIVE FOR SELECT TO authenticated USING (is_company_member(company_id));
CREATE POLICY "Admins have full access to reps" ON public.reps AS PERMISSIVE FOR ALL TO public USING ((current_user_role() = 'admin'::text));
CREATE POLICY "Reps can read reps" ON public.reps AS PERMISSIVE FOR SELECT TO public USING ((current_user_role() = 'rep'::text));
CREATE POLICY "Tenant isolation for reps" ON public.reps AS PERMISSIVE FOR ALL TO public USING ((tenant_id = get_my_tenant())) WITH CHECK ((tenant_id = get_my_tenant()));
CREATE POLICY tenant_isolation ON public.reps AS PERMISSIVE FOR ALL TO public USING ((tenant_id = get_my_tenant_id()));
CREATE POLICY sale_items_delete_company_staff ON public.sale_items AS PERMISSIVE FOR DELETE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text, 'cashier'::text]));
CREATE POLICY sale_items_insert_company_staff ON public.sale_items AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text, 'cashier'::text]));
CREATE POLICY sale_items_select_company_member ON public.sale_items AS PERMISSIVE FOR SELECT TO authenticated USING (is_company_member(company_id));
CREATE POLICY sale_items_update_company_staff ON public.sale_items AS PERMISSIVE FOR UPDATE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text, 'cashier'::text])) WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text, 'cashier'::text]));
CREATE POLICY sale_payments_delete ON public.sale_payments AS PERMISSIVE FOR DELETE TO authenticated USING (has_permission(company_id, 'sales.edit'::text));
CREATE POLICY sale_payments_insert ON public.sale_payments AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_permission(company_id, 'sales.create'::text));
CREATE POLICY sale_payments_select ON public.sale_payments AS PERMISSIVE FOR SELECT TO authenticated USING (is_company_member(company_id));
CREATE POLICY sale_payments_update ON public.sale_payments AS PERMISSIVE FOR UPDATE TO authenticated USING (has_permission(company_id, 'sales.edit'::text)) WITH CHECK (has_permission(company_id, 'sales.edit'::text));
CREATE POLICY sale_return_items_modify_company_staff ON public.sale_return_items AS PERMISSIVE FOR ALL TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text, 'cashier'::text])) WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text, 'cashier'::text]));
CREATE POLICY sale_return_items_select_company_member ON public.sale_return_items AS PERMISSIVE FOR SELECT TO authenticated USING (is_company_member(company_id));
CREATE POLICY sale_returns_delete_company_staff ON public.sale_returns AS PERMISSIVE FOR DELETE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text, 'cashier'::text]));
CREATE POLICY sale_returns_insert_company_staff ON public.sale_returns AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text, 'cashier'::text]));
CREATE POLICY sale_returns_select_company_member ON public.sale_returns AS PERMISSIVE FOR SELECT TO authenticated USING (is_company_member(company_id));
CREATE POLICY sale_returns_update_company_staff ON public.sale_returns AS PERMISSIVE FOR UPDATE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text, 'cashier'::text])) WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text, 'cashier'::text]));
CREATE POLICY sales_delete_company_manager ON public.sales AS PERMISSIVE FOR DELETE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY sales_insert_company_staff ON public.sales AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text, 'cashier'::text]));
CREATE POLICY sales_select_company_member ON public.sales AS PERMISSIVE FOR SELECT TO authenticated USING (is_company_member(company_id));
CREATE POLICY sales_update_company_staff ON public.sales AS PERMISSIVE FOR UPDATE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text, 'cashier'::text])) WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text, 'cashier'::text]));
CREATE POLICY rep_deletes_own_visits ON public.sales_rep_visits AS PERMISSIVE FOR DELETE TO public USING ((EXISTS ( SELECT 1
   FROM sales_reps sr
  WHERE ((sr.id = sales_rep_visits.sales_rep_id) AND (sr.user_id = auth.uid()) AND (sr.company_id = sales_rep_visits.company_id)))));
CREATE POLICY rep_inserts_own_visits ON public.sales_rep_visits AS PERMISSIVE FOR INSERT TO public WITH CHECK ((EXISTS ( SELECT 1
   FROM sales_reps sr
  WHERE ((sr.id = sales_rep_visits.sales_rep_id) AND (sr.user_id = auth.uid()) AND (sr.company_id = sales_rep_visits.company_id)))));
CREATE POLICY rep_sees_own_visits ON public.sales_rep_visits AS PERMISSIVE FOR SELECT TO public USING ((EXISTS ( SELECT 1
   FROM sales_reps sr
  WHERE ((sr.id = sales_rep_visits.sales_rep_id) AND (sr.user_id = auth.uid()) AND (sr.company_id = sales_rep_visits.company_id)))));
CREATE POLICY rep_updates_own_visits ON public.sales_rep_visits AS PERMISSIVE FOR UPDATE TO public USING ((EXISTS ( SELECT 1
   FROM sales_reps sr
  WHERE ((sr.id = sales_rep_visits.sales_rep_id) AND (sr.user_id = auth.uid()) AND (sr.company_id = sales_rep_visits.company_id)))));
CREATE POLICY sales_reps_manage_by_manager ON public.sales_reps AS PERMISSIVE FOR ALL TO public USING (has_company_role(company_id, ARRAY['owner'::text, 'manager'::text, 'admin'::text])) WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'manager'::text, 'admin'::text]));
CREATE POLICY sales_reps_select_self_or_manager ON public.sales_reps AS PERMISSIVE FOR SELECT TO public USING (((user_id = auth.uid()) OR has_company_role(company_id, ARRAY['owner'::text, 'manager'::text, 'admin'::text])));
CREATE POLICY sequences_access ON public.sequences AS PERMISSIVE FOR ALL TO authenticated USING ((tenant_id = get_my_tenant_id())) WITH CHECK ((tenant_id = get_my_tenant_id()));
CREATE POLICY settings_access ON public.settings AS PERMISSIVE FOR ALL TO authenticated USING ((tenant_id = get_my_tenant_id())) WITH CHECK ((tenant_id = get_my_tenant_id()));
CREATE POLICY shifts_insert_company ON public.shifts AS PERMISSIVE FOR INSERT TO public WITH CHECK ((company_id IN ( SELECT company_members.company_id
   FROM company_members
  WHERE (company_members.user_id = auth.uid()))));
CREATE POLICY shifts_select_company ON public.shifts AS PERMISSIVE FOR SELECT TO public USING ((company_id IN ( SELECT company_members.company_id
   FROM company_members
  WHERE (company_members.user_id = auth.uid()))));
CREATE POLICY shifts_update_company ON public.shifts AS PERMISSIVE FOR UPDATE TO public USING ((company_id IN ( SELECT company_members.company_id
   FROM company_members
  WHERE (company_members.user_id = auth.uid()))));
CREATE POLICY stock_count_items_delete ON public.stock_count_items AS PERMISSIVE FOR DELETE TO public USING ((is_company_member(company_id) AND has_permission(company_id, 'inventory.adjust'::text)));
CREATE POLICY stock_count_items_insert ON public.stock_count_items AS PERMISSIVE FOR INSERT TO public WITH CHECK ((is_company_member(company_id) AND has_permission(company_id, 'inventory.adjust'::text)));
CREATE POLICY stock_count_items_select ON public.stock_count_items AS PERMISSIVE FOR SELECT TO public USING (is_company_member(company_id));
CREATE POLICY stock_count_items_update ON public.stock_count_items AS PERMISSIVE FOR UPDATE TO public USING ((is_company_member(company_id) AND has_permission(company_id, 'inventory.adjust'::text))) WITH CHECK ((is_company_member(company_id) AND has_permission(company_id, 'inventory.adjust'::text)));
CREATE POLICY stock_count_sessions_delete ON public.stock_count_sessions AS PERMISSIVE FOR DELETE TO public USING ((is_company_member(company_id) AND has_permission(company_id, 'inventory.adjust'::text) AND (status = 'draft'::text)));
CREATE POLICY stock_count_sessions_insert ON public.stock_count_sessions AS PERMISSIVE FOR INSERT TO public WITH CHECK ((is_company_member(company_id) AND has_permission(company_id, 'inventory.adjust'::text)));
CREATE POLICY stock_count_sessions_select ON public.stock_count_sessions AS PERMISSIVE FOR SELECT TO public USING (is_company_member(company_id));
CREATE POLICY stock_count_sessions_update ON public.stock_count_sessions AS PERMISSIVE FOR UPDATE TO public USING ((is_company_member(company_id) AND has_permission(company_id, 'inventory.adjust'::text))) WITH CHECK ((is_company_member(company_id) AND has_permission(company_id, 'inventory.adjust'::text)));
CREATE POLICY stock_mov_rep_read_own_warehouse ON public.stock_movements AS PERMISSIVE FOR SELECT TO authenticated USING (((warehouse_id IS NOT NULL) AND (warehouse_id IN ( SELECT sr.warehouse_id
   FROM sales_reps sr
  WHERE ((sr.user_id = auth.uid()) AND (sr.warehouse_id IS NOT NULL) AND (sr.is_active = true))))));
CREATE POLICY stock_movements_insert_company_manager ON public.stock_movements AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK ((has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]) AND ((created_by IS NULL) OR (created_by = auth.uid()))));
CREATE POLICY stock_movements_select_company_member ON public.stock_movements AS PERMISSIVE FOR SELECT TO authenticated USING (is_company_member(company_id));
CREATE POLICY stock_negative_review_select_company_member ON public.stock_negative_review AS PERMISSIVE FOR SELECT TO authenticated USING (is_company_member(company_id));
CREATE POLICY "Admin can insert payments" ON public.subscription_payments AS PERMISSIVE FOR INSERT TO public WITH CHECK ((EXISTS ( SELECT 1
   FROM profiles
  WHERE ((profiles.user_id = auth.uid()) AND (profiles.is_platform_admin = true)))));
CREATE POLICY "Admin can read payments" ON public.subscription_payments AS PERMISSIVE FOR SELECT TO public USING ((EXISTS ( SELECT 1
   FROM profiles
  WHERE ((profiles.user_id = auth.uid()) AND (profiles.is_platform_admin = true)))));
CREATE POLICY sub_payments_delete ON public.subscription_payments AS PERMISSIVE FOR DELETE TO authenticated USING (is_platform_admin());
CREATE POLICY sub_payments_insert ON public.subscription_payments AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (is_platform_admin());
CREATE POLICY sub_payments_select ON public.subscription_payments AS PERMISSIVE FOR SELECT TO authenticated USING ((is_platform_admin() OR is_company_member(company_id)));
CREATE POLICY "Admin can read plans" ON public.subscription_plans AS PERMISSIVE FOR SELECT TO public USING ((EXISTS ( SELECT 1
   FROM profiles
  WHERE ((profiles.user_id = auth.uid()) AND (profiles.is_platform_admin = true)))));
CREATE POLICY supplier_payments_delete_company_manager ON public.supplier_payments AS PERMISSIVE FOR DELETE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY supplier_payments_insert_company_manager ON public.supplier_payments AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY supplier_payments_select_company_member ON public.supplier_payments AS PERMISSIVE FOR SELECT TO authenticated USING (is_company_member(company_id));
CREATE POLICY supplier_payments_update_company_manager ON public.supplier_payments AS PERMISSIVE FOR UPDATE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text])) WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY suppliers_delete_company_manager ON public.suppliers AS PERMISSIVE FOR DELETE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY suppliers_insert_company_manager ON public.suppliers AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY suppliers_select_company_member ON public.suppliers AS PERMISSIVE FOR SELECT TO authenticated USING (is_company_member(company_id));
CREATE POLICY suppliers_update_company_manager ON public.suppliers AS PERMISSIVE FOR UPDATE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text])) WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY "Admin can update tickets" ON public.support_tickets AS PERMISSIVE FOR UPDATE TO public USING ((EXISTS ( SELECT 1
   FROM profiles
  WHERE ((profiles.user_id = auth.uid()) AND (profiles.is_platform_admin = true)))));
CREATE POLICY "Users can insert their own tickets" ON public.support_tickets AS PERMISSIVE FOR INSERT TO public WITH CHECK ((auth.uid() = user_id));
CREATE POLICY "Users can view own company tickets" ON public.support_tickets AS PERMISSIVE FOR SELECT TO public USING (((auth.uid() = user_id) OR (EXISTS ( SELECT 1
   FROM profiles
  WHERE ((profiles.user_id = auth.uid()) AND (profiles.is_platform_admin = true))))));
CREATE POLICY system_logs_insert ON public.system_logs AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (((tenant_id = get_my_tenant_id()) AND ((user_id IS NULL) OR (user_id = auth.uid()))));
CREATE POLICY system_logs_read ON public.system_logs AS PERMISSIVE FOR SELECT TO authenticated USING (((tenant_id = get_my_tenant_id()) AND is_my_admin()));
CREATE POLICY tenants_select ON public.tenants AS PERMISSIVE FOR SELECT TO authenticated USING (((id = get_my_tenant_id()) AND (deleted_at IS NULL)));
CREATE POLICY tenants_update_admin ON public.tenants AS PERMISSIVE FOR UPDATE TO authenticated USING (((id = get_my_tenant_id()) AND is_my_admin())) WITH CHECK (((id = get_my_tenant_id()) AND is_my_admin()));
CREATE POLICY "Users can insert replies" ON public.ticket_replies AS PERMISSIVE FOR INSERT TO public WITH CHECK ((auth.uid() = sender_id));
CREATE POLICY "Users can view replies" ON public.ticket_replies AS PERMISSIVE FOR SELECT TO public USING ((EXISTS ( SELECT 1
   FROM support_tickets t
  WHERE ((t.id = ticket_replies.ticket_id) AND ((t.user_id = auth.uid()) OR (EXISTS ( SELECT 1
           FROM profiles
          WHERE ((profiles.user_id = auth.uid()) AND (profiles.is_platform_admin = true)))))))));
CREATE POLICY transactions_access ON public.transactions AS PERMISSIVE FOR ALL TO authenticated USING ((tenant_id = get_my_tenant_id())) WITH CHECK ((tenant_id = get_my_tenant_id()));
CREATE POLICY treasuries_select ON public.treasuries AS PERMISSIVE FOR SELECT TO public USING (((company_id IN ( SELECT company_members.company_id
   FROM company_members
  WHERE (company_members.user_id = auth.uid()))) OR (sales_rep_id IN ( SELECT sales_reps.id
   FROM sales_reps
  WHERE (sales_reps.user_id = auth.uid())))));
CREATE POLICY treasuries_write ON public.treasuries AS PERMISSIVE FOR ALL TO public USING ((company_id IN ( SELECT company_members.company_id
   FROM company_members
  WHERE (company_members.user_id = auth.uid())))) WITH CHECK ((company_id IN ( SELECT company_members.company_id
   FROM company_members
  WHERE (company_members.user_id = auth.uid()))));
CREATE POLICY units_delete_company_manager ON public.units AS PERMISSIVE FOR DELETE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY units_insert_company_manager ON public.units AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY units_select_company_member ON public.units AS PERMISSIVE FOR SELECT TO authenticated USING (is_company_member(company_id));
CREATE POLICY units_update_company_manager ON public.units AS PERMISSIVE FOR UPDATE TO authenticated USING (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text])) WITH CHECK (has_company_role(company_id, ARRAY['owner'::text, 'admin'::text, 'manager'::text]));
CREATE POLICY warehouses_select ON public.warehouses AS PERMISSIVE FOR SELECT TO public USING (((company_id IN ( SELECT company_members.company_id
   FROM company_members
  WHERE (company_members.user_id = auth.uid()))) OR (sales_rep_id IN ( SELECT sales_reps.id
   FROM sales_reps
  WHERE (sales_reps.user_id = auth.uid())))));
CREATE POLICY warehouses_write ON public.warehouses AS PERMISSIVE FOR ALL TO public USING ((company_id IN ( SELECT company_members.company_id
   FROM company_members
  WHERE (company_members.user_id = auth.uid())))) WITH CHECK ((company_id IN ( SELECT company_members.company_id
   FROM company_members
  WHERE (company_members.user_id = auth.uid()))));

-- ==========================================================================
-- foreign keys
-- ==========================================================================

ALTER TABLE public.accounts ADD CONSTRAINT accounts_parent_id_fkey FOREIGN KEY (parent_id) REFERENCES accounts(id) ON DELETE SET NULL;
ALTER TABLE public.app_config ADD CONSTRAINT app_config_updated_by_fkey FOREIGN KEY (updated_by) REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.attendance_records ADD CONSTRAINT attendance_records_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.attendance_records ADD CONSTRAINT attendance_records_employee_id_fkey FOREIGN KEY (employee_id) REFERENCES employees(id) ON DELETE CASCADE;
ALTER TABLE public.audit_logs ADD CONSTRAINT audit_logs_actor_user_id_fkey FOREIGN KEY (actor_user_id) REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.branch_members ADD CONSTRAINT branch_members_branch_fk FOREIGN KEY (company_id, branch_id) REFERENCES branches(company_id, id) ON DELETE CASCADE;
ALTER TABLE public.branch_members ADD CONSTRAINT branch_members_membership_fk FOREIGN KEY (company_id, user_id) REFERENCES company_members(company_id, user_id) ON DELETE CASCADE;
ALTER TABLE public.branches ADD CONSTRAINT branches_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.cash_accounts ADD CONSTRAINT cash_accounts_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.cash_categories ADD CONSTRAINT cash_categories_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_account_id_fkey FOREIGN KEY (account_id) REFERENCES cash_accounts(id) ON DELETE RESTRICT;
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES branches(id) ON DELETE SET NULL;
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_category_id_fkey FOREIGN KEY (category_id) REFERENCES cash_categories(id) ON DELETE RESTRICT;
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_recorded_by_fkey FOREIGN KEY (recorded_by) REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_reversal_of_fkey FOREIGN KEY (reversal_of) REFERENCES cash_transactions(id) ON DELETE SET NULL;
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_reversed_by_fkey FOREIGN KEY (reversed_by) REFERENCES cash_transactions(id) ON DELETE SET NULL;
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_sale_payment_id_fkey FOREIGN KEY (sale_payment_id) REFERENCES sale_payments(id) ON DELETE SET NULL;
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_sale_return_id_fkey FOREIGN KEY (sale_return_id) REFERENCES sale_returns(id) ON DELETE SET NULL;
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_shift_id_fkey FOREIGN KEY (shift_id) REFERENCES shifts(id) ON DELETE SET NULL;
ALTER TABLE public.cash_transactions ADD CONSTRAINT cash_transactions_treasury_id_fkey FOREIGN KEY (treasury_id) REFERENCES treasuries(id) ON DELETE SET NULL;
ALTER TABLE public.categories ADD CONSTRAINT categories_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.company_invoice_counters ADD CONSTRAINT company_invoice_counters_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.company_members ADD CONSTRAINT company_members_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.company_members ADD CONSTRAINT company_members_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE public.company_settings ADD CONSTRAINT company_settings_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.custody_stock_requests ADD CONSTRAINT custody_stock_requests_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.custody_stock_requests ADD CONSTRAINT custody_stock_requests_sales_rep_id_fkey FOREIGN KEY (sales_rep_id) REFERENCES sales_reps(id) ON DELETE CASCADE;
ALTER TABLE public.customer_balance_adjustments ADD CONSTRAINT customer_balance_adjustments_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.customer_balance_adjustments ADD CONSTRAINT customer_balance_adjustments_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.customer_balance_adjustments ADD CONSTRAINT customer_balance_adjustments_customer_company_fk FOREIGN KEY (customer_id, company_id) REFERENCES customers(id, company_id) ON DELETE RESTRICT;
ALTER TABLE public.customer_payments ADD CONSTRAINT customer_payments_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.customer_payments ADD CONSTRAINT customer_payments_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.customer_payments ADD CONSTRAINT customer_payments_customer_company_fk FOREIGN KEY (customer_id, company_id) REFERENCES customers(id, company_id) ON DELETE RESTRICT;
ALTER TABLE public.customer_payments ADD CONSTRAINT customer_payments_sales_rep_id_fkey FOREIGN KEY (sales_rep_id) REFERENCES sales_reps(id) ON DELETE SET NULL;
ALTER TABLE public.customer_payments ADD CONSTRAINT customer_payments_shift_id_fkey FOREIGN KEY (shift_id) REFERENCES shifts(id) ON DELETE SET NULL;
ALTER TABLE public.customers ADD CONSTRAINT customers_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.device_tokens ADD CONSTRAINT device_tokens_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE public.employee_advances ADD CONSTRAINT employee_advances_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.employee_advances ADD CONSTRAINT employee_advances_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.employee_advances ADD CONSTRAINT employee_advances_employee_id_fkey FOREIGN KEY (employee_id) REFERENCES employees(id) ON DELETE RESTRICT;
ALTER TABLE public.employee_salaries ADD CONSTRAINT employee_salaries_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.employee_salaries ADD CONSTRAINT employee_salaries_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.employee_salaries ADD CONSTRAINT employee_salaries_employee_id_fkey FOREIGN KEY (employee_id) REFERENCES employees(id) ON DELETE RESTRICT;
ALTER TABLE public.employees ADD CONSTRAINT employees_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.employees ADD CONSTRAINT employees_company_member_id_fkey FOREIGN KEY (company_member_id) REFERENCES company_members(id) ON DELETE SET NULL;
ALTER TABLE public.employees ADD CONSTRAINT employees_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.expenses ADD CONSTRAINT expenses_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES branches(id) ON DELETE SET NULL;
ALTER TABLE public.expenses ADD CONSTRAINT expenses_category_id_fkey FOREIGN KEY (category_id) REFERENCES cash_categories(id) ON DELETE SET NULL;
ALTER TABLE public.expenses ADD CONSTRAINT expenses_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.expenses ADD CONSTRAINT expenses_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.inventory_balances ADD CONSTRAINT inventory_balances_branch_company_fk FOREIGN KEY (branch_id, company_id) REFERENCES branches(id, company_id) ON DELETE CASCADE;
ALTER TABLE public.inventory_balances ADD CONSTRAINT inventory_balances_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.inventory_balances ADD CONSTRAINT inventory_balances_product_company_fk FOREIGN KEY (product_id, company_id) REFERENCES products(id, company_id) ON DELETE CASCADE;
ALTER TABLE public.invoice_counters ADD CONSTRAINT invoice_counters_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES tenants(id) ON DELETE CASCADE;
ALTER TABLE public.invoices ADD CONSTRAINT invoices_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.invoices ADD CONSTRAINT invoices_customer_id_fkey FOREIGN KEY (customer_id) REFERENCES parties(id) ON DELETE SET NULL;
ALTER TABLE public.invoices ADD CONSTRAINT invoices_supplier_id_fkey FOREIGN KEY (supplier_id) REFERENCES parties(id) ON DELETE SET NULL;
ALTER TABLE public.invoices ADD CONSTRAINT invoices_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES tenants(id) ON DELETE CASCADE;
ALTER TABLE public.invoices ADD CONSTRAINT invoices_voided_by_fkey FOREIGN KEY (voided_by) REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.notification_reads ADD CONSTRAINT notification_reads_notification_id_fkey FOREIGN KEY (notification_id) REFERENCES notifications(id) ON DELETE CASCADE;
ALTER TABLE public.notification_reads ADD CONSTRAINT notification_reads_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE public.notifications ADD CONSTRAINT notifications_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.notifications ADD CONSTRAINT notifications_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE public.offline_review_items ADD CONSTRAINT offline_review_items_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.offline_review_items ADD CONSTRAINT offline_review_items_resolved_by_fkey FOREIGN KEY (resolved_by) REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.operating_expenses ADD CONSTRAINT operating_expenses_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id);
ALTER TABLE public.parties ADD CONSTRAINT parties_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES tenants(id) ON DELETE CASCADE;
ALTER TABLE public.product_units ADD CONSTRAINT product_units_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.product_units ADD CONSTRAINT product_units_product_company_fk FOREIGN KEY (product_id, company_id) REFERENCES products(id, company_id) ON DELETE CASCADE;
ALTER TABLE public.product_units ADD CONSTRAINT product_units_unit_company_fk FOREIGN KEY (unit_id, company_id) REFERENCES units(id, company_id) ON DELETE RESTRICT;
ALTER TABLE public.products ADD CONSTRAINT products_category_company_fk FOREIGN KEY (category_id, company_id) REFERENCES categories(id, company_id) ON DELETE RESTRICT;
ALTER TABLE public.products ADD CONSTRAINT products_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.products ADD CONSTRAINT products_default_unit_company_fk FOREIGN KEY (default_unit_id, company_id) REFERENCES units(id, company_id) ON DELETE RESTRICT;
ALTER TABLE public.profiles ADD CONSTRAINT profiles_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE public.purchase_items ADD CONSTRAINT purchase_items_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.purchase_items ADD CONSTRAINT purchase_items_product_company_fk FOREIGN KEY (product_id, company_id) REFERENCES products(id, company_id) ON DELETE RESTRICT;
ALTER TABLE public.purchase_items ADD CONSTRAINT purchase_items_purchase_company_fk FOREIGN KEY (purchase_id, company_id) REFERENCES purchases(id, company_id) ON DELETE CASCADE;
ALTER TABLE public.purchase_items ADD CONSTRAINT purchase_items_unit_company_fk FOREIGN KEY (unit_id, company_id) REFERENCES units(id, company_id) ON DELETE RESTRICT;
ALTER TABLE public.purchases ADD CONSTRAINT purchases_branch_company_fk FOREIGN KEY (branch_id, company_id) REFERENCES branches(id, company_id) ON DELETE RESTRICT;
ALTER TABLE public.purchases ADD CONSTRAINT purchases_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.purchases ADD CONSTRAINT purchases_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.purchases ADD CONSTRAINT purchases_supplier_company_fk FOREIGN KEY (supplier_id, company_id) REFERENCES suppliers(id, company_id) ON DELETE RESTRICT;
ALTER TABLE public.rep_target_settings ADD CONSTRAINT rep_target_settings_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.rep_target_settings ADD CONSTRAINT rep_target_settings_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.rep_target_settings ADD CONSTRAINT rep_target_settings_rep_id_fkey FOREIGN KEY (rep_id) REFERENCES reps(id) ON DELETE SET NULL;
ALTER TABLE public.rep_target_settings ADD CONSTRAINT rep_target_settings_sales_rep_id_fkey FOREIGN KEY (sales_rep_id) REFERENCES sales_reps(id) ON DELETE CASCADE;
ALTER TABLE public.sale_items ADD CONSTRAINT sale_items_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.sale_items ADD CONSTRAINT sale_items_product_company_fk FOREIGN KEY (product_id, company_id) REFERENCES products(id, company_id) ON DELETE RESTRICT;
ALTER TABLE public.sale_items ADD CONSTRAINT sale_items_sale_company_fk FOREIGN KEY (sale_id, company_id) REFERENCES sales(id, company_id) ON DELETE CASCADE;
ALTER TABLE public.sale_items ADD CONSTRAINT sale_items_unit_company_fk FOREIGN KEY (unit_id, company_id) REFERENCES units(id, company_id) ON DELETE RESTRICT;
ALTER TABLE public.sale_payments ADD CONSTRAINT sale_payments_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.sale_payments ADD CONSTRAINT sale_payments_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.sale_payments ADD CONSTRAINT sale_payments_sale_id_fkey FOREIGN KEY (sale_id) REFERENCES sales(id) ON DELETE CASCADE;
ALTER TABLE public.sale_payments ADD CONSTRAINT sale_payments_shift_id_fkey FOREIGN KEY (shift_id) REFERENCES shifts(id) ON DELETE SET NULL;
ALTER TABLE public.sale_return_items ADD CONSTRAINT sale_return_items_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.sale_return_items ADD CONSTRAINT sale_return_items_product_company_fk FOREIGN KEY (product_id, company_id) REFERENCES products(id, company_id) ON DELETE RESTRICT;
ALTER TABLE public.sale_return_items ADD CONSTRAINT sale_return_items_return_company_fk FOREIGN KEY (return_id, company_id) REFERENCES sale_returns(id, company_id) ON DELETE CASCADE;
ALTER TABLE public.sale_return_items ADD CONSTRAINT sale_return_items_sale_item_company_fk FOREIGN KEY (sale_item_id, company_id) REFERENCES sale_items(id, company_id) ON DELETE SET NULL;
ALTER TABLE public.sale_return_items ADD CONSTRAINT sale_return_items_sale_item_id_fkey FOREIGN KEY (sale_item_id) REFERENCES sale_items(id) ON DELETE SET NULL;
ALTER TABLE public.sale_return_items ADD CONSTRAINT sale_return_items_unit_company_fk FOREIGN KEY (unit_id, company_id) REFERENCES units(id, company_id) ON DELETE RESTRICT;
ALTER TABLE public.sale_returns ADD CONSTRAINT sale_returns_branch_company_fk FOREIGN KEY (branch_id, company_id) REFERENCES branches(id, company_id) ON DELETE RESTRICT;
ALTER TABLE public.sale_returns ADD CONSTRAINT sale_returns_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.sale_returns ADD CONSTRAINT sale_returns_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.sale_returns ADD CONSTRAINT sale_returns_customer_company_fk FOREIGN KEY (customer_id, company_id) REFERENCES customers(id, company_id) ON DELETE RESTRICT;
ALTER TABLE public.sale_returns ADD CONSTRAINT sale_returns_sale_company_fk FOREIGN KEY (sale_id, company_id) REFERENCES sales(id, company_id) ON DELETE SET NULL;
ALTER TABLE public.sale_returns ADD CONSTRAINT sale_returns_sale_id_fkey FOREIGN KEY (sale_id) REFERENCES sales(id) ON DELETE SET NULL;
ALTER TABLE public.sale_returns ADD CONSTRAINT sale_returns_sales_rep_id_fkey FOREIGN KEY (sales_rep_id) REFERENCES sales_reps(id) ON DELETE SET NULL;
ALTER TABLE public.sales ADD CONSTRAINT sales_branch_company_fk FOREIGN KEY (branch_id, company_id) REFERENCES branches(id, company_id) ON DELETE RESTRICT;
ALTER TABLE public.sales ADD CONSTRAINT sales_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.sales ADD CONSTRAINT sales_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.sales ADD CONSTRAINT sales_customer_company_fk FOREIGN KEY (customer_id, company_id) REFERENCES customers(id, company_id) ON DELETE RESTRICT;
ALTER TABLE public.sales ADD CONSTRAINT sales_sales_rep_id_fkey FOREIGN KEY (sales_rep_id) REFERENCES sales_reps(id) ON DELETE SET NULL;
ALTER TABLE public.sales_rep_visits ADD CONSTRAINT sales_rep_visits_customer_id_fkey FOREIGN KEY (customer_id) REFERENCES customers(id) ON DELETE SET NULL;
ALTER TABLE public.sales_rep_visits ADD CONSTRAINT sales_rep_visits_sales_rep_id_fkey FOREIGN KEY (sales_rep_id) REFERENCES sales_reps(id) ON DELETE CASCADE;
ALTER TABLE public.sales_reps ADD CONSTRAINT sales_reps_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES branches(id);
ALTER TABLE public.sales_reps ADD CONSTRAINT sales_reps_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.sales_reps ADD CONSTRAINT sales_reps_rep_id_fkey FOREIGN KEY (rep_id) REFERENCES reps(id) ON DELETE SET NULL;
ALTER TABLE public.sales_reps ADD CONSTRAINT sales_reps_treasury_fk FOREIGN KEY (treasury_id) REFERENCES treasuries(id) ON DELETE SET NULL;
ALTER TABLE public.sales_reps ADD CONSTRAINT sales_reps_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE public.sales_reps ADD CONSTRAINT sales_reps_warehouse_fk FOREIGN KEY (warehouse_id) REFERENCES warehouses(id) ON DELETE SET NULL;
ALTER TABLE public.sequences ADD CONSTRAINT sequences_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES tenants(id) ON DELETE CASCADE;
ALTER TABLE public.settings ADD CONSTRAINT settings_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES tenants(id) ON DELETE CASCADE;
ALTER TABLE public.shifts ADD CONSTRAINT shifts_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES branches(id) ON DELETE SET NULL;
ALTER TABLE public.shifts ADD CONSTRAINT shifts_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.stock_count_items ADD CONSTRAINT stock_count_items_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.stock_count_items ADD CONSTRAINT stock_count_items_product_id_fkey FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE RESTRICT;
ALTER TABLE public.stock_count_items ADD CONSTRAINT stock_count_items_session_id_fkey FOREIGN KEY (session_id) REFERENCES stock_count_sessions(id) ON DELETE CASCADE;
ALTER TABLE public.stock_count_sessions ADD CONSTRAINT stock_count_sessions_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES branches(id) ON DELETE RESTRICT;
ALTER TABLE public.stock_count_sessions ADD CONSTRAINT stock_count_sessions_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.stock_movements ADD CONSTRAINT stock_movements_branch_company_fk FOREIGN KEY (branch_id, company_id) REFERENCES branches(id, company_id) ON DELETE RESTRICT;
ALTER TABLE public.stock_movements ADD CONSTRAINT stock_movements_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.stock_movements ADD CONSTRAINT stock_movements_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.stock_movements ADD CONSTRAINT stock_movements_product_company_fk FOREIGN KEY (product_id, company_id) REFERENCES products(id, company_id) ON DELETE RESTRICT;
ALTER TABLE public.stock_movements ADD CONSTRAINT stock_movements_unit_company_fk FOREIGN KEY (unit_id, company_id) REFERENCES units(id, company_id) ON DELETE RESTRICT;
ALTER TABLE public.stock_movements ADD CONSTRAINT stock_movements_warehouse_id_fkey FOREIGN KEY (warehouse_id) REFERENCES warehouses(id) ON DELETE SET NULL;
ALTER TABLE public.stock_negative_review ADD CONSTRAINT stock_negative_review_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.subscription_payments ADD CONSTRAINT subscription_payments_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.subscription_payments ADD CONSTRAINT subscription_payments_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.supplier_payments ADD CONSTRAINT supplier_payments_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.supplier_payments ADD CONSTRAINT supplier_payments_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.supplier_payments ADD CONSTRAINT supplier_payments_purchase_company_fk FOREIGN KEY (purchase_id, company_id) REFERENCES purchases(id, company_id) ON DELETE SET NULL;
ALTER TABLE public.supplier_payments ADD CONSTRAINT supplier_payments_supplier_company_fk FOREIGN KEY (supplier_id, company_id) REFERENCES suppliers(id, company_id) ON DELETE RESTRICT;
ALTER TABLE public.suppliers ADD CONSTRAINT suppliers_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.support_tickets ADD CONSTRAINT support_tickets_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.support_tickets ADD CONSTRAINT support_tickets_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id);
ALTER TABLE public.system_logs ADD CONSTRAINT system_logs_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES tenants(id) ON DELETE CASCADE;
ALTER TABLE public.system_logs ADD CONSTRAINT system_logs_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.ticket_replies ADD CONSTRAINT ticket_replies_sender_id_fkey FOREIGN KEY (sender_id) REFERENCES auth.users(id);
ALTER TABLE public.ticket_replies ADD CONSTRAINT ticket_replies_ticket_id_fkey FOREIGN KEY (ticket_id) REFERENCES support_tickets(id) ON DELETE CASCADE;
ALTER TABLE public.transactions ADD CONSTRAINT transactions_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.transactions ADD CONSTRAINT transactions_invoice_id_fkey FOREIGN KEY (invoice_id) REFERENCES invoices(id) ON DELETE SET NULL;
ALTER TABLE public.transactions ADD CONSTRAINT transactions_party_id_fkey FOREIGN KEY (party_id) REFERENCES parties(id) ON DELETE SET NULL;
ALTER TABLE public.transactions ADD CONSTRAINT transactions_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES tenants(id) ON DELETE CASCADE;
ALTER TABLE public.treasuries ADD CONSTRAINT treasuries_branch_company_fk FOREIGN KEY (branch_id, company_id) REFERENCES branches(id, company_id) ON DELETE SET NULL;
ALTER TABLE public.treasuries ADD CONSTRAINT treasuries_cash_account_id_fkey FOREIGN KEY (cash_account_id) REFERENCES cash_accounts(id) ON DELETE RESTRICT;
ALTER TABLE public.treasuries ADD CONSTRAINT treasuries_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.treasuries ADD CONSTRAINT treasuries_sales_rep_id_fkey FOREIGN KEY (sales_rep_id) REFERENCES sales_reps(id) ON DELETE SET NULL;
ALTER TABLE public.units ADD CONSTRAINT units_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.warehouses ADD CONSTRAINT warehouses_branch_company_fk FOREIGN KEY (branch_id, company_id) REFERENCES branches(id, company_id) ON DELETE SET NULL;
ALTER TABLE public.warehouses ADD CONSTRAINT warehouses_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE;
ALTER TABLE public.warehouses ADD CONSTRAINT warehouses_sales_rep_id_fkey FOREIGN KEY (sales_rep_id) REFERENCES sales_reps(id) ON DELETE SET NULL;

-- ============================================================================
-- grants (Supabase defaults, in bulk)
-- ============================================================================

grant usage on schema public to anon, authenticated, service_role;
grant all on all tables in schema public to anon, authenticated, service_role;
grant all on all sequences in schema public to anon, authenticated, service_role;
grant all on all functions in schema public to anon, authenticated, service_role;
alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
alter default privileges in schema public grant all on sequences to anon, authenticated, service_role;
alter default privileges in schema public grant all on functions to anon, authenticated, service_role;
