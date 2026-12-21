-- 202612210003_company_backup_restore_start.sql
-- ١ ناقصة من الريبو — company_backup_restore_start(p_job_id uuid)
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.company_backup_restore_start(p_job_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_catalog'
AS $function$
declare
  v_job     record;
  v_missing jsonb := '{}'::jsonb;
  v_rec     record;
  v_n       int;
begin
  select * into v_job from public.backup_restore_jobs j where j.id = p_job_id for update;
  if not found then
    raise exception 'الاسترجاع مش موجود' using errcode = '22023';
  end if;
  if v_job.owner_id is not null and auth.uid() is not null
     and v_job.owner_id <> auth.uid() then
    raise exception 'الاسترجاع ده مش بتاعك' using errcode = '42501';
  end if;
  if v_job.phase <> 'uploading' then
    raise exception 'الاسترجاع مش في مرحلة الرفع (%)', v_job.phase
      using errcode = '22023';
  end if;

  for v_rec in
    select key as tbl, value as cnt
      from jsonb_each(coalesce(v_job.row_counts, '{}'::jsonb))
  loop
    select count(*) into v_n
      from public.backup_stage_rows s
     where s.job_id = p_job_id and s.table_name = v_rec.tbl;
    if v_n <> (v_rec.cnt)::int then
      v_missing := v_missing || jsonb_build_object(v_rec.tbl,
        jsonb_build_object('staged', v_n, 'expected', (v_rec.cnt)::int));
    end if;
  end loop;

  if v_missing <> '{}'::jsonb then
    raise exception 'فيه جداول ما اترفعتش كاملة: %', v_missing::text
      using errcode = '22023';
  end if;

  update public.backup_restore_jobs j
     set phase = 'ready', updated_at = now()
   where j.id = p_job_id;

  return jsonb_build_object('job_id', p_job_id, 'phase', 'ready');
end;
$function$;

-- الصلاحيات زي ما هي على الحي بالظبط: صاحب الدالة + authenticated + service_role.
-- مفيش anon ومفيش public (اتأكدت من proacl على الحي).
revoke all on function public.company_backup_restore_start(uuid) from public, anon;
grant execute on function public.company_backup_restore_start(uuid) to authenticated, service_role;

-- md5(prosrc) على الحي: 16ab629cde63d68507379ffcd11e3352
