-- ROLLBACK_202612311300_set_member_password.sql
begin;
drop function if exists public.set_member_password(uuid, text);
commit;
