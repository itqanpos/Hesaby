-- 202612210038_company_backup_restore_cancel.sql
-- ٣ منطقها مختلف — company_backup_restore_cancel(p_job_id uuid)
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.company_backup_restore_cancel(p_job_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_catalog'
AS $function$
declare
  v_job record;
begin
  select * into v_job from public.backup_restore_jobs j where j.id = p_job_id for update;
  if not found then
    raise exception 'الاسترجاع مش موجود' using errcode = '22023';
  end if;
  if v_job.owner_id is not null and auth.uid() is not null
     and v_job.owner_id <> auth.uid() then
    raise exception 'الاسترجاع ده مش بتاعك' using errcode = '42501';
  end if;
  if v_job.phase = 'applying' then
    raise exception 'الاسترجاع بيتنفذ دلوقتي، ما ينفعش يتلغي' using errcode = '22023';
  end if;

  delete from public.backup_stage_rows s where s.job_id = p_job_id;

  update public.backup_restore_jobs j
     set phase = case when j.phase in ('uploading', 'ready') then 'canceled' else j.phase end,
         status = case when j.status = 'running' and j.phase in ('uploading', 'ready')
                       then 'canceled' else j.status end,
         updated_at = now()
   where j.id = p_job_id;

  return jsonb_build_object('job_id', p_job_id,
    'phase', case when v_job.phase in ('uploading', 'ready') then 'canceled' else v_job.phase end);
end;
$function$;

-- md5(prosrc) على الحي: 5a8867dcef8d656b87d52149cf608ceb
