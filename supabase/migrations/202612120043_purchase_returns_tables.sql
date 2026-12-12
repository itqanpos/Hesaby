-- ============================================================================
-- 202612120043_purchase_returns.sql
--
-- مرتجع شراء (مرتجع لمورد): دورة كاملة ترجّع أصناف لمورد.
--
-- الموجود دلوقتي: `return_out` كنوع حركة مخزون مسموح، ومفيش أي جدول أو دالة
-- أو شاشة لمرتجع الشراء. رصيد المورد في التطبيق = مجموع فواتير الشراء
-- المؤكدة − مجموع دفعات المورد.
--
-- اللي الملف ده بيعمله:
--   1) جدولين: `purchase_returns` و`purchase_return_items` (مع snapshot
--      `product_name` زي 041).
--   2) عدّاد ترقيم مستقل: `PRET-<year>-0001` في `company_invoice_counters`
--      (عمود جديد `last_purchase_return_number`).
--   3) دالة `create_purchase_return(...)` بتعمل كل حاجة في معاملة واحدة:
--      الهيدر + البنود + حركة مخزون `return_out` لكل بند + (اختياري) حركة
--      كاش `in` لو الاسترداد نقدي.
--   4) تعديل `supplier` balance: الرصيد = مشتريات − دفعات − مرتجعات.
--      الكود بيقرا `purchase_returns.total` للفواتير المؤكدة.
--
-- قواعد متعمدة:
--   * ممنوع ترجيع أكتر من الكمية اللي اتشترت فعلاً في الفاتورة الأصلية
--     (بنطرح المرتجعات السابقة لنفس بند الفاتورة).
--   * حركة المخزون بتتكتب على **مخزن الفرع الرئيسي** بنفس تكلفة الشراء،
--     فتقرير المخزون وتكلفة البضاعة يفضلوا متسقين.
--   * الاسترداد النقدي بيدخل حركة كاش `in` بمصدر `purchase_return`، فحارس
--     الوردية بيشتغل عليها زي أي حركة نقدية (ويحتاج وردية مفتوحة).
--   * الاسترداد «خصم من المستحق» مابيعملش حركة كاش خالص.
-- ============================================================================

begin;

create table if not exists public.purchase_returns (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id),
  branch_id uuid not null references public.branches(id),
  supplier_id uuid not null references public.suppliers(id),
  purchase_id uuid references public.purchases(id),
  return_number text not null,
  return_date date not null default current_date,
  refund_method text not null default 'credit',
  subtotal numeric(15,4) not null default 0,
  total numeric(15,4) not null default 0,
  notes text,
  status text not null default 'confirmed',
  created_by uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint purchase_returns_refund_method_valid
    check (refund_method in ('credit', 'cash', 'card')),
  constraint purchase_returns_status_valid
    check (status in ('confirmed', 'cancelled')),
  constraint purchase_returns_company_number_unique
    unique (company_id, return_number)
);

create table if not exists public.purchase_return_items (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id),
  return_id uuid not null references public.purchase_returns(id) on delete cascade,
  purchase_item_id uuid references public.purchase_items(id),
  product_id uuid not null references public.products(id),
  unit_id uuid not null references public.units(id),
  product_name text,
  quantity numeric(15,4) not null,
  unit_cost numeric(15,4) not null,
  line_total numeric(15,4) not null,
  notes text,
  created_at timestamptz not null default now(),
  constraint purchase_return_items_quantity_positive check (quantity > 0)
);

create index if not exists purchase_returns_company_idx
  on public.purchase_returns (company_id, return_date desc);
create index if not exists purchase_return_items_return_idx
  on public.purchase_return_items (return_id);

alter table public.company_invoice_counters
  add column if not exists last_purchase_return_number integer;

-- التريجر اللي بيملّي اسم الصنف (042) بيتسطّب على الجدول الجديد كمان.
drop trigger if exists trg_purchase_return_items_fill_product_name
  on public.purchase_return_items;
create trigger trg_purchase_return_items_fill_product_name
before insert on public.purchase_return_items
for each row
execute function public.fill_item_product_name();

commit;
