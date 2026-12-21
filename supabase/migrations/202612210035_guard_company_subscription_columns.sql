-- 202612210035_guard_company_subscription_columns.sql
-- ٣ منطقها مختلف — guard_company_subscription_columns()
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.guard_company_subscription_columns()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  -- Direct DB access (migrations / service_role / SQL editor): allow.
  if auth.uid() is null then
    return new;
  end if;

  -- Platform admins may change anything on companies.
  if public.is_platform_admin() then
    return new;
  end if;

  -- Active platform staff with the subscriptions permission may too: renewals
  -- are made from the admin panel, not from the owner's app.
  if exists (
       select 1 from public.admin_staff s
        where s.user_id = auth.uid() and s.is_active
     )
     and public.admin_has_permission('subscriptions.write') then
    return new;
  end if;

  -- Guard the *actual* subscription columns on public.companies.
  if new.plan_id                 is distinct from old.plan_id
     or new.subscription_status     is distinct from old.subscription_status
     or new.subscription_started_at is distinct from old.subscription_started_at
     or new.trial_ends_at           is distinct from old.trial_ends_at
     or new.billing_cycle           is distinct from old.billing_cycle
     or new.subscribed_until        is distinct from old.subscribed_until
  then
    raise exception
      'Subscription fields can only be changed by a platform admin'
      using errcode = 'insufficient_privilege';
  end if;

  return new;
end;
$function$;

-- md5(prosrc) على الحي: d8961d7e57fa1653416f737416a66cbe
