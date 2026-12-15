-- ============================================================================
-- Migration : 202612140078_financial_write_policies.sql (نسخة 3 — اللي اتنفذت)
-- الحالة     : اتنفذت على الإنتاج 2026-12-14. الملف مسجّل هنا كمرجع مطابق
--               للّي اتنفذ بالحرف؛ مش محتاج تشغيل تاني.
--
-- تعديل عن النسخة الأولى: سياسات shifts بقت على أكواد خاصة بيها
-- ('shifts.view' / 'shifts.write') بدل cash.view / cash.write. السبب: كودين
-- الخزينة متسجلين في denied_permissions عند كاشيرين في شركة محمد لمنع إدارة
-- الخزينة، مش الورديات، وكانوا هيتقفل عندهم الكاشير بالكامل. الكودين الجديدين
-- مش موجودين في أي قائمة منع، فسلوك اليوم ما بيتغيرش لأي حد.
-- الـ21 سياسة التانية زي ما هي بالحرف.
-- Purpose   : بند (4) من مراجعة الأمان — `denied_permissions` تبقى فعّالة على
--             الكتابة في الجداول المالية، وسياسات `shifts` تتقفل صح.
--
-- الخلفية (من تقرير الإنتاج، 14 ديسمبر): `has_permission` موديل deny-list —
-- owner بياخد true دايمًا، وأي عضو تاني بياخد true لأي كود إلا لو الكود
-- متسجل في `company_members.denied_permissions`. الأكواد المستخدمة فعليًا في
-- الجداول المالية 7: expenses.manage، cash.manage_accounts، sales.edit،
-- cash.write، cash.view، sales.create، expenses.view.
--
-- الفجوة: سياسات الكتابة على sales وsale_items وsale_returns وpurchases
-- وpurchase_returns وcustomer_payments وsupplier_payments بتستخدم
-- `has_company_role(...)` بس، فالكاشير الممنوع من sales.create لسه بيكتب من
-- الـAPI. السياسة الجديدة = نفس شرط الدور **و** `has_permission` — الشرط
-- القديم بيفضل موجود، فمفيش توسيع صلاحيات (inventory_clerk مثلاً ما بيدخلش).
--
-- الأكواد الجديدة `purchases.manage` و`payments.manage` مش موجودة في أي سياسة
-- قبل كده. مع موديل الـdeny-list معناها: مسموح افتراضيًا (نفس سلوك اليوم)
-- لكن بقى ممكن تمنعها لعضو. لو الكود مش موجود في أي كتالوج، مفيش داعي تضيفه.
--
-- القراءة ما اتلمستش: كل سياسات SELECT زي ما هي (`is_company_member` أو
-- `has_permission(..., 'x.view')` اللي كانت موجودة أصلًا).
--
-- `shifts` كانت أضعف جدول: التلات سياسات دورهـا `public`، وشرطها subquery خام
-- على `company_members` **من غير `is_active`**، ومفيش أي قيد دور. بقت
-- `authenticated` + `is_company_member` (اللي بيشترط is_active) +
-- `has_permission('cash.view'/'cash.write')` زي `cash_transactions`.
--
-- ملاحظة: كل الدوال المالية في القاعدة SECURITY DEFINER، فمسارات الـRPC
-- مابتتأثرش بالسياسات دي؛ اللي بيتأثر هو الكتابة المباشرة من العميل.
-- نسخة 3 (14 ديسمبر، على ملف وكيل الـDB c2510625 — فيه تقسيم shifts.*):
--   * المرتجعات (`sale_returns`, `sale_return_items`) وتعديل/مسح بنود الفاتورة
--     (`sale_items` update/delete) بقت للمالك/الأدمن/المدير بس — سياسة (2).
--     الكاشير بيكتب الفاتورة من الـRPC (SECURITY DEFINER) مش كتابة مباشرة.
--   * `shifts` insert/update بقى فيه شرط الملكية: صاحب الوردية أو مالك/أدمن/
--     مدير — سياسة (4). تقسيم `shifts.view`/`shifts.write` زي ما هو.
--   * ملاحظة: تأكيد الفاتورة وإلغاؤها الاتنين `update` على `sales.status`،
--     فالفصل بينهم مش ممكن بالـRLS — ليه trigger منفصل
--     (202612140079_sale_cancel_requires_manager).
-- ============================================================================

begin;

drop policy if exists "sales_insert_company_staff" on public.sales;
create policy "sales_insert_company_staff"
on public.sales
for insert
to authenticated
with check (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager', 'cashier'])
       and public.has_permission(company_id, 'sales.create')
);

drop policy if exists "sales_update_company_staff" on public.sales;
create policy "sales_update_company_staff"
on public.sales
for update
to authenticated
using (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager', 'cashier'])
       and public.has_permission(company_id, 'sales.edit')
)
with check (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager', 'cashier'])
       and public.has_permission(company_id, 'sales.edit')
);

drop policy if exists "sales_delete_company_manager" on public.sales;
create policy "sales_delete_company_manager"
on public.sales
for delete
to authenticated
using (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
       and public.has_permission(company_id, 'sales.edit')
);

drop policy if exists "sale_items_insert_company_staff" on public.sale_items;
create policy "sale_items_insert_company_staff"
on public.sale_items
for insert
to authenticated
with check (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager', 'cashier'])
       and public.has_permission(company_id, 'sales.create')
);

drop policy if exists "sale_items_update_company_staff" on public.sale_items;
create policy "sale_items_update_company_staff"
on public.sale_items
for update
to authenticated
using (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
       and public.has_permission(company_id, 'sales.edit')
)
with check (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
       and public.has_permission(company_id, 'sales.edit')
);

drop policy if exists "sale_items_delete_company_staff" on public.sale_items;
create policy "sale_items_delete_company_staff"
on public.sale_items
for delete
to authenticated
using (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
       and public.has_permission(company_id, 'sales.edit')
);

drop policy if exists "sale_returns_insert_company_staff" on public.sale_returns;
create policy "sale_returns_insert_company_staff"
on public.sale_returns
for insert
to authenticated
with check (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
       and public.has_permission(company_id, 'sales.create')
);

drop policy if exists "sale_returns_update_company_staff" on public.sale_returns;
create policy "sale_returns_update_company_staff"
on public.sale_returns
for update
to authenticated
using (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
       and public.has_permission(company_id, 'sales.edit')
)
with check (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
       and public.has_permission(company_id, 'sales.edit')
);

drop policy if exists "sale_returns_delete_company_staff" on public.sale_returns;
create policy "sale_returns_delete_company_staff"
on public.sale_returns
for delete
to authenticated
using (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
       and public.has_permission(company_id, 'sales.edit')
);

drop policy if exists "sale_return_items_modify_company_staff" on public.sale_return_items;
create policy "sale_return_items_modify_company_staff"
on public.sale_return_items
for all
to authenticated
using (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
       and public.has_permission(company_id, 'sales.edit')
)
with check (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
       and public.has_permission(company_id, 'sales.edit')
);

drop policy if exists "purchases_insert_company_manager" on public.purchases;
create policy "purchases_insert_company_manager"
on public.purchases
for insert
to authenticated
with check (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
       and public.has_permission(company_id, 'purchases.manage')
);

drop policy if exists "purchases_update_company_manager" on public.purchases;
create policy "purchases_update_company_manager"
on public.purchases
for update
to authenticated
using (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
       and public.has_permission(company_id, 'purchases.manage')
)
with check (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
       and public.has_permission(company_id, 'purchases.manage')
);

drop policy if exists "purchases_delete_company_manager" on public.purchases;
create policy "purchases_delete_company_manager"
on public.purchases
for delete
to authenticated
using (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
       and public.has_permission(company_id, 'purchases.manage')
);

drop policy if exists "purchase_items_insert_company_manager" on public.purchase_items;
create policy "purchase_items_insert_company_manager"
on public.purchase_items
for insert
to authenticated
with check (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
       and public.has_permission(company_id, 'purchases.manage')
);

drop policy if exists "purchase_items_update_company_manager" on public.purchase_items;
create policy "purchase_items_update_company_manager"
on public.purchase_items
for update
to authenticated
using (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
       and public.has_permission(company_id, 'purchases.manage')
)
with check (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
       and public.has_permission(company_id, 'purchases.manage')
);

drop policy if exists "purchase_items_delete_company_manager" on public.purchase_items;
create policy "purchase_items_delete_company_manager"
on public.purchase_items
for delete
to authenticated
using (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
       and public.has_permission(company_id, 'purchases.manage')
);

drop policy if exists "purchase_returns_insert_company_manager" on public.purchase_returns;
create policy "purchase_returns_insert_company_manager"
on public.purchase_returns
for insert
to authenticated
with check (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
       and public.has_permission(company_id, 'purchases.manage')
);

drop policy if exists "purchase_returns_update_company_manager" on public.purchase_returns;
create policy "purchase_returns_update_company_manager"
on public.purchase_returns
for update
to authenticated
using (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
       and public.has_permission(company_id, 'purchases.manage')
)
with check (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
       and public.has_permission(company_id, 'purchases.manage')
);

drop policy if exists "purchase_returns_delete_company_manager" on public.purchase_returns;
create policy "purchase_returns_delete_company_manager"
on public.purchase_returns
for delete
to authenticated
using (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
       and public.has_permission(company_id, 'purchases.manage')
);

drop policy if exists "purchase_return_items_modify_company_manager" on public.purchase_return_items;
create policy "purchase_return_items_modify_company_manager"
on public.purchase_return_items
for all
to authenticated
using (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
       and public.has_permission(company_id, 'purchases.manage')
)
with check (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
       and public.has_permission(company_id, 'purchases.manage')
);

drop policy if exists "customer_payments_insert_company_staff" on public.customer_payments;
create policy "customer_payments_insert_company_staff"
on public.customer_payments
for insert
to authenticated
with check (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager', 'cashier'])
       and public.has_permission(company_id, 'payments.manage')
);

drop policy if exists "supplier_payments_insert_company_manager" on public.supplier_payments;
create policy "supplier_payments_insert_company_manager"
on public.supplier_payments
for insert
to authenticated
with check (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
       and public.has_permission(company_id, 'payments.manage')
);

drop policy if exists "supplier_payments_update_company_manager" on public.supplier_payments;
create policy "supplier_payments_update_company_manager"
on public.supplier_payments
for update
to authenticated
using (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
       and public.has_permission(company_id, 'payments.manage')
)
with check (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
       and public.has_permission(company_id, 'payments.manage')
);

drop policy if exists "supplier_payments_delete_company_manager" on public.supplier_payments;
create policy "supplier_payments_delete_company_manager"
on public.supplier_payments
for delete
to authenticated
using (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
       and public.has_permission(company_id, 'payments.manage')
);
-- ----------------------------------------------------------------------------
-- shifts: من public + subquery خام إلى authenticated + is_active + permission
-- ----------------------------------------------------------------------------

drop policy if exists "shifts_select_company" on public.shifts;
create policy "shifts_select_company"
on public.shifts
for select
to authenticated
using (
  public.is_company_member(company_id)
  and public.has_permission(company_id, 'shifts.view')
);

drop policy if exists "shifts_insert_company" on public.shifts;
create policy "shifts_insert_company"
on public.shifts
for insert
to authenticated
with check (
  public.is_company_member(company_id)
  and public.has_permission(company_id, 'shifts.write')
  -- الوردية بتتفتح لصاحبها؛ المدير بيفتح لغيره.
  and (
    user_id = auth.uid()
    or public.has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
  )
);

drop policy if exists "shifts_update_company" on public.shifts;
create policy "shifts_update_company"
on public.shifts
for update
to authenticated
using (
  public.is_company_member(company_id)
  and public.has_permission(company_id, 'shifts.write')
  -- كل واحد وورديته؛ المالك/الأدمن/المدير أي وردية.
  and (
    user_id = auth.uid()
    or public.has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
  )
)
with check (
  public.is_company_member(company_id)
  and public.has_permission(company_id, 'shifts.write')
  and (
    user_id = auth.uid()
    or public.has_company_role(company_id, ARRAY['owner', 'admin', 'manager'])
  )
);

commit;
