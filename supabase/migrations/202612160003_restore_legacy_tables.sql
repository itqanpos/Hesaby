-- ============================================================================
-- 202612160003_restore_legacy_tables.sql
--
-- بند (10) من مراجعة الأمان — الدفعة الأخيرة من تصدير الجداول: عيلة الـtenant
-- القديمة (invoices, invoice_counters, parties, transactions, sequences,
-- returns). الجداول دي موجودة على الإنتاج ومش في migrations، ومربوطة ببعض
-- بمفاتيح أجنبية على `tenants`.
--
-- ⚠ دي **جداول قديمة**: التطبيق الحالي مش بيعمل عليها أي وصول مباشر
-- (`from('invoices')` و`from('transactions')` ... صفر في `lib/`)، والذكر
-- الباقي في الكود أسماء شاشات/مسارات مش استعلامات. الهدف من الملف إن الريبو
-- يبقى مطابق للقاعدة، مش إن الجداول تترجع للاستخدام. لو اتقرر حذفهم من
-- الإنتاج يوم، بيتشالوا بملف واحد بعد التأكد إن مفيش دالة أو تقرير بيقراهم.
--
-- المصدر: baseline الإنتاج (2026-12-12)، قراءة كتالوج مباشرة.
-- الملف idempotent، ومفيش أي أمر كتابة داتا على مستواه.
--
-- التشغيل: مرجعي — محمد / الـDB agent هو اللي بينفذ.
-- ============================================================================


begin;


-- ---------------------------------------------------------------------------
-- 1) الجداول
-- ---------------------------------------------------------------------------

-- invoices
create table if not exists public.invoices (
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

-- invoice_counters
create table if not exists public.invoice_counters (
    tenant_id uuid NOT NULL,
    year text NOT NULL,
    device_id text NOT NULL,
    last_number bigint DEFAULT 0 NOT NULL,
    updated_at timestamp with time zone DEFAULT now()
);

-- parties
create table if not exists public.parties (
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

-- transactions
create table if not exists public.transactions (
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

-- sequences
create table if not exists public.sequences (
    tenant_id uuid NOT NULL,
    name text NOT NULL,
    current_value bigint DEFAULT 0 NOT NULL,
    updated_at timestamp with time zone DEFAULT now()
);

-- returns
create table if not exists public.returns (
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

-- ---------------------------------------------------------------------------
-- 2) المفاتيح والقيود
-- ---------------------------------------------------------------------------
alter table public.invoices drop constraint if exists invoices_card_paid_check;
ALTER TABLE public.invoices ADD CONSTRAINT invoices_card_paid_check CHECK ((card_paid >= (0)::numeric));
alter table public.invoices drop constraint if exists invoices_cash_paid_check;
ALTER TABLE public.invoices ADD CONSTRAINT invoices_cash_paid_check CHECK ((cash_paid >= (0)::numeric));
alter table public.invoices drop constraint if exists invoices_change_amount_check;
ALTER TABLE public.invoices ADD CONSTRAINT invoices_change_amount_check CHECK ((change_amount >= (0)::numeric));
alter table public.invoices drop constraint if exists invoices_discount_check;
ALTER TABLE public.invoices ADD CONSTRAINT invoices_discount_check CHECK (((discount >= (0)::numeric) AND (discount <> 'NaN'::numeric)));
alter table public.invoices drop constraint if exists invoices_invoice_number_check;
ALTER TABLE public.invoices ADD CONSTRAINT invoices_invoice_number_check CHECK ((length(TRIM(BOTH FROM invoice_number)) > 0));
alter table public.invoices drop constraint if exists invoices_items_check;
ALTER TABLE public.invoices ADD CONSTRAINT invoices_items_check CHECK ((jsonb_typeof(items) = 'array'::text));
alter table public.invoices drop constraint if exists invoices_paid_check;
ALTER TABLE public.invoices ADD CONSTRAINT invoices_paid_check CHECK ((paid >= (0)::numeric));
alter table public.invoices drop constraint if exists invoices_payment_method_check;
ALTER TABLE public.invoices ADD CONSTRAINT invoices_payment_method_check CHECK ((payment_method = ANY (ARRAY['cash'::text, 'card'::text, 'transfer'::text, 'credit'::text, 'mixed'::text])));
alter table public.invoices drop constraint if exists invoices_pkey;
ALTER TABLE public.invoices ADD CONSTRAINT invoices_pkey PRIMARY KEY (id);
alter table public.invoices drop constraint if exists invoices_remaining_check;
ALTER TABLE public.invoices ADD CONSTRAINT invoices_remaining_check CHECK ((remaining >= (0)::numeric));
alter table public.invoices drop constraint if exists invoices_status_check;
ALTER TABLE public.invoices ADD CONSTRAINT invoices_status_check CHECK ((status = ANY (ARRAY['paid'::text, 'partial'::text, 'credit'::text, 'held'::text, 'voided'::text])));
alter table public.invoices drop constraint if exists invoices_subtotal_check;
ALTER TABLE public.invoices ADD CONSTRAINT invoices_subtotal_check CHECK ((subtotal <> 'NaN'::numeric));
alter table public.invoices drop constraint if exists invoices_total_check;
ALTER TABLE public.invoices ADD CONSTRAINT invoices_total_check CHECK ((total <> 'NaN'::numeric));
alter table public.invoices drop constraint if exists invoices_transfer_paid_check;
ALTER TABLE public.invoices ADD CONSTRAINT invoices_transfer_paid_check CHECK ((transfer_paid >= (0)::numeric));
alter table public.invoices drop constraint if exists invoices_type_check;
ALTER TABLE public.invoices ADD CONSTRAINT invoices_type_check CHECK ((type = ANY (ARRAY['sale'::text, 'purchase'::text, 'return_sale'::text, 'return_purchase'::text, 'adjustment'::text])));
alter table public.invoices drop constraint if exists invoices_used_balance_check;
ALTER TABLE public.invoices ADD CONSTRAINT invoices_used_balance_check CHECK ((used_balance >= (0)::numeric));
alter table public.invoices drop constraint if exists uq_invoice_number;
ALTER TABLE public.invoices ADD CONSTRAINT uq_invoice_number UNIQUE (tenant_id, invoice_number);
alter table public.invoice_counters drop constraint if exists invoice_counters_pkey;
ALTER TABLE public.invoice_counters ADD CONSTRAINT invoice_counters_pkey PRIMARY KEY (tenant_id, year, device_id);
alter table public.parties drop constraint if exists parties_balance_check;
ALTER TABLE public.parties ADD CONSTRAINT parties_balance_check CHECK ((balance <> 'NaN'::numeric));
alter table public.parties drop constraint if exists parties_credit_limit_check;
ALTER TABLE public.parties ADD CONSTRAINT parties_credit_limit_check CHECK ((credit_limit >= (0)::numeric));
alter table public.parties drop constraint if exists parties_name_check;
ALTER TABLE public.parties ADD CONSTRAINT parties_name_check CHECK ((length(TRIM(BOTH FROM name)) > 0));
alter table public.parties drop constraint if exists parties_pkey;
ALTER TABLE public.parties ADD CONSTRAINT parties_pkey PRIMARY KEY (id);
alter table public.parties drop constraint if exists parties_type_check;
ALTER TABLE public.parties ADD CONSTRAINT parties_type_check CHECK ((type = ANY (ARRAY['customer'::text, 'supplier'::text, 'both'::text])));
alter table public.transactions drop constraint if exists transactions_amount_check;
ALTER TABLE public.transactions ADD CONSTRAINT transactions_amount_check CHECK (((amount > (0)::numeric) AND (amount <> 'NaN'::numeric)));
alter table public.transactions drop constraint if exists transactions_payment_method_check;
ALTER TABLE public.transactions ADD CONSTRAINT transactions_payment_method_check CHECK ((payment_method = ANY (ARRAY['cash'::text, 'card'::text, 'transfer'::text, 'credit'::text, 'mixed'::text])));
alter table public.transactions drop constraint if exists transactions_pkey;
ALTER TABLE public.transactions ADD CONSTRAINT transactions_pkey PRIMARY KEY (id);
alter table public.transactions drop constraint if exists transactions_type_check;
ALTER TABLE public.transactions ADD CONSTRAINT transactions_type_check CHECK ((type = ANY (ARRAY['payment_in'::text, 'payment_out'::text, 'adjustment'::text])));
alter table public.sequences drop constraint if exists sequences_pkey;
ALTER TABLE public.sequences ADD CONSTRAINT sequences_pkey PRIMARY KEY (tenant_id, name);
alter table public.returns drop constraint if exists returns_pkey;
ALTER TABLE public.returns ADD CONSTRAINT returns_pkey PRIMARY KEY (id);
alter table public.returns drop constraint if exists returns_type_check;
ALTER TABLE public.returns ADD CONSTRAINT returns_type_check CHECK ((type = ANY (ARRAY['sale'::text, 'purchase'::text])));

-- ---------------------------------------------------------------------------
-- 3) المفاتيح الأجنبية (بعد كل الجداول — فيه مراجع متبادلة)
-- ---------------------------------------------------------------------------
alter table public.invoices drop constraint if exists invoices_created_by_fkey;
ALTER TABLE public.invoices ADD CONSTRAINT invoices_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
alter table public.invoices drop constraint if exists invoices_customer_id_fkey;
ALTER TABLE public.invoices ADD CONSTRAINT invoices_customer_id_fkey FOREIGN KEY (customer_id) REFERENCES parties(id) ON DELETE SET NULL;
alter table public.invoices drop constraint if exists invoices_supplier_id_fkey;
ALTER TABLE public.invoices ADD CONSTRAINT invoices_supplier_id_fkey FOREIGN KEY (supplier_id) REFERENCES parties(id) ON DELETE SET NULL;
alter table public.invoices drop constraint if exists invoices_tenant_id_fkey;
ALTER TABLE public.invoices ADD CONSTRAINT invoices_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES tenants(id) ON DELETE CASCADE;
alter table public.invoices drop constraint if exists invoices_voided_by_fkey;
ALTER TABLE public.invoices ADD CONSTRAINT invoices_voided_by_fkey FOREIGN KEY (voided_by) REFERENCES auth.users(id) ON DELETE SET NULL;
alter table public.invoice_counters drop constraint if exists invoice_counters_tenant_id_fkey;
ALTER TABLE public.invoice_counters ADD CONSTRAINT invoice_counters_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES tenants(id) ON DELETE CASCADE;
alter table public.parties drop constraint if exists parties_tenant_id_fkey;
ALTER TABLE public.parties ADD CONSTRAINT parties_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES tenants(id) ON DELETE CASCADE;
alter table public.transactions drop constraint if exists transactions_created_by_fkey;
ALTER TABLE public.transactions ADD CONSTRAINT transactions_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
alter table public.transactions drop constraint if exists transactions_invoice_id_fkey;
ALTER TABLE public.transactions ADD CONSTRAINT transactions_invoice_id_fkey FOREIGN KEY (invoice_id) REFERENCES invoices(id) ON DELETE SET NULL;
alter table public.transactions drop constraint if exists transactions_party_id_fkey;
ALTER TABLE public.transactions ADD CONSTRAINT transactions_party_id_fkey FOREIGN KEY (party_id) REFERENCES parties(id) ON DELETE SET NULL;
alter table public.transactions drop constraint if exists transactions_tenant_id_fkey;
ALTER TABLE public.transactions ADD CONSTRAINT transactions_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES tenants(id) ON DELETE CASCADE;
alter table public.sequences drop constraint if exists sequences_tenant_id_fkey;
ALTER TABLE public.sequences ADD CONSTRAINT sequences_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES tenants(id) ON DELETE CASCADE;

-- ---------------------------------------------------------------------------
-- 4) الفهارس
-- ---------------------------------------------------------------------------
create index if not exists idx_invoices_created_by ON public.invoices USING btree (created_by) WHERE (created_by IS NOT NULL);
create index if not exists idx_invoices_customer ON public.invoices USING btree (tenant_id, customer_id, date DESC) WHERE (deleted_at IS NULL);
create index if not exists idx_invoices_date ON public.invoices USING btree (tenant_id, date DESC) WHERE (deleted_at IS NULL);
create index if not exists idx_invoices_number ON public.invoices USING btree (tenant_id, invoice_number);
create index if not exists idx_invoices_status ON public.invoices USING btree (tenant_id, status) WHERE (deleted_at IS NULL);
create index if not exists idx_invoices_supplier ON public.invoices USING btree (tenant_id, supplier_id, date DESC) WHERE (deleted_at IS NULL);
create index if not exists idx_invoices_tenant ON public.invoices USING btree (tenant_id) WHERE (deleted_at IS NULL);
create index if not exists idx_invoices_voided ON public.invoices USING btree (tenant_id, voided_at DESC) WHERE (voided_at IS NOT NULL);
create unique index if not exists uq_invoices_idempotency ON public.invoices USING btree (tenant_id, idempotency_key) WHERE (idempotency_key IS NOT NULL);
create index if not exists idx_parties_phone ON public.parties USING btree (tenant_id, phone) WHERE (phone IS NOT NULL);
create index if not exists idx_parties_tenant ON public.parties USING btree (tenant_id) WHERE (deleted_at IS NULL);
create index if not exists idx_parties_type ON public.parties USING btree (tenant_id, type) WHERE (deleted_at IS NULL);
create index if not exists idx_transactions_created_by ON public.transactions USING btree (created_by) WHERE (created_by IS NOT NULL);
create index if not exists idx_transactions_invoice ON public.transactions USING btree (invoice_id);
create index if not exists idx_transactions_party ON public.transactions USING btree (tenant_id, party_id, date DESC);
create index if not exists idx_transactions_tenant ON public.transactions USING btree (tenant_id, date DESC);
create unique index if not exists uq_transactions_idempotency ON public.transactions USING btree (tenant_id, idempotency_key) WHERE (idempotency_key IS NOT NULL);
create index if not exists idx_returns_deleted_at ON public.returns USING btree (deleted_at);
create index if not exists idx_returns_tenant_id ON public.returns USING btree (tenant_id);
create index if not exists idx_returns_type ON public.returns USING btree (type);

-- ---------------------------------------------------------------------------
-- 5) التريجرز
-- ---------------------------------------------------------------------------
drop trigger if exists trg_invoices_updated on public.invoices;
create trigger trg_invoices_updated BEFORE UPDATE ON public.invoices FOR EACH ROW EXECUTE FUNCTION set_updated_at();
drop trigger if exists trg_parties_updated on public.parties;
create trigger trg_parties_updated BEFORE UPDATE ON public.parties FOR EACH ROW EXECUTE FUNCTION set_updated_at();
drop trigger if exists trg_set_updated_at on public.returns;
create trigger trg_set_updated_at BEFORE UPDATE ON public.returns FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- ---------------------------------------------------------------------------
-- 6) RLS
-- ---------------------------------------------------------------------------
ALTER TABLE public.invoices ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.invoice_counters ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.parties ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sequences ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.returns ENABLE ROW LEVEL SECURITY;

-- ---------------------------------------------------------------------------
-- 7) السياسات
-- ---------------------------------------------------------------------------
-- ---------------------------------------------------------------------------
-- سياسات متشالة عن قصد: أي سياسة بتنادي `get_my_tenant_id()` / `get_my_tenant()`
-- (دالتين بيقروا `profiles.tenant_id` و`profiles.deleted_at`، والعمودين مش موجودين
-- على الإنتاج). RLS على الجداول دي متفعّل من غير سياسات = مقفول للجميع، وده أأمن
-- من سياسة بترجع خطأ. الدالتين بيتشالوا في 202612160004.
-- ---------------------------------------------------------------------------

-- ---------------------------------------------------------------------------
-- تحقق داخل نفس المعاملة
-- ---------------------------------------------------------------------------
do $$
declare
  v_missing text;
begin
  select string_agg(t, ', ') into v_missing from unnest(array['invoices','invoice_counters','parties','transactions','sequences','returns']) t
   where to_regclass('public.' || t) is null;
  if v_missing is not null then
    raise exception 'tables missing after migration: %', v_missing;
  end if;

  raise notice '6 table(s) in place';
end $$;

commit;
