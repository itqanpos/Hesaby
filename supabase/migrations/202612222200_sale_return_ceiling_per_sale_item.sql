-- ============================================================================
-- Migration : 202612222200_sale_return_ceiling_per_sale_item.sql
-- Purpose   : سقف المرتجع يتقاس على سطر الفاتورة، مش على الصنف في الشركة كلها.
--
-- المشكلة: `trg_sale_return_check_ceiling` بيجمّع بنود المرتجع **بالصنف**
-- (`group by product_id`)، وبيقارن بـ`v_sold` = مجموع الكمية المبيعة من نفس
-- الصنف في **كل فواتير الشركة المؤكدة**. يعني عميل عنده فاتورة فيها وحدة
-- واحدة من صنف، والشركة باعت نفس الصنف 7 وحدات في فواتير تانية → يقدر يرجّع
-- من الفاتورة الصغيرة 7 وحدات.
--
-- والأثر مش نظري: `apply_sale_return_balance_on_insert` بتخصم `new.total` من
-- `customers.balance`، فمرتجع أكبر من الفاتورة بيخلي رصيد العميل **دائن بأكتر
-- من حقه** — فلوس على حساب الشركة.
--
-- والشاشة أدق من الـtrigger: `get_returnable_sale_items` بتحسب
-- `already_returned` لكل سطر عن طريق `sri.sale_item_id = si.id`. فالواجهة
-- بتقول «المتاح 1 من 1» والـtrigger بيوافق على 7.
--
-- اللي بيتغير: لما بند المرتجع مربوط بسطر فاتورة (`sale_item_id` مش null)،
-- السقف بقى كمية **السطر ده** ناقص اللي اترجّع منه قبل كده. المرتجع المستقل
-- (بدون فاتورة، `sale_item_id` null) بيفضل على القاعدة القديمة: الصنف على
-- مستوى الشركة — لأنه مفيش سطر فاتورة يتقاس عليه.
--
-- آمنة تتشغل أكتر من مرة (`create or replace`). مفيش داتا بتتغير.
-- ============================================================================

create or replace function public.trg_sale_return_check_ceiling()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_item      record;
  v_sold      numeric(15,4);
  v_returned  numeric(15,4);
  v_available numeric(15,4);
begin
  for v_item in
    select sri.sale_item_id,
           sri.product_id,
           sum(
             coalesce(sri.quantity, 0)
               * public.unit_conversion_factor(sri.product_id, sri.unit_id)
           ) as quantity
      from public.sale_return_items sri
     where sri.return_id = new.id
     group by sri.sale_item_id, sri.product_id
  loop
    if v_item.sale_item_id is not null then
      -- بند مربوط بسطر فاتورة: السقف كمية السطر نفسه.
      select coalesce(sum(
               si.quantity
                 * public.unit_conversion_factor(si.product_id, si.unit_id)
             ), 0)
        into v_sold
        from public.sale_items si
        join public.sales s on s.id = si.sale_id
       where si.id         = v_item.sale_item_id
         and si.company_id = new.company_id
         and s.status      = 'confirmed';

      if v_sold <= 0 then
        raise exception
          'sale item % not found or its sale is not confirmed',
          v_item.sale_item_id
          using errcode = 'check_violation';
      end if;

      select coalesce(sum(
               sri2.quantity
                 * public.unit_conversion_factor(sri2.product_id, sri2.unit_id)
             ), 0)
        into v_returned
        from public.sale_return_items sri2
        join public.sale_returns sr on sr.id = sri2.return_id
       where sri2.sale_item_id = v_item.sale_item_id
         and sr.company_id     = new.company_id
         and sr.status         = 'confirmed'
         and sr.id            <> new.id;
    else
      -- مرتجع مستقل بدون فاتورة: مفيش سطر يتقاس عليه، فالسقف على مستوى
      -- الصنف في الشركة — نفس القاعدة القديمة بالحرف.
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
               sri2.quantity
                 * public.unit_conversion_factor(sri2.product_id, sri2.unit_id)
             ), 0)
        into v_returned
        from public.sale_return_items sri2
        join public.sale_returns sr on sr.id = sri2.return_id
       where sr.company_id  = new.company_id
         and sri2.product_id = v_item.product_id
         and sr.status       = 'confirmed'
         and sr.id          <> new.id;
    end if;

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
$function$;
comment on function public.trg_sale_return_check_ceiling() is
  'سقف المرتجع: كمية سطر الفاتورة لما البند مربوط بـsale_item_id، وكمية الصنف في الشركة للمرتجع المستقل.';

do $verify$
declare
  v_def text;
begin
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'trg_sale_return_check_ceiling'
   limit 1;

  if v_def is null then
    raise exception 'trg_sale_return_check_ceiling مش موجودة';
  end if;
  if position('sale_item_id' in v_def) = 0 then
    raise exception 'السقف لسه مش بيتقاس على سطر الفاتورة';
  end if;
  if position('group by sri.sale_item_id' in v_def) = 0 then
    raise exception 'التجميع لسه على الصنف بس';
  end if;
end
$verify$;
