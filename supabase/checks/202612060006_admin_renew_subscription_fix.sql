-- Read-only checks for 202612060006_admin_renew_subscription_fix.sql.
-- Run after the migration. Every statement here is a SELECT: nothing writes.

-- 1) Which admin_renew_subscription overloads exist now. Exactly one row, with
--    the (uuid, uuid, text, numeric, timestamptz) signature the shipped client
--    calls: a second row means an extra overload is still installed.
select p.oid::regprocedure::text  as signature,
       p.prosecdef                as security_definer,
       pg_get_userbyid(p.proowner) as owner,
       pg_get_function_arguments(p.oid) as arguments
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public'
   and p.proname = 'admin_renew_subscription';

-- 2) Execute rights: authenticated yes, anon no.
select r.rolname as role,
       has_function_privilege(
         r.oid,
         'public.admin_renew_subscription(uuid, uuid, text, numeric, timestamptz)',
         'execute'
       ) as can_execute
  from pg_roles r
 where r.rolname in ('anon', 'authenticated', 'service_role')
 order by r.rolname;

-- 3) Every column the function writes must exist with the expected type.
--    An empty result set means all of them are there.
with expected(table_name, column_name, data_type) as (
  values
    ('subscription_payments', 'company_id',     'uuid'),
    ('subscription_payments', 'amount',         'numeric'),
    ('subscription_payments', 'payment_method', 'text'),
    ('subscription_payments', 'notes',          'text'),
    ('subscription_payments', 'created_by',     'uuid'),
    ('companies', 'subscription_status',     'text'),
    ('companies', 'plan_id',                 'text'),
    ('companies', 'subscribed_until',        'timestamp with time zone'),
    ('companies', 'subscription_end',        'timestamp with time zone'),
    ('companies', 'billing_cycle',           'text'),
    ('companies', 'is_lifetime',             'boolean'),
    ('companies', 'subscription_started_at', 'timestamp with time zone'),
    ('companies', 'is_active',               'boolean'),
    ('companies', 'updated_at',              'timestamp with time zone')
)
select e.table_name, e.column_name, e.data_type as expected_type,
       c.data_type as actual_type
  from expected e
  left join information_schema.columns c
         on c.table_schema = 'public'
        and c.table_name   = e.table_name
        and c.column_name  = e.column_name
 where c.column_name is null
    or c.data_type <> e.data_type;

-- 4) Does subscription_plans carry the duration the function reads? A missing
--    duration_days only means billing_cycle is left as it was.
select column_name, data_type
  from information_schema.columns
 where table_schema = 'public'
   and table_name   = 'subscription_plans'
 order by ordinal_position;

-- 5) Lifecycle state across the platform, to see what a renewal would change.
select coalesce(subscription_status, '(null)') as subscription_status,
       billing_cycle,
       is_lifetime,
       count(*)                                          as companies,
       count(*) filter (where subscribed_until is null)   as without_end,
       count(*) filter (where subscribed_until is not null
                          and extract(year from subscribed_until) >= 2100)
                                                          as lifetime_sentinel
  from public.companies
 group by 1, 2, 3
 order by 4 desc;

-- 6) Payments recorded so far, newest first: the revenue report reads this.
select id, company_id, amount, payment_method, notes, created_at
  from public.subscription_payments
 order by created_at desc
 limit 20;
