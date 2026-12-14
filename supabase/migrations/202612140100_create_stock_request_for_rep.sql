-- 202612140100_create_stock_request_for_rep.sql

begin;

-- إنشاء طلب توريد من حسابي للمالك/المدير، بنفس الدالة اللي تطبيق المندوب
-- بيستخدمها.
--
-- قبل كده: `create_stock_request(p_company_id, p_items)` بتجيب المندوب من
-- `auth.uid()` بس. المالك مش مندوب، فما كانش يقدر يعمل طلب لحد.
--
-- بعد كده: بارامتر تالت **اختياري** `p_sales_rep_id`.
--   * من غيره → نفس السلوك بالحرف (المندوب من الجلسة). تطبيق المندوب ما
--     بيتغيرش فيه سطر.
--   * بيه → لازم النادي يكون owner/admin/manager في نفس الشركة، والمندوب
--     نشط وفي نفس الشركة.
--
-- الجسم الأصلي من `pg_get_functiondef` على الإنتاج، والتغيير الوحيد هو
-- مصدر `v_rep_id` + فحص الصلاحية. التوقيع القديم بيتشال في نفس الملف عشان
-- ما يبقاش فيه أوفرلود يلبّس على النداءات القديمة.

-- 1) التوقيع القديم (بارامترين) بيتشال: النداء بـ2 بارامتر هيروح للتوقيع
--    الجديد لأن البارامتر التالت له default.
drop function if exists public.create_stock_request(uuid, jsonb);

-- 2) التوقيع الجديد.
create or replace function public.create_stock_request(
  p_company_id   uuid,
  p_items        jsonb,
  p_sales_rep_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $function$
declare
  v_rep_id     uuid;
  v_req_id     uuid;
  v_can_create boolean;
begin
  if p_sales_rep_id is null then
    -- نفس السلوك القديم بالحرف: المندوب هو صاحب الجلسة.
    select id
      into v_rep_id
      from sales_reps
     where user_id = auth.uid()
       and company_id = p_company_id
       and is_active = true;

    if v_rep_id is null then
      raise exception 'Not an active rep';
    end if;
  else
    -- إنشاء بالنيابة: للمالك والمدير والأدمن في نفس الشركة.
    select exists (
             select 1
               from company_members cm
              where cm.company_id = p_company_id
                and cm.user_id = auth.uid()
                and cm.role in ('owner', 'admin', 'manager')
                and coalesce(cm.is_active, true)
           )
      into v_can_create;

    -- فحص الدور + الصلاحية: `has_permission` بتحترم denied_permissions،
    -- والمالك بيرجع true تلقائي. الاتنين مع بعض عشان منع صلاحية في
    -- company_members يوقف الإنابة فعلاً.
    if not (coalesce(v_can_create, false)
            and public.has_permission(p_company_id, 'inventory.adjust')) then
      raise exception 'Not allowed to create a stock request for another rep';
    end if;

    select id
      into v_rep_id
      from sales_reps
     where id = p_sales_rep_id
       and company_id = p_company_id
       and is_active = true;

    if v_rep_id is null then
      raise exception 'Rep not found or not active';
    end if;
  end if;

  if p_items is null or jsonb_array_length(p_items) = 0 then
    raise exception 'Empty items';
  end if;

  insert into custody_stock_requests (company_id, sales_rep_id, items)
  values (p_company_id, v_rep_id, p_items)
  returning id into v_req_id;

  return jsonb_build_object('request_id', v_req_id, 'status', 'pending');
end $function$;

comment on function public.create_stock_request(uuid, jsonb, uuid) is
  'Creates a custody stock request. Without p_sales_rep_id the rep is the '
  'caller (the rep app path, unchanged). With it, the caller must be '
  'owner/admin/manager of the company and the rep must be active in it.';

-- قاعدة 075: grants صريحة بعد أي create or replace.
revoke all on function public.create_stock_request(uuid, jsonb, uuid) from public;
revoke all on function public.create_stock_request(uuid, jsonb, uuid) from anon;
grant execute on function public.create_stock_request(uuid, jsonb, uuid)
  to authenticated, service_role;

-- بعد الـdrop للتوقيع القديم، كاش الـschema ممكن يفضل شايف الدالة القديمة
-- وكل نداء من تطبيق المندوب ياخد PGRST202 لحد ما يتحدث لوحده. ده اللي حصل
-- مع create_sale_draft، فبنعمل reload هنا صراحةً.
notify pgrst, 'reload schema';

-- التحقق بعد التنفيذ:
--   select proname, pg_get_function_identity_arguments(oid) from pg_proc
--    where proname = 'create_stock_request';

commit;
