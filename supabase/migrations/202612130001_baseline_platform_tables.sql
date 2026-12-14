-- ============================================================================
-- 202612130001_baseline_platform_tables.sql
--
-- يعيد إنشاء الجداول اللي اتعملت على قاعدة الإنتاج من غير migration في الريبو،
-- بوصف مطابق للتعريف الحقيقي على الإنتاج (أعمدة، أنواع، defaults، قيود، فهارس،
-- RLS وسياسات، تعليقات، صلاحيات)، وكمان عمود app_releases.app بتاع ميجريشن 046.
--
-- الملف idempotent بالكامل: كل خطوة بتتخطى لو موجودة، فتشغيله على قاعدة فيها
-- الجداول مش بيعمل حاجة، وتشغيله على قاعدة فاضية بينشئها زي الإنتاج.
-- الترتيب: جداول، قيود، فهارس، RLS، سياسات، تعليقات، صلاحيات، عمود app.
-- ============================================================================

begin;


-- admin_mfa_recovery_attempts
create table if not exists public.admin_mfa_recovery_attempts (
  user_id uuid not null,
  attempts integer not null default 0,
  window_start timestamp with time zone not null default now()
);


-- admin_mfa_recovery_codes
create table if not exists public.admin_mfa_recovery_codes (
  id uuid not null default gen_random_uuid(),
  user_id uuid not null,
  code_hash text not null,
  created_at timestamp with time zone not null default now(),
  used_at timestamp with time zone
);


-- admin_permissions
create table if not exists public.admin_permissions (
  key text not null,
  area text not null,
  name_ar text not null
);


-- admin_role_permissions
create table if not exists public.admin_role_permissions (
  role_id text not null,
  permission_key text not null
);


-- admin_roles
create table if not exists public.admin_roles (
  id text not null,
  name_ar text not null,
  rank integer not null,
  description text
);


-- admin_session_elevations
create table if not exists public.admin_session_elevations (
  session_id uuid not null,
  user_id uuid not null,
  device_id uuid not null,
  elevated_until timestamp with time zone not null,
  created_at timestamp with time zone not null default now(),
  last_seen_at timestamp with time zone not null default now()
);


-- admin_staff
create table if not exists public.admin_staff (
  user_id uuid not null,
  role_id text not null,
  is_active boolean not null default true,
  display_name text,
  notes text,
  created_at timestamp with time zone not null default now(),
  created_by uuid,
  updated_at timestamp with time zone not null default now()
);


-- admin_trusted_devices
create table if not exists public.admin_trusted_devices (
  id uuid not null default gen_random_uuid(),
  user_id uuid not null,
  token_hash text not null,
  label text,
  user_agent text,
  ip inet,
  created_at timestamp with time zone not null default now(),
  last_used_at timestamp with time zone,
  expires_at timestamp with time zone not null,
  revoked_at timestamp with time zone,
  revoked_reason text
);


-- company_support_grants
create table if not exists public.company_support_grants (
  id uuid not null default gen_random_uuid(),
  company_id uuid not null,
  admin_user_id uuid not null,
  reason text not null,
  granted_at timestamp with time zone not null default now(),
  expires_at timestamp with time zone not null,
  revoked_at timestamp with time zone,
  revoked_by uuid
);


-- error_groups
create table if not exists public.error_groups (
  fingerprint text not null,
  app text,
  kind text,
  severity text not null default 'error'::text,
  message text,
  screen text,
  company_id uuid,
  first_seen timestamp with time zone not null default now(),
  last_seen timestamp with time zone not null default now(),
  occurrences integer not null default 1,
  status text not null default 'open'::text,
  notes text,
  resolved_by uuid,
  resolved_at timestamp with time zone
);


-- error_samples
create table if not exists public.error_samples (
  id uuid not null default gen_random_uuid(),
  fingerprint text not null,
  occurred_at timestamp with time zone not null default now(),
  app_version text,
  platform text,
  user_id uuid,
  company_id uuid,
  stack text,
  context jsonb
);


-- login_events
create table if not exists public.login_events (
  id uuid not null default gen_random_uuid(),
  user_id uuid,
  email text,
  success boolean not null,
  reason text,
  ip inet,
  user_agent text,
  created_at timestamp with time zone not null default now()
);


-- notification_campaigns
create table if not exists public.notification_campaigns (
  id uuid not null default gen_random_uuid(),
  title text not null,
  body text not null,
  audience text not null default 'all'::text,
  company_ids uuid[],
  user_ids uuid[],
  type text not null default 'platform'::text,
  severity text not null default 'info'::text,
  route text,
  scheduled_at timestamp with time zone,
  status text not null default 'draft'::text,
  created_by uuid,
  created_at timestamp with time zone not null default now(),
  sent_at timestamp with time zone
);


-- notification_deliveries
create table if not exists public.notification_deliveries (
  id uuid not null default gen_random_uuid(),
  campaign_id uuid not null,
  company_id uuid,
  user_id uuid,
  status text not null default 'sent'::text,
  error text,
  created_at timestamp with time zone not null default now()
);


-- perf_samples
create table if not exists public.perf_samples (
  id uuid not null default gen_random_uuid(),
  occurred_at timestamp with time zone not null default now(),
  app text,
  app_version text,
  platform text,
  company_id uuid,
  user_id uuid,
  screen text,
  metric text not null,
  value_ms numeric not null,
  meta jsonb
);


-- platform_settings
create table if not exists public.platform_settings (
  key text not null,
  value jsonb not null,
  updated_at timestamp with time zone not null default now(),
  updated_by uuid
);


-- ticket_notes
create table if not exists public.ticket_notes (
  id uuid not null default gen_random_uuid(),
  ticket_id uuid not null,
  author_id uuid,
  body text not null,
  created_at timestamp with time zone not null default now()
);


-- user_devices
create table if not exists public.user_devices (
  id uuid not null default gen_random_uuid(),
  user_id uuid not null,
  device_key text not null,
  platform text,
  app text,
  app_version text,
  label text,
  first_seen_at timestamp with time zone not null default now(),
  last_seen_at timestamp with time zone not null default now(),
  last_ip inet,
  is_blocked boolean not null default false,
  blocked_at timestamp with time zone,
  blocked_by uuid,
  blocked_reason text,
  created_at timestamp with time zone not null default now()
);


-- ---------------------------------------------------------------------------
-- 2) القيود (PK / unique / check / FK)
-- ---------------------------------------------------------------------------


do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.admin_mfa_recovery_attempts'::regclass and conname = 'admin_mfa_recovery_attempts_pkey') then alter table public.admin_mfa_recovery_attempts add constraint admin_mfa_recovery_attempts_pkey PRIMARY KEY (user_id); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.admin_mfa_recovery_codes'::regclass and conname = 'admin_mfa_recovery_codes_pkey') then alter table public.admin_mfa_recovery_codes add constraint admin_mfa_recovery_codes_pkey PRIMARY KEY (id); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.admin_permissions'::regclass and conname = 'admin_permissions_pkey') then alter table public.admin_permissions add constraint admin_permissions_pkey PRIMARY KEY (key); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.admin_role_permissions'::regclass and conname = 'admin_role_permissions_pkey') then alter table public.admin_role_permissions add constraint admin_role_permissions_pkey PRIMARY KEY (role_id, permission_key); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.admin_roles'::regclass and conname = 'admin_roles_pkey') then alter table public.admin_roles add constraint admin_roles_pkey PRIMARY KEY (id); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.admin_session_elevations'::regclass and conname = 'admin_session_elevations_pkey') then alter table public.admin_session_elevations add constraint admin_session_elevations_pkey PRIMARY KEY (session_id); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.admin_staff'::regclass and conname = 'admin_staff_pkey') then alter table public.admin_staff add constraint admin_staff_pkey PRIMARY KEY (user_id); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.admin_trusted_devices'::regclass and conname = 'admin_trusted_devices_pkey') then alter table public.admin_trusted_devices add constraint admin_trusted_devices_pkey PRIMARY KEY (id); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.admin_trusted_devices'::regclass and conname = 'admin_trusted_devices_token_hash_key') then alter table public.admin_trusted_devices add constraint admin_trusted_devices_token_hash_key UNIQUE (token_hash); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.company_support_grants'::regclass and conname = 'company_support_grants_pkey') then alter table public.company_support_grants add constraint company_support_grants_pkey PRIMARY KEY (id); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.error_groups'::regclass and conname = 'error_groups_pkey') then alter table public.error_groups add constraint error_groups_pkey PRIMARY KEY (fingerprint); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.error_groups'::regclass and conname = 'error_groups_status_valid') then alter table public.error_groups add constraint error_groups_status_valid CHECK ((status = ANY (ARRAY['open'::text, 'resolved'::text, 'ignored'::text]))); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.error_samples'::regclass and conname = 'error_samples_pkey') then alter table public.error_samples add constraint error_samples_pkey PRIMARY KEY (id); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.login_events'::regclass and conname = 'login_events_pkey') then alter table public.login_events add constraint login_events_pkey PRIMARY KEY (id); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.notification_campaigns'::regclass and conname = 'notification_campaigns_audience_valid') then alter table public.notification_campaigns add constraint notification_campaigns_audience_valid CHECK ((audience = ANY (ARRAY['all'::text, 'companies'::text, 'users'::text]))); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.notification_campaigns'::regclass and conname = 'notification_campaigns_pkey') then alter table public.notification_campaigns add constraint notification_campaigns_pkey PRIMARY KEY (id); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.notification_campaigns'::regclass and conname = 'notification_campaigns_status_valid') then alter table public.notification_campaigns add constraint notification_campaigns_status_valid CHECK ((status = ANY (ARRAY['draft'::text, 'scheduled'::text, 'sent'::text, 'cancelled'::text]))); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.notification_deliveries'::regclass and conname = 'notification_deliveries_pkey') then alter table public.notification_deliveries add constraint notification_deliveries_pkey PRIMARY KEY (id); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.perf_samples'::regclass and conname = 'perf_samples_pkey') then alter table public.perf_samples add constraint perf_samples_pkey PRIMARY KEY (id); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.platform_settings'::regclass and conname = 'platform_settings_pkey') then alter table public.platform_settings add constraint platform_settings_pkey PRIMARY KEY (key); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.ticket_notes'::regclass and conname = 'ticket_notes_pkey') then alter table public.ticket_notes add constraint ticket_notes_pkey PRIMARY KEY (id); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.user_devices'::regclass and conname = 'user_devices_pkey') then alter table public.user_devices add constraint user_devices_pkey PRIMARY KEY (id); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.user_devices'::regclass and conname = 'user_devices_user_id_device_key_key') then alter table public.user_devices add constraint user_devices_user_id_device_key_key UNIQUE (user_id, device_key); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.admin_mfa_recovery_attempts'::regclass and conname = 'admin_mfa_recovery_attempts_user_id_fkey') then alter table public.admin_mfa_recovery_attempts add constraint admin_mfa_recovery_attempts_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE; end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.admin_mfa_recovery_codes'::regclass and conname = 'admin_mfa_recovery_codes_user_id_fkey') then alter table public.admin_mfa_recovery_codes add constraint admin_mfa_recovery_codes_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE; end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.admin_role_permissions'::regclass and conname = 'admin_role_permissions_permission_key_fkey') then alter table public.admin_role_permissions add constraint admin_role_permissions_permission_key_fkey FOREIGN KEY (permission_key) REFERENCES admin_permissions(key) ON DELETE CASCADE; end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.admin_role_permissions'::regclass and conname = 'admin_role_permissions_role_id_fkey') then alter table public.admin_role_permissions add constraint admin_role_permissions_role_id_fkey FOREIGN KEY (role_id) REFERENCES admin_roles(id) ON DELETE CASCADE; end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.admin_session_elevations'::regclass and conname = 'admin_session_elevations_device_id_fkey') then alter table public.admin_session_elevations add constraint admin_session_elevations_device_id_fkey FOREIGN KEY (device_id) REFERENCES admin_trusted_devices(id) ON DELETE CASCADE; end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.admin_session_elevations'::regclass and conname = 'admin_session_elevations_user_id_fkey') then alter table public.admin_session_elevations add constraint admin_session_elevations_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE; end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.admin_staff'::regclass and conname = 'admin_staff_created_by_fkey') then alter table public.admin_staff add constraint admin_staff_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.admin_staff'::regclass and conname = 'admin_staff_role_id_fkey') then alter table public.admin_staff add constraint admin_staff_role_id_fkey FOREIGN KEY (role_id) REFERENCES admin_roles(id); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.admin_staff'::regclass and conname = 'admin_staff_user_id_fkey') then alter table public.admin_staff add constraint admin_staff_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE; end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.admin_trusted_devices'::regclass and conname = 'admin_trusted_devices_user_id_fkey') then alter table public.admin_trusted_devices add constraint admin_trusted_devices_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE; end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.company_support_grants'::regclass and conname = 'company_support_grants_admin_user_id_fkey') then alter table public.company_support_grants add constraint company_support_grants_admin_user_id_fkey FOREIGN KEY (admin_user_id) REFERENCES auth.users(id) ON DELETE CASCADE; end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.company_support_grants'::regclass and conname = 'company_support_grants_company_id_fkey') then alter table public.company_support_grants add constraint company_support_grants_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE; end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.company_support_grants'::regclass and conname = 'company_support_grants_revoked_by_fkey') then alter table public.company_support_grants add constraint company_support_grants_revoked_by_fkey FOREIGN KEY (revoked_by) REFERENCES auth.users(id); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.error_groups'::regclass and conname = 'error_groups_company_id_fkey') then alter table public.error_groups add constraint error_groups_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE SET NULL; end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.error_groups'::regclass and conname = 'error_groups_resolved_by_fkey') then alter table public.error_groups add constraint error_groups_resolved_by_fkey FOREIGN KEY (resolved_by) REFERENCES auth.users(id); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.error_samples'::regclass and conname = 'error_samples_company_id_fkey') then alter table public.error_samples add constraint error_samples_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE SET NULL; end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.error_samples'::regclass and conname = 'error_samples_user_id_fkey') then alter table public.error_samples add constraint error_samples_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE SET NULL; end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.login_events'::regclass and conname = 'login_events_user_id_fkey') then alter table public.login_events add constraint login_events_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE SET NULL; end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.notification_campaigns'::regclass and conname = 'notification_campaigns_created_by_fkey') then alter table public.notification_campaigns add constraint notification_campaigns_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.notification_deliveries'::regclass and conname = 'notification_deliveries_campaign_id_fkey') then alter table public.notification_deliveries add constraint notification_deliveries_campaign_id_fkey FOREIGN KEY (campaign_id) REFERENCES notification_campaigns(id) ON DELETE CASCADE; end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.notification_deliveries'::regclass and conname = 'notification_deliveries_company_id_fkey') then alter table public.notification_deliveries add constraint notification_deliveries_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE SET NULL; end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.notification_deliveries'::regclass and conname = 'notification_deliveries_user_id_fkey') then alter table public.notification_deliveries add constraint notification_deliveries_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE SET NULL; end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.perf_samples'::regclass and conname = 'perf_samples_company_id_fkey') then alter table public.perf_samples add constraint perf_samples_company_id_fkey FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE SET NULL; end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.perf_samples'::regclass and conname = 'perf_samples_user_id_fkey') then alter table public.perf_samples add constraint perf_samples_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE SET NULL; end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.platform_settings'::regclass and conname = 'platform_settings_updated_by_fkey') then alter table public.platform_settings add constraint platform_settings_updated_by_fkey FOREIGN KEY (updated_by) REFERENCES auth.users(id); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.ticket_notes'::regclass and conname = 'ticket_notes_author_id_fkey') then alter table public.ticket_notes add constraint ticket_notes_author_id_fkey FOREIGN KEY (author_id) REFERENCES auth.users(id) ON DELETE SET NULL; end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.ticket_notes'::regclass and conname = 'ticket_notes_ticket_id_fkey') then alter table public.ticket_notes add constraint ticket_notes_ticket_id_fkey FOREIGN KEY (ticket_id) REFERENCES support_tickets(id) ON DELETE CASCADE; end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.user_devices'::regclass and conname = 'user_devices_blocked_by_fkey') then alter table public.user_devices add constraint user_devices_blocked_by_fkey FOREIGN KEY (blocked_by) REFERENCES auth.users(id); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.user_devices'::regclass and conname = 'user_devices_user_id_fkey') then alter table public.user_devices add constraint user_devices_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE; end if; end $do$;

-- ---------------------------------------------------------------------------
-- 3) الفهارس (اللي مش تابعة لقيد)
-- ---------------------------------------------------------------------------


CREATE INDEX IF NOT EXISTS idx_admin_mfa_recovery_codes_user ON public.admin_mfa_recovery_codes USING btree (user_id) WHERE (used_at IS NULL);
CREATE INDEX IF NOT EXISTS idx_admin_trusted_devices_user ON public.admin_trusted_devices USING btree (user_id) WHERE (revoked_at IS NULL);
CREATE INDEX IF NOT EXISTS company_support_grants_company_idx ON public.company_support_grants USING btree (company_id, expires_at DESC);
CREATE INDEX IF NOT EXISTS error_groups_last_seen_idx ON public.error_groups USING btree (last_seen DESC);
CREATE INDEX IF NOT EXISTS error_samples_fp_idx ON public.error_samples USING btree (fingerprint, occurred_at DESC);
CREATE INDEX IF NOT EXISTS login_events_created_idx ON public.login_events USING btree (created_at DESC);
CREATE INDEX IF NOT EXISTS login_events_email_idx ON public.login_events USING btree (lower(email));
CREATE INDEX IF NOT EXISTS notification_deliveries_campaign_idx ON public.notification_deliveries USING btree (campaign_id, created_at DESC);
CREATE INDEX IF NOT EXISTS perf_samples_screen_idx ON public.perf_samples USING btree (screen, occurred_at DESC);
CREATE INDEX IF NOT EXISTS perf_samples_time_idx ON public.perf_samples USING btree (occurred_at DESC);
CREATE INDEX IF NOT EXISTS ticket_notes_ticket_idx ON public.ticket_notes USING btree (ticket_id, created_at);
CREATE INDEX IF NOT EXISTS user_devices_last_seen_idx ON public.user_devices USING btree (last_seen_at DESC);
CREATE INDEX IF NOT EXISTS user_devices_user_idx ON public.user_devices USING btree (user_id);

-- ---------------------------------------------------------------------------
-- 4) RLS
-- ---------------------------------------------------------------------------


alter table public.admin_mfa_recovery_attempts enable row level security;
alter table public.admin_mfa_recovery_codes enable row level security;
alter table public.admin_permissions enable row level security;
alter table public.admin_role_permissions enable row level security;
alter table public.admin_roles enable row level security;
alter table public.admin_session_elevations enable row level security;
alter table public.admin_staff enable row level security;
alter table public.admin_trusted_devices enable row level security;
alter table public.company_support_grants enable row level security;
alter table public.error_groups enable row level security;
alter table public.error_samples enable row level security;
alter table public.login_events enable row level security;
alter table public.notification_campaigns enable row level security;
alter table public.notification_deliveries enable row level security;
alter table public.perf_samples enable row level security;
alter table public.platform_settings enable row level security;
alter table public.ticket_notes enable row level security;
alter table public.user_devices enable row level security;

-- ---------------------------------------------------------------------------
-- 5) سياسات RLS
-- ---------------------------------------------------------------------------


do $do$ begin if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'admin_permissions' and policyname = 'admin_permissions_read') then create policy admin_permissions_read on public.admin_permissions as permissive for all to authenticated using (is_admin()); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'admin_role_permissions' and policyname = 'admin_role_permissions_read') then create policy admin_role_permissions_read on public.admin_role_permissions as permissive for all to authenticated using (is_admin()); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'admin_roles' and policyname = 'admin_roles_read') then create policy admin_roles_read on public.admin_roles as permissive for all to authenticated using (is_admin()); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'admin_staff' and policyname = 'admin_staff_read') then create policy admin_staff_read on public.admin_staff as permissive for all to authenticated using ((is_admin() OR (user_id = auth.uid()))); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'company_support_grants' and policyname = 'company_support_grants_read') then create policy company_support_grants_read on public.company_support_grants as permissive for all to authenticated using ((admin_has_permission('companies.support'::text) OR admin_has_permission('audit.read'::text))); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'error_groups' and policyname = 'error_groups_read') then create policy error_groups_read on public.error_groups as permissive for all to authenticated using (admin_has_permission('errors.read'::text)); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'error_samples' and policyname = 'error_samples_read') then create policy error_samples_read on public.error_samples as permissive for all to authenticated using (admin_has_permission('errors.read'::text)); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'login_events' and policyname = 'login_events_read') then create policy login_events_read on public.login_events as permissive for all to authenticated using (admin_has_permission('security.read'::text)); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'notification_campaigns' and policyname = 'notification_campaigns_read') then create policy notification_campaigns_read on public.notification_campaigns as permissive for all to authenticated using (admin_has_permission('notifications.send'::text)); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'notification_deliveries' and policyname = 'notification_deliveries_read') then create policy notification_deliveries_read on public.notification_deliveries as permissive for all to authenticated using (admin_has_permission('notifications.send'::text)); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'perf_samples' and policyname = 'perf_samples_read') then create policy perf_samples_read on public.perf_samples as permissive for all to authenticated using (admin_has_permission('performance.read'::text)); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'platform_settings' and policyname = 'platform_settings_read') then create policy platform_settings_read on public.platform_settings as permissive for all to authenticated using (admin_has_permission('settings.read'::text)); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'ticket_notes' and policyname = 'ticket_notes_read') then create policy ticket_notes_read on public.ticket_notes as permissive for all to authenticated using (admin_has_permission('support.read'::text)); end if; end $do$;
do $do$ begin if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'user_devices' and policyname = 'user_devices_read') then create policy user_devices_read on public.user_devices as permissive for all to authenticated using ((admin_has_permission('devices.read'::text) OR (user_id = auth.uid()))); end if; end $do$;

-- ---------------------------------------------------------------------------
-- 6) تعليقات الأعمدة
-- ---------------------------------------------------------------------------



-- ---------------------------------------------------------------------------
-- 7) الصلاحيات على مستوى الجدول
-- ---------------------------------------------------------------------------


grant all privileges on table public.admin_mfa_recovery_attempts to service_role;
grant all privileges on table public.admin_mfa_recovery_codes to service_role;
grant all privileges on table public.admin_permissions to anon;
grant all privileges on table public.admin_permissions to authenticated;
grant all privileges on table public.admin_permissions to service_role;
grant all privileges on table public.admin_role_permissions to anon;
grant all privileges on table public.admin_role_permissions to authenticated;
grant all privileges on table public.admin_role_permissions to service_role;
grant all privileges on table public.admin_roles to anon;
grant all privileges on table public.admin_roles to authenticated;
grant all privileges on table public.admin_roles to service_role;
grant all privileges on table public.admin_session_elevations to service_role;
grant all privileges on table public.admin_staff to anon;
grant all privileges on table public.admin_staff to authenticated;
grant all privileges on table public.admin_staff to service_role;
grant all privileges on table public.admin_trusted_devices to service_role;
grant all privileges on table public.company_support_grants to anon;
grant all privileges on table public.company_support_grants to authenticated;
grant all privileges on table public.company_support_grants to service_role;
grant all privileges on table public.error_groups to anon;
grant all privileges on table public.error_groups to authenticated;
grant all privileges on table public.error_groups to service_role;
grant all privileges on table public.error_samples to anon;
grant all privileges on table public.error_samples to authenticated;
grant all privileges on table public.error_samples to service_role;
grant all privileges on table public.login_events to anon;
grant all privileges on table public.login_events to authenticated;
grant all privileges on table public.login_events to service_role;
grant all privileges on table public.notification_campaigns to anon;
grant all privileges on table public.notification_campaigns to authenticated;
grant all privileges on table public.notification_campaigns to service_role;
grant all privileges on table public.notification_deliveries to anon;
grant all privileges on table public.notification_deliveries to authenticated;
grant all privileges on table public.notification_deliveries to service_role;
grant all privileges on table public.perf_samples to anon;
grant all privileges on table public.perf_samples to authenticated;
grant all privileges on table public.perf_samples to service_role;
grant all privileges on table public.platform_settings to anon;
grant all privileges on table public.platform_settings to authenticated;
grant all privileges on table public.platform_settings to service_role;
grant all privileges on table public.ticket_notes to anon;
grant all privileges on table public.ticket_notes to authenticated;
grant all privileges on table public.ticket_notes to service_role;
grant all privileges on table public.user_devices to anon;
grant all privileges on table public.user_devices to authenticated;
grant all privileges on table public.user_devices to service_role;

alter table public.app_releases
  add column if not exists app text not null default 'hesaby';

do $do$ begin if not exists (select 1 from pg_constraint where conrelid = 'public.app_releases'::regclass and conname = 'app_releases_app_valid') then alter table public.app_releases add constraint app_releases_app_valid check (app in ('hesaby', 'rep')); end if; end $do$;

create index if not exists app_releases_app_build_idx
  on public.app_releases (app, build_number desc);

notify pgrst, 'reload schema';

commit;

