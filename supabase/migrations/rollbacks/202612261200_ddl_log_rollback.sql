-- rollback: 202612261200_ddl_log
drop event trigger if exists ddl_log_command_end;
drop event trigger if exists ddl_log_sql_drop;
drop function if exists public.ddl_log_capture();
drop table if exists public.ddl_log;
