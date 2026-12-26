-- ============================================================================
-- 202612261200_ddl_log — سجل لكل عملية DDL على القاعدة.
--
-- ليه: محمد عنده قاعدة «سجّل كل عملية»، ومفيش أي سجل لعمليات القاعدة نفسها:
--   * مفيش `supabase_migrations` schema — الميجريشنز بتتطبق بإيد بـpsql.
--   * `audit_logs` تطبيقي، و`system_logs` فاضي.
--   * `pg_stat_statements` أثبت إن ميجريشن 202612212030 اتنفّذ مرتين في
--     ٢١ ديسمبر — ومن غير اسم إنسان.
--
-- اللي بيعمله:
--   * `public.ddl_log` — صف لكل أمر DDL (وقت · دور · IP · نوع الأمر ·
--     الأوبجكت · نص الأمر · actor_guc).
--   * event triggers على `ddl_command_end` و`sql_drop`.
--   * الدالة security definer وملفوفة في exception handler: **فشل التسجيل
--     مايقفش الـDDL أبدًا**.
--   * الصلاحيات مسحوبة عن anon/authenticated: حد يقدر يكتب في السجل.
--
-- حدود لازم تكون معروفة:
--   * بيسجّل **الدور** مش الإنسان. الاسم بيتسجل بس لو الاتصال عمل
--     `set local app.ddl_actor = '...'` قبل الأمر.
--   * الـIP غالبًا IP الـpooler (Supavisor)، مش IP الإنسان.
-- ============================================================================

create table if not exists public.ddl_log (
    id            bigserial primary key,
    occurred_at   timestamptz not null default now(),
    db_role       text        not null,
    session_user_ text        not null,
    client_addr   text,
    command_tag   text        not null,
    object_type   text,
    object_ident  text,
    actor_guc     text,
    query_text    text        not null,
    txid          bigint
);

comment on table public.ddl_log is
    'سجل كل أوامر DDL على القاعدة (event trigger). بيسجّل الدور مش الإنسان، إلا لو app.ddl_actor اتحط.';
comment on column public.ddl_log.actor_guc is
    'الاسم اللي الاتصال قاله عن نفسه (`set local app.ddl_actor`). null = الاتصال ماقالش.';
comment on column public.ddl_log.client_addr is
    'IP العميل — على Supabase غالبًا IP الـpooler مش IP الإنسان.';

create index if not exists ddl_log_occurred_at_idx on public.ddl_log (occurred_at desc);

-- ---------------------------------------------------------------------------
-- الصلاحيات: مفيش كتابة ولا قراءة من الأدوار العامة.
-- القراءة لـservice_role (لوحة الأدمن) وpostgres.
-- ---------------------------------------------------------------------------
revoke all on public.ddl_log from anon, authenticated, public;
grant select on public.ddl_log to service_role;
grant usage, select on sequence public.ddl_log_id_seq to service_role;

alter table public.ddl_log enable row level security;
-- مفيش policy: مفيش وصول من anon/authenticated أصلاً (الـrevoke فوق).
-- service_role عندها bypassrls.

-- ---------------------------------------------------------------------------
-- الدالة اللي بتكتب السجل.
--
-- `security definer` عشان تقدر تكتب في الجدول حتى لو الأمر جاي من دور
-- مالوش صلاحية. وملفوفة في exception handler عشان **أي فشل في التسجيل
-- مايمنعش الـDDL نفسه** — السجل مش أهم من الشغل.
-- ---------------------------------------------------------------------------
create or replace function public.ddl_log_capture()
returns event_trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $fn$
declare
    v_role      text;
    v_tag       text;
    v_actor     text;
    v_addr      text;
    v_obj_type  text;
    v_obj_ident text;
    v_query     text;
    v_txid      bigint;
begin
    -- كل حاجة جوه handler: الفشل بيتكتب تحذير وخلاص، الأمر بيكمّل.
    begin
        v_role := session_user;
        v_tag  := tg_tag;
        v_addr := coalesce(
            current_setting('request.headers', true)::json ->> 'x-forwarded-for',
            inet_client_addr()::text
        );
        v_actor := current_setting('app.ddl_actor', true);
        if v_actor = '' then
            v_actor := null;
        end if;
        v_query     := current_query();
        v_txid      := txid_current_if_assigned();
    exception when others then
        null; -- مفيش حاجة تمنع الـDDL
    end;

    begin
        -- تفاصيل الأوبجكت: من ddl_command_end بنقرا الأوامر، ومن sql_drop
        -- بنقرا الأوبجكتات اللي اتشالت.
        if tg_event = 'sql_drop' then
            select string_agg(coalesce(d.object_identity, d.object_type::text), ', ')
              into v_obj_ident
              from pg_event_trigger_dropped_objects() d;
            select string_agg(distinct d.object_type::text, ', ')
              into v_obj_type
              from pg_event_trigger_dropped_objects() d;
        else
            select string_agg(coalesce(c.object_identity, c.object_type::text), ', ')
              into v_obj_ident
              from pg_event_trigger_ddl_commands() c;
            select string_agg(distinct c.object_type::text, ', ')
              into v_obj_type
              from pg_event_trigger_ddl_commands() c;
        end if;

        insert into public.ddl_log (
            db_role, session_user_, client_addr, command_tag,
            object_type, object_ident, actor_guc, query_text, txid
        ) values (
            current_user, v_role, v_addr, v_tag,
            v_obj_type, v_obj_ident, v_actor, v_query, v_txid
        );
    exception when others then
        -- السجل مش أهم من الشغل: بنكتب تحذير في الـlog بتاع السيرفر وبنكمل.
        raise warning 'ddl_log_capture: فشل تسجيل أمر % — %', v_tag, sqlerrm;
    end;
end;
$fn$;

comment on function public.ddl_log_capture() is
    'event trigger: بيسجّل كل DDL في public.ddl_log. أي فشل جواه بيتحوّل لتحذير ومابيمنعش الأمر.';

revoke all on function public.ddl_log_capture() from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- الـevent triggers
-- ---------------------------------------------------------------------------
drop event trigger if exists ddl_log_command_end;
create event trigger ddl_log_command_end
    on ddl_command_end
    execute function public.ddl_log_capture();

drop event trigger if exists ddl_log_sql_drop;
create event trigger ddl_log_sql_drop
    on sql_drop
    execute function public.ddl_log_capture();

comment on event trigger ddl_log_command_end is 'تسجيل كل DDL ناجح في public.ddl_log.';
comment on event trigger ddl_log_sql_drop is 'تسجيل كل DROP في public.ddl_log.';
