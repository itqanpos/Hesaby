-- ============================================================================
-- Migration : 202612140106_guard_live_rep_and_admin_rpcs.sql
-- Purpose   : حراس على 4 دوال حية كانت بتقرا/تكتب بيانات شركة أو مندوب تاني
--             من غير تحقق كافي.
--
--   1) get_rep_sales            — مبيعات مندوب: المندوب نفسه بس، أو
--      owner/admin/manager. مندوب ما يقراش مبيعات زميله (عمولات وعملاء
--      وأسعار مكشوفة).
--   2) get_rep_sale_detail      — تفاصيل فاتورة: صاحب الفاتورة أو
--      owner/admin/manager.
--   3) admin_approve_stock_request (النسخة التنائية) — بتتشال بالكامل: صفر
--      نداءات، ومفيش أي عميل بيستخدمها، والنسخة التلاتية المحمية هي المستخدمة.
--   5) admin_role_of          — حد يشوف رتبته هو، أو أدمن المنصة. غير كده 42501.
--   6) admin_mfa_state        — `exempt_emails` بتغيب من الـjsonb لغير أدمن
--      المنصة (باقي الحقول زي ما هي لأنها بتتكلم عن المُنادي نفسه).
--   4) next_purchase_invoice_number — عضوية الشركة.
--
-- الأجسام منقولة من baseline الإنتاج بالحرف، والتغيير بلوك حارس في الأول —
-- مفيش أي تغيير في منطق الاستعلام أو المخرجات.
--
-- آمنة تتكرر.
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) get_rep_sales
-- ---------------------------------------------------------------------------
-- الدالة كانت LANGUAGE sql، ومفيش فيها مكان لحارس بيرمي استثناء، فبقت plpgsql
-- بنفس التوقيع ونفس أعمدة الإرجاع ونفس الترتيب.
--
-- العزل: المندوب بيقرا مبيعاته هو بس. اللي بيشوف كل المندوبين هو
-- owner/admin/manager — مش أي عضو شركة (كاشير مثلاً مايشوفش عمولات مندوب).
--
-- ملاحظة مهمة على الشرط: `current_sales_rep_id` بترجّع null لو المستخدم مش
-- مندوب، و`null = p_sales_rep_id` بتطلع null، و`not (false or null)` بتطلع
-- null — و`if null then` مش بيرمي. عشان كده المقارنة ملفوفة في coalesce(...,
-- false)، وإلا الحارس كان بيعدّي بالظبط للحالة اللي بتحمي منها.

create or replace function public.get_rep_sales(
  p_company_id uuid,
  p_sales_rep_id uuid,
  p_from_date timestamptz default null,
  p_to_date timestamptz default null,
  p_search text default null,
  p_limit integer default 100
)
returns table (
  id uuid,
  invoice_number text,
  customer_id uuid,
  customer_name text,
  sale_date timestamptz,
  subtotal numeric,
  discount numeric,
  total numeric,
  paid_amount numeric,
  payment_status text,
  status text,
  item_count integer,
  confirmed_at timestamptz
)
language plpgsql
stable
security definer
set search_path = public
as $function$
begin
  if not (coalesce(public.current_sales_rep_id(p_company_id) = p_sales_rep_id,
                   false)
          or public.has_company_role(p_company_id,
                                     array['owner','admin','manager'])) then
    raise exception 'الوصول لمبيعات المندوب ده مش مسموح لحسابك.'
      using errcode = '42501';
  end if;

  return query
    select
      s.id,
      s.invoice_number,
      s.customer_id,
      coalesce(c.name, 'عميل نقدي'),
      s.sale_date,
      coalesce(s.subtotal, 0),
      coalesce(s.discount, 0),
      coalesce(s.total, 0),
      coalesce(s.paid_amount, 0),
      s.payment_status,
      s.status,
      coalesce((select count(*) from sale_items si where si.sale_id = s.id), 0)::integer,
      s.confirmed_at
    from sales s
    left join customers c on c.id = s.customer_id
    where s.company_id = p_company_id
      and s.sales_rep_id = p_sales_rep_id
      and s.status <> 'draft'
      and (p_from_date is null or s.sale_date >= p_from_date)
      and (p_to_date is null or s.sale_date <= p_to_date)
      and (
        p_search is null or p_search = ''
        or s.invoice_number ilike '%' || p_search || '%'
        or coalesce(c.name, '') ilike '%' || p_search || '%'
      )
    order by s.sale_date desc
    limit p_limit;
end;
$function$;

-- ---------------------------------------------------------------------------
-- 2) get_rep_sale_detail
-- ---------------------------------------------------------------------------

create or replace function public.get_rep_sale_detail(
  p_sale_id uuid,
  p_company_id uuid
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $function$
declare
  v_result jsonb;
  v_rep_id uuid;
begin
  -- الأول: الفاتورة دي في الشركة دي؟ لو لأ، بنرجّع null زي ما كانت بتعمل
  -- بالظبط (مفيش تسريب ومفيش تغيير في السلوك).
  select s.sales_rep_id
    into v_rep_id
    from public.sales s
   where s.id = p_sale_id
     and s.company_id = p_company_id;
  if not found then
    return null;
  end if;

  -- وبعدين: صاحب الفاتورة أو owner/admin/manager. فاتورة من غير مندوب
  -- (بيعة من الإدارة) مالهاش صاحب، فبتتقفل على الإدارة.
  if not (public.has_company_role(p_company_id,
                                  array['owner','admin','manager'])
          or coalesce(public.current_sales_rep_id(p_company_id) = v_rep_id,
                      false)) then
    raise exception 'الوصول لتفاصيل الفاتورة دي مش مسموح لحسابك.'
      using errcode = '42501';
  end if;

  select jsonb_build_object(
    'id', s.id,
    'invoice_number', s.invoice_number,
    'customer_id', s.customer_id,
    'customer_name', coalesce(c.name, 'عميل نقدي'),
    'customer_phone', c.phone,
    'sale_date', s.sale_date,
    'status', s.status,
    'payment_status', s.payment_status,
    'subtotal', s.subtotal,
    'discount', s.discount,
    'tax_amount', s.tax_amount,
    'total', s.total,
    'paid_amount', s.paid_amount,
    'notes', s.notes,
    'confirmed_at', s.confirmed_at,
    'items', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', si.id,
        'product_id', si.product_id,
        'product_name', coalesce(p.name, 'منتج محذوف'),
        'unit_id', si.unit_id,
        'unit_name', coalesce(u.name, 'قطعة'),
        'quantity', si.quantity,
        'unit_price', si.unit_price,
        'line_total', si.line_total
      ) order by si.id)
      from sale_items si
      left join products p on p.id = si.product_id
      left join units u on u.id = si.unit_id
      where si.sale_id = s.id
    ), '[]'::jsonb)
  ) into v_result
  from sales s
  left join customers c on c.id = s.customer_id
  where s.id = p_sale_id and s.company_id = p_company_id;

  return v_result;
end;
$function$;

-- ---------------------------------------------------------------------------
-- 3) admin_approve_stock_request — النسخة التنائية بتتشال
-- ---------------------------------------------------------------------------
-- النسخة التلاتية (p_company_id, p_request_id, p_admin_notes) هي اللي التطبيق
-- بيناديها وفيها فحص الدور أصلًا. التنائية (p_request_id, p_admin_notes) صفر
-- نداءات، وبتوافق على أي طلب بمجرد معرفة الـid — فبتتشال بدل ما تتحمي: كود ميت
-- مكشوف ما يستاهلش يفضل موجود.

drop function if exists public.admin_approve_stock_request(uuid, text);

-- ---------------------------------------------------------------------------
-- 4) next_purchase_invoice_number
-- ---------------------------------------------------------------------------

create or replace function public.next_purchase_invoice_number(p_company_id uuid)
returns text
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_year integer;
  v_next integer;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'الوصول لترقيم فواتير المشتريات مش مسموح لحسابك.'
      using errcode = '42501';
  end if;

  v_year := extract(year from now())::integer;

  insert into public.company_invoice_counters (
    company_id,
    year,
    last_purchase_number
  )
  values (p_company_id, v_year, 1)
  on conflict (company_id, year) do update
    set last_purchase_number =
          public.company_invoice_counters.last_purchase_number + 1,
        updated_at = now()
  returning last_purchase_number into v_next;

  return format('PUR-%s-%s', v_year, lpad(v_next::text, 4, '0'));
end;
$function$;

-- ---------------------------------------------------------------------------
-- 5) admin_role_of
-- ---------------------------------------------------------------------------
-- الجسم من القاعدة بالحرف (LANGUAGE sql كان):
--   select s.role_id from public.admin_staff s
--    where s.user_id = p_user and s.is_active limit 1;
-- اتحوّل plpgsql عشان الحارس، بنفس الـreturns ونفس الـDEFAULT
-- (p_user uuid default auth.uid()) ونفس search_path.
--
-- استثناء `auth.uid() is null` ده للـSQL Editor وservice_role بس: `anon`
-- مسحوب منه EXECUTE تحت في نفس الملف، والطلب المجهول uid بتاعه null — لولا
-- السحب ده كان أي حد من غير تسجيل دخول يقدر يسأل عن رتبة أي مستخدم.

create or replace function public.admin_role_of(p_user uuid default auth.uid())
returns text
language plpgsql
stable
security definer
set search_path = public, auth
as $function$
begin
  if not (auth.uid() is null
          or coalesce(p_user = auth.uid(), false)
          or public.is_platform_admin()) then
    raise exception 'مش مسموحلك تشوف رتبة حساب تاني.'
      using errcode = '42501';
  end if;

  return (
    select s.role_id
      from public.admin_staff s
     where s.user_id = p_user
       and s.is_active
     limit 1
  );
end;
$function$;

-- ---------------------------------------------------------------------------
-- 6) admin_mfa_state
-- ---------------------------------------------------------------------------
-- الجسم من القاعدة بالحرف (LANGUAGE plpgsql, STABLE, search_path=public, auth):
--   jsonb_build_object('enforced', admin_mfa_required(), 'exempt',
--   admin_mfa_exempt(), 'aal', admin_aal(), 'exempt_emails', coalesce(
--   (select value from platform_settings where key='security.mfa_exempt_emails'),
--   '[]'::jsonb))
--
-- التغيير الوحيد: `exempt_emails` (قايمة إيميلات إدارة المنصة) بتتضاف **بس**
-- لأدمن المنصة، وبتغيب خالص لغير كده — مش null — عشان الشاشة اللي بتقرا
-- الحقل ما تتكسرش. باقي الحقول زي ما هي لأنها بتتكلم عن المُنادي نفسه.
-- ملاحظة: الدالة اللي بترجّع مستوى التحقق اسمها `public.admin_aal()` — مش
-- `admin_mfa_aal` (اللي مش موجودة أصلًا).

create or replace function public.admin_mfa_state()
returns jsonb
language plpgsql
stable
security definer
set search_path = public, auth
as $function$
declare
  v_state jsonb;
begin
  v_state := jsonb_build_object(
    'enforced', public.admin_mfa_required(),
    'exempt', public.admin_mfa_exempt(),
    'aal', public.admin_aal()
  );

  if public.is_platform_admin() then
    v_state := v_state || jsonb_build_object(
      'exempt_emails',
      coalesce(
        (select value
           from public.platform_settings
          where key = 'security.mfa_exempt_emails'),
        '[]'::jsonb
      )
    );
  end if;

  return v_state;
end;
$function$;

-- ---------------------------------------------------------------------------
-- 7) إعادة المنح بعد كل create or replace (تريجر 075)
-- ---------------------------------------------------------------------------

revoke all on function public.get_rep_sales(uuid, uuid, timestamptz, timestamptz, text, integer)
  from public, anon;
grant execute on function public.get_rep_sales(uuid, uuid, timestamptz, timestamptz, text, integer)
  to authenticated;

revoke all on function public.get_rep_sale_detail(uuid, uuid) from public, anon;
grant execute on function public.get_rep_sale_detail(uuid, uuid) to authenticated;

revoke all on function public.next_purchase_invoice_number(uuid) from public, anon;
grant execute on function public.next_purchase_invoice_number(uuid) to authenticated;

revoke all on function public.admin_role_of(uuid) from public, anon;
grant execute on function public.admin_role_of(uuid) to authenticated;

revoke all on function public.admin_mfa_state() from public, anon;
grant execute on function public.admin_mfa_state() to authenticated;

-- ---------------------------------------------------------------------------
-- 8) تحقق مضاد: التوقيعات ما اتغيرتش، والحراس موجودين، والمنح لسه مكانها
-- ---------------------------------------------------------------------------

do $$
declare
  v_oid oid;
  v_def text;
  v_sig text;
begin
  foreach v_sig in array array[
    'public.get_rep_sales(uuid,uuid,timestamptz,timestamptz,text,integer)',
    'public.get_rep_sale_detail(uuid,uuid)',
    'public.next_purchase_invoice_number(uuid)',
    'public.admin_role_of(uuid)',
    'public.admin_mfa_state()'
  ] loop
    -- لو التوقيع اتغيّر، الـcast ده نفسه بيفشل: الدالة مش موجودة بالشكل ده.
    v_oid := v_sig::regprocedure;

    if not has_function_privilege('authenticated', v_oid, 'EXECUTE') then
      raise exception 'authenticated lost EXECUTE on %', v_sig;
    end if;

    v_def := pg_get_functiondef(v_oid);
    if position('42501' in v_def) = 0 then
      raise exception '% has no 42501 guard', v_sig;
    end if;
  end loop;

  -- الحراس: null-safe + عزل المندوبين (دور إداري أو صاحب المندوب).
  v_def := pg_get_functiondef(
    'public.get_rep_sales(uuid,uuid,timestamptz,timestamptz,text,integer)'::regprocedure);
  if position('coalesce' in lower(v_def)) = 0 then
    raise exception 'get_rep_sales guard is not null-safe';
  end if;
  if position('has_company_role' in v_def) = 0
     or position('current_sales_rep_id' in v_def) = 0 then
    raise exception 'get_rep_sales has no rep-isolation guard';
  end if;

  v_def := pg_get_functiondef('public.get_rep_sale_detail(uuid,uuid)'::regprocedure);
  if position('coalesce' in lower(v_def)) = 0 then
    raise exception 'get_rep_sale_detail guard is not null-safe';
  end if;
  if position('has_company_role' in v_def) = 0
     or position('current_sales_rep_id' in v_def) = 0 then
    raise exception 'get_rep_sale_detail has no rep-isolation guard';
  end if;

  -- التنائية اتشالت خلاص.
  if to_regprocedure('public.admin_approve_stock_request(uuid,text)') is not null then
    raise exception 'two-arg admin_approve_stock_request is still there';
  end if;

  -- والتلاتية (المحمية) ما اتلمستش ولسه عليها EXECUTE.
  if not has_function_privilege('authenticated',
       'public.admin_approve_stock_request(uuid,uuid,text)'::regprocedure, 'EXECUTE') then
    raise exception 'authenticated lost EXECUTE on three-arg admin_approve_stock_request';
  end if;
  v_def := pg_get_functiondef(
    'public.admin_approve_stock_request(uuid,uuid,text)'::regprocedure);
  if position('has_company_role' in v_def) = 0 then
    raise exception 'three-arg admin_approve_stock_request lost its role check';
  end if;

  -- admin_role_of: الـDEFAULT ما اتغيّرش، والحارس موجود، وanon ممنوع.
  if position('auth.uid()' in
       pg_get_function_arguments('public.admin_role_of(uuid)'::regprocedure)) = 0 then
    raise exception 'admin_role_of lost its auth.uid() default';
  end if;
  if has_function_privilege('anon',
       'public.admin_role_of(uuid)'::regprocedure, 'EXECUTE') then
    raise exception 'anon must not execute admin_role_of';
  end if;

  -- admin_mfa_state: الفلتر موجود، وبتنادي admin_aal (مش admin_mfa_aal)،
  -- وanon ممنوع.
  v_def := pg_get_functiondef('public.admin_mfa_state()'::regprocedure);
  if position('is_platform_admin' in v_def) = 0 then
    raise exception 'admin_mfa_state does not filter exempt_emails';
  end if;
  if position('public.admin_aal()' in v_def) = 0 then
    raise exception 'admin_mfa_state does not call public.admin_aal()';
  end if;
  if position('admin_mfa_aal' in v_def) > 0 then
    raise exception 'admin_mfa_state still calls the missing admin_mfa_aal()';
  end if;
  if has_function_privilege('anon',
       'public.admin_mfa_state()'::regprocedure, 'EXECUTE') then
    raise exception 'anon must not execute admin_mfa_state';
  end if;

  raise notice 'rep and admin RPC guards ready';
end $$;

notify pgrst, 'reload schema';

commit;
