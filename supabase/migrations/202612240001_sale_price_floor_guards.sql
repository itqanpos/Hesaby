-- 202612240001_sale_price_floor_guards.sql
--
-- تسجيل حراس سعر البيع في الريبو — **نقل حرفي من قاعدة الإنتاج**.
--
-- الدوال والتريجرز دي موجودة على القاعدة فعلاً (اتعملت مباشرة هناك)، ومفيش
-- لها أي ملف في `supabase/migrations` — يعني أي إعادة بناء للقاعدة من
-- الـmigrations كانت هتطلع **من غير أي فحص تكلفة**، وأي restore كمان.
-- الملف ده بيسجّل التعريفات زي ما هي بالحرف من `pg_get_functiondef` /
-- `pg_get_triggerdef` (مش من الذاكرة)، فإعادة البناء بتطلّع نفس الحاجة.
--
-- ما بيمسّش أي بيانات: دوال + تريجرز بس، وكلها `CREATE OR REPLACE` /
-- `DROP TRIGGER IF EXISTS` فتنفيذه على القاعدة الحالية لا يغيّر سلوكًا.
--
-- الأساس اللي الحراس بتحميه:
--   assert_sale_item_price_floor — الأرضية = max(حد الصنف الأدنى,
--     min(سعر الكتالوج, التكلفة))، وبتسمح للمدير/المالك بالتصفية.
--   assert_sale_pricing — فحص مؤجّل على مستوى الفاتورة بعد الخصم، وبيسجّل
--     في audit_logs لما المدير يبيع تحت الأرضية.
--   sale_items_price_guard — BEFORE INSERT/UPDATE على sale_items.
--   sales_price_guard — CONSTRAINT TRIGGER مؤجّل AFTER INSERT/UPDATE على sales.

begin;

-- ١) دوال الفحص
CREATE OR REPLACE FUNCTION public.assert_sale_item_price_floor(p_company_id uuid, p_product_id uuid, p_unit_id uuid, p_price numeric, p_branch_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_min       numeric;
  v_max       numeric;
  v_factor    numeric := 1;
  v_catalogue numeric := 0;
  v_cost      numeric := 0;
  v_floor     numeric;
begin
  if p_product_id is null then
    raise exception 'VALIDATION_FAILED: product_id مفقود في أحد العناصر'
      using errcode = 'P0001';
  end if;

  if p_price is null then
    raise exception 'VALIDATION_FAILED: سعر الوحدة مفقود (product=%)', p_product_id
      using errcode = 'P0001';
  end if;

  if p_price < 0 then
    raise exception 'VALIDATION_FAILED: سعر الوحدة لا يمكن أن يكون سالبًا (product=%)', p_product_id
      using errcode = 'P0001';
  end if;

  -- حدود الصنف + معامل تحويل الوحدة + السعر القياسي.
  select coalesce(pu.min_selling_price, p.min_selling_price),
         coalesce(pu.max_selling_price, p.max_selling_price),
         coalesce(pu.conversion_factor, 1),
         coalesce(p.selling_price, 0) * coalesce(pu.conversion_factor, 1)
    into v_min, v_max, v_factor, v_catalogue
    from public.products p
    left join public.product_units pu
      on pu.product_id = p.id
     and pu.company_id = p.company_id
     and p_unit_id is not null
     and pu.unit_id = p_unit_id
   where p.id = p_product_id
     and p.company_id = p_company_id
   limit 1;

  -- تكلفة الوحدة: متوسط تكلفة الفرع × المعامل، وإلا cost_price × المعامل.
  if p_branch_id is not null then
    select coalesce(nullif(ib.average_cost, 0), p.cost_price, 0) * v_factor
      into v_cost
      from public.products p
      left join public.inventory_balances ib
        on ib.product_id = p.id
       and ib.company_id = p.company_id
       and ib.branch_id  = p_branch_id
     where p.id = p_product_id
       and p.company_id = p_company_id
     limit 1;
  else
    select coalesce(p.cost_price, 0) * v_factor
      into v_cost
      from public.products p
     where p.id = p_product_id
       and p.company_id = p_company_id
     limit 1;
  end if;

  v_cost  := coalesce(v_cost, 0);
  v_floor := least(v_catalogue, v_cost);

  -- مفيش سعر قياسي ومفيش تكلفة: الشرط الوحيد سعر أكبر من صفر.
  if v_floor <= 0 and v_max is null then
    if p_price <= 0 then
      raise exception 'VALIDATION_FAILED: سعر الوحدة لازم يكون أكبر من صفر (product=%)', p_product_id
        using errcode = 'P0001';
    end if;
    return;
  end if;

  if v_floor > 0 and p_price < v_floor - 0.005 then
    -- التصفية/التالف مسموحة للمدير بس (owner/admin/manager) — والدور من
    -- السيرفر، مش أي علم من العميل. التسجيل بيتم في الفحص المؤجّل اللي
    -- بيعرف رقم الفاتورة.
    if public.has_company_role(p_company_id, array['owner', 'admin', 'manager']) then
      return;
    end if;
    raise exception 'PRICE_BELOW_FLOOR: السعر % أقل من الحد المسموح % (التكلفة %) (product=%)',
      to_char(p_price, 'FM999999990.00'),
      to_char(v_floor, 'FM999999990.00'),
      to_char(v_cost, 'FM999999990.00'),
      p_product_id
      using errcode = 'P0001';
  end if;

  if v_max is not null and p_price > v_max then
    raise exception 'PRICE_ABOVE_MAX: السعر % أعلى من أعلى سعر مسموح % (product=%)',
      to_char(p_price, 'FM999999990.00'), to_char(v_max, 'FM999999990.00'), p_product_id
      using errcode = 'P0001';
  end if;
end;
$function$;

CREATE OR REPLACE FUNCTION public.assert_sale_pricing(p_sale_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_company  uuid;
  v_branch   uuid;
  v_status   text;
  v_discount numeric;
  v_subtotal numeric;
  v_ratio    numeric := 1;
  v_line     record;
  v_floor    numeric;
  v_effective numeric;
  v_is_manager boolean;
begin
  if coalesce(current_setting('app.price_guard', true), '') = 'off' then
    return;
  end if;

  select s.company_id, s.branch_id, s.status, coalesce(s.discount, 0)
    into v_company, v_branch, v_status, v_discount
    from public.sales s
   where s.id = p_sale_id;

  if v_company is null or v_status = 'cancelled' then
    return;
  end if;

  select coalesce(sum(si.line_total), 0)
    into v_subtotal
    from public.sale_items si
   where si.sale_id = p_sale_id;

  if v_subtotal <= 0 then
    return;
  end if;

  v_ratio := (v_subtotal - v_discount) / v_subtotal;
  v_is_manager := public.has_company_role(v_company, array['owner', 'admin', 'manager']);

  for v_line in
    select si.product_id,
           si.unit_id,
           si.unit_price,
           coalesce(p.selling_price, 0) * coalesce(pu.conversion_factor, 1) as catalogue,
           coalesce(nullif(ib.average_cost, 0), p.cost_price, 0) * coalesce(pu.conversion_factor, 1) as cost
      from public.sale_items si
      join public.products p
        on p.id = si.product_id
       and p.company_id = si.company_id
      left join public.product_units pu
        on pu.product_id = si.product_id
       and pu.company_id = si.company_id
       and pu.unit_id = si.unit_id
      left join public.inventory_balances ib
        on ib.product_id = si.product_id
       and ib.company_id = si.company_id
       and ib.branch_id  = v_branch
     where si.sale_id = p_sale_id
  loop
    v_floor := least(v_line.catalogue, v_line.cost);
    v_effective := v_line.unit_price * v_ratio;

    if v_floor > 0 and v_effective < v_floor - 0.005 then
      if not v_is_manager then
        raise exception 'PRICE_BELOW_FLOOR: السعر بعد الخصم % أقل من الحد المسموح % (التكلفة %) (product=%)',
          to_char(v_effective, 'FM999999990.00'),
          to_char(v_floor, 'FM999999990.00'),
          to_char(v_line.cost, 'FM999999990.00'),
          v_line.product_id
          using errcode = 'P0001';
      end if;

      insert into public.audit_logs (
        actor_user_id, action, entity_type, entity_id, reason,
        before_state, after_state, metadata
      )
      values (
        auth.uid(),
        'sale_price_below_cost',
        'sale',
        p_sale_id,
        (select nullif(btrim(coalesce(s.notes, '')), '') from public.sales s where s.id = p_sale_id),
        jsonb_build_object('floor', v_floor, 'cost', v_line.cost, 'catalogue', v_line.catalogue),
        jsonb_build_object('effective_price', v_effective, 'unit_price', v_line.unit_price, 'discount_ratio', v_ratio),
        jsonb_build_object(
          'company_id', v_company,
          'branch_id', v_branch,
          'product_id', v_line.product_id,
          'unit_id', v_line.unit_id,
          'approved_by_role', 'manager'
        )
      );
    end if;
  end loop;
end;
$function$;

-- ٢) دوال التريجر
CREATE OR REPLACE FUNCTION public.enforce_sale_item_price_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_branch_id uuid;
begin
  -- استثناء مقصود للترحيل والاستيراد والبيانات التجريبية.
  if coalesce(current_setting('app.price_guard', true), '') = 'off' then
    return new;
  end if;

  select s.branch_id into v_branch_id
    from public.sales s
   where s.id = new.sale_id;

  -- فاتورة مش موجودة: المفتاح الأجنبي هو اللي يرفض، مش إحنا.
  if v_branch_id is null then
    return new;
  end if;

  perform public.assert_sale_item_price_floor(
    new.company_id, new.product_id, new.unit_id, new.unit_price, v_branch_id
  );

  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.enforce_sale_pricing_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.assert_sale_pricing(new.id);
  return null;
end;
$function$;

-- ٣) التريجرز (drop + create عشان التعريف يبقى مطابق)
drop trigger if exists sale_items_price_guard on public.sale_items;
drop trigger if exists sales_price_guard on public.sales;

CREATE TRIGGER sale_items_price_guard BEFORE INSERT OR UPDATE OF unit_price, product_id, unit_id ON public.sale_items FOR EACH ROW EXECUTE FUNCTION enforce_sale_item_price_guard();
CREATE CONSTRAINT TRIGGER sales_price_guard AFTER INSERT OR UPDATE ON public.sales DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION enforce_sale_pricing_guard();

commit;
