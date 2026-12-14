-- 202612140096_notify_recipients.sql

begin;
--
-- الأساس المشترك لتوجيه الإشعارات: «مين المفروض ياخد الإشعار ده؟»
--
-- قبل كده كان فيه طريقين بس: `notify_company` (إشعار لكل الشركة، أي عضو
-- مسجل عنده جهاز) و`notify_user` (شخص واحد). مفيش طريقة تقول «المالك
-- والمدير، ومش اللي عمل الحركة» — وده اللي بيخلي الكاشير ياخد إشعار على
-- كل فاتورة بيعملها هو، وبعدها يقفل الإشعارات.
--
-- الملف ده فيه دالتين مساعدتين **وتريجر واحد**: الفاتورة المؤكدة. باقي
-- الأحداث في ملفاتها: المرتجع 098، تحويل المخزون 099، التجديد 097.

-- ----------------------------------------------------------------------------
-- notify_managers_except
--   إشعار لكل مالك/مدير في الشركة، ما عدا الشخص اللي عمل الحركة.
--   بيرجع عدد الإشعارات اللي اتكتبت (مفيد للّوج وللاختبار).
-- ----------------------------------------------------------------------------
create or replace function public.notify_managers_except(
  p_company_id    uuid,
  p_actor_user_id uuid,
  p_type          text,
  p_severity      text,
  p_title         text,
  p_body          text default null,
  p_route         text default null,
  p_entity_id     uuid default null,
  p_dedupe_prefix text default null
)
returns integer
language plpgsql
security definer
set search_path = public, auth
as $function$
declare
  v_count integer := 0;
  v_member record;
begin
  if p_company_id is null then
    return 0;
  end if;

  for v_member in
    select cm.user_id
      from public.company_members cm
     where cm.company_id = p_company_id
       and cm.role in ('owner', 'admin', 'manager')
       and coalesce(cm.is_active, true)
       and cm.user_id is not null
       -- is distinct from: العمود ممكن يكون NULL، و<> مع NULL بترجع NULL
       -- (يعني الصف بيتشال بالغلط).
       and (p_actor_user_id is null or cm.user_id is distinct from p_actor_user_id)
  loop
    perform public.notify_user(
      p_company_id => p_company_id,
      p_user_id    => v_member.user_id,
      p_type       => p_type,
      p_severity   => p_severity,
      p_title      => p_title,
      p_body       => p_body,
      p_route      => p_route,
      p_entity_id  => p_entity_id,
      -- المفتاح لكل مستخدم: نفس الحدث ما بيتكررش لنفس الشخص، لكن كل شخص
      -- بياخد صفّه.
      p_dedupe_key => case
                        when p_dedupe_prefix is null then null
                        else p_dedupe_prefix || ':' || v_member.user_id::text
                      end
    );
    v_count := v_count + 1;
  end loop;

  return v_count;
end;
$function$;

comment on function public.notify_managers_except(
  uuid, uuid, text, text, text, text, text, uuid, text
) is
  'Inserts one targeted notification per active owner/admin/manager of the company, '
  'skipping the user who performed the action. Used so a cashier is not '
  'notified about their own sale, and so company-wide rows stop fanning out to '
  'every member. Dedupe key is suffixed with the recipient id.';

-- مش محتاجة تتندى من الـAPI: الـtriggers والدوال بتنادىها كصاحب الجدول.
revoke all on function public.notify_managers_except(
  uuid, uuid, text, text, text, text, text, uuid, text
) from public;
revoke all on function public.notify_managers_except(
  uuid, uuid, text, text, text, text, text, uuid, text
) from anon;
revoke all on function public.notify_managers_except(
  uuid, uuid, text, text, text, text, text, uuid, text
) from authenticated;

-- ----------------------------------------------------------------------------
-- الحدث 1: فاتورة جديدة مؤكدة → المالك والمدير، مش اللي عمل الفاتورة.
--
-- على `sales` عند الانتقال لـ'confirmed' (مش عند الإنشاء: الفاتورة بتتولد
-- 'draft'، والإشعار على مسودة بيبقى إشعار على حاجة لسه مش موجودة).
--
-- dedupe_key = 'sale:<id>:<user>' فإعادة تأكيد نفس الفاتورة ما بتكررش
-- الإشعار لنفس الشخص.
-- ----------------------------------------------------------------------------
create or replace function public.notify_sale_confirmed()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $function$
declare
  v_number text;
begin
  if new.status <> 'confirmed' then
    return new;
  end if;
  if tg_op = 'UPDATE' and old.status is not distinct from 'confirmed' then
    return new;
  end if;

  v_number := coalesce(nullif(trim(new.invoice_number), ''), left(new.id::text, 8));

  perform public.notify_managers_except(
    p_company_id    => new.company_id,
    p_actor_user_id => new.created_by,
    p_type          => 'sale_created',
    p_severity      => 'info',
    p_title         => 'فاتورة جديدة ' || v_number,
    p_body          => 'إجمالي ' || to_char(coalesce(new.total, 0), 'FM999G999G990D00'),
    -- اسم المسار اللي التطبيق بيعرفه في جدول التنقّل (AppRouter.salesName).
    p_route         => 'sales',
    p_entity_id     => new.id,
    p_dedupe_prefix => 'sale:' || new.id::text
  );

  return new;
exception
  when others then
    -- دي بتشتغل جوه معاملة تأكيد الفاتورة: أي خطأ هنا بيرجّع تأكيد الفاتورة
    -- كله والكاشير واقف قدام العميل. الإشعار ما يفشّلش البيع أبداً.
    return new;
end;
$function$;

comment on function public.notify_sale_confirmed() is
  'Notifies the company owner and managers (never the cashier who created the '
  'invoice) when a sale is confirmed. Dedupe key is sale:<id>:<user>.';

revoke all on function public.notify_sale_confirmed() from public;
revoke all on function public.notify_sale_confirmed() from anon;
revoke all on function public.notify_sale_confirmed() from authenticated;

drop trigger if exists trg_notify_sale_confirmed on public.sales;
create trigger trg_notify_sale_confirmed
  after insert or update of status on public.sales
  for each row
  execute function public.notify_sale_confirmed();

-- ----------------------------------------------------------------------------
-- notify_roles: إشعار لصاحب دور معيّن (أو أكتر) في الشركة.
-- نفس فكرة notify_managers_except بس بدون استثناء شخص، وبأدوار مفتوحة.
-- ----------------------------------------------------------------------------
create or replace function public.notify_roles(
  p_company_id    uuid,
  p_roles         text[],
  p_type          text,
  p_severity      text,
  p_title         text,
  p_body          text default null,
  p_route         text default null,
  p_entity_id     uuid default null,
  p_dedupe_prefix text default null
)
returns integer
language plpgsql
security definer
set search_path = public, auth
as $function$
declare
  v_count integer := 0;
  v_member record;
begin
  if p_company_id is null or p_roles is null or array_length(p_roles, 1) is null then
    return 0;
  end if;

  for v_member in
    select cm.user_id
      from public.company_members cm
     where cm.company_id = p_company_id
       and cm.role = any (p_roles)
       and coalesce(cm.is_active, true)
       and cm.user_id is not null
  loop
    perform public.notify_user(
      p_company_id => p_company_id,
      p_user_id    => v_member.user_id,
      p_type       => p_type,
      p_severity   => p_severity,
      p_title      => p_title,
      p_body       => p_body,
      p_route      => p_route,
      p_entity_id  => p_entity_id,
      p_dedupe_key => case
                        when p_dedupe_prefix is null then null
                        else p_dedupe_prefix || ':' || v_member.user_id::text
                      end
    );
    v_count := v_count + 1;
  end loop;

  return v_count;
end;
$function$;

comment on function public.notify_roles(uuid, text[], text, text, text, text, text, uuid, text) is
  'Inserts one targeted notification per active member holding one of the '
  'given roles. Used so inventory alerts reach the people who can act on them '
  'instead of every member of the company.';

revoke all on function public.notify_roles(uuid, text[], text, text, text, text, text, uuid, text) from public;
revoke all on function public.notify_roles(uuid, text[], text, text, text, text, text, uuid, text) from anon;
revoke all on function public.notify_roles(uuid, text[], text, text, text, text, text, uuid, text) from authenticated;

-- ----------------------------------------------------------------------------
-- notify_stock_threshold: نفس منطق العبور بالحرف (crossing) ونفس مفاتيح
-- التكرار اليومية، بس الإشعار بقى يروح للمالك/المدير/أمين المخزن بدل ما
-- يتنشر على كل أعضاء الشركة.
--
-- ملاحظة مهمة: التكرار اليومي لكل صنف كان موجود أصلاً (`out_of_stock:<product>:<date>`
-- مع on conflict do nothing في notify_company). الـ26 إشعار في 24 ساعة هم
-- 26 **صنف مختلف** نفد فعلاً، مش 26 إشعار لنفس الصنف. اللي اتغير هنا هو
-- المستقبِل، مش التكرار.
-- ----------------------------------------------------------------------------
create or replace function public.notify_stock_threshold()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $function$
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
  -- still raise the stronger alert.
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
    perform public.notify_roles(
      p_company_id    => new.company_id,
      p_roles         => array['owner', 'manager', 'inventory_clerk'],
      p_type          => 'out_of_stock',
      p_severity      => 'critical',
      p_title         => 'نفد من المخزون: ' || coalesce(v_name, 'صنف'),
      p_body          => 'الرصيد صفر — الحد الأدنى ' || to_char(v_min, 'FM999,999,990.####'),
      p_route         => 'inventory',
      p_entity_id     => new.product_id,
      p_dedupe_prefix => v_key
    );
  else
    v_key := 'low_stock:' || new.product_id::text || ':' || to_char(current_date, 'YYYY-MM-DD');
    perform public.notify_roles(
      p_company_id    => new.company_id,
      p_roles         => array['owner', 'manager', 'inventory_clerk'],
      p_type          => 'low_stock',
      p_severity      => 'warning',
      p_title         => 'مخزون منخفض: ' || coalesce(v_name, 'صنف'),
      p_body          => 'المتبقي ' || to_char(v_qty, 'FM999,999,990.####') ||
                         ' — الحد الأدنى ' || to_char(v_min, 'FM999,999,990.####'),
      p_route         => 'inventory',
      p_entity_id     => new.product_id,
      p_dedupe_prefix => v_key
    );
  end if;

  return new;
exception
  when others then
    -- A notification must never fail the stock movement that caused it.
    return new;
end;
$function$;

comment on function public.notify_stock_threshold() is
  'Trigger on inventory_balances: warns on crossing the minimum (and on going '
  'empty), once per product per day, to owner/manager/inventory_clerk only.';

revoke all on function public.notify_stock_threshold() from public;
revoke all on function public.notify_stock_threshold() from anon;
revoke all on function public.notify_stock_threshold() from authenticated;

commit;
