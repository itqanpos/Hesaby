-- 202612210005_company_backup_stage_begin.sql
-- ١ ناقصة من الريبو — company_backup_stage_begin(p_company_id uuid, p_manifest jsonb)
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.company_backup_stage_begin(p_company_id uuid, p_manifest jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_catalog'
AS $function$
declare
  v_missing  text[] := array[]::text[];
  v_tables   text[] := array[]::text[];
  v_t        text;
  v_job      uuid;
  v_order    text[];
  v_cyclic   text[] := array[]::text[];
  v_nodefer  jsonb := '{}'::jsonb;
  v_defer    jsonb := '{}'::jsonb;
  v_edge     record;
  v_uid      uuid := auth.uid();
  v_busy     uuid;
begin
  if not public.has_company_role(p_company_id, array['owner'])
     and not exists (
       select 1 from public.backup_restore_jobs j
        where j.company_id = p_company_id
          and j.owner_id = auth.uid()
          and j.owner_id is not null) then
    raise exception 'الاسترجاع للمالك بس' using errcode = '42501';
  end if;

  if coalesce(p_manifest ->> 'company_id', '') <> p_company_id::text then
    raise exception 'النسخة دي مش للشركة دي (%)',
      coalesce(p_manifest ->> 'company_id', 'فاضي') using errcode = '22023';
  end if;

  select coalesce(array_agg(t.table_name order by t.table_name), array[]::text[])
    into v_missing
    from public.backup_company_tables() t
   where t.role not in ('derived', 'excluded')
     and not (coalesce(p_manifest -> 'tables', '[]'::jsonb) ? t.table_name);

  if array_length(v_missing, 1) > 0 then
    raise exception 'النسخة ناقصة جداول: %',
      array_to_string(v_missing, ', ') using errcode = '22023';
  end if;

  -- استرجاع شغال بالفعل: ما بنبدأش واحد تاني.
  select j.id into v_busy
    from public.backup_restore_jobs j
   where j.company_id = p_company_id
     and j.status = 'running'
     and j.phase in ('uploading', 'ready', 'applying')
   limit 1;
  if v_busy is not null then
    raise exception 'فيه استرجاع شغال بالفعل على الشركة دي (%)', v_busy
      using errcode = '22023';
  end if;

  select coalesce(array_agg(distinct t.table_name), array[]::text[])
    into v_tables
    from public.backup_company_tables() t
   where t.role in ('source', 'indirect');

  -- أعمدة ممنوع تأجيلها (زي 4ب): تصفيرها بيكسر unique index بدل ما يصلّحه.
  select coalesce(jsonb_object_agg(x.tbl, x.cols), '{}'::jsonb) into v_nodefer
    from (
      select c.conrelid::regclass::text as tbl,
             array_agg(distinct a.attname) as cols
        from pg_constraint c
        join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
       where c.contype = 'f'
         and array_length(c.conkey, 1) = 1
         and not a.attnotnull
         and c.conrelid::regclass::text = any (v_tables)
         and exists (
           select 1 from pg_index i
            where i.indrelid = c.conrelid
              and i.indisunique
              and (
                (i.indpred is not null
                 and pg_get_expr(i.indpred, i.indrelid)
                     ~* ('\m' || a.attname || '\M\s+IS\s+NULL'))
                or (i.indexprs is not null
                    and pg_get_expr(i.indexprs, i.indrelid)
                        ~* ('\m' || a.attname || '\M'))
              )
         )
       group by 1
    ) x;

  -- التأجيل على كل جداول الاسترجاع مرة واحدة (بيتقري في apply).
  v_cyclic := public.backup_cyclic_tables(v_tables);
  if coalesce(array_length(v_cyclic, 1), 0) > 0 then
    for v_edge in
      select c.conrelid::regclass::text as child, a.attname as col
        from pg_constraint c
        join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
       where c.contype = 'f'
         and array_length(c.conkey, 1) = 1
         and not a.attnotnull
         and c.conrelid::regclass::text = any (v_cyclic)
         and c.confrelid::regclass::text = any (v_cyclic)
         and not exists (
           select 1 from jsonb_array_elements_text(
                  coalesce(v_nodefer -> c.conrelid::regclass::text, '[]'::jsonb)) nd
            where nd = a.attname)
         and not exists (
           select 1 from pg_constraint cc
            where cc.conrelid = c.conrelid
              and cc.contype = 'c'
              and pg_get_constraintdef(cc.oid) like '%' || a.attname || '%')
    loop
      v_defer := jsonb_set(
        v_defer,
        array[v_edge.child],
        coalesce(v_defer -> v_edge.child, '[]'::jsonb) || to_jsonb(v_edge.col));
    end loop;
  end if;

  v_order := public.backup_table_order(v_tables);

  insert into public.backup_restore_jobs (company_id, owner_id, created_by,
                                          tables_total, row_counts, defer,
                                          phase, status, stats)
  values (p_company_id, v_uid, v_uid, v_tables,
          coalesce(p_manifest -> 'row_counts', '{}'::jsonb), v_defer,
          'uploading', 'running', jsonb_build_object('began_at', now()))
  returning id into v_job;

  return jsonb_build_object(
    'job_id',     v_job,
    'company_id', p_company_id,
    'tables',     to_jsonb(v_order),
    'row_counts', coalesce(p_manifest -> 'row_counts', '{}'::jsonb),
    'deferred',   v_defer);
end;
$function$;

-- الصلاحيات زي ما هي على الحي بالظبط: صاحب الدالة + authenticated + service_role.
-- مفيش anon ومفيش public (اتأكدت من proacl على الحي).
revoke all on function public.company_backup_stage_begin(uuid, jsonb) from public, anon;
grant execute on function public.company_backup_stage_begin(uuid, jsonb) to authenticated, service_role;

-- md5(prosrc) على الحي: 794f1145aa78f668750818a24744ad1f
