-- 202612120037_default_privileges_lock.sql
--
-- `202612120028_revoke_anon_execute` شال الـEXECUTE الافتراضي من `anon` بس.
-- الـ`PUBLIC` فضل زي ما هو، وأي `drop function` + `create function` بيرجّع
-- الصلاحية لـ`PUBLIC` تلقائيًا — يعني الدالة الجديدة بتبقى قابلة للتنفيذ
-- بالـanon key من غير ما حد ياخد باله. اتكرر مع `admin_list_warehouse_stock`.
--
-- القاعدة الجديدة: أي دالة جديدة في `public` مش بتاخد EXECUTE افتراضي لحد،
-- وبعدين بندي `authenticated` صريح. أي دالة محتاجة `anon` (مفيش حاليًا)
-- لازم تاخده بـ`grant` صريح في الميجريشن بتاعتها.
--
-- مفيش تغيير في منطق أي دالة — صلاحيات بس.

begin;

alter default privileges in schema public
  revoke execute on functions from public;

alter default privileges in schema public
  grant execute on functions to authenticated;

-- الدوال الموجودة اللي `PUBLIC` لسه عنده عليها EXECUTE. المنطق الداخلي في
-- معظمها بيحمي نفسه، بس الصلاحية أوسع من اللازم، والـanon key منشور.
do $$
declare
  v_fn text;
begin
  for v_fn in
    select p.oid::regprocedure::text
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and p.prokind = 'f'
       and has_function_privilege('anon', p.oid, 'execute')
  loop
    execute format('revoke execute on function %s from public, anon', v_fn);
    execute format('grant execute on function %s to authenticated', v_fn);
  end loop;
end $$;

commit;
