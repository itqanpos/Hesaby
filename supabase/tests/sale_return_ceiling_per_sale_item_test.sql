-- ============================================================================
-- Test      : sale_return_ceiling_per_sale_item_test.sql
-- Purpose   : يثبت حاجتين:
--   (1) السلوك اللي المستخدم شايفه: مرتجع أكبر من سطر الفاتورة بيترفض بـ23514
--       — مهما كان مين اللي رفضه. ده اللي يهم.
--   (2) التحصين المزدوج: لو الـvalidator `trg_sale_return_items_validate_quantity`
--       اتعطّل، `trg_sale_return_check_ceiling` لسه بيرفض. من غير الفحص ده
--       الشبكة التانية مجرد كود مش متأكد منه.
--
-- التشغيل
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f sale_return_ceiling_per_sale_item_test.sql
--
-- القواعد
--   * كله جوه transaction وبيترجع بـrollback: مفيش أثر على الداتا.
--   * لو مفيش حالة مناسبة في القاعدة، بيطبع SKIP ويمشي (مش فشل).
--   * أي فحص بيفشل بيرمي exception (مش warning).
-- ============================================================================

\set ON_ERROR_STOP on

begin;

do $$
declare
  v_si       record;
  v_return   uuid;
begin
  -- سطر فاتورة مؤكد، والصنف اتباع في الشركة أكتر من كمية السطر نفسه.
  -- (ده الشرط اللي كان بيسمح بالتجاوز لما السقف كان على مستوى الصنف.)
  select si.id            as sale_item_id,
         si.sale_id,
         si.product_id,
         si.unit_id,
         si.quantity,
         s.company_id,
         s.branch_id,
         s.customer_id
    into v_si
    from public.sale_items si
    join public.sales s on s.id = si.sale_id
   where s.status = 'confirmed'
     and si.quantity > 0
     and (
       select coalesce(sum(si2.quantity), 0)
         from public.sale_items si2
         join public.sales s2 on s2.id = si2.sale_id
        where s2.status = 'confirmed'
          and s2.company_id = s.company_id
          and si2.product_id = si.product_id
     ) > si.quantity
   order by si.quantity asc
   limit 1;

  if v_si.sale_item_id is null then
    raise notice 'SKIP: مفيش سطر فاتورة مناسب في القاعدة (صنف اتباع أكتر من كمية السطر).';
    return;
  end if;

  raise notice 'الحالة: sale_item % · كمية السطر % · شركة %',
    v_si.sale_item_id, v_si.quantity, v_si.company_id;

  insert into public.sale_returns (
    company_id, branch_id, sale_id, customer_id, status, refund_method, total
  ) values (
    v_si.company_id, v_si.branch_id, v_si.sale_id, v_si.customer_id,
    'draft', 'credit_note', 0
  ) returning id into v_return;

  -- ------------------------------------------------------------------------
  -- (1) السلوك: كمية أكبر من سطر الفاتورة بوحدة، وأقل من إجمالي الصنف
  --     في الشركة. لازم يترفض بـ23514 — من الإدخال أو من التأكيد، مش مهم.
  -- ------------------------------------------------------------------------
  begin
    insert into public.sale_return_items (
      company_id, return_id, sale_item_id, product_id, unit_id,
      quantity, unit_price, line_total
    ) values (
      v_si.company_id, v_return, v_si.sale_item_id, v_si.product_id, v_si.unit_id,
      v_si.quantity + 1, 0, 0
    );

    -- الإدخال عدّى (يعني الـvalidator مش موجود/متعطّل) — التأكيد لازم يرفض.
    update public.sale_returns set status = 'confirmed' where id = v_return;

    raise exception 'FAIL (1): مرتجع أكبر من سطر الفاتورة عدّى واتأكد — مفيش سقف شغال';
  exception
    when check_violation then
      raise notice 'PASS (1): المرتجع الأكبر من سطر الفاتورة اترفض بـ23514.';
  end;

  -- ------------------------------------------------------------------------
  -- (2) التحصين المزدوج: نعطّل الـvalidator ونجرّب تاني.
  --     لازم `trg_sale_return_check_ceiling` يرفض لوحده.
  -- ------------------------------------------------------------------------
  execute 'alter table public.sale_return_items disable trigger trg_sale_return_items_validate_quantity';

  begin
    insert into public.sale_return_items (
      company_id, return_id, sale_item_id, product_id, unit_id,
      quantity, unit_price, line_total
    ) values (
      v_si.company_id, v_return, v_si.sale_item_id, v_si.product_id, v_si.unit_id,
      v_si.quantity + 1, 0, 0
    );

    update public.sale_returns set status = 'confirmed' where id = v_return;

    raise exception 'FAIL (2): بعد تعطيل الـvalidator المرتجع الزايد اتنفّذ — الشبكة التانية مش شغالة';
  exception
    when check_violation then
      raise notice 'PASS (2): التحصين المزدوج شغال — الـceiling رفض لوحده بعد تعطيل الـvalidator.';
  end;

  execute 'alter table public.sale_return_items enable trigger trg_sale_return_items_validate_quantity';
end
$$;

rollback;
