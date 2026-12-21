-- 202612210002_company_backup_restore_apply_tick.sql
-- ١ ناقصة من الريبو — company_backup_restore_apply_tick()
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.company_backup_restore_apply_tick()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_catalog'
AS $function$
declare
  v_job  uuid;
  v_res  jsonb;
begin
  select j.id into v_job
    from public.backup_restore_jobs j
   where j.phase = 'ready' and j.status = 'running'
   order by j.started_at
   limit 1
   for update skip locked;

  if v_job is null then
    -- تنظيف: staging أقدم من 24 ساعة لاسترجاع مش ناجح.
    delete from public.backup_stage_rows s
     using public.backup_restore_jobs j
     where s.job_id = j.id
       and j.phase in ('uploading', 'failed', 'canceled')
       and j.started_at < now() - interval '24 hours';
    return jsonb_build_object('job_id', null, 'phase', 'idle');
  end if;

  begin
    v_res := public.company_backup_restore_apply(v_job, false);
  exception when others then
    -- الـapply اترولباك بالكامل؛ بنسجل الفشل في معاملة فرعية منفصلة.
    update public.backup_restore_jobs j
       set phase = 'failed', status = 'failed',
           error = sqlerrm, updated_at = now()
     where j.id = v_job;
    return jsonb_build_object('job_id', v_job, 'phase', 'failed', 'error', sqlerrm);
  end;

  return v_res;
end;
$function$;

-- الصلاحيات زي ما هي على الحي بالظبط: صاحب الدالة + authenticated + service_role.
-- مفيش anon ومفيش public (اتأكدت من proacl على الحي).
revoke all on function public.company_backup_restore_apply_tick() from public, anon;
grant execute on function public.company_backup_restore_apply_tick() to authenticated, service_role;

-- md5(prosrc) على الحي: 7c7bccb49ae83036187bc7996b432b16
