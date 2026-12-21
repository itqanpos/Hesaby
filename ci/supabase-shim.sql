-- ============================================================================
-- ci/supabase-shim.sql — الحد الأدنى اللي الميجريشنز بتفترضه من Supabase.
--
-- بيتبني على قاعدة Postgres عادية (service container في CI) عشان نقدر
-- نجرب: هل الميجريشنز تبني قاعدة من الأول؟ الحاجة دي مش بديل عن Supabase —
-- دي أدوات كافية إن الميجريشنز تعدي أو تفشل بسبب حقيقي مش بسبب غياب schema.
--
-- مفيش أي داتا حقيقية هنا، ومفيش أي اتصال بأي مشروع شغال.
-- ============================================================================

-- الأدوار اللي Supabase بيوفرها
do $$
begin
    if not exists (select 1 from pg_roles where rolname = 'anon') then
        create role anon nologin noinherit;
    end if;
    if not exists (select 1 from pg_roles where rolname = 'authenticated') then
        create role authenticated nologin noinherit;
    end if;
    if not exists (select 1 from pg_roles where rolname = 'service_role') then
        create role service_role nologin noinherit bypassrls;
    end if;
    if not exists (select 1 from pg_roles where rolname = 'supabase_admin') then
        create role supabase_admin nologin noinherit;
    end if;
    if not exists (select 1 from pg_roles where rolname = 'postgres') then
        create role postgres nologin noinherit superuser;
    end if;
end $$;

create schema if not exists auth;
create schema if not exists storage;
create schema if not exists extensions;
create schema if not exists vault;

grant usage on schema public to anon, authenticated, service_role;
grant usage on schema auth to anon, authenticated, service_role;

-- auth.users: الجدول اللي كل الميجريشنز بتشاور عليه
create table if not exists auth.users (
    id uuid primary key default gen_random_uuid(),
    email text unique,
    encrypted_password text,
    email_confirmed_at timestamptz,
    raw_user_meta_data jsonb default '{}'::jsonb,
    created_at timestamptz default now(),
    updated_at timestamptz default now()
);

-- الدوال اللي سياسات RLS بتستخدمها
create or replace function auth.uid() returns uuid
language sql stable as $$
    select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid;
$$;

create or replace function auth.role() returns text
language sql stable as $$
    select nullif(current_setting('request.jwt.claim.role', true), '');
$$;

create or replace function auth.jwt() returns jsonb
language sql stable as $$
    select coalesce(nullif(current_setting('request.jwt.claims', true), '')::jsonb, '{}'::jsonb);
$$;

-- storage: أقل قدر ممكن عشان الميجريشنز اللي بتتكلم عن buckets تعدي
create table if not exists storage.buckets (
    id text primary key,
    name text not null,
    public boolean default false,
    created_at timestamptz default now()
);

create table if not exists storage.objects (
    id uuid primary key default gen_random_uuid(),
    bucket_id text references storage.buckets(id),
    name text,
    owner uuid,
    created_at timestamptz default now()
);

-- إكستنشنز شائعة في الميجريشنز.
-- ملاحظة: الميجريشنز بتنادي extensions.crypt / extensions.gen_salt،
-- فالإكستنشن لازم يتحط في schema اسمه extensions مش في public.
create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;
create extension if not exists "uuid-ossp";

-- vault: أسرار Supabase (9 ميجريشنز بتستخدمها)
create schema if not exists vault;

create table if not exists vault.secrets (
    id uuid primary key default gen_random_uuid(),
    name text,
    description text,
    secret text,
    created_at timestamptz default now()
);

create or replace view vault.decrypted_secrets as
    select id, name, description, secret as decrypted_secret, created_at
    from vault.secrets;

create or replace function vault.create_secret(new_secret text, new_name text default null, new_description text default null)
returns uuid language sql as $$
    insert into vault.secrets (secret, name, description)
    values (new_secret, new_name, new_description)
    returning id;
$$;

-- net: طلبات HTTP من داخل قاعدة البيانات (9 ميجريشنز بتستخدمها)
create schema if not exists net;

create table if not exists net._http_response (
    id bigserial primary key,
    status_code int,
    content_type text,
    headers jsonb,
    content text,
    created timestamptz default now()
);

create or replace function net.http_post(url text, body jsonb default '{}'::jsonb, headers jsonb default '{}'::jsonb, timeout_milliseconds int default 5000)
returns bigint language sql as $$
    select nextval('net._http_response_id_seq');
$$;

create or replace function net.http_get(url text, headers jsonb default '{}'::jsonb, timeout_milliseconds int default 5000)
returns bigint language sql as $$
    select nextval('net._http_response_id_seq');
$$;
