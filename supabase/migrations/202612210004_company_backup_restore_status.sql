-- 202612210004_company_backup_restore_status.sql
-- ١ ناقصة من الريبو — company_backup_restore_status(p_job_id uuid)
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.company_backup_restore_status(p_job_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_catalog'
AS $function$
declare
  v_job     record;
  v_staged  jsonb;
  v_missing jsonb;
begin
  select * into v_job from public.backup_restore_jobs j where j.id = p_job_id;
  if not found then
    raise exception 'الاسترجاع مش موجود' using errcode = '22023';
  end if;
  if v_job.owner_id is not null and auth.uid() is not null
     and v_job.owner_id <> auth.uid() then
    raise exception 'الاسترجاع ده مش بتاعك' using errcode = '42501';
  end if;

  select coalesce(jsonb_object_agg(s.table_name, s.n), '{}'::jsonb) into v_staged
    from (select table_name, count(*) as n
            from public.backup_stage_rows
           where job_id = p_job_id
           group by 1) s;

  select coalesce(jsonb_object_agg(k, jsonb_build_object(
           'staged', coalesce((v_staged ->> k)::int, 0),
           'expected', coalesce((v_job.row_counts ->> k)::int, 0))), '{}'::jsonb)
    into v_missing
    from jsonb_object_keys(coalesce(v_job.row_counts, '{}'::jsonb)) k;

  return jsonb_build_object(
    'job_id',     p_job_id,
    'company_id', v_job.company_id,
    'phase',      v_job.phase,
    'status',     v_job.status,
    'error',      v_job.error,
    'tables',     v_missing,
    'applied',    v_job.applied_rows,
    'started_at', v_job.started_at,
    'applied_at', v_job.applied_at);
end;
$function$;

-- الصلاحيات زي ما هي على الحي بالظبط: صاحب الدالة + authenticated + service_role.
-- مفيش anon ومفيش public (اتأكدت من proacl على الحي).
revoke all on function public.company_backup_restore_status(uuid) from public, anon;
grant execute on function public.company_backup_restore_status(uuid) to authenticated, service_role;

-- md5(prosrc) على الحي: d7797e4b20863cfa18cf1bcde51e54c0
