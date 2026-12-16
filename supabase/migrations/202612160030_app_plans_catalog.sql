begin;
do $$
begin
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'subscription_plans'
       and column_name = 'code'
  ) then
    raise exception '030 needs 029 first: subscription_plans.code is missing'
      using errcode = 'P0001';
  end if;
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'subscription_payments'
       and column_name = 'applied_at'
  ) then
    raise exception '030 needs 027 first: subscription_payments.applied_at is missing'
      using errcode = 'P0001';
  end if;
end;
$$;
create or replace function public.app_plans_catalog()
returns jsonb
language plpgsql
stable
security definer
set search_path = public, auth
as $function$
declare
  v_out jsonb;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;
  select coalesce(jsonb_agg(x.plan_json order by x.sort_order, x.price), '[]'::jsonb)
    into v_out
    from (
      select p.sort_order,
             p.price,
             jsonb_build_object(
               'code',               p.code,
               'plan_row_id',        p.id,
               'package_key',        p.package_key,
               'name',               p.name,
               'label',              p.label,
               'billing_cycle',      p.billing_cycle,
               'price',              p.price,
               'currency',           'EGP',
               'vat_included',       p.vat_included,
               'trial_days',         p.trial_days,
               'price_lock_months',  p.price_lock_months,
               'limits_soft',        p.limits_soft,
               'price_note',         p.price_note,
               'tier',               p.tier,
               'duration_days',      p.duration_days,
               'max_users',          p.max_users,
               'max_branches',       p.max_branches,
               'max_reps',           p.max_reps,
               'max_devices',        p.max_devices,
               'max_products',       p.max_products,
               'max_invoices_month', p.max_invoices_month,
               'storage_mb',         p.storage_mb,
               'features',           p.features
             ) as plan_json
        from public.subscription_plans p
       where p.is_active
    ) x;
  return v_out;
end;
$function$;
comment on function public.app_plans_catalog() is
  'الباقات النشطة لتطبيق العملاء. مفيش أي كتابة، ومفيش فتح للجدول: الباقات غير النشطة مش بتظهر.';
revoke all on function public.app_plans_catalog() from public;
revoke all on function public.app_plans_catalog() from anon;
grant execute on function public.app_plans_catalog() to authenticated;
alter table public.support_tickets
  add column if not exists plan_id uuid references public.subscription_plans(id) on delete set null,
  add column if not exists plan_snapshot jsonb;
comment on column public.support_tickets.plan_id is
  'الباقة اللي العميل طلبها في تذاكر التجديد. NULL = تذكرة دعم عادية.';
comment on column public.support_tickets.plan_snapshot is
  'لقطة الباقة وقت الطلب: code/label/price/billing_cycle/vat_included.';
create index if not exists support_tickets_plan_idx
  on public.support_tickets (plan_id)
  where plan_id is not null;
alter table public.subscription_payments
  add column if not exists currency text not null default 'EGP';
comment on column public.subscription_payments.currency is
  'عملة الدفعة. التطابق مع حدث البوابة شرط قبل التفعيل.';
create table if not exists public.subscription_payment_events (
  id              uuid primary key default gen_random_uuid(),
  gateway_id      text not null,
  provider_txn_id text not null,
  payment_id      uuid references public.subscription_payments(id) on delete set null,
  event_status    text not null,
  amount          numeric(14, 2),
  currency        text,
  payload         jsonb not null default '{}'::jsonb,
  error           text,
  created_at      timestamptz not null default now(),
  unique (gateway_id, provider_txn_id)
);
comment on table public.subscription_payment_events is
  'أحداث الدفع الواردة من البوابات. مفتاح التكرار (gateway_id, provider_txn_id).';
comment on column public.subscription_payment_events.event_status is
  'received = وصل واتقبل / applied = اطبق على الشركة / rejected = مرفوض (مبلغ أو عملة أو دفعة غير موجودة).';
alter table public.subscription_payment_events enable row level security;
drop policy if exists subscription_payment_events_admin_read
  on public.subscription_payment_events;
create policy subscription_payment_events_admin_read
  on public.subscription_payment_events
  for select to authenticated
  using (public.is_platform_admin());
create or replace function public.subscription_apply_core(
  p_payment_id uuid,
  p_source     text,
  p_reason     text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, auth
as $function$
declare
  v_pay      public.subscription_payments;
  v_plan     public.subscription_plans;
  v_company  public.companies;
  v_before   jsonb;
  v_after    jsonb;
  v_until    timestamptz;
  v_lifetime boolean;
  v_touched  uuid;
begin
  select * into v_pay
    from public.subscription_payments
   where id = p_payment_id
     for update;
  if not found then
    raise exception 'payment_not_found' using errcode = 'P0002';
  end if;
  if v_pay.applied_at is not null then
    select c.subscribed_until into v_until
      from public.companies c where c.id = v_pay.company_id;
    return jsonb_build_object(
      'ok', true,
      'duplicate', true,
      'payment_id', p_payment_id,
      'company_id', v_pay.company_id,
      'subscribed_until', v_until
    );
  end if;
  if v_pay.status <> 'received' then
    raise exception 'payment_not_received' using errcode = '22023';
  end if;
  if v_pay.plan_id is null then
    raise exception 'payment_without_plan' using errcode = '22023';
  end if;
  select * into v_plan from public.subscription_plans where id = v_pay.plan_id;
  if not found then
    raise exception 'plan_not_found' using errcode = 'P0002';
  end if;
  select * into v_company from public.companies where id = v_pay.company_id;
  if not found then
    raise exception 'company_not_found' using errcode = 'P0002';
  end if;
  v_lifetime := (v_plan.billing_cycle = 'lifetime' or v_plan.duration_days is null);
  v_until := case
               when v_lifetime then timestamptz '2100-01-30 00:00:00+00'
               when v_pay.period_end is not null then v_pay.period_end::timestamptz
               else greatest(coalesce(v_company.subscribed_until, now()), now())
                    + (v_plan.duration_days * interval '1 day')
             end;
  v_before := jsonb_build_object(
    'subscription_status', v_company.subscription_status,
    'plan_id',             v_company.plan_id,
    'subscribed_until',    v_company.subscribed_until,
    'billing_cycle',       v_company.billing_cycle,
    'is_lifetime',         v_company.is_lifetime,
    'max_users',           v_company.max_users,
    'max_branches',        v_company.max_branches,
    'max_products',        v_company.max_products,
    'max_invoices_month',  v_company.max_invoices_month,
    'max_reps',            v_company.max_reps,
    'max_devices',         v_company.max_devices
  );
  update public.companies
     set subscription_status     = 'active',
         plan_id                 = coalesce(v_plan.tier, plan_id),
         subscribed_until        = v_until,
         subscription_end        = v_until,
         billing_cycle           = case when v_lifetime then billing_cycle
                                        else v_plan.billing_cycle end,
         is_lifetime             = v_lifetime,
         subscription_started_at = coalesce(subscription_started_at, now()),
         is_active               = true,
         max_users               = v_plan.max_users,
         max_branches            = v_plan.max_branches,
         max_products            = v_plan.max_products,
         max_invoices_month      = v_plan.max_invoices_month,
         max_reps                = v_plan.max_reps,
         max_devices             = v_plan.max_devices,
         updated_at              = now()
   where id = v_pay.company_id
  returning jsonb_build_object(
              'subscription_status', subscription_status,
              'plan_id',             plan_id,
              'subscribed_until',    subscribed_until,
              'billing_cycle',       billing_cycle,
              'is_lifetime',         is_lifetime,
              'max_users',           max_users,
              'max_branches',        max_branches,
              'max_products',        max_products,
              'max_invoices_month',  max_invoices_month,
              'max_reps',            max_reps,
              'max_devices',         max_devices
            ) into v_after;
  update public.subscription_payments
     set applied_at  = now(),
         applied_by  = coalesce(auth.uid(), applied_by),
         verified_by = coalesce(verified_by, auth.uid()),
         verified_at = coalesce(verified_at, now())
   where id = p_payment_id
     and applied_at is null
  returning id into v_touched;
  if v_touched is null then
    return jsonb_build_object('ok', true, 'duplicate', true, 'payment_id', p_payment_id);
  end if;
  if p_source = 'admin' then
    perform public.admin_audit(
      'payment.apply', 'subscription_payment', p_payment_id,
      v_company.name || ' — ' || v_plan.label,
      p_reason, v_before, v_after,
      jsonb_build_object(
        'plan', v_plan.name,
        'plan_code', v_plan.code,
        'amount', v_pay.amount,
        'currency', v_pay.currency,
        'source', p_source
      )
    );
  end if;
  return jsonb_build_object(
    'ok', true,
    'duplicate', false,
    'payment_id', p_payment_id,
    'company_id', v_pay.company_id,
    'subscribed_until', v_until,
    'is_lifetime', v_lifetime,
    'before', v_before,
    'after', v_after
  );
end;
$function$;
revoke all on function public.subscription_apply_core(uuid, text, text) from public;
revoke all on function public.subscription_apply_core(uuid, text, text) from anon;
revoke all on function public.subscription_apply_core(uuid, text, text) from authenticated;
create or replace function public.admin_payment_apply(
  p_payment_id uuid,
  p_reason     text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, auth
as $function$
begin
  perform public.require_admin_permission('subscriptions.write');
  return public.subscription_apply_core(p_payment_id, 'admin', p_reason);
end;
$function$;
revoke all on function public.admin_payment_apply(uuid, text) from public;
revoke all on function public.admin_payment_apply(uuid, text) from anon;
grant execute on function public.admin_payment_apply(uuid, text) to authenticated;
create or replace function public.subscription_gateway_payment(
  p_gateway_id      text,
  p_provider_txn_id text,
  p_payment_id      uuid,
  p_amount          numeric,
  p_currency        text default 'EGP',
  p_payload         jsonb default '{}'::jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public, auth
as $function$
declare
  v_pay      public.subscription_payments;
  v_event_id uuid;
  v_result   jsonb;
  v_currency text := coalesce(nullif(btrim(p_currency), ''), 'EGP');
begin
  if not (coalesce(auth.role(), '') = 'service_role'
          or session_user in ('postgres', 'supabase_admin')) then
    raise exception 'gateway_caller_not_allowed' using errcode = '42501';
  end if;
  if coalesce(btrim(p_gateway_id), '') = ''
     or coalesce(btrim(p_provider_txn_id), '') = '' then
    raise exception 'gateway_event_missing_ids' using errcode = '22023';
  end if;
  insert into public.subscription_payment_events
    (gateway_id, provider_txn_id, payment_id, event_status, amount, currency, payload)
  values
    (btrim(p_gateway_id), btrim(p_provider_txn_id), p_payment_id, 'received',
     p_amount, v_currency, coalesce(p_payload, '{}'::jsonb))
  on conflict (gateway_id, provider_txn_id) do nothing
  returning id into v_event_id;
  if v_event_id is null then
    return jsonb_build_object(
      'ok', true,
      'duplicate', true,
      'gateway_id', btrim(p_gateway_id),
      'provider_txn_id', btrim(p_provider_txn_id)
    );
  end if;
  select * into v_pay
    from public.subscription_payments
   where id = p_payment_id
     for update;
  if not found then
    update public.subscription_payment_events
       set event_status = 'rejected', error = 'payment_not_found'
     where id = v_event_id;
    return jsonb_build_object('ok', false, 'rejected', 'payment_not_found', 'payment_id', p_payment_id);
  end if;
  if p_amount is null or v_pay.amount is null or p_amount <> v_pay.amount then
    update public.subscription_payment_events
       set event_status = 'rejected', error = 'amount_mismatch'
     where id = v_event_id;
    return jsonb_build_object(
      'ok', false,
      'rejected', 'amount_mismatch',
      'expected_amount', v_pay.amount,
      'received_amount', p_amount
    );
  end if;
  if v_currency <> coalesce(v_pay.currency, 'EGP') then
    update public.subscription_payment_events
       set event_status = 'rejected', error = 'currency_mismatch'
     where id = v_event_id;
    return jsonb_build_object(
      'ok', false,
      'rejected', 'currency_mismatch',
      'expected_currency', coalesce(v_pay.currency, 'EGP'),
      'received_currency', v_currency
    );
  end if;
  update public.subscription_payments
     set status      = 'received',
         gateway_ref = btrim(p_provider_txn_id),
         verified_at = coalesce(verified_at, now())
   where id = p_payment_id;
  v_result := public.subscription_apply_core(
    p_payment_id, 'gateway',
    'تأكيد دفع من البوابة ' || btrim(p_gateway_id)
  );
  update public.subscription_payment_events
     set event_status = 'applied'
   where id = v_event_id;
  return v_result || jsonb_build_object(
    'gateway_id', btrim(p_gateway_id),
    'provider_txn_id', btrim(p_provider_txn_id)
  );
end;
$function$;
comment on function public.subscription_gateway_payment(text, text, uuid, numeric, text, jsonb) is
  'نقطة الدخول الموحّدة لأي بوابة: تسجّل الحدث مرة واحدة، تطابق المبلغ والعملة مع صف الدفعة، وتطبّق التفعيل عبر subscription_apply_core.';
revoke all on function public.subscription_gateway_payment(text, text, uuid, numeric, text, jsonb) from public;
revoke all on function public.subscription_gateway_payment(text, text, uuid, numeric, text, jsonb) from anon;
revoke all on function public.subscription_gateway_payment(text, text, uuid, numeric, text, jsonb) from authenticated;
grant execute on function public.subscription_gateway_payment(text, text, uuid, numeric, text, jsonb) to service_role;
do $$
begin
  if to_regprocedure('public.app_plans_catalog()') is null then
    raise exception 'app_plans_catalog() was not created';
  end if;
  if to_regprocedure('public.subscription_apply_core(uuid,text,text)') is null then
    raise exception 'subscription_apply_core(uuid,text,text) was not created';
  end if;
  if to_regprocedure('public.subscription_gateway_payment(text,text,uuid,numeric,text,jsonb)') is null then
    raise exception 'subscription_gateway_payment(...) was not created';
  end if;
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'support_tickets'
       and column_name in ('plan_id', 'plan_snapshot')
     group by table_name having count(*) = 2
  ) then
    raise exception 'support_tickets.plan_id / plan_snapshot are missing';
  end if;
end;
$$;
commit;
