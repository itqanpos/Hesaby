-- ============================================================================
-- Migration : 202612080004_company_identity_fields.sql
-- Purpose   : The identity a shop puts on its invoices.
--
--   بيانات الشركة in the app already has the fields — الاسم القانوني،
--   الرقم الضريبي، السجل التجاري، الهاتف، البريد، العنوان — and the invoice
--   print already lays them out. What was missing was the columns: the form
--   sent tax_number / commercial_register / legal_name / phone / email /
--   address on every save, and the database rejected the whole update because
--   it did not know those names. So the shop could type its tax number, see
--   «تعذّر حفظ بيانات الشركة», and nothing was stored, which is why the screen
--   looked like it only had the company name.
--
--   Everything here is additive and repeatable: `add column if not exists`
--   means running it on a database that already has some of them changes
--   nothing, and no existing value is touched.
--
--   After it runs, PostgREST is asked to reload its schema cache so the new
--   column names are accepted on the very next save instead of after a pause.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1) The columns
-- ----------------------------------------------------------------------------
-- All nullable on purpose: a shop that has not filled its tax number yet is a
-- normal shop, and the print side already hides an empty line.

alter table public.companies
  add column if not exists legal_name text;

alter table public.companies
  add column if not exists tax_number text;

alter table public.companies
  add column if not exists commercial_register text;

alter table public.companies
  add column if not exists phone text;

alter table public.companies
  add column if not exists email text;

alter table public.companies
  add column if not exists address text;

comment on column public.companies.legal_name is
  'الاسم القانوني كما يظهر في الأوراق الرسمية.';
comment on column public.companies.tax_number is
  'الرقم الضريبي، يُطبع على فاتورة العميل عند تفعيله.';
comment on column public.companies.commercial_register is
  'السجل التجاري، يُطبع على فاتورة العميل عند تفعيله.';
comment on column public.companies.phone is
  'هاتف الشركة، يُطبع في ترويسة الفاتورة وكشف الحساب.';
comment on column public.companies.email is
  'بريد الشركة للتواصل.';
comment on column public.companies.address is
  'عنوان الشركة، يُطبع في ترويسة الفاتورة وكشف الحساب.';

-- ----------------------------------------------------------------------------
-- 2) Let PostgREST see them immediately
-- ----------------------------------------------------------------------------
-- Without this the API can answer PGRST204 ("Could not find the 'tax_number'
-- column") for a short while after the migration, which is the same failure
-- this migration is fixing. NOTIFY with nothing listening is a no-op.
notify pgrst, 'reload schema';


-- ----------------------------------------------------------------------------
-- End of migration
-- ----------------------------------------------------------------------------
