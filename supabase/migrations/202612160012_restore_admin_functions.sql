-- ============================================================================
-- 202612160012_restore_admin_functions.sql
--
-- سطح الإدارة كامل: 78 دالة `admin_*` / `require_admin_*` موجودة على الإنتاج
-- ومش موجودة في `supabase/migrations`. منهم 27 بتكتب بيانات (insert/update/
-- delete) و51 قراءة بس.
--
-- المصدر: تفريغ `pg_get_functiondef` الحي (16 ديسمبر 2026)، منقول بايت ببايت.
-- الترتيب داخل الملف: الدوال اللي بتتنادى من دالة تانية بتتأخر عن اللي بتناديها
-- (مهم لدوال `LANGUAGE sql` اللي Postgres بيتحقق من جسمها وقت الإنشاء).
--
-- اعتماديات لازم تتأكد قبل التشغيل:
--   * جداول `admin_*` (admin_staff، admin_trusted_devices، admin_session_elevations،
--     admin_role_permissions، ...) — موجودة في 202612130001_baseline_platform_tables ✓
--   * أعمدة ناقصة من الريبو زي `companies.max_users` — شوف بند مقارنة الأعمدة.
--   * `require_admin_permission` نفسها جوه الملف (الدوال التانية بتناديها).
--
-- الصلاحيات: مسحوبة من public و anon، وممنوحة لـauthenticated و service_role.
-- سطح الإدارة بيتنادى من تطبيق الأدمن بعد تسجيل دخول، مش من anon.
--
-- التشغيل: مرجعي — محمد / الـDB agent هو اللي بينفذ.
-- ============================================================================


begin;

-- admin_aal()
CREATE OR REPLACE FUNCTION public.admin_aal()
 RETURNS text
 LANGUAGE sql
 STABLE
AS $function$
  select coalesce(nullif(current_setting('request.jwt.claims', true)::json ->> 'aal', ''), 'aal1');
$function$;
revoke all on function public.admin_aal() from public, anon;
grant execute on function public.admin_aal() to authenticated, service_role;

-- admin_app_config_set(boolean, text, text, boolean, text, jsonb, text)
CREATE OR REPLACE FUNCTION public.admin_app_config_set(p_maintenance_mode boolean DEFAULT NULL::boolean, p_maintenance_message text DEFAULT NULL::text, p_announcement_text text DEFAULT NULL::text, p_announcement_visible boolean DEFAULT NULL::boolean, p_announcement_severity text DEFAULT NULL::text, p_feature_flags jsonb DEFAULT NULL::jsonb, p_reason text DEFAULT NULL::text)
 RETURNS app_config
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_before public.app_config;
  v_after  public.app_config;
begin
  perform public.require_admin_permission('settings.write');

  select * into v_before from public.app_config order by updated_at desc limit 1;
  if v_before.id is null then
    raise exception 'app_config row not found' using errcode = 'P0002';
  end if;

  update public.app_config
     set maintenance_mode     = coalesce(p_maintenance_mode, maintenance_mode),
         maintenance_message  = coalesce(p_maintenance_message, maintenance_message),
         announcement_text    = coalesce(p_announcement_text, announcement_text),
         announcement_visible = coalesce(p_announcement_visible, announcement_visible),
         announcement_severity = coalesce(p_announcement_severity, announcement_severity),
         feature_flags        = coalesce(p_feature_flags, feature_flags),
         updated_at           = now(),
         updated_by           = auth.uid()
   where id = v_before.id
  returning * into v_after;

  perform public.admin_audit(
    p_action       => 'settings.app_config',
    p_entity_type  => 'app_config',
    p_entity_id    => null,
    p_entity_label => 'app_config',
    p_reason       => p_reason,
    p_before       => to_jsonb(v_before),
    p_after        => to_jsonb(v_after)
  );

  return v_after;
end;
$function$;
revoke all on function public.admin_app_config_set(boolean, text, text, boolean, text, jsonb, text) from public, anon;
grant execute on function public.admin_app_config_set(boolean, text, text, boolean, text, jsonb, text) to authenticated, service_role;

-- admin_approve_stock_request(uuid, uuid, text)
CREATE OR REPLACE FUNCTION public.admin_approve_stock_request(p_company_id uuid, p_request_id uuid, p_admin_notes text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_req record;
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then raise exception 'Permission denied'; end if;

  select * into v_req from custody_stock_requests where id = p_request_id and company_id = p_company_id;
  if v_req is null then raise exception 'Request not found'; end if;
  if v_req.status != 'pending' then raise exception 'Request already processed'; end if;

  perform public.custody_transfer_stock(p_company_id, v_req.sales_rep_id, 'assign', v_req.items, 'Approved: ' || p_request_id);

  update custody_stock_requests set status = 'approved', admin_notes = p_admin_notes, updated_at = now() where id = p_request_id;
  return jsonb_build_object('status', 'approved');
end $function$;
revoke all on function public.admin_approve_stock_request(uuid, uuid, text) from public, anon;
grant execute on function public.admin_approve_stock_request(uuid, uuid, text) to authenticated, service_role;

-- admin_audit(text, text, uuid, text, text, jsonb, jsonb, jsonb)
CREATE OR REPLACE FUNCTION public.admin_audit(p_action text, p_entity_type text, p_entity_id uuid, p_entity_label text DEFAULT NULL::text, p_reason text DEFAULT NULL::text, p_before jsonb DEFAULT NULL::jsonb, p_after jsonb DEFAULT NULL::jsonb, p_metadata jsonb DEFAULT NULL::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_id       uuid;
  v_actor    uuid := auth.uid();
  v_email    text;
  v_kind     text := case
                       when coalesce(current_setting('app.actor_kind', true), '') = 'automation'
                         then 'automation'
                       else 'human'
                     end;
  v_approved text := nullif(current_setting('app.approved_by_email', true), '');
begin
  if v_actor is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if not public.is_admin() then
    raise exception 'admin only' using errcode = '42501';
  end if;

  select u.email into v_email from auth.users u where u.id = v_actor;

  insert into public.audit_logs (
    actor_user_id, actor_email, actor_kind, approved_by_email, action,
    entity_type, entity_id, entity_label, reason,
    before_state, after_state, metadata,
    ip_address, session_id, user_agent
  ) values (
    v_actor, v_email, v_kind, v_approved, p_action,
    p_entity_type, p_entity_id, p_entity_label, p_reason,
    p_before, p_after, p_metadata,
    public.request_header('x-forwarded-for')::inet,
    public.request_header('x-session-id'),
    public.request_header('user-agent')
  )
  returning id into v_id;

  return v_id;
end;
$function$;
revoke all on function public.admin_audit(text, text, uuid, text, text, jsonb, jsonb, jsonb) from public, anon;
grant execute on function public.admin_audit(text, text, uuid, text, text, jsonb, jsonb, jsonb) to authenticated, service_role;

-- admin_audit_logs(text, text, text, integer, integer)
CREATE OR REPLACE FUNCTION public.admin_audit_logs(p_action_prefix text DEFAULT NULL::text, p_entity_type text DEFAULT NULL::text, p_search text DEFAULT NULL::text, p_limit integer DEFAULT 100, p_offset integer DEFAULT 0)
 RETURNS TABLE(id uuid, created_at timestamp with time zone, actor_user_id uuid, actor_email text, actor_kind text, approved_by_email text, action text, entity_type text, entity_id uuid, entity_label text, reason text, before_state jsonb, after_state jsonb, metadata jsonb, ip_address inet, session_id text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  perform public.require_admin_permission('audit.read');

  return query
  select al.id, al.created_at, al.actor_user_id, al.actor_email,
         al.actor_kind, al.approved_by_email,
         al.action, al.entity_type, al.entity_id, al.entity_label, al.reason,
         al.before_state, al.after_state, al.metadata,
         al.ip_address, al.session_id
    from public.audit_logs al
   where (p_action_prefix is null or al.action like p_action_prefix || '%')
     and (p_entity_type is null or al.entity_type = p_entity_type)
     and (p_search is null or length(trim(p_search)) = 0
          or al.entity_label ilike '%' || p_search || '%'
          or al.actor_email ilike '%' || p_search || '%'
          or al.reason ilike '%' || p_search || '%')
   order by al.created_at desc
   limit greatest(1, least(coalesce(p_limit, 100), 500))
  offset greatest(0, coalesce(p_offset, 0));
end;
$function$;
revoke all on function public.admin_audit_logs(text, text, text, integer, integer) from public, anon;
grant execute on function public.admin_audit_logs(text, text, text, integer, integer) to authenticated, service_role;

-- admin_block_device(uuid, boolean, text)
CREATE OR REPLACE FUNCTION public.admin_block_device(p_device_id uuid, p_block boolean, p_reason text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_actor  uuid := auth.uid();
  v_before jsonb;
  v_after  jsonb;
  v_email  text;
begin
  perform public.require_admin_permission('devices.write');

  if p_block and (p_reason is null or length(trim(p_reason)) = 0) then
    raise exception 'سبب الحجب مطلوب' using errcode = '22023';
  end if;

  select to_jsonb(d.*) into v_before from public.user_devices d where d.id = p_device_id;
  if v_before is null then
    raise exception 'device not found' using errcode = 'P0002';
  end if;

  update public.user_devices
     set is_blocked     = p_block,
         blocked_at     = case when p_block then now() else null end,
         blocked_by     = case when p_block then v_actor else null end,
         blocked_reason = case when p_block then p_reason else null end
   where id = p_device_id
  returning to_jsonb(user_devices.*) into v_after;

  select u.email into v_email from auth.users u where u.id = (v_before->>'user_id')::uuid;

  perform public.admin_audit(
    p_action       => case when p_block then 'device.block' else 'device.unblock' end,
    p_entity_type  => 'device',
    p_entity_id    => p_device_id,
    p_entity_label => v_email,
    p_reason       => p_reason,
    p_before       => v_before,
    p_after        => v_after
  );
end;
$function$;
revoke all on function public.admin_block_device(uuid, boolean, text) from public, anon;
grant execute on function public.admin_block_device(uuid, boolean, text) to authenticated, service_role;

-- admin_campaign_send(text, text, text, uuid[], uuid[], text, text, text)
CREATE OR REPLACE FUNCTION public.admin_campaign_send(p_title text, p_body text, p_audience text DEFAULT 'all'::text, p_company_ids uuid[] DEFAULT NULL::uuid[], p_user_ids uuid[] DEFAULT NULL::uuid[], p_type text DEFAULT 'platform'::text, p_severity text DEFAULT 'info'::text, p_route text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_actor    uuid := auth.uid();
  v_campaign uuid;
  v_row      record;
  v_count    int := 0;
begin
  perform public.require_admin_permission('notifications.send');

  if p_title is null or p_body is null or length(trim(p_title)) = 0 or length(trim(p_body)) = 0 then
    raise exception 'العنوان والنص مطلوبان' using errcode = '22023';
  end if;
  if p_audience not in ('all', 'companies', 'users') then
    raise exception 'جمهور غير معروف: %', p_audience using errcode = '22023';
  end if;
  if p_audience = 'companies' and (p_company_ids is null or array_length(p_company_ids, 1) is null) then
    raise exception 'اختر شركة واحدة على الأقل' using errcode = '22023';
  end if;
  if p_audience = 'users' and (p_user_ids is null or array_length(p_user_ids, 1) is null) then
    raise exception 'اختر مستخدمًا واحدًا على الأقل' using errcode = '22023';
  end if;

  insert into public.notification_campaigns (
    title, body, audience, company_ids, user_ids, type, severity, route, status, created_by, sent_at
  ) values (
    p_title, p_body, p_audience, p_company_ids, p_user_ids,
    p_type, p_severity, p_route, 'sent', v_actor, now()
  )
  returning id into v_campaign;

  if p_audience = 'all' then
    for v_row in select id from public.companies where not coalesce(is_suspended, false) loop
      begin
        perform public.notify_company(
          p_company_id => v_row.id, p_type => p_type, p_severity => p_severity,
          p_title => p_title, p_body => p_body, p_route => p_route,
          p_entity_id => v_campaign, p_dedupe_key => 'campaign:' || v_campaign::text
        );
        insert into public.notification_deliveries (campaign_id, company_id, status)
        values (v_campaign, v_row.id, 'sent');
        v_count := v_count + 1;
      exception when others then
        insert into public.notification_deliveries (campaign_id, company_id, status, error)
        values (v_campaign, v_row.id, 'failed', sqlerrm);
      end;
    end loop;

  elsif p_audience = 'companies' then
    for v_row in select unnest(p_company_ids) as id loop
      begin
        perform public.notify_company(
          p_company_id => v_row.id, p_type => p_type, p_severity => p_severity,
          p_title => p_title, p_body => p_body, p_route => p_route,
          p_entity_id => v_campaign, p_dedupe_key => 'campaign:' || v_campaign::text
        );
        insert into public.notification_deliveries (campaign_id, company_id, status)
        values (v_campaign, v_row.id, 'sent');
        v_count := v_count + 1;
      exception when others then
        insert into public.notification_deliveries (campaign_id, company_id, status, error)
        values (v_campaign, v_row.id, 'failed', sqlerrm);
      end;
    end loop;

  else
    for v_row in select unnest(p_user_ids) as id loop
      begin
        perform public.notify_user(
          p_company_id => null, p_user_id => v_row.id, p_type => p_type, p_severity => p_severity,
          p_title => p_title, p_body => p_body, p_route => p_route,
          p_entity_id => v_campaign, p_dedupe_key => 'campaign:' || v_campaign::text
        );
        insert into public.notification_deliveries (campaign_id, user_id, status)
        values (v_campaign, v_row.id, 'sent');
        v_count := v_count + 1;
      exception when others then
        insert into public.notification_deliveries (campaign_id, user_id, status, error)
        values (v_campaign, v_row.id, 'failed', sqlerrm);
      end;
    end loop;
  end if;

  perform public.admin_audit(
    p_action       => 'notifications.campaign_send',
    p_entity_type  => 'notification_campaign',
    p_entity_id    => v_campaign,
    p_entity_label => p_title,
    p_reason       => null,
    p_after        => jsonb_build_object('audience', p_audience, 'delivered', v_count)
  );

  return v_campaign;
end;
$function$;
revoke all on function public.admin_campaign_send(text, text, text, uuid[], uuid[], text, text, text) from public, anon;
grant execute on function public.admin_campaign_send(text, text, text, uuid[], uuid[], text, text, text) to authenticated, service_role;

-- admin_companies_over_limit()
CREATE OR REPLACE FUNCTION public.admin_companies_over_limit()
 RETURNS TABLE(company_id uuid, company_name text, exceeded text, usage jsonb, limits jsonb)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  r record;
  s jsonb;
begin
  perform public.require_admin_permission('companies.read');

  for r in select id from public.companies where not is_suspended loop
    s := public.company_limit_status(r.id);
    if (s->>'over_limit')::boolean then
      company_id   := r.id;
      company_name := s->>'company_name';
      exceeded     := array_to_string(array(select jsonb_array_elements_text(s->'exceeded')), ',');
      usage        := s->'usage';
      limits       := s->'limits';
      return next;
    end if;
  end loop;
end;
$function$;
revoke all on function public.admin_companies_over_limit() from public, anon;
grant execute on function public.admin_companies_over_limit() to authenticated, service_role;

-- admin_company_archive(uuid, boolean, text)
CREATE OR REPLACE FUNCTION public.admin_company_archive(p_company_id uuid, p_archive boolean, p_reason text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_before jsonb;
  v_after  jsonb;
  v_name   text;
begin
  perform public.require_admin_permission('companies.write');

  if p_archive and (p_reason is null or length(trim(p_reason)) = 0) then
    raise exception 'سبب الأرشفة مطلوب' using errcode = '22023';
  end if;

  select to_jsonb(c.*), c.name into v_before, v_name
    from public.companies c where c.id = p_company_id;
  if v_before is null then
    raise exception 'company not found' using errcode = 'P0002';
  end if;

  update public.companies
     set archived_at    = case when p_archive then now() else null end,
         archive_reason = case when p_archive then p_reason else null end,
         updated_at     = now()
   where id = p_company_id
  returning to_jsonb(companies.*) into v_after;

  perform public.admin_audit(
    p_action       => case when p_archive then 'company.archive' else 'company.unarchive' end,
    p_entity_type  => 'company',
    p_entity_id    => p_company_id,
    p_entity_label => v_name,
    p_reason       => p_reason,
    p_before       => v_before,
    p_after        => v_after
  );
end;
$function$;
revoke all on function public.admin_company_archive(uuid, boolean, text) from public, anon;
grant execute on function public.admin_company_archive(uuid, boolean, text) to authenticated, service_role;

-- admin_company_assign_plan(uuid, uuid, text)
CREATE OR REPLACE FUNCTION public.admin_company_assign_plan(p_company_id uuid, p_plan_row_id uuid, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_plan    public.subscription_plans;
  v_before  jsonb;
  v_after   jsonb;
begin
  perform public.require_admin_permission('subscriptions.write');
  if p_reason is null or btrim(p_reason) = '' then
    raise exception 'reason_required' using errcode = '22023';
  end if;
  select * into v_plan from public.subscription_plans where id = p_plan_row_id;
  if not found then
    raise exception 'plan_not_found' using errcode = 'P0002';
  end if;
  if not v_plan.is_active then
    raise exception 'plan_inactive' using errcode = '22023';
  end if;
  select jsonb_build_object(
           'plan_id', plan_id,
           'max_users', max_users,
           'max_branches', max_branches,
           'max_products', max_products,
           'max_invoices_month', max_invoices_month,
           'max_reps', max_reps,
           'max_devices', max_devices,
           'name', name)
    into v_before
    from public.companies where id = p_company_id;
  if v_before is null then
    raise exception 'company_not_found' using errcode = 'P0002';
  end if;
  update public.companies
     set plan_id            = v_plan.tier,
         max_users          = v_plan.max_users,
         max_branches       = v_plan.max_branches,
         max_products       = v_plan.max_products,
         max_invoices_month = v_plan.max_invoices_month,
         max_reps           = v_plan.max_reps,
         max_devices        = v_plan.max_devices,
         updated_at         = now()
   where id = p_company_id
  returning jsonb_build_object(
              'plan_id', plan_id,
              'max_users', max_users,
              'max_branches', max_branches,
              'max_products', max_products,
              'max_invoices_month', max_invoices_month,
              'max_reps', max_reps,
              'max_devices', max_devices,
              'name', name)
    into v_after;
  perform public.admin_audit(
    p_action       => 'company.plan_assigned',
    p_entity_type  => 'company',
    p_entity_id    => p_company_id,
    p_entity_label => v_after->>'name',
    p_reason       => btrim(p_reason),
    p_before       => v_before,
    p_after        => v_after,
    p_metadata     => jsonb_build_object(
      'plan_row_id', v_plan.id,
      'plan_label', v_plan.label,
      'plan_tier', v_plan.tier,
      'plan_price', v_plan.price,
      'plan_duration_days', v_plan.duration_days,
      'snapshot', true
    )
  );
  return jsonb_build_object(
    'ok', true,
    'plan_name', v_plan.name,
    'plan_label', v_plan.label,
    'limits', v_after
  );
end;
$function$;
revoke all on function public.admin_company_assign_plan(uuid, uuid, text) from public, anon;
grant execute on function public.admin_company_assign_plan(uuid, uuid, text) to authenticated, service_role;

-- admin_company_detail(uuid)
CREATE OR REPLACE FUNCTION public.admin_company_detail(p_company_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_company jsonb;
  v_result  jsonb;
begin
  perform public.require_admin_permission('companies.read');

  select to_jsonb(c.*) into v_company from public.companies c where c.id = p_company_id;
  if v_company is null then
    raise exception 'company not found' using errcode = 'P0002';
  end if;

  select v_company || jsonb_build_object(
    'members_count',     (select count(*) from public.company_members m where m.company_id = p_company_id),
    'active_members',    (select count(*) from public.company_members m where m.company_id = p_company_id and m.is_active),
    'branches_count',    (select count(*) from public.branches b where b.company_id = p_company_id),
    'warehouses_count',  (select count(*) from public.warehouses w where w.company_id = p_company_id),
    'products_count',    (select count(*) from public.products pr where pr.company_id = p_company_id),
    'customers_count',   (select count(*) from public.customers cu where cu.company_id = p_company_id),
    'sales_count',       (select count(*) from public.sales s where s.company_id = p_company_id),
    'sales_last_30d',    (select count(*) from public.sales s where s.company_id = p_company_id and s.sale_date >= now() - interval '30 days'),
    'last_sale_at',      (select max(s.sale_date) from public.sales s where s.company_id = p_company_id),
    'purchases_count',   (select count(*) from public.purchases p where p.company_id = p_company_id),
    'reps_count',        (select count(*) from public.sales_reps r where r.company_id = p_company_id and r.is_active),
    'payments_total',    (select coalesce(sum(amount), 0) from public.subscription_payments sp where sp.company_id = p_company_id and sp.status = 'received'),
    'payments_count',    (select count(*) from public.subscription_payments sp where sp.company_id = p_company_id),
    'tickets_count',     (select count(*) from public.support_tickets t where t.company_id = p_company_id),
    'open_tickets',      (select count(*) from public.support_tickets t where t.company_id = p_company_id and coalesce(t.status, 'open') not in ('closed', 'resolved')),
    'support_grants',    (select coalesce(jsonb_agg(to_jsonb(g) order by g.granted_at desc), '[]'::jsonb)
                            from public.company_support_grants g
                           where g.company_id = p_company_id),
    'recent_audit',      (select coalesce(jsonb_agg(to_jsonb(a) order by a.created_at desc), '[]'::jsonb)
                            from (select id, created_at, actor_email, action, entity_label, reason
                                    from public.audit_logs
                                   where entity_id = p_company_id
                                   order by created_at desc
                                   limit 20) a)
  ) into v_result;

  return v_result;
end;
$function$;
revoke all on function public.admin_company_detail(uuid) from public, anon;
grant execute on function public.admin_company_detail(uuid) to authenticated, service_role;

-- admin_company_payments(uuid)
CREATE OR REPLACE FUNCTION public.admin_company_payments(p_company_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_result jsonb;
begin
  perform public.require_admin_permission('subscriptions.read');

  select coalesce(jsonb_agg(row order by created_at desc), '[]'::jsonb)
    into v_result
    from (
      select jsonb_build_object(
               'id', sp.id,
               'amount', sp.amount,
               'status', sp.status,
               'payment_method', sp.payment_method,
               'gateway_id', sp.gateway_id,
               'gateway_mode', sp.gateway_mode,
               'gateway_ref', sp.gateway_ref,
               'checkout_url', sp.checkout_url,
               'notes', sp.notes,
               'receipt_no', sp.receipt_no,
               'period_start', sp.period_start,
               'period_end', sp.period_end,
               'plan_label', p.label,
               'created_at', sp.created_at,
               'verified_at', sp.verified_at,
               'applied_at', sp.applied_at
             ) as row,
             sp.created_at
        from public.subscription_payments sp
        left join public.subscription_plans p on p.id = sp.plan_id
       where sp.company_id = p_company_id
       order by sp.created_at desc
       limit 50
    ) x;

  return v_result;
end;
$function$;
revoke all on function public.admin_company_payments(uuid) from public, anon;
grant execute on function public.admin_company_payments(uuid) to authenticated, service_role;

-- admin_company_set_limits(uuid, integer, integer, text, integer, integer, integer)
CREATE OR REPLACE FUNCTION public.admin_company_set_limits(p_company_id uuid, p_max_users integer DEFAULT NULL::integer, p_max_branches integer DEFAULT NULL::integer, p_reason text DEFAULT NULL::text, p_max_products integer DEFAULT NULL::integer, p_max_invoices_month integer DEFAULT NULL::integer, p_max_reps integer DEFAULT NULL::integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_before jsonb;
  v_after  jsonb;
begin
  perform public.require_admin_permission('companies.write');

  if p_max_users is not null and p_max_users < 1 then
    raise exception 'حد المستخدمين يجب أن يكون 1 أو أكثر' using errcode = '22023';
  end if;
  if p_max_branches is not null and p_max_branches < 1 then
    raise exception 'حد الفروع يجب أن يكون 1 أو أكثر' using errcode = '22023';
  end if;
  if (p_max_products is not null and p_max_products < 0)
     or (p_max_invoices_month is not null and p_max_invoices_month < 0)
     or (p_max_reps is not null and p_max_reps < 0) then
    raise exception 'الحدود لا تكون سالبة' using errcode = '22023';
  end if;

  select jsonb_build_object(
           'max_users', max_users, 'max_branches', max_branches,
           'max_products', max_products, 'max_invoices_month', max_invoices_month,
           'max_reps', max_reps, 'name', name)
    into v_before
    from public.companies where id = p_company_id;

  if v_before is null then
    raise exception 'company not found' using errcode = 'P0002';
  end if;

  update public.companies
     set max_users          = coalesce(p_max_users, max_users),
         max_branches       = coalesce(p_max_branches, max_branches),
         max_products       = coalesce(p_max_products, max_products),
         max_invoices_month = coalesce(p_max_invoices_month, max_invoices_month),
         max_reps           = coalesce(p_max_reps, max_reps),
         updated_at         = now()
   where id = p_company_id
  returning jsonb_build_object(
              'max_users', max_users, 'max_branches', max_branches,
              'max_products', max_products, 'max_invoices_month', max_invoices_month,
              'max_reps', max_reps, 'name', name)
    into v_after;

  perform public.admin_audit(
    p_action       => 'company.set_limits',
    p_entity_type  => 'company',
    p_entity_id    => p_company_id,
    p_entity_label => v_after->>'name',
    p_reason       => p_reason,
    p_before       => v_before,
    p_after        => v_after,
    p_metadata     => null
  );
end;
$function$;
revoke all on function public.admin_company_set_limits(uuid, integer, integer, text, integer, integer, integer) from public, anon;
grant execute on function public.admin_company_set_limits(uuid, integer, integer, text, integer, integer, integer) to authenticated, service_role;

-- admin_db_stats()
CREATE OR REPLACE FUNCTION public.admin_db_stats()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'extensions'
AS $function$
declare
  v_result jsonb;
begin
  perform public.require_admin_permission('database.read');

  select jsonb_build_object(
    'db_size', pg_size_pretty(pg_database_size(current_database())),
    'db_size_bytes', pg_database_size(current_database()),
    'connections', (select count(*) from pg_stat_activity),
    'connections_active', (select count(*) from pg_stat_activity where state = 'active'),
    'max_connections', current_setting('max_connections')::int,
    'cache_hit_ratio', (
      select case when sum(blks_hit) + sum(blks_read) = 0 then null
                  else round(100.0 * sum(blks_hit) / (sum(blks_hit) + sum(blks_read)), 2) end
        from pg_stat_database where datname = current_database()
    ),
    'tables', (
      select coalesce(jsonb_agg(row_to_json(t) order by t.total_bytes desc), '[]'::jsonb)
        from (
          select c.relname as table_name,
                 pg_total_relation_size(c.oid) as total_bytes,
                 pg_size_pretty(pg_total_relation_size(c.oid)) as total_size,
                 coalesce(s.n_live_tup, 0) as live_rows,
                 coalesce(s.seq_scan, 0) as seq_scans,
                 coalesce(s.idx_scan, 0) as idx_scans
            from pg_class c
            join pg_namespace n on n.oid = c.relnamespace
            left join pg_stat_user_tables s on s.relid = c.oid
           where n.nspname = 'public' and c.relkind = 'r'
        ) t
    ),
    'slow_queries', (
      select coalesce(jsonb_agg(row_to_json(t)), '[]'::jsonb)
        from (
          select left(query, 400) as query,
                 calls,
                 round(total_exec_time::numeric, 1) as total_ms,
                 round(mean_exec_time::numeric, 1) as mean_ms,
                 rows
            from extensions.pg_stat_statements
           where query not ilike '%pg_stat_statements%'
           order by mean_exec_time desc
           limit 15
        ) t
    )
  ) into v_result;

  return v_result;
end;
$function$;
revoke all on function public.admin_db_stats() from public, anon;
grant execute on function public.admin_db_stats() to authenticated, service_role;

-- admin_device_elevate(text)
CREATE OR REPLACE FUNCTION public.admin_device_elevate(p_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_uid   uuid := auth.uid();
  v_sid   uuid;
  v_hash  text;
  v_dev   public.admin_trusted_devices;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;
  if p_token is null or length(btrim(p_token)) < 32 then
    raise exception 'invalid_device_token' using errcode = '42501';
  end if;

  begin
    v_sid := nullif(current_setting('request.jwt.claims', true)::json ->> 'session_id', '')::uuid;
  exception when others then
    raise exception 'invalid_session' using errcode = '42501';
  end;
  if v_sid is null then
    raise exception 'invalid_session' using errcode = '42501';
  end if;

  v_hash := encode(sha256(convert_to(btrim(p_token), 'UTF8')), 'hex');

  select * into v_dev
    from public.admin_trusted_devices d
   where d.token_hash = v_hash
     and d.user_id = v_uid
     and d.revoked_at is null
     and d.expires_at > now();
  if not found then
    raise exception 'invalid_device_token' using errcode = '42501';
  end if;

  insert into public.admin_session_elevations (session_id, user_id, device_id, elevated_until)
  values (v_sid, v_uid, v_dev.id, v_dev.expires_at)
  on conflict (session_id) do update
    set user_id = excluded.user_id,
        device_id = excluded.device_id,
        elevated_until = excluded.elevated_until,
        last_seen_at = now();

  update public.admin_trusted_devices set last_used_at = now() where id = v_dev.id;

  return jsonb_build_object('ok', true, 'device_id', v_dev.id, 'elevated_until', v_dev.expires_at);
end;
$function$;
revoke all on function public.admin_device_elevate(text) from public, anon;
grant execute on function public.admin_device_elevate(text) to authenticated, service_role;

-- admin_devices_list(text, integer, integer)
CREATE OR REPLACE FUNCTION public.admin_devices_list(p_search text DEFAULT NULL::text, p_limit integer DEFAULT 100, p_offset integer DEFAULT 0)
 RETURNS TABLE(device_id uuid, user_id uuid, email text, full_name text, device_key text, platform text, app text, app_version text, first_seen_at timestamp with time zone, last_seen_at timestamp with time zone, last_ip inet, is_blocked boolean, blocked_reason text, company_names text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  perform public.require_admin_permission('devices.read');

  return query
  select d.id, d.user_id, u.email::text, p.full_name,
         d.device_key, d.platform, d.app, d.app_version,
         d.first_seen_at, d.last_seen_at, d.last_ip,
         d.is_blocked, d.blocked_reason,
         (select string_agg(c.name, '، ')
            from public.company_members m
            join public.companies c on c.id = m.company_id
           where m.user_id = d.user_id)::text
    from public.user_devices d
    join auth.users u on u.id = d.user_id
    left join public.profiles p on p.user_id = d.user_id
   where p_search is null
      or length(trim(p_search)) = 0
      or u.email ilike '%' || p_search || '%'
      or p.full_name ilike '%' || p_search || '%'
      or d.device_key ilike '%' || p_search || '%'
   order by d.last_seen_at desc
   limit greatest(1, least(coalesce(p_limit, 100), 500))
  offset greatest(0, coalesce(p_offset, 0));
end;
$function$;
revoke all on function public.admin_devices_list(text, integer, integer) from public, anon;
grant execute on function public.admin_devices_list(text, integer, integer) to authenticated, service_role;

-- admin_error_groups(text, text, integer, integer)
CREATE OR REPLACE FUNCTION public.admin_error_groups(p_search text DEFAULT NULL::text, p_status text DEFAULT NULL::text, p_limit integer DEFAULT 100, p_offset integer DEFAULT 0)
 RETURNS TABLE(fingerprint text, severity text, kind text, message text, screen text, app text, company_id uuid, first_seen timestamp with time zone, last_seen timestamp with time zone, occurrences integer, status text, notes text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  perform public.require_admin_permission('errors.read');

  return query
  select g.fingerprint, g.severity, g.kind, g.message, g.screen, g.app, g.company_id,
         g.first_seen, g.last_seen, g.occurrences, g.status, g.notes
    from public.error_groups g
   where (p_status is null or p_status = '' or g.status = p_status)
     and (p_search is null or length(trim(p_search)) = 0
          or g.message ilike '%' || p_search || '%'
          or g.screen ilike '%' || p_search || '%'
          or g.fingerprint ilike '%' || p_search || '%')
   order by g.last_seen desc
   limit greatest(1, least(coalesce(p_limit, 100), 500))
  offset greatest(0, coalesce(p_offset, 0));
end;
$function$;
revoke all on function public.admin_error_groups(text, text, integer, integer) from public, anon;
grant execute on function public.admin_error_groups(text, text, integer, integer) to authenticated, service_role;

-- admin_error_samples(text, integer)
CREATE OR REPLACE FUNCTION public.admin_error_samples(p_fingerprint text, p_limit integer DEFAULT 50)
 RETURNS TABLE(id uuid, occurred_at timestamp with time zone, app_version text, platform text, user_id uuid, company_id uuid, stack text, context jsonb)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  perform public.require_admin_permission('errors.read');

  return query
  select s.id, s.occurred_at, s.app_version, s.platform, s.user_id, s.company_id, s.stack, s.context
    from public.error_samples s
   where s.fingerprint = p_fingerprint
   order by s.occurred_at desc
   limit greatest(1, least(coalesce(p_limit, 50), 200));
end;
$function$;
revoke all on function public.admin_error_samples(text, integer) from public, anon;
grant execute on function public.admin_error_samples(text, integer) to authenticated, service_role;

-- admin_error_update(text, text, text)
CREATE OR REPLACE FUNCTION public.admin_error_update(p_fingerprint text, p_status text, p_notes text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_before jsonb;
  v_after  jsonb;
begin
  perform public.require_admin_permission('errors.write');

  if p_status not in ('open', 'resolved', 'ignored') then
    raise exception 'حالة غير معروفة: %', p_status using errcode = '22023';
  end if;

  select to_jsonb(g.*) into v_before from public.error_groups g where g.fingerprint = p_fingerprint;
  if v_before is null then
    raise exception 'error group not found' using errcode = 'P0002';
  end if;

  update public.error_groups
     set status      = p_status,
         notes       = coalesce(p_notes, notes),
         resolved_by = case when p_status = 'resolved' then auth.uid() else null end,
         resolved_at = case when p_status = 'resolved' then now() else null end
   where fingerprint = p_fingerprint
  returning to_jsonb(error_groups.*) into v_after;

  perform public.admin_audit(
    p_action       => 'error.update_status',
    p_entity_type  => 'error_group',
    p_entity_id    => null,
    p_entity_label => p_fingerprint,
    p_reason       => p_notes,
    p_before       => v_before,
    p_after        => v_after
  );
end;
$function$;
revoke all on function public.admin_error_update(text, text, text) from public, anon;
grant execute on function public.admin_error_update(text, text, text) to authenticated, service_role;

-- admin_gateway_save(text, text, boolean, jsonb, text)
CREATE OR REPLACE FUNCTION public.admin_gateway_save(p_gateway_id text, p_mode text, p_is_enabled boolean, p_public_config jsonb, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_before jsonb;
  v_after  jsonb;
  v_label  text;
begin
  perform public.require_admin_permission('subscriptions.write');

  if p_mode not in ('test', 'live') then
    raise exception 'mode_invalid' using errcode = '22023';
  end if;

  select label into v_label from public.payment_gateways where id = p_gateway_id;
  if v_label is null then
    raise exception 'gateway_not_found' using errcode = 'P0002';
  end if;

  select to_jsonb(c) into v_before
    from public.payment_gateway_configs c
   where c.gateway_id = p_gateway_id and c.mode = p_mode;

  insert into public.payment_gateway_configs as cfg (
    gateway_id, mode, is_enabled, public_config, updated_by, updated_at
  ) values (
    p_gateway_id, p_mode, coalesce(p_is_enabled, false),
    coalesce(p_public_config, '{}'::jsonb), auth.uid(), now()
  )
  on conflict (gateway_id, mode) do update
    set is_enabled    = excluded.is_enabled,
        public_config = excluded.public_config,
        updated_by    = excluded.updated_by,
        updated_at    = now()
  returning to_jsonb(cfg) into v_after;

  perform public.admin_audit(
    'gateway.save', 'payment_gateway', null,
    v_label || ' — ' || case p_mode when 'test' then 'اختبار' else 'إنتاج' end,
    p_reason, v_before, v_after, jsonb_build_object('gateway_id', p_gateway_id, 'mode', p_mode)
  );

  return v_after;
end;
$function$;
revoke all on function public.admin_gateway_save(text, text, boolean, jsonb, text) from public, anon;
grant execute on function public.admin_gateway_save(text, text, boolean, jsonb, text) to authenticated, service_role;

-- admin_gateway_secret_clear(text, text, text, text)
CREATE OR REPLACE FUNCTION public.admin_gateway_secret_clear(p_gateway_id text, p_mode text, p_secret_name text, p_reason text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_label text;
  v_hint  text;
begin
  perform public.require_admin_permission('subscriptions.write');

  if p_mode not in ('test', 'live') then
    raise exception 'mode_invalid' using errcode = '22023';
  end if;

  select label into v_label from public.payment_gateways where id = p_gateway_id;
  if v_label is null then
    raise exception 'gateway_not_found' using errcode = 'P0002';
  end if;

  select right(secret_value, 4) into v_hint
    from public.payment_gateway_secrets
   where gateway_id = p_gateway_id and mode = p_mode and secret_name = p_secret_name;
  if v_hint is null then
    raise exception 'secret_not_found' using errcode = 'P0002';
  end if;

  delete from public.payment_gateway_secrets
   where gateway_id = p_gateway_id and mode = p_mode and secret_name = p_secret_name;

  perform public.admin_audit(
    'gateway.secret_clear', 'payment_gateway', null,
    v_label || ' — ' || case p_mode when 'test' then 'اختبار' else 'إنتاج' end || ' — ' || p_secret_name,
    p_reason,
    jsonb_build_object('secret_hint', v_hint),
    null,
    jsonb_build_object('gateway_id', p_gateway_id, 'mode', p_mode, 'secret_name', p_secret_name)
  );
end;
$function$;
revoke all on function public.admin_gateway_secret_clear(text, text, text, text) from public, anon;
grant execute on function public.admin_gateway_secret_clear(text, text, text, text) to authenticated, service_role;

-- admin_gateway_secret_set(text, text, text, text, text)
CREATE OR REPLACE FUNCTION public.admin_gateway_secret_set(p_gateway_id text, p_mode text, p_secret_name text, p_secret_value text, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_fields jsonb;
  v_allowed boolean := false;
  v_label  text;
  v_old_hint text;
begin
  perform public.require_admin_permission('subscriptions.write');

  if p_mode not in ('test', 'live') then
    raise exception 'mode_invalid' using errcode = '22023';
  end if;
  if p_secret_value is null or length(btrim(p_secret_value)) < 8 then
    raise exception 'secret_too_short' using errcode = '22023';
  end if;
  if p_secret_value ~ '\s' then
    raise exception 'secret_contains_whitespace' using errcode = '22023';
  end if;

  select label, fields into v_label, v_fields
    from public.payment_gateways where id = p_gateway_id;
  if v_label is null then
    raise exception 'gateway_not_found' using errcode = 'P0002';
  end if;

  select exists (
    select 1
      from jsonb_array_elements(coalesce(v_fields, '[]'::jsonb)) f
     where f ->> 'key' = p_secret_name
       and coalesce((f ->> 'secret')::boolean, false)
  ) into v_allowed;
  if not v_allowed then
    raise exception 'unknown_secret_field' using errcode = '22023';
  end if;

  -- الصف الأب لازم يكون موجود عشان المفتاح الأجنبي المركّب
  insert into public.payment_gateway_configs (gateway_id, mode)
  values (p_gateway_id, p_mode)
  on conflict (gateway_id, mode) do nothing;

  select right(secret_value, 4) into v_old_hint
    from public.payment_gateway_secrets
   where gateway_id = p_gateway_id and mode = p_mode and secret_name = p_secret_name;

  insert into public.payment_gateway_secrets as s (
    gateway_id, mode, secret_name, secret_value, updated_by, updated_at
  ) values (
    p_gateway_id, p_mode, p_secret_name, btrim(p_secret_value), auth.uid(), now()
  )
  on conflict (gateway_id, mode, secret_name) do update
    set secret_value = excluded.secret_value,
        updated_by   = excluded.updated_by,
        updated_at   = now();

  perform public.admin_audit(
    'gateway.secret_set', 'payment_gateway', null,
    v_label || ' — ' || case p_mode when 'test' then 'اختبار' else 'إنتاج' end || ' — ' || p_secret_name,
    p_reason,
    case when v_old_hint is null then null
         else jsonb_build_object('secret_hint', v_old_hint) end,
    jsonb_build_object('secret_hint', right(btrim(p_secret_value), 4)),
    jsonb_build_object('gateway_id', p_gateway_id, 'mode', p_mode, 'secret_name', p_secret_name)
  );

  return jsonb_build_object(
    'secret_name', p_secret_name,
    'hint', right(btrim(p_secret_value), 4),
    'updated_at', now()
  );
end;
$function$;
revoke all on function public.admin_gateway_secret_set(text, text, text, text, text) from public, anon;
grant execute on function public.admin_gateway_secret_set(text, text, text, text, text) to authenticated, service_role;

-- admin_gateway_test_poll(uuid)
CREATE OR REPLACE FUNCTION public.admin_gateway_test_poll(p_test_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_test    public.payment_gateway_tests;
  v_resp    net._http_response;
  v_ok      integer[] := array[200, 201];
  v_status  text;
  v_message text;
  v_label   text;
begin
  perform public.require_admin_permission('subscriptions.read');

  select * into v_test from public.payment_gateway_tests where id = p_test_id;
  if not found then
    raise exception 'test_not_found' using errcode = 'P0002';
  end if;

  if v_test.status <> 'running' then
    return to_jsonb(v_test);
  end if;

  select * into v_resp from net._http_response where id = v_test.request_id;
  if not found then
    return to_jsonb(v_test);
  end if;

  select coalesce(array_agg((x)::int), array[200]) into v_ok
    from jsonb_array_elements_text(
           (select probe -> 'ok_status' from public.payment_gateways where id = v_test.gateway_id)
         ) x;

  if v_resp.timed_out then
    v_status  := 'error';
    v_message := 'انتهت المهلة بدون رد من البوابة.';
  elsif v_resp.error_msg is not null then
    v_status  := 'error';
    v_message := left(v_resp.error_msg, 400);
  elsif v_resp.status_code = any (v_ok) then
    v_status  := 'ok';
    v_message := coalesce(
      (select probe ->> 'ok_message' from public.payment_gateways where id = v_test.gateway_id),
      'البوابة قبلت المفاتيح (HTTP ' || v_resp.status_code || ').'
    );
  elsif v_resp.status_code in (401, 403) then
    v_status  := 'fail';
    v_message := 'البوابة رفضت المفاتيح (HTTP ' || v_resp.status_code || '): ' || left(coalesce(v_resp.content, ''), 300);
  else
    v_status  := 'fail';
    v_message := 'رد غير متوقع (HTTP ' || v_resp.status_code || '): ' || left(coalesce(v_resp.content, ''), 300);
  end if;

  update public.payment_gateway_tests
     set status = v_status,
         http_status = v_resp.status_code,
         message = v_message,
         finished_at = now()
   where id = p_test_id
  returning * into v_test;

  update public.payment_gateway_configs
     set last_test_at = now(),
         last_test_ok = (v_status = 'ok'),
         last_test_message = v_message
   where gateway_id = v_test.gateway_id and mode = v_test.mode;

  select label into v_label from public.payment_gateways where id = v_test.gateway_id;

  perform public.admin_audit(
    'gateway.test', 'payment_gateway', null,
    coalesce(v_label, v_test.gateway_id) || ' — ' || case v_test.mode when 'test' then 'اختبار' else 'إنتاج' end,
    null, null, jsonb_build_object('status', v_status, 'http_status', v_resp.status_code),
    jsonb_build_object('gateway_id', v_test.gateway_id, 'mode', v_test.mode)
  );

  return to_jsonb(v_test);
end;
$function$;
revoke all on function public.admin_gateway_test_poll(uuid) from public, anon;
grant execute on function public.admin_gateway_test_poll(uuid) to authenticated, service_role;

-- admin_gateway_test_start(text, text)
CREATE OR REPLACE FUNCTION public.admin_gateway_test_start(p_gateway_id text, p_mode text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_gw       public.payment_gateways;
  v_cfg      public.payment_gateway_configs;
  v_secrets  jsonb := '{}'::jsonb;
  v_missing  text[] := '{}'::text[];
  v_field    jsonb;
  v_url      text;
  v_method   text;
  v_headers  jsonb := '{}'::jsonb;
  v_body     jsonb := null;
  v_body_txt text;
  v_ok       integer[] := array[200, 201];
  v_req      bigint;
  v_test_id  uuid;
  v_key      text;
  v_val      text;
begin
  perform public.require_admin_permission('subscriptions.write');

  if p_mode not in ('test', 'live') then
    raise exception 'mode_invalid' using errcode = '22023';
  end if;

  select * into v_gw from public.payment_gateways where id = p_gateway_id;
  if not found then
    raise exception 'gateway_not_found' using errcode = 'P0002';
  end if;

  if coalesce(v_gw.probe ->> 'kind', 'none') <> 'http' then
    raise exception 'probe_not_supported' using errcode = '22023';
  end if;

  select * into v_cfg from public.payment_gateway_configs
   where gateway_id = p_gateway_id and mode = p_mode;

  -- الأسرار المخزنة لهذه البيئة
  select coalesce(jsonb_object_agg(s.secret_name, s.secret_value), '{}'::jsonb)
    into v_secrets
    from public.payment_gateway_secrets s
   where s.gateway_id = p_gateway_id and s.mode = p_mode;

  -- الحقول المطلوبة: السرية من الجدول، والعامة من الإعداد
  for v_field in select * from jsonb_array_elements(coalesce(v_gw.fields, '[]'::jsonb)) loop
    if coalesce((v_field ->> 'required')::boolean, false) then
      v_key := v_field ->> 'key';
      if coalesce((v_field ->> 'secret')::boolean, false) then
        if coalesce(v_secrets ->> v_key, '') = '' then
          v_missing := v_missing || (v_field ->> 'label');
        end if;
      else
        if coalesce(v_cfg.public_config ->> v_key, '') = '' then
          v_missing := v_missing || (v_field ->> 'label');
        end if;
      end if;
    end if;
  end loop;

  if array_length(v_missing, 1) is not null then
    raise exception 'missing_fields: %', array_to_string(v_missing, '، ') using errcode = '22023';
  end if;

  v_url := v_gw.probe #>> array['url', p_mode];
  if coalesce(v_url, '') = '' then
    raise exception 'probe_not_available_in_mode' using errcode = '22023';
  end if;

  v_url := public.pg_apply_template(v_url, coalesce(v_cfg.public_config, '{}'::jsonb), v_secrets);
  v_method := upper(coalesce(v_gw.probe ->> 'method', 'POST'));

  for v_key, v_val in select key, value #>> '{}' from jsonb_each(coalesce(v_gw.probe -> 'headers', '{}'::jsonb)) loop
    v_headers := v_headers || jsonb_build_object(
      v_key, public.pg_apply_template(v_val, coalesce(v_cfg.public_config, '{}'::jsonb), v_secrets)
    );
  end loop;

  if v_gw.probe ? 'body' and jsonb_typeof(v_gw.probe -> 'body') = 'object' then
    v_body_txt := public.pg_apply_template(
      (v_gw.probe -> 'body')::text,
      coalesce(v_cfg.public_config, '{}'::jsonb),
      v_secrets
    );
    v_body := v_body_txt::jsonb;
  end if;

  if v_gw.probe ? 'ok_status' then
    select coalesce(array_agg((x)::int), array[200]) into v_ok
      from jsonb_array_elements_text(v_gw.probe -> 'ok_status') x;
  end if;

  if v_method = 'GET' then
    v_req := net.http_get(url := v_url, headers := v_headers, timeout_milliseconds := 15000);
  else
    v_req := net.http_post(
      url := v_url,
      body := coalesce(v_body, '{}'::jsonb),
      headers := case when v_headers = '{}'::jsonb
                      then '{"Content-Type":"application/json"}'::jsonb
                      else v_headers end,
      timeout_milliseconds := 15000
    );
  end if;

  insert into public.payment_gateway_tests (gateway_id, mode, request_id, status, started_by)
  values (p_gateway_id, p_mode, v_req, 'running', auth.uid())
  returning id into v_test_id;

  return jsonb_build_object(
    'test_id', v_test_id,
    'request_id', v_req,
    'ok_status', to_jsonb(v_ok),
    'url', v_url
  );
end;
$function$;
revoke all on function public.admin_gateway_test_start(text, text) from public, anon;
grant execute on function public.admin_gateway_test_start(text, text) to authenticated, service_role;

-- admin_gateways_overview()
CREATE OR REPLACE FUNCTION public.admin_gateways_overview()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_result jsonb;
begin
  perform public.require_admin_permission('subscriptions.read');

  select coalesce(jsonb_agg(g order by g_sort, g_id), '[]'::jsonb)
    into v_result
    from (
      select pg.id                              as g_id,
             pg.sort_order                      as g_sort,
             jsonb_build_object(
               'id', pg.id,
               'label', pg.label,
               'tagline', pg.tagline,
               'docs_url', pg.docs_url,
               'is_manual', pg.is_manual,
               'methods', pg.methods,
               'supports_recurring', pg.supports_recurring,
               'fields', pg.fields,
               'probe_notes', pg.probe ->> 'notes',
               'checkout_supported', (pg.checkout ? 'url'),
               'modes', jsonb_build_object(
                 'test', jsonb_build_object(
                   'is_enabled', coalesce(cfg_t.is_enabled, false),
                   'public_config', coalesce(cfg_t.public_config, '{}'::jsonb),
                   'last_test_at', cfg_t.last_test_at,
                   'last_test_ok', cfg_t.last_test_ok,
                   'last_test_message', cfg_t.last_test_message,
                   'secrets', coalesce(sec_t.list, '[]'::jsonb)
                 ),
                 'live', jsonb_build_object(
                   'is_enabled', coalesce(cfg_l.is_enabled, false),
                   'public_config', coalesce(cfg_l.public_config, '{}'::jsonb),
                   'last_test_at', cfg_l.last_test_at,
                   'last_test_ok', cfg_l.last_test_ok,
                   'last_test_message', cfg_l.last_test_message,
                   'secrets', coalesce(sec_l.list, '[]'::jsonb)
                 )
               )
             ) as g
        from public.payment_gateways pg
        left join public.payment_gateway_configs cfg_t
               on cfg_t.gateway_id = pg.id and cfg_t.mode = 'test'
        left join public.payment_gateway_configs cfg_l
               on cfg_l.gateway_id = pg.id and cfg_l.mode = 'live'
        left join (
          select s.gateway_id, s.mode,
                 jsonb_agg(jsonb_build_object(
                   'name', s.secret_name,
                   'hint', right(s.secret_value, 4),
                   'updated_at', s.updated_at
                 ) order by s.secret_name) as list
            from public.payment_gateway_secrets s
           where s.mode = 'test'
           group by s.gateway_id, s.mode
        ) sec_t on sec_t.gateway_id = pg.id
        left join (
          select s.gateway_id, s.mode,
                 jsonb_agg(jsonb_build_object(
                   'name', s.secret_name,
                   'hint', right(s.secret_value, 4),
                   'updated_at', s.updated_at
                 ) order by s.secret_name) as list
            from public.payment_gateway_secrets s
           where s.mode = 'live'
           group by s.gateway_id, s.mode
        ) sec_l on sec_l.gateway_id = pg.id
       where pg.is_active
    ) x;

  return v_result;
end;
$function$;
revoke all on function public.admin_gateways_overview() from public, anon;
grant execute on function public.admin_gateways_overview() to authenticated, service_role;

-- admin_get_rep_ledger_cash(uuid, uuid, zone, zone)
CREATE OR REPLACE FUNCTION public.admin_get_rep_ledger_cash(p_company_id uuid, p_rep_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS TABLE(id uuid, transaction_date timestamp with time zone, direction text, amount numeric, source_type text, reference text, notes text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_t uuid;
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then raise exception 'Permission denied'; end if;
  
  -- إصلاح: استخدام sr.id بدلاً من id
  select sr.treasury_id into v_t from sales_reps sr where sr.id = p_rep_id and sr.company_id = p_company_id;
  
  if v_t is null then return; end if;
  
  return query 
    select ct.id, ct.transaction_date, ct.direction, ct.amount,
           ct.source_type, ct.reference, ct.notes
    from cash_transactions ct
    where ct.treasury_id = v_t
      and (p_from is null or ct.transaction_date >= p_from)
      and (p_to is null or ct.transaction_date <= p_to)
    order by ct.transaction_date desc;
end $function$;
revoke all on function public.admin_get_rep_ledger_cash(uuid, uuid, zone, zone) from public, anon;
grant execute on function public.admin_get_rep_ledger_cash(uuid, uuid, zone, zone) to authenticated, service_role;

-- admin_grant_rep_custody(uuid, uuid)
CREATE OR REPLACE FUNCTION public.admin_grant_rep_custody(p_company_id uuid, p_rep_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_treasury_id uuid;
  v_warehouse_id uuid;
  v_rep_name text;
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied';
  end if;
  if not exists (select 1 from sales_reps where id=p_rep_id and company_id=p_company_id) then
    raise exception 'sales_rep % not found for company %', p_rep_id, p_company_id;
  end if;

  select coalesce(p.full_name, 'Rep') into v_rep_name
  from sales_reps sr left join profiles p on p.user_id = sr.user_id
  where sr.id = p_rep_id;

  select id into v_treasury_id from treasuries
  where company_id=p_company_id and kind='rep_custody' and sales_rep_id=p_rep_id;

  if v_treasury_id is null then
    insert into treasuries (company_id, name, kind, sales_rep_id)
    values (p_company_id, 'عهدة ' || v_rep_name, 'rep_custody', p_rep_id)
    returning id into v_treasury_id;
  end if;

  select id into v_warehouse_id from warehouses
  where company_id=p_company_id and kind='rep_custody' and sales_rep_id=p_rep_id;

  if v_warehouse_id is null then
    insert into warehouses (company_id, name, kind, sales_rep_id)
    values (p_company_id, 'مخزن عهدة ' || v_rep_name, 'rep_custody', p_rep_id)
    returning id into v_warehouse_id;
  end if;

  update sales_reps set
    rep_type='custody', treasury_id=v_treasury_id, warehouse_id=v_warehouse_id
  where id=p_rep_id and company_id=p_company_id;

  return jsonb_build_object(
    'sales_rep_id', p_rep_id,
    'treasury_id', v_treasury_id,
    'warehouse_id', v_warehouse_id
  );
end $function$;
revoke all on function public.admin_grant_rep_custody(uuid, uuid) from public, anon;
grant execute on function public.admin_grant_rep_custody(uuid, uuid) to authenticated, service_role;

-- admin_has_permission(text)
CREATE OR REPLACE FUNCTION public.admin_has_permission(p_permission text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  select exists (
    select 1
      from public.admin_staff s
      join public.admin_role_permissions rp on rp.role_id = s.role_id
     where s.user_id = auth.uid()
       and s.is_active
       and rp.permission_key = p_permission
  );
$function$;
revoke all on function public.admin_has_permission(text) from public, anon;
grant execute on function public.admin_has_permission(text) to authenticated, service_role;

-- admin_list_rep_candidates(uuid)
CREATE OR REPLACE FUNCTION public.admin_list_rep_candidates(p_company_id uuid)
 RETURNS TABLE(user_id uuid, full_name text, email text, role text, is_already_rep boolean, sales_rep_id uuid)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  -- التحقق من صلاحية المستخدم
  if public.has_company_role(p_company_id, array['owner','manager','admin']) is not true then
    raise exception 'PERMISSION_DENIED';
  end if;

  return query
  select
    cm.user_id,
    -- جلب الاسم من بيانات المستخدم أو البريد الإلكتروني
    coalesce(u.raw_user_meta_data->>'full_name', u.email, 'بدون اسم')::text as full_name,
    u.email::text,
    cm.role::text,
    (sr.id is not null)::boolean as is_already_rep,
    sr.id as sales_rep_id
  from public.company_members cm
  -- الربط بجدول المستخدمين الأساسي لضمان وجود id و email
  left join auth.users u on u.id = cm.user_id
  left join public.sales_reps sr on sr.company_id = cm.company_id and sr.user_id = cm.user_id
  where cm.company_id = p_company_id and cm.is_active = true
  order by sr.id nulls first, u.email;
end;
$function$;
revoke all on function public.admin_list_rep_candidates(uuid) from public, anon;
grant execute on function public.admin_list_rep_candidates(uuid) to authenticated, service_role;

-- admin_list_rep_custody(uuid)
CREATE OR REPLACE FUNCTION public.admin_list_rep_custody(p_company_id uuid)
 RETURNS TABLE(sales_rep_id uuid, user_id uuid, full_name text, rep_type text, treasury_id uuid, warehouse_id uuid, is_provisioned boolean, cash_balance numeric, total_stock_qty numeric, distinct_products integer, cash_last_movement timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied';
  end if;
  return query
    select sr.id,
           sr.user_id,
           coalesce(p.full_name, 'بدون اسم'),
           sr.rep_type,
           sr.treasury_id,
           sr.warehouse_id,
           (sr.treasury_id is not null and sr.warehouse_id is not null),
           coalesce(s.cash_balance, 0)::numeric(14,2),
           coalesce(s.total_stock_qty, 0)::numeric(14,3),
           coalesce(s.distinct_products, 0)::int,
           s.cash_last_movement
    from public.sales_reps sr
    left join public.profiles p on p.user_id = sr.user_id
    left join public.rep_custody_summary s on s.sales_rep_id = sr.id
    where sr.company_id = p_company_id and sr.is_active = true
    order by p.full_name nulls last, sr.id;
end $function$;
revoke all on function public.admin_list_rep_custody(uuid) from public, anon;
grant execute on function public.admin_list_rep_custody(uuid) to authenticated, service_role;

-- admin_list_stock_requests(uuid)
CREATE OR REPLACE FUNCTION public.admin_list_stock_requests(p_company_id uuid)
 RETURNS TABLE(id uuid, sales_rep_id uuid, rep_name text, items jsonb, status text, admin_notes text, created_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied';
  end if;
  return query
    select r.id, r.sales_rep_id, coalesce(p.full_name, 'Rep'),
      (select jsonb_agg(jsonb_build_object(
          'product_id', pr.id, 'product_name', pr.name,
          'quantity', (i->>'quantity')::numeric))
       from jsonb_array_elements(r.items) i
       join public.products pr on pr.id = (i->>'product_id')::uuid) as items_list,
      r.status, r.admin_notes, r.created_at
    from public.custody_stock_requests r
    left join public.sales_reps sr on sr.id = r.sales_rep_id
    left join public.profiles p on p.user_id = sr.user_id
    where r.company_id = p_company_id
    order by r.created_at desc;
end $function$;
revoke all on function public.admin_list_stock_requests(uuid) from public, anon;
grant execute on function public.admin_list_stock_requests(uuid) to authenticated, service_role;

-- admin_list_treasuries(uuid)
CREATE OR REPLACE FUNCTION public.admin_list_treasuries(p_company_id uuid)
 RETURNS TABLE(id uuid, name text, kind text, branch_id uuid, sales_rep_id uuid, cash_account_id uuid, is_active boolean, balance numeric, movements_count bigint, last_movement_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if not has_permission(p_company_id, 'cash.view') then
    raise exception 'Permission denied: cash.view';
  end if;
  return query
    select t.id, t.name, t.kind, t.branch_id, t.sales_rep_id,
           t.cash_account_id, t.is_active,
           coalesce(tb.balance,0), coalesce(tb.movements_count,0), tb.last_movement_at
    from treasuries t
    left join treasury_balances tb on tb.treasury_id = t.id
    where t.company_id = p_company_id
    order by t.kind, t.name;
end $function$;
revoke all on function public.admin_list_treasuries(uuid) from public, anon;
grant execute on function public.admin_list_treasuries(uuid) to authenticated, service_role;

-- admin_list_warehouses(uuid)
CREATE OR REPLACE FUNCTION public.admin_list_warehouses(p_company_id uuid)
 RETURNS TABLE(id uuid, name text, kind text, branch_id uuid, sales_rep_id uuid, is_active boolean, distinct_products integer, total_qty numeric, last_movement_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied';
  end if;
  return query
    select w.id, w.name, w.kind, w.branch_id, w.sales_rep_id, w.is_active,
           coalesce((select count(*)::int from warehouse_balances wb where wb.warehouse_id=w.id),0),
           coalesce((select sum(wb.quantity_on_hand) from warehouse_balances wb where wb.warehouse_id=w.id),0),
           (select max(wb.last_movement_at) from warehouse_balances wb where wb.warehouse_id=w.id)
    from warehouses w
    where w.company_id = p_company_id
    order by w.kind, w.name;
end $function$;
revoke all on function public.admin_list_warehouses(uuid) from public, anon;
grant execute on function public.admin_list_warehouses(uuid) to authenticated, service_role;

-- admin_login_events(text, integer, integer)
CREATE OR REPLACE FUNCTION public.admin_login_events(p_search text DEFAULT NULL::text, p_limit integer DEFAULT 100, p_offset integer DEFAULT 0)
 RETURNS TABLE(id uuid, created_at timestamp with time zone, email text, success boolean, reason text, ip inet, user_agent text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  perform public.require_admin_permission('security.read');

  return query
  select e.id, e.created_at, e.email, e.success, e.reason, e.ip, e.user_agent
    from public.login_events e
   where p_search is null
      or length(trim(p_search)) = 0
      or e.email ilike '%' || p_search || '%'
   order by e.created_at desc
   limit greatest(1, least(coalesce(p_limit, 100), 500))
  offset greatest(0, coalesce(p_offset, 0));
end;
$function$;
revoke all on function public.admin_login_events(text, integer, integer) from public, anon;
grant execute on function public.admin_login_events(text, integer, integer) to authenticated, service_role;

-- admin_mfa_clear_unverified()
CREATE OR REPLACE FUNCTION public.admin_mfa_clear_unverified()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_uid     uuid := auth.uid();
  v_removed integer;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;
  if not exists (
    select 1 from public.admin_staff s where s.user_id = v_uid and s.is_active
  ) then
    raise exception 'not_admin' using errcode = '42501';
  end if;

  delete from auth.mfa_factors
   where user_id = v_uid and status <> 'verified';
  get diagnostics v_removed = row_count;

  if v_removed > 0 then
    perform public.admin_audit(
      'mfa.unverified_factors_cleared', 'admin_user', v_uid, null,
      'مسح عوامل مصادقة غير مكتملة من شاشة الأمان',
      jsonb_build_object('unverified', v_removed), jsonb_build_object('unverified', 0), null
    );
  end if;

  return v_removed;
end;
$function$;
revoke all on function public.admin_mfa_clear_unverified() from public, anon;
grant execute on function public.admin_mfa_clear_unverified() to authenticated, service_role;

-- admin_mfa_exempt()
CREATE OR REPLACE FUNCTION public.admin_mfa_exempt()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  select coalesce(
    (
      select true
        from public.platform_settings s,
             jsonb_array_elements_text(coalesce(s.value, '[]'::jsonb)) e(email)
        join auth.users u on lower(u.email) = lower(btrim(e.email))
       where s.key = 'security.mfa_exempt_emails'
         and u.id = auth.uid()
       limit 1
    ),
    false
  );
$function$;
revoke all on function public.admin_mfa_exempt() from public, anon;
grant execute on function public.admin_mfa_exempt() to authenticated, service_role;

-- admin_mfa_factors()
CREATE OR REPLACE FUNCTION public.admin_mfa_factors()
 RETURNS TABLE(id uuid, friendly_name text, status text, created_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;
  if not exists (
    select 1 from public.admin_staff s where s.user_id = v_uid and s.is_active
  ) then
    raise exception 'not_admin' using errcode = '42501';
  end if;

  return query
  select f.id, f.friendly_name, f.status::text, f.created_at
    from auth.mfa_factors f
   where f.user_id = v_uid
   order by f.created_at;
end;
$function$;
revoke all on function public.admin_mfa_factors() from public, anon;
grant execute on function public.admin_mfa_factors() to authenticated, service_role;

-- admin_mfa_overview()
CREATE OR REPLACE FUNCTION public.admin_mfa_overview()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_actor uuid := auth.uid();
begin
  perform public.require_admin_permission('team.read');

  return jsonb_build_object(
    'enforced', public.admin_mfa_required(),
    'my_aal', public.admin_aal(),
    'my_factors', (
      select count(*) from auth.mfa_factors f
       where f.user_id = v_actor and f.status = 'verified'
    ),
    'admins_without_mfa', (
      select coalesce(jsonb_agg(u.email order by u.email), '[]'::jsonb)
        from public.admin_staff s
        join auth.users u on u.id = s.user_id
       where s.is_active
         and not exists (
           select 1 from auth.mfa_factors f
            where f.user_id = s.user_id and f.status = 'verified'
         )
    )
  );
end;
$function$;
revoke all on function public.admin_mfa_overview() from public, anon;
grant execute on function public.admin_mfa_overview() to authenticated, service_role;

-- admin_mfa_recovery_generate()
CREATE OR REPLACE FUNCTION public.admin_mfa_recovery_generate()
 RETURNS text[]
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'extensions'
AS $function$
declare
  v_uid   uuid := auth.uid();
  v_codes text[] := '{}';
  v_code  text;
  i       int;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;
  if not exists (
    select 1 from public.admin_staff s
     where s.user_id = v_uid and s.is_active
  ) then
    raise exception 'not_admin' using errcode = '42501';
  end if;
  perform public.require_admin_permission('security.write');

  if public.admin_aal() <> 'aal2' then
    raise exception 'mfa_required' using errcode = '42501';
  end if;
  if not exists (
    select 1 from auth.mfa_factors f
     where f.user_id = v_uid and f.status = 'verified'
  ) then
    raise exception 'no_verified_factor' using errcode = '42501';
  end if;

  delete from public.admin_mfa_recovery_codes
   where user_id = v_uid and used_at is null;

  for i in 1..8 loop
    v_code := upper(substr(encode(gen_random_bytes(5), 'hex'), 1, 4)
             || '-' || substr(encode(gen_random_bytes(5), 'hex'), 1, 4));
    insert into public.admin_mfa_recovery_codes (user_id, code_hash)
    values (v_uid, encode(sha256(convert_to(v_code, 'UTF8')), 'hex'));
    v_codes := v_codes || v_code;
  end loop;

  perform public.admin_audit(
    'mfa.recovery_codes_generated', 'admin_user', v_uid, null,
    'توليد كودات استرجاع للمصادقة الثنائية',
    null, jsonb_build_object('count', 8), null
  );

  return v_codes;
end;
$function$;
revoke all on function public.admin_mfa_recovery_generate() from public, anon;
grant execute on function public.admin_mfa_recovery_generate() to authenticated, service_role;

-- admin_mfa_recovery_status()
CREATE OR REPLACE FUNCTION public.admin_mfa_recovery_status()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;

  return jsonb_build_object(
    'remaining', (
      select count(*) from public.admin_mfa_recovery_codes c
       where c.user_id = v_uid and c.used_at is null
    ),
    'generated_at', (
      select max(c.created_at) from public.admin_mfa_recovery_codes c
       where c.user_id = v_uid and c.used_at is null
    ),
    'factors', (
      select count(*) from auth.mfa_factors f
       where f.user_id = v_uid and f.status = 'verified'
    ),
    'aal', public.admin_aal()
  );
end;
$function$;
revoke all on function public.admin_mfa_recovery_status() from public, anon;
grant execute on function public.admin_mfa_recovery_status() to authenticated, service_role;

-- admin_mfa_recovery_use(text)
CREATE OR REPLACE FUNCTION public.admin_mfa_recovery_use(p_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_uid      uuid := auth.uid();
  v_hash     text;
  v_code_id  uuid;
  v_removed  int;
  v_attempts int;
  v_window   timestamptz;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;
  if not exists (
    select 1 from public.admin_staff s
     where s.user_id = v_uid and s.is_active
  ) then
    raise exception 'not_admin' using errcode = '42501';
  end if;

  select a.attempts, a.window_start into v_attempts, v_window
    from public.admin_mfa_recovery_attempts a
   where a.user_id = v_uid;

  if v_window is null or v_window < now() - interval '15 minutes' then
    v_attempts := 0;
  end if;
  if v_attempts >= 5 then
    raise exception 'too_many_attempts' using errcode = '42501';
  end if;

  v_hash := encode(sha256(convert_to(upper(btrim(coalesce(p_code, ''))), 'UTF8')), 'hex');

  select c.id into v_code_id
    from public.admin_mfa_recovery_codes c
   where c.user_id = v_uid and c.code_hash = v_hash and c.used_at is null
   limit 1;

  if v_code_id is null then
    insert into public.admin_mfa_recovery_attempts (user_id, attempts, window_start)
    values (v_uid, 1, now())
    on conflict (user_id) do update
      set attempts = case
            when public.admin_mfa_recovery_attempts.window_start < now() - interval '15 minutes' then 1
            else public.admin_mfa_recovery_attempts.attempts + 1 end,
          window_start = case
            when public.admin_mfa_recovery_attempts.window_start < now() - interval '15 minutes' then now()
            else public.admin_mfa_recovery_attempts.window_start end;

    perform public.admin_audit(
      'mfa.recovery_failed', 'admin_user', v_uid, null,
      'محاولة استخدام كود استرجاع غير صحيح', null, null, null
    );
    raise exception 'invalid_code' using errcode = '42501';
  end if;

  update public.admin_mfa_recovery_codes set used_at = now() where id = v_code_id;

  delete from public.admin_mfa_recovery_attempts where user_id = v_uid;

  delete from auth.mfa_factors where user_id = v_uid;
  get diagnostics v_removed = row_count;

  perform public.admin_audit(
    'mfa.factors_reset_with_recovery_code', 'admin_user', v_uid, null,
    'إعادة تعيين المصادقة الثنائية بكود استرجاع',
    jsonb_build_object('factors', v_removed), jsonb_build_object('factors', 0), null
  );

  return jsonb_build_object('ok', true, 'factors_removed', v_removed);
end;
$function$;
revoke all on function public.admin_mfa_recovery_use(text) from public, anon;
grant execute on function public.admin_mfa_recovery_use(text) to authenticated, service_role;

-- admin_mfa_required()
CREATE OR REPLACE FUNCTION public.admin_mfa_required()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  select coalesce(
    (select (value #>> '{}')::boolean from public.platform_settings
      where key = 'security.require_mfa_for_admins'),
    false
  );
$function$;
revoke all on function public.admin_mfa_required() from public, anon;
grant execute on function public.admin_mfa_required() to authenticated, service_role;

-- admin_overview()
CREATE OR REPLACE FUNCTION public.admin_overview()
 RETURNS TABLE(companies_total integer, companies_active integer, companies_trial integer, companies_suspended integer, companies_lifetime integer, companies_new_today integer, companies_new_this_month integer, companies_new_this_year integer, companies_active_last_7d integer, users_total integer, branches_total integer, sales_total bigint, sales_today bigint, sales_this_month bigint, products_total bigint, customers_total bigint, revenue_total numeric, revenue_this_month numeric, computed_at timestamp with time zone, recent_companies jsonb)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_now timestamptz := now();
  v_today_start timestamptz := date_trunc('day', v_now at time zone 'Africa/Cairo') at time zone 'Africa/Cairo';
  v_month_start timestamptz := date_trunc('month', v_now at time zone 'Africa/Cairo') at time zone 'Africa/Cairo';
  v_year_start  timestamptz := date_trunc('year',  v_now at time zone 'Africa/Cairo') at time zone 'Africa/Cairo';
  v_can_see_money boolean := public.admin_has_permission('revenue.read');
begin
  perform public.require_admin_permission('companies.read');

  return query
  select
    (select count(*)::int from public.companies),
    (select count(*)::int from public.companies where subscription_status = 'active' and not is_suspended and not is_lifetime),
    (select count(*)::int from public.companies where subscription_status = 'trial' and not is_suspended),
    (select count(*)::int from public.companies where is_suspended),
    (select count(*)::int from public.companies where is_lifetime and not is_suspended),
    (select count(*)::int from public.companies where created_at >= v_today_start),
    (select count(*)::int from public.companies where created_at >= v_month_start),
    (select count(*)::int from public.companies where created_at >= v_year_start),
    (select count(*)::int from public.companies where updated_at >= v_now - interval '7 days'),
    (select count(*)::int from public.profiles),
    (select count(*)::int from public.branches),
    (select count(*)::bigint from public.sales where status is distinct from 'voided'),
    (select count(*)::bigint from public.sales where status is distinct from 'voided' and sale_date >= v_today_start),
    (select count(*)::bigint from public.sales where status is distinct from 'voided' and sale_date >= v_month_start),
    (select count(*)::bigint from public.products),
    (select count(*)::bigint from public.customers),
    case when v_can_see_money
      then (select coalesce(sum(amount), 0) from public.subscription_payments where status = 'received')
      else null end,
    case when v_can_see_money
      then (select coalesce(sum(amount), 0) from public.subscription_payments where status = 'received' and created_at >= v_month_start)
      else null end,
    v_now,
    (select coalesce(jsonb_agg(to_jsonb(t) order by t.created_at desc), '[]'::jsonb)
       from (select id, name, subscription_status, is_suspended, is_lifetime, created_at
               from public.companies order by created_at desc limit 5) t);
end;
$function$;
revoke all on function public.admin_overview() from public, anon;
grant execute on function public.admin_overview() to authenticated, service_role;

-- admin_payment_apply(uuid, text)
CREATE OR REPLACE FUNCTION public.admin_payment_apply(p_payment_id uuid, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  perform public.require_admin_permission('subscriptions.write');
  return public.subscription_apply_core(p_payment_id, 'admin', p_reason);
end;
$function$;
revoke all on function public.admin_payment_apply(uuid, text) from public, anon;
grant execute on function public.admin_payment_apply(uuid, text) to authenticated, service_role;

-- admin_payment_attempt_create(uuid, uuid, text, text, text)
CREATE OR REPLACE FUNCTION public.admin_payment_attempt_create(p_company_id uuid, p_plan_row_id uuid, p_gateway_id text, p_mode text DEFAULT 'test'::text, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_plan        public.subscription_plans;
  v_company     public.companies;
  v_gateway     public.payment_gateways;
  v_cfg         public.payment_gateway_configs;
  v_start       date;
  v_end         date;
  v_amount      numeric;
  v_payment_id  uuid;
  v_receipt     text;
  v_label       text;
  v_notes       text;
  v_method      text;
begin
  perform public.require_admin_permission('subscriptions.write');

  if p_mode not in ('test', 'live') then
    raise exception 'mode_invalid' using errcode = '22023';
  end if;

  select * into v_company from public.companies where id = p_company_id;
  if not found then
    raise exception 'company_not_found' using errcode = 'P0002';
  end if;

  select * into v_plan from public.subscription_plans where id = p_plan_row_id;
  if not found then
    raise exception 'plan_not_found' using errcode = 'P0002';
  end if;
  if not v_plan.is_active then
    raise exception 'plan_inactive' using errcode = '22023';
  end if;

  select * into v_gateway from public.payment_gateways where id = p_gateway_id;
  if not found then
    raise exception 'gateway_not_found' using errcode = 'P0002';
  end if;

  if not v_gateway.is_manual then
    select * into v_cfg from public.payment_gateway_configs
     where gateway_id = p_gateway_id and mode = p_mode;
    if not found or not coalesce(v_cfg.is_enabled, false) then
      raise exception 'gateway_disabled' using errcode = '22023';
    end if;
  end if;

  v_amount := coalesce(v_plan.price, 0);
  if v_amount < 0 then
    raise exception 'amount_negative' using errcode = '22023';
  end if;

  -- التجديد يبدأ من انتهاء الاشتراك الحالي لو لسه ساري، وإلا من النهارده
  v_start := greatest(current_date, coalesce(v_company.subscribed_until::date, current_date));
  v_end   := case
               when v_plan.billing_cycle = 'lifetime' or v_plan.duration_days is null then null
               else v_start + v_plan.duration_days
             end;

  v_receipt := 'SUB-' || to_char(now(), 'YYYYMMDD') || '-'
               || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 6));

  v_method := case when v_gateway.is_manual then 'instapay' else v_gateway.id end;

  v_label := v_plan.label;
  v_notes := 'تجديد — ' || v_label || ' — '
             || case when v_end is null then 'مدى الحياة'
                     else 'من ' || to_char(v_start, 'YYYY-MM-DD')
                          || ' إلى ' || to_char(v_end, 'YYYY-MM-DD') end;

  insert into public.subscription_payments (
    company_id, amount, payment_method, notes, created_by, status,
    plan_id, period_start, period_end, receipt_no,
    gateway_id, gateway_mode
  ) values (
    p_company_id, v_amount, v_method, v_notes, auth.uid(), 'pending',
    v_plan.id, v_start, v_end, v_receipt,
    v_gateway.id, case when v_gateway.is_manual then null else p_mode end
  )
  returning id into v_payment_id;

  perform public.admin_audit(
    'payment.attempt_create', 'subscription_payment', v_payment_id,
    v_company.name || ' — ' || v_label,
    p_reason, null,
    jsonb_build_object(
      'amount', v_amount, 'plan', v_plan.name, 'gateway', v_gateway.id,
      'mode', p_mode, 'period_start', v_start, 'period_end', v_end,
      'receipt_no', v_receipt, 'status', 'pending'
    ),
    jsonb_build_object('company_id', p_company_id, 'plan_row_id', p_plan_row_id)
  );

  return jsonb_build_object(
    'payment_id', v_payment_id,
    'receipt_no', v_receipt,
    'amount', v_amount,
    'status', 'pending',
    'gateway_id', v_gateway.id,
    'gateway_mode', case when v_gateway.is_manual then null else p_mode end,
    'is_manual', v_gateway.is_manual,
    'period_start', v_start,
    'period_end', v_end,
    'plan_label', v_label,
    'notes', v_notes
  );
end;
$function$;
revoke all on function public.admin_payment_attempt_create(uuid, uuid, text, text, text) from public, anon;
grant execute on function public.admin_payment_attempt_create(uuid, uuid, text, text, text) to authenticated, service_role;

-- admin_payment_checkout_poll(uuid)
CREATE OR REPLACE FUNCTION public.admin_payment_checkout_poll(p_payment_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_pay     public.subscription_payments;
  v_gateway public.payment_gateways;
  v_req     bigint;
  v_resp    net._http_response;
  v_content jsonb;
  v_path    text;
  v_value   text;
  v_url     text;
  v_ok      integer[] := array[200, 201];
  v_ref     text;
begin
  perform public.require_admin_permission('subscriptions.read');

  select * into v_pay from public.subscription_payments where id = p_payment_id;
  if not found then
    raise exception 'payment_not_found' using errcode = 'P0002';
  end if;
  if v_pay.checkout_started_at is null then
    raise exception 'checkout_not_started' using errcode = '22023';
  end if;
  if v_pay.checkout_url is not null then
    return jsonb_build_object('payment_id', p_payment_id, 'checkout_url', v_pay.checkout_url, 'status', 'ready');
  end if;

  select * into v_gateway from public.payment_gateways where id = v_pay.gateway_id;

  v_req := nullif(split_part(coalesce(v_pay.gateway_ref, ''), ':', 2), '')::bigint;
  if v_req is null then
    raise exception 'checkout_request_unknown' using errcode = '22023';
  end if;

  select * into v_resp from net._http_response where id = v_req;
  if not found then
    return jsonb_build_object('payment_id', p_payment_id, 'status', 'pending',
                              'message', 'البوابة لم ترد بعد.');
  end if;

  if v_gateway.checkout ? 'ok_status' then
    select coalesce(array_agg((x)::int), v_ok) into v_ok
      from jsonb_array_elements_text(v_gateway.checkout -> 'ok_status') x;
  end if;

  if v_resp.timed_out or v_resp.error_msg is not null then
    return jsonb_build_object('payment_id', p_payment_id, 'status', 'error',
                              'message', coalesce(v_resp.error_msg, 'انتهت المهلة.'));
  end if;

  if not (v_resp.status_code = any (v_ok)) then
    return jsonb_build_object('payment_id', p_payment_id, 'status', 'error',
                              'http_status', v_resp.status_code,
                              'message', left(coalesce(v_resp.content, ''), 400));
  end if;

  begin
    v_content := coalesce(v_resp.content, '{}')::jsonb;
  exception when others then
    return jsonb_build_object('payment_id', p_payment_id, 'status', 'error',
                              'message', 'رد غير مفهوم من البوابة.');
  end;

  v_path := v_gateway.checkout ->> 'url_path';
  v_value := v_content #>> string_to_array(v_path, '.');

  if coalesce(v_value, '') = '' then
    return jsonb_build_object('payment_id', p_payment_id, 'status', 'error',
                              'message', 'البوابة لم ترجع رابط دفع.');
  end if;

  if v_gateway.checkout ? 'follow_up' then
    v_url := replace(v_gateway.checkout #>> array['follow_up', 'url'], '{{value}}', v_value);
    v_url := public.pg_apply_template(
      v_url,
      coalesce((select public_config from public.payment_gateway_configs
                 where gateway_id = v_pay.gateway_id and mode = v_pay.gateway_mode), '{}'::jsonb),
      (select coalesce(jsonb_object_agg(s.secret_name, s.secret_value), '{}'::jsonb)
         from public.payment_gateway_secrets s
        where s.gateway_id = v_pay.gateway_id and s.mode = v_pay.gateway_mode)
    );
  else
    v_url := v_value;
  end if;

  v_ref := coalesce(v_content ->> 'order', v_content ->> 'id', v_pay.receipt_no);

  update public.subscription_payments
     set checkout_url = v_url,
         gateway_ref = v_ref,
         checkout_expires_at = now() + interval '24 hours'
   where id = p_payment_id;

  perform public.admin_audit(
    'payment.checkout_ready', 'subscription_payment', p_payment_id,
    v_pay.receipt_no, null, null,
    jsonb_build_object('gateway_ref', v_ref), jsonb_build_object('gateway_id', v_pay.gateway_id)
  );

  return jsonb_build_object('payment_id', p_payment_id, 'status', 'ready',
                            'checkout_url', v_url, 'gateway_ref', v_ref);
end;
$function$;
revoke all on function public.admin_payment_checkout_poll(uuid) from public, anon;
grant execute on function public.admin_payment_checkout_poll(uuid) to authenticated, service_role;

-- admin_payment_checkout_start(uuid)
CREATE OR REPLACE FUNCTION public.admin_payment_checkout_start(p_payment_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_pay      public.subscription_payments;
  v_gateway  public.payment_gateways;
  v_cfg      public.payment_gateway_configs;
  v_secrets  jsonb := '{}'::jsonb;
  v_url      text;
  v_headers  jsonb := '{}'::jsonb;
  v_body_txt text;
  v_key      text;
  v_val      text;
  v_req      bigint;
  v_amount   text;
begin
  perform public.require_admin_permission('subscriptions.write');

  select * into v_pay from public.subscription_payments where id = p_payment_id;
  if not found then
    raise exception 'payment_not_found' using errcode = 'P0002';
  end if;
  if v_pay.status <> 'pending' then
    raise exception 'payment_not_pending' using errcode = '22023';
  end if;
  if v_pay.gateway_id is null or v_pay.gateway_mode is null then
    raise exception 'payment_has_no_gateway' using errcode = '22023';
  end if;

  select * into v_gateway from public.payment_gateways where id = v_pay.gateway_id;
  if not found or not (v_gateway.checkout ? 'url') then
    raise exception 'checkout_not_supported' using errcode = '22023';
  end if;

  select * into v_cfg from public.payment_gateway_configs
   where gateway_id = v_pay.gateway_id and mode = v_pay.gateway_mode;
  if not found or not coalesce(v_cfg.is_enabled, false) then
    raise exception 'gateway_disabled' using errcode = '22023';
  end if;

  v_url := v_gateway.checkout #>> array['url', v_pay.gateway_mode];
  if coalesce(v_url, '') = '' then
    raise exception 'checkout_not_available_in_mode' using errcode = '22023';
  end if;

  select coalesce(jsonb_object_agg(s.secret_name, s.secret_value), '{}'::jsonb)
    into v_secrets
    from public.payment_gateway_secrets s
   where s.gateway_id = v_pay.gateway_id and s.mode = v_pay.gateway_mode;

  v_amount := to_char(coalesce(v_pay.amount, 0), 'FM9999999990.00');

  -- استبدال قيم الدفعة فوق قالب البوابة
  v_url := replace(v_url, '{{amount}}', v_amount);
  v_body_txt := (v_gateway.checkout -> 'body')::text;
  v_body_txt := replace(v_body_txt, '{{amount}}', v_amount);
  v_body_txt := replace(v_body_txt, '{{amount_cents}}',
                        ((coalesce(v_pay.amount, 0) * 100)::bigint)::text);
  v_body_txt := replace(v_body_txt, '{{order_ref}}', v_pay.receipt_no);
  v_body_txt := replace(v_body_txt, '{{item_name}}', coalesce(v_pay.notes, 'اشتراك حسابي'));
  v_body_txt := replace(v_body_txt, '{{return_url}}', 'https://hesaby.pages.dev/subscription');
  v_body_txt := public.pg_apply_template(
    v_body_txt, coalesce(v_cfg.public_config, '{}'::jsonb), v_secrets
  );
  v_url := public.pg_apply_template(v_url, coalesce(v_cfg.public_config, '{}'::jsonb), v_secrets);

  for v_key, v_val in select key, value #>> '{}' from jsonb_each(coalesce(v_gateway.checkout -> 'headers', '{}'::jsonb)) loop
    v_headers := v_headers || jsonb_build_object(
      v_key, public.pg_apply_template(v_val, coalesce(v_cfg.public_config, '{}'::jsonb), v_secrets)
    );
  end loop;

  v_req := net.http_post(
    url := v_url,
    body := v_body_txt::jsonb,
    headers := case when v_headers = '{}'::jsonb
                    then '{"Content-Type":"application/json"}'::jsonb
                    else v_headers end,
    timeout_milliseconds := 15000
  );

  update public.subscription_payments
     set checkout_started_at = now(),
         gateway_ref = coalesce(gateway_ref, 'req:' || v_req)
   where id = p_payment_id;

  perform public.admin_audit(
    'payment.checkout_start', 'subscription_payment', p_payment_id,
    v_pay.receipt_no, null, null,
    jsonb_build_object('request_id', v_req, 'gateway', v_pay.gateway_id, 'mode', v_pay.gateway_mode),
    jsonb_build_object('gateway_id', v_pay.gateway_id)
  );

  return jsonb_build_object('payment_id', p_payment_id, 'request_id', v_req, 'url', v_url);
end;
$function$;
revoke all on function public.admin_payment_checkout_start(uuid) from public, anon;
grant execute on function public.admin_payment_checkout_start(uuid) to authenticated, service_role;

-- admin_payment_verify(uuid, boolean)
CREATE OR REPLACE FUNCTION public.admin_payment_verify(p_payment_id uuid, p_verify boolean DEFAULT true)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_before jsonb;
  v_after  jsonb;
  v_name   text;
begin
  perform public.require_admin_permission('revenue.write');

  select to_jsonb(sp.*), c.name into v_before, v_name
    from public.subscription_payments sp
    left join public.companies c on c.id = sp.company_id
   where sp.id = p_payment_id;

  if v_before is null then
    raise exception 'payment not found' using errcode = 'P0002';
  end if;

  update public.subscription_payments
     set status      = case when p_verify then 'received' else 'pending' end,
         verified_by = case when p_verify then auth.uid() else null end,
         verified_at = case when p_verify then now() else null end
   where id = p_payment_id
  returning to_jsonb(subscription_payments.*) into v_after;

  perform public.admin_audit(
    p_action       => case when p_verify then 'payment.verify' else 'payment.unverify' end,
    p_entity_type  => 'subscription_payment',
    p_entity_id    => p_payment_id,
    p_entity_label => v_name,
    p_reason       => null,
    p_before       => v_before,
    p_after        => v_after
  );
end;
$function$;
revoke all on function public.admin_payment_verify(uuid, boolean) from public, anon;
grant execute on function public.admin_payment_verify(uuid, boolean) to authenticated, service_role;

-- admin_perf_summary(integer)
CREATE OR REPLACE FUNCTION public.admin_perf_summary(p_days integer DEFAULT 7)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_since timestamptz := now() - make_interval(days => greatest(1, least(coalesce(p_days, 7), 90)));
  v_result jsonb;
begin
  perform public.require_admin_permission('performance.read');

  select jsonb_build_object(
    'since', v_since,
    'samples', (select count(*) from public.perf_samples where occurred_at >= v_since),
    'by_metric', (
      select coalesce(jsonb_agg(row_to_json(t)), '[]'::jsonb)
        from (
          select metric,
                 count(*) as samples,
                 round(avg(value_ms)::numeric, 1) as avg_ms,
                 round(percentile_cont(0.5) within group (order by value_ms)::numeric, 1) as p50_ms,
                 round(percentile_cont(0.95) within group (order by value_ms)::numeric, 1) as p95_ms,
                 round(max(value_ms)::numeric, 1) as max_ms
            from public.perf_samples
           where occurred_at >= v_since
           group by metric
           order by count(*) desc
        ) t
    ),
    'slowest_screens', (
      select coalesce(jsonb_agg(row_to_json(t)), '[]'::jsonb)
        from (
          select coalesce(screen, '(بدون شاشة)') as screen,
                 count(*) as samples,
                 round(avg(value_ms)::numeric, 1) as avg_ms,
                 round(percentile_cont(0.95) within group (order by value_ms)::numeric, 1) as p95_ms
            from public.perf_samples
           where occurred_at >= v_since
           group by 1
           order by avg(value_ms) desc
           limit 15
        ) t
    )
  ) into v_result;

  return v_result;
end;
$function$;
revoke all on function public.admin_perf_summary(integer) from public, anon;
grant execute on function public.admin_perf_summary(integer) to authenticated, service_role;

-- admin_plan_save(uuid, jsonb, text)
CREATE OR REPLACE FUNCTION public.admin_plan_save(p_id uuid, p_payload jsonb, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_name      text := btrim(coalesce(p_payload ->> 'name', ''));
  v_label     text := btrim(coalesce(p_payload ->> 'label', ''));
  v_price     numeric := coalesce((p_payload ->> 'price')::numeric, 0);
  v_cycle     text := coalesce(p_payload ->> 'billing_cycle', 'monthly');
  v_package   text := nullif(btrim(coalesce(p_payload ->> 'package_key', '')), '');
  v_tier      text := nullif(btrim(coalesce(p_payload ->> 'tier', '')), '');
  v_duration  integer;
  v_features  jsonb := coalesce(p_payload -> 'features', '{}'::jsonb);
  v_before    jsonb;
  v_after     jsonb;
  v_id        uuid := p_id;
  v_int       integer;
  v_key       text;
  v_nullable  text[] := array['max_users','max_branches','max_products','max_invoices_month','max_reps','max_devices','storage_mb'];
  v_limits    jsonb := '{}'::jsonb;
begin
  perform public.require_admin_permission('subscriptions.write');

  if v_name = '' or v_label = '' then
    raise exception 'name_and_label_required' using errcode = '22023';
  end if;
  if v_cycle not in ('monthly', 'yearly', 'lifetime') then
    raise exception 'billing_cycle_invalid' using errcode = '22023';
  end if;
  if v_tier is not null and v_tier not in ('basic', 'pro') then
    raise exception 'tier_invalid' using errcode = '22023';
  end if;
  if v_price < 0 then
    raise exception 'price_negative' using errcode = '22023';
  end if;
  if v_features is not null and jsonb_typeof(v_features) <> 'object' then
    raise exception 'features_not_object' using errcode = '22023';
  end if;

  v_duration := case v_cycle when 'monthly' then 30 when 'yearly' then 365 else null end;

  -- الحدود: رقم صحيح غير سالب أو NULL (بلا حد)
  foreach v_key in array v_nullable loop
    if p_payload ? v_key and p_payload ->> v_key is not null and btrim(p_payload ->> v_key) <> '' then
      begin
        v_int := (p_payload ->> v_key)::integer;
      exception when others then
        raise exception 'limit_not_integer: %', v_key using errcode = '22023';
      end;
      if v_int < 0 then
        raise exception 'limit_negative: %', v_key using errcode = '22023';
      end if;
      v_limits := v_limits || jsonb_build_object(v_key, v_int);
    else
      v_limits := v_limits || jsonb_build_object(v_key, null);
    end if;
  end loop;

  if v_id is null then
    if exists (select 1 from public.subscription_plans p where p.name = v_name) then
      raise exception 'plan_name_taken' using errcode = '23505';
    end if;

    insert into public.subscription_plans (
      name, label, price, duration_days, tier, billing_cycle, package_key,
      max_users, max_products, max_invoices_month, max_branches, max_reps,
      max_devices, storage_mb, features, is_active, sort_order
    ) values (
      v_name, v_label, v_price, v_duration, v_tier, v_cycle, v_package,
      (v_limits ->> 'max_users')::integer,
      (v_limits ->> 'max_products')::integer,
      (v_limits ->> 'max_invoices_month')::integer,
      (v_limits ->> 'max_branches')::integer,
      (v_limits ->> 'max_reps')::integer,
      (v_limits ->> 'max_devices')::integer,
      (v_limits ->> 'storage_mb')::integer,
      v_features,
      coalesce((p_payload ->> 'is_active')::boolean, true),
      coalesce((p_payload ->> 'sort_order')::integer, 100)
    )
    returning id into v_id;

    select to_jsonb(p) into v_after from public.subscription_plans p where p.id = v_id;

    perform public.admin_audit(
      'plan.create', 'subscription_plan', v_id, v_label,
      p_reason, null, v_after, jsonb_build_object('name', v_name)
    );

    return v_after;
  end if;

  select to_jsonb(p) into v_before from public.subscription_plans p where p.id = v_id;
  if v_before is null then
    raise exception 'plan_not_found' using errcode = 'P0002';
  end if;

  if exists (select 1 from public.subscription_plans p where p.name = v_name and p.id <> v_id) then
    raise exception 'plan_name_taken' using errcode = '23505';
  end if;

  update public.subscription_plans
     set name               = v_name,
         label              = v_label,
         price              = v_price,
         duration_days      = v_duration,
         tier               = v_tier,
         billing_cycle      = v_cycle,
         package_key        = v_package,
         max_users          = (v_limits ->> 'max_users')::integer,
         max_products       = (v_limits ->> 'max_products')::integer,
         max_invoices_month = (v_limits ->> 'max_invoices_month')::integer,
         max_branches       = (v_limits ->> 'max_branches')::integer,
         max_reps           = (v_limits ->> 'max_reps')::integer,
         max_devices        = (v_limits ->> 'max_devices')::integer,
         storage_mb         = (v_limits ->> 'storage_mb')::integer,
         features           = coalesce(v_features, '{}'::jsonb),
         is_active          = coalesce((p_payload ->> 'is_active')::boolean, is_active),
         sort_order         = coalesce((p_payload ->> 'sort_order')::integer, sort_order),
         updated_at         = now()
   where id = v_id
  returning to_jsonb(subscription_plans.*) into v_after;

  perform public.admin_audit(
    'plan.update', 'subscription_plan', v_id, v_label,
    p_reason, v_before, v_after, jsonb_build_object('name', v_name)
  );

  return v_after;
end;
$function$;
revoke all on function public.admin_plan_save(uuid, jsonb, text) from public, anon;
grant execute on function public.admin_plan_save(uuid, jsonb, text) to authenticated, service_role;

-- admin_plan_upsert(uuid, text, text, numeric, integer, text, integer, integer, integer, integer, jsonb, boolean, integer, integer, integer)
CREATE OR REPLACE FUNCTION public.admin_plan_upsert(p_id uuid, p_name text, p_label text, p_price numeric, p_duration_days integer, p_tier text DEFAULT NULL::text, p_max_users integer DEFAULT NULL::integer, p_max_products integer DEFAULT NULL::integer, p_max_invoices_month integer DEFAULT NULL::integer, p_storage_mb integer DEFAULT NULL::integer, p_features jsonb DEFAULT '{}'::jsonb, p_is_active boolean DEFAULT true, p_sort_order integer DEFAULT 100, p_max_branches integer DEFAULT NULL::integer, p_max_reps integer DEFAULT NULL::integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_before jsonb;
  v_after  jsonb;
begin
  perform public.require_admin_permission('subscriptions.write');

  if p_max_branches is not null and p_max_branches < 0 then
    raise exception 'max_branches_negative' using errcode = '22023';
  end if;
  if p_max_reps is not null and p_max_reps < 0 then
    raise exception 'max_reps_negative' using errcode = '22023';
  end if;

  select to_jsonb(p) into v_before
    from public.subscription_plans p where p.id = p_id;

  update public.subscription_plans
     set name               = p_name,
         label              = p_label,
         price              = p_price,
         duration_days      = p_duration_days,
         tier               = p_tier,
         max_users          = p_max_users,
         max_products       = p_max_products,
         max_invoices_month = p_max_invoices_month,
         max_branches       = p_max_branches,
         max_reps           = p_max_reps,
         storage_mb         = p_storage_mb,
         features           = coalesce(p_features, '{}'::jsonb),
         is_active          = p_is_active,
         sort_order         = p_sort_order,
         updated_at         = now()
   where id = p_id;

  if not found then
    raise exception 'plan_not_found' using errcode = 'P0002';
  end if;

  select to_jsonb(p) into v_after
    from public.subscription_plans p where p.id = p_id;

  perform public.admin_audit(
    'plan.update', 'subscription_plan', p_id, p_name,
    'تعديل باقة وحدودها من لوحة المنصة',
    v_before, v_after, null
  );
end;
$function$;
revoke all on function public.admin_plan_upsert(uuid, text, text, numeric, integer, text, integer, integer, integer, integer, jsonb, boolean, integer, integer, integer) from public, anon;
grant execute on function public.admin_plan_upsert(uuid, text, text, numeric, integer, text, integer, integer, integer, integer, jsonb, boolean, integer, integer, integer) to authenticated, service_role;

-- admin_platform_setting_set(text, jsonb, text)
CREATE OR REPLACE FUNCTION public.admin_platform_setting_set(p_key text, p_value jsonb, p_reason text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_before jsonb;
  v_after  jsonb;
begin
  perform public.require_admin_permission('settings.write');

  if p_key is null or length(trim(p_key)) = 0 then
    raise exception 'المفتاح مطلوب' using errcode = '22023';
  end if;

  select to_jsonb(s.*) into v_before from public.platform_settings s where s.key = p_key;

  insert into public.platform_settings as ps (key, value, updated_at, updated_by)
  values (p_key, p_value, now(), auth.uid())
  on conflict (key) do update
    set value      = excluded.value,
        updated_at = now(),
        updated_by = auth.uid()
  returning to_jsonb(ps.*) into v_after;

  perform public.admin_audit(
    p_action       => 'settings.set',
    p_entity_type  => 'platform_setting',
    p_entity_id    => null,
    p_entity_label => p_key,
    p_reason       => p_reason,
    p_before       => v_before,
    p_after        => v_after
  );
end;
$function$;
revoke all on function public.admin_platform_setting_set(text, jsonb, text) from public, anon;
grant execute on function public.admin_platform_setting_set(text, jsonb, text) to authenticated, service_role;

-- admin_reject_stock_request(uuid, uuid, text)
CREATE OR REPLACE FUNCTION public.admin_reject_stock_request(p_company_id uuid, p_request_id uuid, p_admin_notes text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then raise exception 'Permission denied'; end if;

  update custody_stock_requests set status = 'rejected', admin_notes = p_admin_notes, updated_at = now()
  where id = p_request_id and company_id = p_company_id and status = 'pending';

  if not found then raise exception 'Request not found or already processed'; end if;
  return jsonb_build_object('status', 'rejected');
end $function$;
revoke all on function public.admin_reject_stock_request(uuid, uuid, text) from public, anon;
grant execute on function public.admin_reject_stock_request(uuid, uuid, text) to authenticated, service_role;

-- admin_rep_set_active(uuid, boolean, text)
CREATE OR REPLACE FUNCTION public.admin_rep_set_active(p_sales_rep_id uuid, p_active boolean, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_before        public.sales_reps;
  v_company       text;
  v_email         text;
  v_sessions      int := 0;
  v_banned        boolean := false;
  v_unbanned      boolean := false;
  v_last_action   text;
begin
  perform public.require_admin_permission('users.write');

  if p_reason is null or btrim(p_reason) = '' then
    raise exception 'reason_required' using errcode = '22023';
  end if;

  select * into v_before from public.sales_reps where id = p_sales_rep_id;
  if not found then
    raise exception 'rep_not_found' using errcode = 'P0002';
  end if;

  select c.name into v_company from public.companies c where c.id = v_before.company_id;
  select u.email::text into v_email from auth.users u where u.id = v_before.user_id;

  update public.sales_reps
     set is_active = p_active, updated_at = now()
   where id = p_sales_rep_id;

  if v_before.user_id is not null then
    if not p_active then
      -- منع الدخول + إنهاء الجلسات المفتوحة
      update auth.users
         set banned_until = timestamptz 'infinity', updated_at = now()
       where id = v_before.user_id;
      v_banned := true;

      with gone as (delete from auth.sessions where user_id = v_before.user_id returning 1)
      select count(*) into v_sessions from gone;
    else
      -- نفكّ الحظر فقط لو آخر إجراء مسجّل على هذا المندوب هو الإيقاف
      select a.action into v_last_action
        from public.audit_logs a
       where a.entity_type = 'sales_rep' and a.entity_id = p_sales_rep_id
         and a.action in ('rep.deactivated', 'rep.activated')
       order by a.created_at desc
       limit 1;

      if v_last_action = 'rep.deactivated' then
        update auth.users
           set banned_until = null, updated_at = now()
         where id = v_before.user_id
           and banned_until is not null;
        v_unbanned := true;
      end if;
    end if;
  end if;

  perform public.admin_audit(
    case when p_active then 'rep.activated' else 'rep.deactivated' end,
    'sales_rep',
    p_sales_rep_id,
    v_company,
    btrim(p_reason),
    jsonb_build_object('is_active', v_before.is_active),
    jsonb_build_object(
      'is_active', p_active,
      'login_blocked', v_banned,
      'login_unblocked', v_unbanned,
      'sessions_terminated', v_sessions
    ),
    jsonb_build_object(
      'company_id', v_before.company_id,
      'user_id', v_before.user_id,
      'email', v_email
    )
  );

  return jsonb_build_object(
    'ok', true,
    'is_active', p_active,
    'login_blocked', v_banned,
    'login_unblocked', v_unbanned,
    'sessions_terminated', v_sessions
  );
end;
$function$;
revoke all on function public.admin_rep_set_active(uuid, boolean, text) from public, anon;
grant execute on function public.admin_rep_set_active(uuid, boolean, text) to authenticated, service_role;

-- admin_reps_list(uuid, uuid, boolean, text)
CREATE OR REPLACE FUNCTION public.admin_reps_list(p_company_id uuid DEFAULT NULL::uuid, p_branch_id uuid DEFAULT NULL::uuid, p_active boolean DEFAULT NULL::boolean, p_search text DEFAULT NULL::text)
 RETURNS TABLE(sales_rep_id uuid, company_id uuid, company_name text, branch_id uuid, branch_name text, user_id uuid, email text, full_name text, phone text, rep_type text, employee_code text, region text, is_active boolean, cash_balance numeric, stock_qty numeric, distinct_products integer, last_visit timestamp with time zone, sessions_count integer, devices_count integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  perform public.require_admin_permission('users.read');

  return query
  select sr.id,
         sr.company_id,
         c.name::text,
         sr.branch_id,
         b.name::text,
         sr.user_id,
         u.email::text,
         coalesce(p.full_name, u.email::text),
         coalesce(sr.phone, p.phone),
         sr.rep_type,
         sr.employee_code,
         sr.region,
         sr.is_active,
         coalesce(rcs.cash_balance, 0),
         coalesce(rcs.total_stock_qty, 0),
         coalesce(rcs.distinct_products, 0),
         (select max(v.visit_date) from public.sales_rep_visits v where v.sales_rep_id = sr.id),
         (select count(*)::int from auth.sessions s where s.user_id = sr.user_id),
         (select count(*)::int from public.user_devices d where d.user_id = sr.user_id)
    from public.sales_reps sr
    join public.companies c on c.id = sr.company_id
    left join public.branches b on b.id = sr.branch_id
    left join auth.users u on u.id = sr.user_id
    left join public.profiles p on p.user_id = sr.user_id
    left join public.rep_custody_summary rcs on rcs.sales_rep_id = sr.id
   where (p_company_id is null or sr.company_id = p_company_id)
     and (p_branch_id is null or sr.branch_id = p_branch_id)
     and (p_active is null or sr.is_active = p_active)
     and (
       p_search is null or btrim(p_search) = ''
       or u.email ilike '%' || btrim(p_search) || '%'
       or coalesce(p.full_name, '') ilike '%' || btrim(p_search) || '%'
       or coalesce(sr.employee_code, '') ilike '%' || btrim(p_search) || '%'
       or coalesce(sr.phone, '') ilike '%' || btrim(p_search) || '%'
       or coalesce(sr.region, '') ilike '%' || btrim(p_search) || '%'
     )
   order by c.name, sr.created_at;
end;
$function$;
revoke all on function public.admin_reps_list(uuid, uuid, boolean, text) from public, anon;
grant execute on function public.admin_reps_list(uuid, uuid, boolean, text) to authenticated, service_role;

-- admin_session_elevated()
CREATE OR REPLACE FUNCTION public.admin_session_elevated()
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_sid uuid;
  v_ok  boolean := false;
begin
  if v_uid is null then
    return false;
  end if;

  begin
    v_sid := nullif(current_setting('request.jwt.claims', true)::json ->> 'session_id', '')::uuid;
  exception when others then
    return false;                       -- توكن بلا session_id: لا ترقية
  end;

  if v_sid is null then
    return false;
  end if;

  -- لا معنى لترقية حساب بلا عامل موثّق
  if not exists (
    select 1 from auth.mfa_factors f
     where f.user_id = v_uid and f.status = 'verified'
  ) then
    return false;
  end if;

  begin
    select true into v_ok
      from public.admin_session_elevations e
     where e.session_id = v_sid
       and e.user_id = v_uid
       and e.elevated_until > now()
     limit 1;
  exception when others then
    return false;                       -- أي خطأ = لا ترقية
  end;

  return coalesce(v_ok, false);
end;
$function$;
revoke all on function public.admin_session_elevated() from public, anon;
grant execute on function public.admin_session_elevated() to authenticated, service_role;

-- admin_sessions_list(text, integer, integer)
CREATE OR REPLACE FUNCTION public.admin_sessions_list(p_search text DEFAULT NULL::text, p_limit integer DEFAULT 100, p_offset integer DEFAULT 0)
 RETURNS TABLE(session_id uuid, user_id uuid, email text, full_name text, created_at timestamp with time zone, refreshed_at timestamp with time zone, not_after timestamp with time zone, ip inet, user_agent text, aal text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  perform public.require_admin_permission('devices.read');

  return query
  select s.id, s.user_id, u.email::text, p.full_name,
         s.created_at, s.refreshed_at::timestamptz, s.not_after,
         s.ip, s.user_agent, s.aal::text
    from auth.sessions s
    join auth.users u on u.id = s.user_id
    left join public.profiles p on p.user_id = s.user_id
   where p_search is null
      or length(trim(p_search)) = 0
      or u.email ilike '%' || p_search || '%'
      or p.full_name ilike '%' || p_search || '%'
   order by coalesce(s.refreshed_at, s.created_at) desc
   limit greatest(1, least(coalesce(p_limit, 100), 500))
  offset greatest(0, coalesce(p_offset, 0));
end;
$function$;
revoke all on function public.admin_sessions_list(text, integer, integer) from public, anon;
grant execute on function public.admin_sessions_list(text, integer, integer) to authenticated, service_role;

-- admin_support_grant(uuid, text, integer)
CREATE OR REPLACE FUNCTION public.admin_support_grant(p_company_id uuid, p_reason text, p_minutes integer DEFAULT 60)
 RETURNS company_support_grants
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_actor uuid := auth.uid();
  v_row   public.company_support_grants;
  v_name  text;
begin
  perform public.require_admin_permission('companies.support');

  if p_reason is null or length(trim(p_reason)) = 0 then
    raise exception 'سبب الوصول مطلوب' using errcode = '22023';
  end if;
  if coalesce(p_minutes, 0) < 5 or coalesce(p_minutes, 0) > 1440 then
    raise exception 'المدة يجب أن تكون بين 5 و1440 دقيقة' using errcode = '22023';
  end if;

  select c.name into v_name from public.companies c where c.id = p_company_id;
  if v_name is null then
    raise exception 'company not found' using errcode = 'P0002';
  end if;

  insert into public.company_support_grants (company_id, admin_user_id, reason, expires_at)
  values (p_company_id, v_actor, p_reason, now() + make_interval(mins => p_minutes))
  returning * into v_row;

  perform public.admin_audit(
    p_action       => 'company.support_access_grant',
    p_entity_type  => 'company',
    p_entity_id    => p_company_id,
    p_entity_label => v_name,
    p_reason       => p_reason,
    p_after        => to_jsonb(v_row)
  );

  return v_row;
end;
$function$;
revoke all on function public.admin_support_grant(uuid, text, integer) from public, anon;
grant execute on function public.admin_support_grant(uuid, text, integer) to authenticated, service_role;

-- admin_support_list(text, text, integer, integer)
CREATE OR REPLACE FUNCTION public.admin_support_list(p_search text DEFAULT NULL::text, p_status text DEFAULT NULL::text, p_limit integer DEFAULT 100, p_offset integer DEFAULT 0)
 RETURNS TABLE(id uuid, subject text, company_id uuid, company_name text, status text, priority text, category text, assigned_to uuid, assignee_email text, created_at timestamp with time zone, updated_at timestamp with time zone, first_response_at timestamp with time zone, replies integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  perform public.require_admin_permission('support.read');

  return query
  select t.id, t.subject, t.company_id, c.name,
         t.status, t.priority, t.category, t.assigned_to,
         au.email::text,
         t.created_at, t.updated_at, t.first_response_at,
         (select count(*)::int from public.ticket_replies r where r.ticket_id = t.id)
    from public.support_tickets t
    left join public.companies c on c.id = t.company_id
    left join auth.users au on au.id = t.assigned_to
   where (p_status is null or p_status = '' or t.status = p_status)
     and (p_search is null or length(trim(p_search)) = 0
          or t.subject ilike '%' || p_search || '%'
          or c.name ilike '%' || p_search || '%')
   order by
     case coalesce(t.status, 'open')
       when 'open' then 0 when 'in_progress' then 1 when 'pending' then 2 else 3 end,
     t.created_at desc
   limit greatest(1, least(coalesce(p_limit, 100), 500))
  offset greatest(0, coalesce(p_offset, 0));
end;
$function$;
revoke all on function public.admin_support_list(text, text, integer, integer) from public, anon;
grant execute on function public.admin_support_list(text, text, integer, integer) to authenticated, service_role;

-- admin_support_revoke(uuid, text)
CREATE OR REPLACE FUNCTION public.admin_support_revoke(p_grant_id uuid, p_reason text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_before jsonb;
  v_name   text;
begin
  perform public.require_admin_permission('companies.support');

  select to_jsonb(g.*), c.name into v_before, v_name
    from public.company_support_grants g
    join public.companies c on c.id = g.company_id
   where g.id = p_grant_id;

  if v_before is null then
    raise exception 'grant not found' using errcode = 'P0002';
  end if;

  update public.company_support_grants
     set revoked_at = now(), revoked_by = auth.uid()
   where id = p_grant_id;

  perform public.admin_audit(
    p_action       => 'company.support_access_revoke',
    p_entity_type  => 'company',
    p_entity_id    => (v_before->>'company_id')::uuid,
    p_entity_label => v_name,
    p_reason       => p_reason,
    p_before       => v_before,
    p_after        => null
  );
end;
$function$;
revoke all on function public.admin_support_revoke(uuid, text) from public, anon;
grant execute on function public.admin_support_revoke(uuid, text) to authenticated, service_role;

-- admin_team_list()
CREATE OR REPLACE FUNCTION public.admin_team_list()
 RETURNS TABLE(user_id uuid, email text, full_name text, role_id text, role_name_ar text, is_active boolean, created_at timestamp with time zone, last_sign_in timestamp with time zone, mfa_enabled boolean)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  perform public.require_admin_permission('team.read');

  return query
  select s.user_id,
         u.email::text,
         p.full_name,
         s.role_id,
         r.name_ar,
         s.is_active,
         s.created_at,
         u.last_sign_in_at,
         exists (
           select 1 from auth.mfa_factors f
            where f.user_id = s.user_id
              and f.status = 'verified'
         )
    from public.admin_staff s
    join auth.users u on u.id = s.user_id
    left join public.profiles p on p.user_id = s.user_id
    left join public.admin_roles r on r.id = s.role_id
   order by r.rank nulls last, s.created_at;
end;
$function$;
revoke all on function public.admin_team_list() from public, anon;
grant execute on function public.admin_team_list() to authenticated, service_role;

-- admin_terminate_session(uuid)
CREATE OR REPLACE FUNCTION public.admin_terminate_session(p_session_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_row jsonb;
  v_email text;
begin
  perform public.require_admin_permission('devices.write');

  select to_jsonb(s.*) into v_row from auth.sessions s where s.id = p_session_id;
  if v_row is null then
    raise exception 'session not found' using errcode = 'P0002';
  end if;

  delete from auth.sessions where id = p_session_id;

  select u.email into v_email from auth.users u where u.id = (v_row->>'user_id')::uuid;

  perform public.admin_audit(
    p_action       => 'session.terminate',
    p_entity_type  => 'session',
    p_entity_id    => p_session_id,
    p_entity_label => v_email,
    p_reason       => null,
    p_before       => v_row,
    p_after        => null
  );
end;
$function$;
revoke all on function public.admin_terminate_session(uuid) from public, anon;
grant execute on function public.admin_terminate_session(uuid) to authenticated, service_role;

-- admin_terminate_user_sessions(uuid)
CREATE OR REPLACE FUNCTION public.admin_terminate_user_sessions(p_user_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_count int;
  v_email text;
begin
  perform public.require_admin_permission('devices.write');

  select u.email into v_email from auth.users u where u.id = p_user_id;
  if v_email is null then
    raise exception 'user not found' using errcode = 'P0002';
  end if;

  with gone as (delete from auth.sessions where user_id = p_user_id returning 1)
  select count(*) into v_count from gone;

  perform public.admin_audit(
    p_action       => 'session.terminate_all',
    p_entity_type  => 'user',
    p_entity_id    => p_user_id,
    p_entity_label => v_email,
    p_reason       => null,
    p_before       => jsonb_build_object('sessions', v_count),
    p_after        => null
  );

  return v_count;
end;
$function$;
revoke all on function public.admin_terminate_user_sessions(uuid) from public, anon;
grant execute on function public.admin_terminate_user_sessions(uuid) to authenticated, service_role;

-- admin_ticket_detail(uuid)
CREATE OR REPLACE FUNCTION public.admin_ticket_detail(p_ticket_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_ticket jsonb;
begin
  perform public.require_admin_permission('support.read');

  select to_jsonb(t.*) into v_ticket
    from public.support_tickets t where t.id = p_ticket_id;

  if v_ticket is null then
    raise exception 'ticket not found' using errcode = 'P0002';
  end if;

  return v_ticket || jsonb_build_object(
    'company_name', (select c.name from public.companies c where c.id = (v_ticket->>'company_id')::uuid),
    'replies', (
      select coalesce(jsonb_agg(to_jsonb(r) order by r.created_at), '[]'::jsonb)
        from public.ticket_replies r where r.ticket_id = p_ticket_id
    ),
    'notes', (
      select coalesce(jsonb_agg(to_jsonb(n) order by n.created_at), '[]'::jsonb)
        from public.ticket_notes n where n.ticket_id = p_ticket_id
    )
  );
end;
$function$;
revoke all on function public.admin_ticket_detail(uuid) from public, anon;
grant execute on function public.admin_ticket_detail(uuid) to authenticated, service_role;

-- admin_ticket_reply(uuid, text, boolean)
CREATE OR REPLACE FUNCTION public.admin_ticket_reply(p_ticket_id uuid, p_body text, p_is_internal boolean DEFAULT false)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_actor uuid := auth.uid();
  v_ticket public.support_tickets;
begin
  perform public.require_admin_permission('support.write');

  if p_body is null or length(trim(p_body)) = 0 then
    raise exception 'نص الرد مطلوب' using errcode = '22023';
  end if;

  select * into v_ticket from public.support_tickets where id = p_ticket_id;
  if v_ticket.id is null then
    raise exception 'ticket not found' using errcode = 'P0002';
  end if;

  if p_is_internal then
    insert into public.ticket_notes (ticket_id, author_id, body)
    values (p_ticket_id, v_actor, p_body);
  else
    insert into public.ticket_replies (ticket_id, sender_id, message, is_admin_reply)
    values (p_ticket_id, v_actor, p_body, true);

    update public.support_tickets
       set first_response_at = coalesce(first_response_at, now()),
           updated_at        = now(),
           updated_by        = v_actor,
           status            = case when coalesce(status, 'open') = 'open' then 'in_progress' else status end
     where id = p_ticket_id;
  end if;

  perform public.admin_audit(
    p_action       => case when p_is_internal then 'ticket.internal_note' else 'ticket.reply' end,
    p_entity_type  => 'support_ticket',
    p_entity_id    => p_ticket_id,
    p_entity_label => v_ticket.subject,
    p_reason       => null,
    p_after        => jsonb_build_object('internal', p_is_internal, 'length', length(p_body))
  );
end;
$function$;
revoke all on function public.admin_ticket_reply(uuid, text, boolean) from public, anon;
grant execute on function public.admin_ticket_reply(uuid, text, boolean) to authenticated, service_role;

-- admin_ticket_update(uuid, text, text, text, uuid)
CREATE OR REPLACE FUNCTION public.admin_ticket_update(p_ticket_id uuid, p_status text DEFAULT NULL::text, p_priority text DEFAULT NULL::text, p_category text DEFAULT NULL::text, p_assigned_to uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_before jsonb;
  v_after  jsonb;
begin
  perform public.require_admin_permission('support.write');

  select to_jsonb(t.*) into v_before from public.support_tickets t where t.id = p_ticket_id;
  if v_before is null then
    raise exception 'ticket not found' using errcode = 'P0002';
  end if;

  update public.support_tickets
     set status      = coalesce(p_status, status),
         priority    = coalesce(p_priority, priority),
         category    = coalesce(p_category, category),
         assigned_to = coalesce(p_assigned_to, assigned_to),
         closed_at   = case when p_status in ('closed', 'resolved') then now() else closed_at end,
         updated_at  = now(),
         updated_by  = auth.uid()
   where id = p_ticket_id
  returning to_jsonb(support_tickets.*) into v_after;

  perform public.admin_audit(
    p_action       => 'ticket.update',
    p_entity_type  => 'support_ticket',
    p_entity_id    => p_ticket_id,
    p_entity_label => v_before->>'subject',
    p_reason       => null,
    p_before       => v_before,
    p_after        => v_after
  );
end;
$function$;
revoke all on function public.admin_ticket_update(uuid, text, text, text, uuid) from public, anon;
grant execute on function public.admin_ticket_update(uuid, text, text, text, uuid) to authenticated, service_role;

-- admin_trusted_device_create(text)
CREATE OR REPLACE FUNCTION public.admin_trusted_device_create(p_label text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'extensions'
AS $function$
declare
  v_uid    uuid := auth.uid();
  v_token  text;
  v_hash   text;
  v_id     uuid;
  v_count  int;
  v_oldest uuid;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;
  if not exists (select 1 from public.admin_staff s where s.user_id = v_uid and s.is_active) then
    raise exception 'not_admin' using errcode = '42501';
  end if;
  if public.admin_aal() <> 'aal2' then
    raise exception 'mfa_required' using errcode = '42501';
  end if;
  if not exists (select 1 from auth.mfa_factors f where f.user_id = v_uid and f.status = 'verified') then
    raise exception 'no_verified_factor' using errcode = '42501';
  end if;

  -- سقف ٥ أجهزة: أقدم واحد يُلغى تلقائيًا
  select count(*) into v_count
    from public.admin_trusted_devices d
   where d.user_id = v_uid and d.revoked_at is null and d.expires_at > now();

  if v_count >= 5 then
    select d.id into v_oldest
      from public.admin_trusted_devices d
     where d.user_id = v_uid and d.revoked_at is null
     order by d.created_at
     limit 1;
    update public.admin_trusted_devices
       set revoked_at = now(), revoked_reason = 'auto_limit'
     where id = v_oldest;
    delete from public.admin_session_elevations where device_id = v_oldest;
  end if;

  v_token := encode(gen_random_bytes(32), 'hex');
  v_hash  := encode(sha256(convert_to(v_token, 'UTF8')), 'hex');

  insert into public.admin_trusted_devices
    (user_id, token_hash, label, user_agent, ip, expires_at)
  values (
    v_uid, v_hash,
    left(coalesce(nullif(btrim(p_label), ''), 'جهاز'), 80),
    left(public.request_header('user-agent'), 300),
    case when split_part(coalesce(public.request_header('x-forwarded-for'), ''), ',', 1)
              ~ '^[0-9]{1,3}(\.[0-9]{1,3}){3}$'
         then split_part(public.request_header('x-forwarded-for'), ',', 1)::inet else null end,
    now() + interval '30 days'
  )
  returning id into v_id;

  perform public.admin_audit(
    'mfa.device_trusted', 'admin_user', v_uid, null,
    'تعليم جهاز موثوق لمدة ٣٠ يومًا',
    null,
    jsonb_build_object('device_id', v_id, 'label', p_label, 'expires_at', now() + interval '30 days'),
    null
  );

  return jsonb_build_object('device_id', v_id, 'token', v_token, 'expires_at', now() + interval '30 days');
end;
$function$;
revoke all on function public.admin_trusted_device_create(text) from public, anon;
grant execute on function public.admin_trusted_device_create(text) to authenticated, service_role;

-- admin_trusted_device_revoke(uuid, text)
CREATE OR REPLACE FUNCTION public.admin_trusted_device_revoke(p_device_id uuid, p_reason text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_dev public.admin_trusted_devices;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;

  select * into v_dev from public.admin_trusted_devices d
   where d.id = p_device_id and d.user_id = v_uid;
  if not found then
    raise exception 'device_not_found' using errcode = 'P0002';
  end if;

  update public.admin_trusted_devices
     set revoked_at = now(), revoked_reason = coalesce(nullif(btrim(p_reason), ''), 'manual')
   where id = p_device_id;

  delete from public.admin_session_elevations where device_id = p_device_id;

  perform public.admin_audit(
    'mfa.device_revoked', 'admin_user', v_uid, null,
    coalesce(nullif(btrim(p_reason), ''), 'إلغاء ثقة جهاز من مركز الأمان'),
    jsonb_build_object('device_id', p_device_id, 'label', v_dev.label),
    jsonb_build_object('revoked', true),
    null
  );
end;
$function$;
revoke all on function public.admin_trusted_device_revoke(uuid, text) from public, anon;
grant execute on function public.admin_trusted_device_revoke(uuid, text) to authenticated, service_role;

-- admin_trusted_devices_list()
CREATE OR REPLACE FUNCTION public.admin_trusted_devices_list()
 RETURNS TABLE(device_id uuid, label text, user_agent text, ip text, created_at timestamp with time zone, last_used_at timestamp with time zone, expires_at timestamp with time zone, is_current boolean)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_sid uuid;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;

  begin
    v_sid := nullif(current_setting('request.jwt.claims', true)::json ->> 'session_id', '')::uuid;
  exception when others then
    v_sid := null;
  end;

  return query
  select d.id, d.label, d.user_agent, d.ip::text, d.created_at, d.last_used_at, d.expires_at,
         exists (
           select 1 from public.admin_session_elevations e
            where e.device_id = d.id and e.session_id = v_sid and e.elevated_until > now()
         )
    from public.admin_trusted_devices d
   where d.user_id = v_uid and d.revoked_at is null and d.expires_at > now()
   order by d.created_at desc;
end;
$function$;
revoke all on function public.admin_trusted_devices_list() from public, anon;
grant execute on function public.admin_trusted_devices_list() to authenticated, service_role;

-- admin_trusted_devices_revoke_all(text)
CREATE OR REPLACE FUNCTION public.admin_trusted_devices_revoke_all(p_reason text DEFAULT NULL::text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_n int;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;

  update public.admin_trusted_devices
     set revoked_at = now(), revoked_reason = coalesce(nullif(btrim(p_reason), ''), 'revoke_all')
   where user_id = v_uid and revoked_at is null;
  get diagnostics v_n = row_count;

  delete from public.admin_session_elevations where user_id = v_uid;

  if v_n > 0 then
    perform public.admin_audit(
      'mfa.device_revoked', 'admin_user', v_uid, null,
      coalesce(nullif(btrim(p_reason), ''), 'إلغاء ثقة كل الأجهزة'),
      jsonb_build_object('revoked_count', v_n), jsonb_build_object('revoked_count', 0), null
    );
  end if;

  return v_n;
end;
$function$;
revoke all on function public.admin_trusted_devices_revoke_all(text) from public, anon;
grant execute on function public.admin_trusted_devices_revoke_all(text) to authenticated, service_role;

-- admin_upsert_sales_rep(uuid, uuid, text, uuid, uuid, uuid, text, text, text, boolean)
CREATE OR REPLACE FUNCTION public.admin_upsert_sales_rep(p_company_id uuid, p_user_id uuid, p_rep_type text, p_branch_id uuid, p_warehouse_id uuid DEFAULT NULL::uuid, p_treasury_id uuid DEFAULT NULL::uuid, p_employee_code text DEFAULT NULL::text, p_phone text DEFAULT NULL::text, p_region text DEFAULT NULL::text, p_is_active boolean DEFAULT true)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_branch_ok boolean;
  v_rep_id    uuid;
begin
  if public.has_company_role(p_company_id, array['owner','manager','admin']) is not true then
    raise exception 'PERMISSION_DENIED: فقط المدير أو المالك يمكنه إدارة المندوبين' using errcode = '42501';
  end if;

  if p_rep_type not in ('custody','no_custody') then
    raise exception 'VALIDATION_FAILED: rep_type يجب أن يكون custody أو no_custody' using errcode = '22023';
  end if;

  if p_branch_id is null then
    raise exception 'VALIDATION_FAILED: branch_id مطلوب' using errcode = '22023';
  end if;

  select true into v_branch_ok from public.branches where id = p_branch_id and company_id = p_company_id;
  if v_branch_ok is not true then
    raise exception 'VALIDATION_FAILED: الفرع لا ينتمي للشركة' using errcode = '22023';
  end if;

  if not exists (select 1 from public.company_members where company_id = p_company_id and user_id = p_user_id and is_active = true) then
    raise exception 'VALIDATION_FAILED: المستخدم ليس عضوًا نشطًا في الشركة' using errcode = '22023';
  end if;

  insert into public.sales_reps (
    company_id, user_id, rep_type, branch_id, warehouse_id, treasury_id, employee_code, phone, region, is_active
  ) values (
    p_company_id, p_user_id, p_rep_type, p_branch_id, p_warehouse_id, p_treasury_id, p_employee_code, p_phone, p_region, p_is_active
  )
  on conflict (company_id, user_id) do update
    set rep_type = excluded.rep_type, branch_id = excluded.branch_id, warehouse_id = excluded.warehouse_id,
        treasury_id = excluded.treasury_id, employee_code = excluded.employee_code, phone = excluded.phone,
        region = excluded.region, is_active = excluded.is_active, updated_at = now()
  returning id into v_rep_id;

  return v_rep_id;
end;
$function$;
revoke all on function public.admin_upsert_sales_rep(uuid, uuid, text, uuid, uuid, uuid, text, text, text, boolean) from public, anon;
grant execute on function public.admin_upsert_sales_rep(uuid, uuid, text, uuid, uuid, uuid, text, text, text, boolean) to authenticated, service_role;

-- admin_upsert_staff(uuid, text, boolean, text)
CREATE OR REPLACE FUNCTION public.admin_upsert_staff(p_user_id uuid, p_role_id text, p_is_active boolean DEFAULT true, p_notes text DEFAULT NULL::text)
 RETURNS admin_staff
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_actor   uuid := auth.uid();
  v_role    text;
  v_before  jsonb;
  v_after   public.admin_staff;
  v_email   text;
begin
  perform public.require_admin_permission('team.write');

  if p_role_id is null or not exists (select 1 from public.admin_roles r where r.id = p_role_id) then
    raise exception 'دور غير معروف: %', p_role_id using errcode = '22023';
  end if;

  if p_user_id = v_actor then
    raise exception 'لا يمكن للموظف تغيير دوره أو حالة حسابه بنفسه' using errcode = '42501';
  end if;

  -- لا يرقّي أحد نفسه إلى super_admin، ولا يُنزع آخر super_admin
  if p_role_id = 'super_admin' and public.admin_role_of(v_actor) <> 'super_admin' then
    raise exception 'ترقية إلى مدير عام تحتاج مديرًا عامًا' using errcode = '42501';
  end if;

  select to_jsonb(s.*) into v_before from public.admin_staff s where s.user_id = p_user_id;

  if v_before is not null
     and (v_before->>'role_id') = 'super_admin'
     and (p_role_id <> 'super_admin' or p_is_active = false)
     and (select count(*) from public.admin_staff where role_id = 'super_admin' and is_active) <= 1 then
    raise exception 'لا يمكن تعطيل آخر مدير عام' using errcode = '42501';
  end if;

  insert into public.admin_staff (user_id, role_id, is_active, notes, created_by)
  values (p_user_id, p_role_id, p_is_active, p_notes, v_actor)
  on conflict (user_id) do update
    set role_id    = excluded.role_id,
        is_active  = excluded.is_active,
        notes      = coalesce(excluded.notes, public.admin_staff.notes),
        updated_at = now()
  returning * into v_after;

  select u.email into v_email from auth.users u where u.id = p_user_id;

  perform public.admin_audit(
    p_action       => 'team.upsert',
    p_entity_type  => 'admin_staff',
    p_entity_id    => p_user_id,
    p_entity_label => v_email,
    p_reason       => null,
    p_before       => v_before,
    p_after        => to_jsonb(v_after)
  );

  return v_after;
end;
$function$;
revoke all on function public.admin_upsert_staff(uuid, text, boolean, text) from public, anon;
grant execute on function public.admin_upsert_staff(uuid, text, boolean, text) to authenticated, service_role;

-- admin_upsert_treasury(uuid, jsonb)
CREATE OR REPLACE FUNCTION public.admin_upsert_treasury(p_company_id uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_id uuid;
  v_kind text := coalesce(p_payload->>'kind','branch');
  v_name text := p_payload->>'name';
  v_branch_id uuid := nullif(p_payload->>'branch_id','')::uuid;
  v_cash_account_id uuid := nullif(p_payload->>'cash_account_id','')::uuid;
  v_is_active boolean := coalesce((p_payload->>'is_active')::boolean, true);
  v_notes text := p_payload->>'notes';
begin
  if not has_permission(p_company_id, 'cash.write') then
    raise exception 'Permission denied: cash.write';
  end if;
  if v_kind not in ('main','branch','other') then
    raise exception 'Invalid kind. Use custody RPCs for rep_custody.';
  end if;
  if v_name is null or char_length(trim(v_name)) = 0 then
    raise exception 'name is required';
  end if;
  if v_branch_id is not null and not exists (
    select 1 from branches where id = v_branch_id and company_id = p_company_id
  ) then
    raise exception 'branch_id does not belong to company';
  end if;

  v_id := nullif(p_payload->>'id','')::uuid;

  if v_id is null then
    if v_cash_account_id is null then
      insert into cash_accounts (company_id, name, type)
      values (p_company_id, v_name, 'cash') returning id into v_cash_account_id;
    end if;
    insert into treasuries (company_id, branch_id, name, kind, cash_account_id, is_active, notes)
    values (p_company_id, v_branch_id, v_name, v_kind, v_cash_account_id, v_is_active, v_notes)
    returning id into v_id;
  else
    update treasuries set
      branch_id = v_branch_id, name = v_name, kind = v_kind,
      cash_account_id = coalesce(v_cash_account_id, cash_account_id),
      is_active = v_is_active, notes = v_notes
    where id = v_id and company_id = p_company_id;
    if not found then raise exception 'Treasury % not found', v_id; end if;
  end if;
  return v_id;
end $function$;
revoke all on function public.admin_upsert_treasury(uuid, jsonb) from public, anon;
grant execute on function public.admin_upsert_treasury(uuid, jsonb) to authenticated, service_role;

-- admin_upsert_warehouse(uuid, jsonb)
CREATE OR REPLACE FUNCTION public.admin_upsert_warehouse(p_company_id uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_id uuid;
  v_kind text := coalesce(p_payload->>'kind','branch');
  v_name text := p_payload->>'name';
  v_branch_id uuid := nullif(p_payload->>'branch_id','')::uuid;
  v_is_active boolean := coalesce((p_payload->>'is_active')::boolean, true);
  v_notes text := p_payload->>'notes';
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied: owner/admin/manager only';
  end if;
  if v_kind not in ('main','branch','other') then
    raise exception 'Invalid kind. Use custody RPCs for rep_custody.';
  end if;
  if v_name is null or char_length(trim(v_name)) = 0 then
    raise exception 'name is required';
  end if;
  if v_branch_id is not null and not exists (
    select 1 from branches where id = v_branch_id and company_id = p_company_id
  ) then
    raise exception 'branch_id does not belong to company';
  end if;

  v_id := nullif(p_payload->>'id','')::uuid;

  if v_id is null then
    insert into warehouses (company_id, branch_id, name, kind, is_active, notes)
    values (p_company_id, v_branch_id, v_name, v_kind, v_is_active, v_notes)
    returning id into v_id;
  else
    update warehouses set
      branch_id = v_branch_id, name = v_name, kind = v_kind,
      is_active = v_is_active, notes = v_notes
    where id = v_id and company_id = p_company_id;
    if not found then raise exception 'Warehouse % not found', v_id; end if;
  end if;
  return v_id;
end $function$;
revoke all on function public.admin_upsert_warehouse(uuid, jsonb) from public, anon;
grant execute on function public.admin_upsert_warehouse(uuid, jsonb) to authenticated, service_role;

-- admin_user_detail(uuid)
CREATE OR REPLACE FUNCTION public.admin_user_detail(p_user_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_user jsonb;
begin
  perform public.require_admin_permission('users.read');

  select jsonb_build_object(
    'user_id', u.id,
    'email', u.email,
    'created_at', u.created_at,
    'last_sign_in_at', u.last_sign_in_at,
    'email_confirmed_at', u.email_confirmed_at,
    'banned_until', u.banned_until,
    'full_name', p.full_name,
    'phone', p.phone,
    'is_platform_admin', coalesce(p.is_platform_admin, false),
    'companies', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'company_id', c.id, 'name', c.name, 'role', m.role,
               'is_active', m.is_active, 'denied_permissions', m.denied_permissions
             ) order by c.name), '[]'::jsonb)
        from public.company_members m
        join public.companies c on c.id = m.company_id
       where m.user_id = p_user_id
    ),
    'devices', (
      select coalesce(jsonb_agg(to_jsonb(d) order by d.last_seen_at desc), '[]'::jsonb)
        from public.user_devices d where d.user_id = p_user_id
    ),
    'sessions', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'session_id', s.id, 'created_at', s.created_at,
               'refreshed_at', s.refreshed_at, 'ip', s.ip, 'user_agent', s.user_agent
             ) order by coalesce(s.refreshed_at, s.created_at) desc), '[]'::jsonb)
        from auth.sessions s where s.user_id = p_user_id
    )
  ) into v_user
  from auth.users u
  left join public.profiles p on p.user_id = u.id
  where u.id = p_user_id;

  if v_user is null then
    raise exception 'user not found' using errcode = 'P0002';
  end if;

  return v_user;
end;
$function$;
revoke all on function public.admin_user_detail(uuid) from public, anon;
grant execute on function public.admin_user_detail(uuid) to authenticated, service_role;

-- admin_user_set_disabled(uuid, boolean, text)
CREATE OR REPLACE FUNCTION public.admin_user_set_disabled(p_user_id uuid, p_disable boolean, p_reason text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_actor  uuid := auth.uid();
  v_email  text;
  v_before jsonb;
  v_after  jsonb;
  v_sessions int := 0;
begin
  perform public.require_admin_permission('users.write');

  if p_user_id = v_actor then
    raise exception 'لا يمكن للموظف إيقاف حسابه بنفسه' using errcode = '42501';
  end if;

  if p_disable and (p_reason is null or length(trim(p_reason)) = 0) then
    raise exception 'سبب الإيقاف مطلوب' using errcode = '22023';
  end if;

  select u.email::text, jsonb_build_object('banned_until', u.banned_until)
    into v_email, v_before
    from auth.users u where u.id = p_user_id;

  if v_email is null then
    raise exception 'user not found' using errcode = 'P0002';
  end if;

  -- لا يُوقف حساب أدمن منصة من موظف ليس مديرًا عامًا
  if p_disable and exists (select 1 from public.profiles pr where pr.user_id = p_user_id and pr.is_platform_admin)
     and public.admin_role_of(v_actor) <> 'super_admin' then
    raise exception 'إيقاف حساب أدمن يحتاج مديرًا عامًا' using errcode = '42501';
  end if;

  update auth.users
     set banned_until = case when p_disable then timestamptz 'infinity' else null end,
         updated_at   = now()
   where id = p_user_id;

  if p_disable then
    with gone as (delete from auth.sessions where user_id = p_user_id returning 1)
    select count(*) into v_sessions from gone;
  end if;

  select jsonb_build_object('banned_until', u.banned_until)
    into v_after
    from auth.users u where u.id = p_user_id;

  perform public.admin_audit(
    p_action       => case when p_disable then 'user.disable' else 'user.enable' end,
    p_entity_type  => 'user',
    p_entity_id    => p_user_id,
    p_entity_label => v_email,
    p_reason       => p_reason,
    p_before       => v_before,
    p_after        => v_after || jsonb_build_object('sessions_terminated', v_sessions)
  );
end;
$function$;
revoke all on function public.admin_user_set_disabled(uuid, boolean, text) from public, anon;
grant execute on function public.admin_user_set_disabled(uuid, boolean, text) to authenticated, service_role;

-- admin_users_list(text, integer, integer)
CREATE OR REPLACE FUNCTION public.admin_users_list(p_search text DEFAULT NULL::text, p_limit integer DEFAULT 100, p_offset integer DEFAULT 0)
 RETURNS TABLE(user_id uuid, email text, full_name text, phone text, created_at timestamp with time zone, last_sign_in_at timestamp with time zone, is_platform_admin boolean, is_banned boolean, companies text, companies_count integer, devices_count integer, sessions_count integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  perform public.require_admin_permission('users.read');

  return query
  select u.id,
         u.email::text,
         p.full_name,
         p.phone,
         u.created_at,
         u.last_sign_in_at,
         coalesce(p.is_platform_admin, false),
         (u.banned_until is not null and u.banned_until > now()),
         (select string_agg(c.name, '، ' order by c.name)
            from public.company_members m
            join public.companies c on c.id = m.company_id
           where m.user_id = u.id)::text,
         (select count(*)::int from public.company_members m where m.user_id = u.id),
         (select count(*)::int from public.user_devices d where d.user_id = u.id),
         (select count(*)::int from auth.sessions s where s.user_id = u.id)
    from auth.users u
    left join public.profiles p on p.user_id = u.id
   where p_search is null
      or length(trim(p_search)) = 0
      or u.email ilike '%' || p_search || '%'
      or p.full_name ilike '%' || p_search || '%'
      or p.phone ilike '%' || p_search || '%'
      or exists (
           select 1 from public.company_members m
             join public.companies c on c.id = m.company_id
            where m.user_id = u.id and c.name ilike '%' || p_search || '%'
         )
   order by coalesce(u.last_sign_in_at, u.created_at) desc
   limit greatest(1, least(coalesce(p_limit, 100), 500))
  offset greatest(0, coalesce(p_offset, 0));
end;
$function$;
revoke all on function public.admin_users_list(text, integer, integer) from public, anon;
grant execute on function public.admin_users_list(text, integer, integer) to authenticated, service_role;

-- require_admin_permission(text)
CREATE OR REPLACE FUNCTION public.require_admin_permission(p_permission text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if not public.admin_has_permission(p_permission) then
    raise exception 'permission denied: %', p_permission using errcode = '42501';
  end if;

  if public.admin_mfa_required() and public.admin_aal() <> 'aal2' then
    if public.admin_mfa_exempt() then
      if not exists (
        select 1 from public.audit_logs a
         where a.entity_id = v_uid and a.action = 'mfa.exemption_used'
           and a.created_at >= date_trunc('day', now())
      ) then
        perform public.admin_audit(
          'mfa.exemption_used', 'admin_user', v_uid, null,
          'تنفيذ عملية إدارية بجلسة بخطوة واحدة بموجب استثناء إجبار المصادقة',
          null, jsonb_build_object('permission', p_permission), null
        );
      end if;
    elsif public.admin_session_elevated() then
      if not exists (
        select 1 from public.audit_logs a
         where a.entity_id = v_uid and a.action = 'mfa.device_elevated'
           and a.created_at >= date_trunc('day', now())
      ) then
        perform public.admin_audit(
          'mfa.device_elevated', 'admin_user', v_uid, null,
          'تنفيذ عملية إدارية بجلسة مرقّاة بجهاز موثوق',
          null, jsonb_build_object('permission', p_permission), null
        );
      end if;
    else
      raise exception 'mfa_required: يجب التحقق بخطوة ثانية (TOTP) قبل تنفيذ عمليات المنصة'
        using errcode = '42501';
    end if;
  end if;
end;
$function$;
revoke all on function public.require_admin_permission(text) from public, anon;
grant execute on function public.require_admin_permission(text) to authenticated, service_role;

do $$
declare
  v_missing text;
begin
  select string_agg(f, ', ') into v_missing from unnest(array['admin_aal','admin_app_config_set','admin_approve_stock_request','admin_audit','admin_audit_logs','admin_block_device','admin_campaign_send','admin_companies_over_limit','admin_company_archive','admin_company_assign_plan','admin_company_detail','admin_company_payments','admin_company_set_limits','admin_db_stats','admin_device_elevate','admin_devices_list','admin_error_groups','admin_error_samples','admin_error_update','admin_gateway_save','admin_gateway_secret_clear','admin_gateway_secret_set','admin_gateway_test_poll','admin_gateway_test_start','admin_gateways_overview','admin_get_rep_ledger_cash','admin_grant_rep_custody','admin_has_permission','admin_list_rep_candidates','admin_list_rep_custody','admin_list_stock_requests','admin_list_treasuries','admin_list_warehouses','admin_login_events','admin_mfa_clear_unverified','admin_mfa_exempt','admin_mfa_factors','admin_mfa_overview','admin_mfa_recovery_generate','admin_mfa_recovery_status','admin_mfa_recovery_use','admin_mfa_required','admin_overview','admin_payment_apply','admin_payment_attempt_create','admin_payment_checkout_poll','admin_payment_checkout_start','admin_payment_verify','admin_perf_summary','admin_plan_save','admin_plan_upsert','admin_platform_setting_set','admin_reject_stock_request','admin_rep_set_active','admin_reps_list','admin_session_elevated','admin_sessions_list','admin_support_grant','admin_support_list','admin_support_revoke','admin_team_list','admin_terminate_session','admin_terminate_user_sessions','admin_ticket_detail','admin_ticket_reply','admin_ticket_update','admin_trusted_device_create','admin_trusted_device_revoke','admin_trusted_devices_list','admin_trusted_devices_revoke_all','admin_upsert_sales_rep','admin_upsert_staff','admin_upsert_treasury','admin_upsert_warehouse','admin_user_detail','admin_user_set_disabled','admin_users_list','require_admin_permission']) f
   where not exists (select 1 from pg_proc p
                        join pg_namespace n on n.oid = p.pronamespace
                       where n.nspname = 'public' and p.proname = f);
  if v_missing is not null then
    raise exception 'functions missing after migration: %', v_missing;
  end if;
  raise notice '78 function(s) in place';
end $$;

commit;
