-- ============================================================================
-- 202612140092_returns_allow_cashier.sql
--
-- اتنفذت على الإنتاج 2026-12-14. تصحيح لـ078 بعد قرار محمد: «الكاشير هو اللي هيعمل
-- مرتجع». 078 كانت شالت الكاشير من `sale_returns` و`sale_return_items`،
-- والملف ده بيرجّعه.
--
-- اللي بيتغيّر: أربع سياسات بس.
--   sale_returns       insert / update / delete
--   sale_return_items  all
-- كل واحدة: نفس الاسم + نفس الشكل، والفرق إن `cashier` دخل في مصفوفة الأدوار.
--
-- كود الصلاحية: `sales.create` في الأربعة (بدل `sales.create` للـinsert
-- و`sales.edit` للباقي زي 078). السبب: `sales.edit` مخصص لتعديل فاتورة قديمة،
-- والكاشير عادة ممنوع منه؛ ولو سيبناها عليه، الكاشير مش هيقدر يكمّل مرتجع
-- أصلاً — والتطبيق بيعمل update للهيدر وdelete+insert للبنود جوه نفس عملية
-- المرتجع (sales_remote_datasource: 826 و914). `sales.create` هو الكود اللي
-- بيعني «يقدر يبيع ويرتجع»، وقائمة المنع تفضل شغالة عليه.
--
-- اللي مش بيتغيّر:
--   * تعديل أو مسح بنود فاتورة قديمة (`sale_items` update/delete) — تفضل
--     owner/admin/manager.
--   * أي سياسة SELECT على الجدولين.
--   * أي سياسة تانية من 078.
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- sale_returns
-- ---------------------------------------------------------------------------
drop policy if exists "sale_returns_insert_company_staff" on public.sale_returns;
create policy "sale_returns_insert_company_staff"
on public.sale_returns
for insert
to authenticated
with check (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager', 'cashier'])
    and public.has_permission(company_id, 'sales.create')
);

drop policy if exists "sale_returns_update_company_staff" on public.sale_returns;
create policy "sale_returns_update_company_staff"
on public.sale_returns
for update
to authenticated
using (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager', 'cashier'])
    and public.has_permission(company_id, 'sales.create')
)
with check (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager', 'cashier'])
    and public.has_permission(company_id, 'sales.create')
);

drop policy if exists "sale_returns_delete_company_staff" on public.sale_returns;
create policy "sale_returns_delete_company_staff"
on public.sale_returns
for delete
to authenticated
using (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager', 'cashier'])
    and public.has_permission(company_id, 'sales.create')
);

-- ---------------------------------------------------------------------------
-- sale_return_items
-- ---------------------------------------------------------------------------
drop policy if exists "sale_return_items_modify_company_staff" on public.sale_return_items;
create policy "sale_return_items_modify_company_staff"
on public.sale_return_items
for all
to authenticated
using (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager', 'cashier'])
    and public.has_permission(company_id, 'sales.create')
)
with check (
  has_company_role(company_id, ARRAY['owner', 'admin', 'manager', 'cashier'])
    and public.has_permission(company_id, 'sales.create')
);

-- ---------------------------------------------------------------------------
-- تحقق داخل المعاملة
-- ---------------------------------------------------------------------------
do $$
declare
  v_bad text;
begin
  select string_agg(policyname, ', ') into v_bad
    from pg_policies
   where schemaname = 'public'
     and policyname in (
       'sale_returns_insert_company_staff',
       'sale_returns_update_company_staff',
       'sale_returns_delete_company_staff',
       'sale_return_items_modify_company_staff'
     )
     and coalesce(qual, '') || coalesce(with_check, '') not like '%cashier%';

  if v_bad is not null then
    raise exception 'policy still without cashier: %', v_bad;
  end if;

  if (select count(*) from pg_policies
       where schemaname = 'public'
         and policyname in (
           'sale_returns_insert_company_staff',
           'sale_returns_update_company_staff',
           'sale_returns_delete_company_staff',
           'sale_return_items_modify_company_staff'
         )) <> 4 then
    raise exception 'expected 4 policies on the returns tables';
  end if;

  -- تأكيد إن تعديل بنود الفاتورة القديمة ما اتلمسش
  if not exists (
    select 1 from pg_policies
     where schemaname = 'public'
       and policyname = 'sale_items_update_company_staff'
       and coalesce(qual, '') || coalesce(with_check, '') like '%manager%'
       and coalesce(qual, '') || coalesce(with_check, '') not like '%cashier%'
  ) then
    raise exception 'sale_items_update_company_staff changed unexpectedly';
  end if;

  raise notice 'cashier restored on the returns tables';
end $$;

commit;

-- ============================================================================
-- ROLLBACK — ترجّع سياسات 078 زي ما كانت (من غير cashier، و sales.edit
-- للـupdate/delete). شغّلها في transaction واحدة لو احتجت.
-- ============================================================================
-- begin;
--
-- drop policy if exists "sale_returns_insert_company_staff" on public.sale_returns;
-- create policy "sale_returns_insert_company_staff" on public.sale_returns
-- for insert to authenticated
-- with check (has_company_role(company_id, ARRAY['owner','admin','manager'])
--             and public.has_permission(company_id, 'sales.create'));
--
-- drop policy if exists "sale_returns_update_company_staff" on public.sale_returns;
-- create policy "sale_returns_update_company_staff" on public.sale_returns
-- for update to authenticated
-- using (has_company_role(company_id, ARRAY['owner','admin','manager'])
--        and public.has_permission(company_id, 'sales.edit'))
-- with check (has_company_role(company_id, ARRAY['owner','admin','manager'])
--             and public.has_permission(company_id, 'sales.edit'));
--
-- drop policy if exists "sale_returns_delete_company_staff" on public.sale_returns;
-- create policy "sale_returns_delete_company_staff" on public.sale_returns
-- for delete to authenticated
-- using (has_company_role(company_id, ARRAY['owner','admin','manager'])
--        and public.has_permission(company_id, 'sales.edit'));
--
-- drop policy if exists "sale_return_items_modify_company_staff" on public.sale_return_items;
-- create policy "sale_return_items_modify_company_staff" on public.sale_return_items
-- for all to authenticated
-- using (has_company_role(company_id, ARRAY['owner','admin','manager'])
--        and public.has_permission(company_id, 'sales.edit'))
-- with check (has_company_role(company_id, ARRAY['owner','admin','manager'])
--             and public.has_permission(company_id, 'sales.edit'));
--
-- commit;
