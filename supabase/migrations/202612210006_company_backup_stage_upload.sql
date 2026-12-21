-- 202612210006_company_backup_stage_upload.sql
-- ١ ناقصة من الريبو — company_backup_stage_upload(p_job_id uuid, p_table text, p_rows jsonb, p_offset integer)
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.company_backup_stage_upload(p_job_id uuid, p_table text, p_rows jsonb, p_offset integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_catalog'
AS $function$
declare
  v_job    record;
  v_off    int;
  v_count  int;
  v_total  int;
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
    raise exception 'الرفع اتقفل (%)', v_job.phase using errcode = '22023';
  end if;
  -- companies مش في tables_total (صف الشركة = tenant)، بس لازم يترفع كمان
  -- لأن هوية الشركة بتتكتب منه في apply.
  if not (p_table = any (v_job.tables_total)) and p_table <> 'companies' then
    raise exception 'جدول مش في النسخة: %', p_table using errcode = '22023';
  end if;
  if p_rows is null or jsonb_typeof(p_rows) <> 'array' then
    raise exception 'الجزء لازم يكون مصفوفة صفوف' using errcode = '22023';
  end if;

  v_off := coalesce(p_offset, 0);

  insert into public.backup_stage_rows (job_id, table_name, row_no, data)
  select p_job_id, p_table, v_off + (e.ord - 1), e.value
    from jsonb_array_elements(p_rows) with ordinality as e(value, ord)
  on conflict (job_id, table_name, row_no) do nothing;

  get diagnostics v_count = row_count;

  select count(*) into v_total
    from public.backup_stage_rows s
   where s.job_id = p_job_id and s.table_name = p_table;

  update public.backup_restore_jobs j
     set updated_at = now()
   where j.id = p_job_id;

  return jsonb_build_object(
    'table', p_table,
    'inserted', v_count,
    'staged', v_total,
    'expected', coalesce((v_job.row_counts ->> p_table)::int, 0));
end;
$function$;

-- الصلاحيات زي ما هي على الحي بالظبط: صاحب الدالة + authenticated + service_role.
-- مفيش anon ومفيش public (اتأكدت من proacl على الحي).
revoke all on function public.company_backup_stage_upload(uuid, text, jsonb, integer) from public, anon;
grant execute on function public.company_backup_stage_upload(uuid, text, jsonb, integer) to authenticated, service_role;

-- md5(prosrc) على الحي: a8779019d4f9cc6faf78b3108243ac67
