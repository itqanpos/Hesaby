-- 202612140099_notify_stock_transfer_in.sql

begin;
--
-- الحدث 3: تحويل مخزون → إشعار للمخزن **المستقبِل** بس.
--
-- التحويل بيتسجل في `stock_movements` بحركتين: `transfer_out` من المخزن
-- الراسل و`transfer_in` للمستقبل، مربوطين بـ`reference_type` + `reference_id`.
-- التريجر بيشتغل على `transfer_in` **بس**، فمفيش إشعارين لنفس التحويل.
--
-- مفيش عمود مستقبِل في الجدول: المستقبِل هو `warehouse_id` في حركة الدخول.
--
-- المستقبِلون:
--   1. المندوبين النشطين المرتبطين بالمخزن: `sales_reps.warehouse_id`.
--      الربط من `sales_reps` مش من `warehouses.sales_rep_id` لأن الاتنين
--      ممكن يختلفوا، واللي بيتستخدم فعلاً في الحركة هو الأول.
--   2. لو مفيش مندوب نشط على المخزن → owner + manager + inventory_clerk.
--
-- مفتاح التكرار `transfer:<reference_id>:<user>` معناه: التحويل الواحد
-- بيسجل صف `transfer_in` لكل صنف، والإشعار بيتبعت **مرة واحدة** لكل مستخدم
-- لكل تحويل — أول صنف بيبعت، والباقي بيتصادم مع الـdedupe وبيسكت.

-- ----------------------------------------------------------------------------
-- notify_users: إشعار لقائمة مستخدمين محددة (بدون تكرار في القائمة).
-- ----------------------------------------------------------------------------
create or replace function public.notify_users(
  p_company_id    uuid,
  p_user_ids      uuid[],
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
  v_user  uuid;
begin
  if p_company_id is null or p_user_ids is null then
    return 0;
  end if;

  for v_user in
    select distinct u from unnest(p_user_ids) as u where u is not null
  loop
    perform public.notify_user(
      p_company_id => p_company_id,
      p_user_id    => v_user,
      p_type       => p_type,
      p_severity   => p_severity,
      p_title      => p_title,
      p_body       => p_body,
      p_route      => p_route,
      p_entity_id  => p_entity_id,
      p_dedupe_key => case
                        when p_dedupe_prefix is null then null
                        else p_dedupe_prefix || ':' || v_user::text
                      end
    );
    v_count := v_count + 1;
  end loop;

  return v_count;
end;
$function$;

comment on function public.notify_users(uuid, uuid[], text, text, text, text, text, uuid, text) is
  'Inserts one targeted notification per distinct user id, dedupe-suffixed per '
  'user. Used when the recipients are a computed list rather than a role.';

revoke all on function public.notify_users(uuid, uuid[], text, text, text, text, text, uuid, text) from public;
revoke all on function public.notify_users(uuid, uuid[], text, text, text, text, text, uuid, text) from anon;
revoke all on function public.notify_users(uuid, uuid[], text, text, text, text, text, uuid, text) from authenticated;

-- ----------------------------------------------------------------------------
-- notify_stock_transfer_in
-- ----------------------------------------------------------------------------
create or replace function public.notify_stock_transfer_in()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $function$
declare
  v_users   uuid[];
  v_sent    integer := 0;
  v_ref     uuid;
  v_name    text;
  v_key     text;
begin
  -- حركة الدخول بس: التحويل بيتسجل حركتين، والإشعار مرة واحدة.
  if lower(coalesce(new.movement_type, '')) <> 'transfer_in' then
    return new;
  end if;

  if new.warehouse_id is null then
    return new;
  end if;

  -- التحويل نفسه (اللي بيربط الحركتين). لو مش موجود، بنستخدم الحركة نفسها
  -- عشان على الأقل ما يتكررش لنفس المستخدم.
  v_ref := coalesce(new.reference_id, new.id);
  v_key := 'transfer:' || v_ref::text;

  -- مندوبو المخزن المستقبِل، النشطين، من غير اللي سجل الحركة.
  select array_agg(distinct r.user_id)
    into v_users
    from public.sales_reps r
   where r.company_id = new.company_id
     and r.warehouse_id = new.warehouse_id
     and coalesce(r.is_active, true)
     and r.user_id is not null
     and (new.created_by is null or r.user_id is distinct from new.created_by);

  if v_users is not null and array_length(v_users, 1) is not null then
    select p.name into v_name from public.products p where p.id = new.product_id;

    v_sent := public.notify_users(
      p_company_id    => new.company_id,
      p_user_ids      => v_users,
      p_type          => 'stock_transfer_in',
      p_severity      => 'info',
      p_title         => 'وصلت لك بضاعة — تحويل مخزون',
      p_body          => case
                           when v_name is null then 'راجع المخزن لتأكيد الاستلام.'
                           else 'منها: ' || v_name || ' — راجع المخزن لتأكيد الاستلام.'
                         end,
      p_route         => 'inventory',
      p_entity_id     => v_ref,
      p_dedupe_prefix => v_key
    );
  end if;

  -- مفيش مندوب مرتبط بالمخزن: الإشعار يروح للي بيتصرف في المخزون.
  if v_sent = 0 then
    perform public.notify_roles(
      p_company_id    => new.company_id,
      p_roles         => array['owner', 'admin', 'manager', 'inventory_clerk'],
      p_type          => 'stock_transfer_in',
      p_severity      => 'info',
      p_title         => 'وصلت بضاعة لتحويل مخزون',
      p_body          => 'مفيش مندوب مرتبط بالمخزن المستقبِل — راجع المخزن لتأكيد الاستلام.',
      p_route         => 'inventory',
      p_entity_id     => v_ref,
      p_dedupe_prefix => v_key
    );
  end if;

  return new;
exception
  when others then
    -- إشعار ما يفشّلش تسجيل حركة المخزون أبداً.
    return new;
end;
$function$;

comment on function public.notify_stock_transfer_in() is
  'Trigger on stock_movements: notifies the receiving warehouse''s active reps '
  '(sales_reps.warehouse_id) once per transfer, falling back to '
  'owner/manager/inventory_clerk when no rep is linked. Only transfer_in rows '
  'fire, so the two legs of a transfer never send two notifications.';

revoke all on function public.notify_stock_transfer_in() from public;
revoke all on function public.notify_stock_transfer_in() from anon;
revoke all on function public.notify_stock_transfer_in() from authenticated;

drop trigger if exists trg_notify_stock_transfer_in on public.stock_movements;
create trigger trg_notify_stock_transfer_in
  after insert on public.stock_movements
  for each row
  execute function public.notify_stock_transfer_in();

commit;
