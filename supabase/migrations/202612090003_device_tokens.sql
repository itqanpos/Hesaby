-- Push device tokens.
--
-- One row per device that agreed to receive notifications. The token is what
-- Firebase Cloud Messaging pushes to, so the server needs it before anything
-- can be delivered. Tokens are stored per user rather than per company: the
-- same person can work in more than one company, and switching companies must
-- not stop their alerts.
--
-- Safe to run more than once.

create table if not exists public.device_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  token text not null,
  platform text not null check (platform in ('web', 'android')),
  app text not null check (app in ('hesaby', 'rep')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now()
);

create unique index if not exists device_tokens_token_key
  on public.device_tokens (token);

create index if not exists device_tokens_user_idx
  on public.device_tokens (user_id);

comment on table public.device_tokens is
  'Devices that agreed to push notifications, one row per FCM token.';

alter table public.device_tokens enable row level security;

drop policy if exists device_tokens_select_own on public.device_tokens;
create policy device_tokens_select_own on public.device_tokens
  for select to authenticated
  using (user_id = auth.uid());

drop policy if exists device_tokens_insert_own on public.device_tokens;
create policy device_tokens_insert_own on public.device_tokens
  for insert to authenticated
  with check (user_id = auth.uid());

drop policy if exists device_tokens_update_own on public.device_tokens;
create policy device_tokens_update_own on public.device_tokens
  for update to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

drop policy if exists device_tokens_delete_own on public.device_tokens;
create policy device_tokens_delete_own on public.device_tokens
  for delete to authenticated
  using (user_id = auth.uid());

-- The app writes its own row; nothing else gets near this table.
grant select, insert, update, delete on public.device_tokens to authenticated;

drop trigger if exists device_tokens_set_updated_at on public.device_tokens;
create trigger device_tokens_set_updated_at
  before update on public.device_tokens
  for each row
  execute function public.set_updated_at();
