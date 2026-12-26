-- ============================================================================
-- pgTAP: public.ddl_log + الـevent triggers
--
-- بيتشغّل في CI على Postgres 17 بعد ما الميجريشنز تتطبق. مش بيلمس أي قاعدة
-- شغالة.
-- ============================================================================
begin;
select plan(15);

-- 1) الجدول والأعمدة
select has_table('public', 'ddl_log', 'جدول ddl_log موجود');
select has_column('public', 'ddl_log', 'occurred_at', 'عمود الوقت');
select has_column('public', 'ddl_log', 'command_tag', 'عمود نوع الأمر');
select has_column('public', 'ddl_log', 'object_ident', 'عمود الأوبجكت');
select has_column('public', 'ddl_log', 'actor_guc', 'عمود الاسم اللي الاتصال قاله');

-- 2) الـevent triggers
select ok(
  exists (select 1 from pg_event_trigger where evtname = 'ddl_log_command_end'),
  'event trigger ddl_command_end موجود');
select ok(
  exists (select 1 from pg_event_trigger where evtname = 'ddl_log_sql_drop'),
  'event trigger sql_drop موجود');

-- 3) CREATE بيتسجل
create table public.ddl_log_probe (id int);
select ok(
  exists (
    select 1 from public.ddl_log
     where command_tag = 'CREATE TABLE'
       and object_ident like '%ddl_log_probe%'
  ),
  'CREATE TABLE اتسجل في ddl_log');

-- 4) DROP بيتسجل
drop table public.ddl_log_probe;
select ok(
  exists (
    select 1 from public.ddl_log
     where command_tag = 'DROP TABLE'
       and object_ident like '%ddl_log_probe%'
  ),
  'DROP TABLE اتسجل في ddl_log');

-- 5) actor: الاسم بيتسجل لو الاتصال قاله
set local app.ddl_actor = 'tarek';
create table public.ddl_log_probe2 (id int);
select is(
  (select actor_guc from public.ddl_log
    where object_ident like '%ddl_log_probe2%'
    order by id desc limit 1),
  'tarek',
  'app.ddl_actor بيتسجل في actor_guc');
reset app.ddl_actor;
drop table public.ddl_log_probe2;

-- 6) 🔴 الأهم: فشل جوه دالة التسجيل مايمنعش الـDDL
create or replace function public.ddl_log_boom()
returns event_trigger language plpgsql as $fn$
begin
  raise exception 'boom من داخل التسجيل';
end $fn$;

drop event trigger ddl_log_command_end;
create event trigger ddl_log_command_end
  on ddl_command_end execute function public.ddl_log_boom();

create table public.ddl_log_probe3 (id int);
select ok(
  to_regclass('public.ddl_log_probe3') is not null,
  'DDL نجح رغم إن دالة التسجيل بترمي استثناء');

drop event trigger ddl_log_command_end;
create event trigger ddl_log_command_end
  on ddl_command_end execute function public.ddl_log_capture();
drop function public.ddl_log_boom();

-- 7) الفشل جوه الدالة الحقيقية نفسها (جدول السجل مش موجود) مايمنعش الـDDL
alter table public.ddl_log rename to ddl_log_hidden;
create table public.ddl_log_probe4 (id int);
select ok(
  to_regclass('public.ddl_log_probe4') is not null,
  'DDL نجح والجدول المستهدف للتسجيل نفسه مش موجود');
alter table public.ddl_log_hidden rename to ddl_log;
drop table public.ddl_log_probe3;
drop table public.ddl_log_probe4;

-- 8) الصلاحيات: anon/authenticated مالهمش أي وصول
select ok(
  not has_table_privilege('anon', 'public.ddl_log', 'SELECT')
  and not has_table_privilege('anon', 'public.ddl_log', 'INSERT'),
  'anon مالوش قراءة ولا كتابة على ddl_log');
select ok(
  not has_table_privilege('authenticated', 'public.ddl_log', 'SELECT')
  and not has_table_privilege('authenticated', 'public.ddl_log', 'INSERT'),
  'authenticated مالوش قراءة ولا كتابة على ddl_log');
select ok(
  has_table_privilege('service_role', 'public.ddl_log', 'SELECT'),
  'service_role بتقرا السجل');

select * from finish();
rollback;
