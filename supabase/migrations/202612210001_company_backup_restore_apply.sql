-- 202612210001_company_backup_restore_apply.sql
-- ١ ناقصة من الريبو — company_backup_restore_apply(p_job_id uuid, p_debug boolean)
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.company_backup_restore_apply(p_job_id uuid, p_debug boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_catalog'
AS $function$
declare
  v_job      record;
  v_rec      record;
  v_edge     record;
  v_tables   text[] := array[]::text[];
  v_del      text[];
  v_ins      text[];
  v_left     text[] := array[]::text[];
  v_pass     text[] := array[]::text[];
  v_t        text;
  v_col      text;
  v_cols     text;
  v_col_type text;
  v_deferred text[] := array[]::text[];
  v_defer    jsonb := '{}'::jsonb;
  v_nodefer  jsonb := '{}'::jsonb;
  v_count    int;
  v_applied  jsonb := '{}'::jsonb;
  v_mismatch jsonb := '{}'::jsonb;
  v_actual   bigint;
  v_n        int;
  v_guard    int := 0;
  v_progress boolean;
  v_broke    boolean;
  v_ts       timestamptz := clock_timestamp();
begin
  select * into v_job from public.backup_restore_jobs j where j.id = p_job_id for update;
  if not found then
    raise exception 'الاسترجاع مش موجود' using errcode = '22023';
  end if;
  if v_job.phase <> 'ready' then
    raise exception 'الاسترجاع مش جاهز للتنفيذ (%)', v_job.phase
      using errcode = '22023';
  end if;

  -- قفل على الشركة: استرجاع واحد بس في نفس الوقت.
  if not pg_try_advisory_xact_lock(hashtext('backup_restore:' || v_job.company_id::text)) then
    raise exception 'فيه تنفيذ شغال على الشركة دي' using errcode = '22023';
  end if;

  v_tables := v_job.tables_total;
  v_defer  := coalesce(v_job.defer, '{}'::jsonb);

  update public.backup_restore_jobs j
     set phase = 'applying', updated_at = now()
   where j.id = p_job_id;

  -- (1) التريجرات تتوقف لكل مدة المعاملة.
  foreach v_t in array v_tables loop
    execute format('alter table public.%I disable trigger user', v_t);
  end loop;
  if to_regclass('public.inventory_balances') is not null then
    execute 'alter table public.inventory_balances disable trigger user';
  end if;

  -- (2) المسح: الأبناء قبل الآباء، والدورات بتتفك بعمود اختياري.
  v_del := public.backup_delete_order(v_tables);
  v_left := v_del;
  while coalesce(array_length(v_left, 1), 0) > 0 loop
    v_guard := v_guard + 1;
    if v_guard > 200 then
      raise exception 'المسح مش بيتقدم بعد 200 دورة: %',
        array_to_string(v_left, ', ') using errcode = '23503';
    end if;
    v_progress := false;
    v_pass := v_left;
    foreach v_t in array v_pass loop
      begin
        if exists (select 1 from public.backup_company_tables() b
                    where b.table_name = v_t and b.role = 'indirect') then
          select * into v_rec from public.backup_company_tables() b
           where b.table_name = v_t;
          execute format(
            'delete from public.%I t where t.%I in '
            '(select p.id from public.%I p where p.company_id = $1)',
            v_t, v_rec.child_column, v_rec.parent_table)
            using v_job.company_id;
        else
          execute format('delete from public.%I where company_id = $1', v_t)
            using v_job.company_id;
        end if;
        v_left := array_remove(v_left, v_t);
        v_progress := true;
      exception when integrity_constraint_violation then
        null;
      end;
    end loop;

    exit when coalesce(array_length(v_left, 1), 0) = 0;

    if not v_progress then
      v_broke := false;
      for v_edge in
        select c.conrelid::regclass::text as child, a.attname as col
          from pg_constraint c
          join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
         where c.contype = 'f'
           and array_length(c.conkey, 1) = 1
           and not a.attnotnull
           and c.conrelid::regclass::text = any (v_left)
           and not exists (
             select 1 from pg_constraint cc
              where cc.conrelid = c.conrelid
                and cc.contype = 'c'
                and pg_get_constraintdef(cc.oid) like '%' || a.attname || '%')
      loop
        begin
          execute format('update public.%I set %I = null where company_id = $1',
                         v_edge.child, v_edge.col)
            using v_job.company_id;
          v_broke := true;
        exception when others then null;
        end;
      end loop;

      if not v_broke then
        raise exception 'دورة تبعية مش قابلة للكسر في المسح: %',
          array_to_string(v_left, ', ') using errcode = '23503';
      end if;
    end if;
  end loop;

  if p_debug then
    raise notice 'apply: delete % ms',
      round(extract(epoch from clock_timestamp() - v_ts) * 1000);
  end if;
  v_ts := clock_timestamp();

  -- (3) الإدخال من الـstaging: الأب قبل الابن، والأعمدة المؤجلة بتتخطى.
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

  v_ins := public.backup_table_order(v_tables);
  v_left := v_ins;
  v_guard := 0;
  while coalesce(array_length(v_left, 1), 0) > 0 loop
    v_guard := v_guard + 1;
    if v_guard > 60 then
      raise exception 'الإدخال مش بيتقدم: %',
        array_to_string(v_left, ', ') using errcode = '23503';
    end if;
    v_progress := false;
    v_pass := v_left;
    foreach v_t in array v_pass loop
      select coalesce(array_agg(x), array[]::text[]) into v_deferred
        from jsonb_array_elements_text(coalesce(v_defer -> v_t, '[]'::jsonb)) x;

      select string_agg(format('%I', a.attname), ', ' order by a.attnum)
        into v_cols
        from pg_attribute a
       where a.attrelid = ('public.' || v_t)::regclass
         and a.attnum > 0
         and not a.attisdropped
         and a.attname in (
           select jsonb_object_keys(
             coalesce((select s.data from public.backup_stage_rows s
                        where s.job_id = p_job_id and s.table_name = v_t
                        order by s.row_no limit 1), '{}'::jsonb)))
         and not (a.attname = any (v_deferred));

      begin
        if v_cols is null then
          v_left := array_remove(v_left, v_t);
          v_applied := v_applied || jsonb_build_object(v_t, 0);
          v_progress := true;
          continue;
        end if;

        execute format(
          'insert into public.%I (%s) '
          'select %s from jsonb_populate_recordset(null::public.%I, '
          '(select coalesce(jsonb_agg(s.data order by s.row_no), ''[]''::jsonb) '
          '   from public.backup_stage_rows s '
          '  where s.job_id = $1 and s.table_name = $2))',
          v_t, v_cols, v_cols, v_t)
          using p_job_id, v_t;
        get diagnostics v_count = row_count;
        v_applied := v_applied || jsonb_build_object(v_t, v_count);
        v_left := array_remove(v_left, v_t);
        v_progress := true;
        if p_debug then
          raise notice 'apply insert %: % rows', v_t, v_count;
        end if;
      exception when integrity_constraint_violation then
        if p_debug then
          raise notice 'apply insert % failed: %', v_t, sqlerrm;
        end if;
      end;
    end loop;

    exit when coalesce(array_length(v_left, 1), 0) = 0;

    if not v_progress then
      -- دورة: نأجّل عمود اختياري واحد ونعيد.
      select c.conrelid::regclass::text as child, a.attname as col
        into v_edge
        from pg_constraint c
        join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
       where c.contype = 'f'
         and array_length(c.conkey, 1) = 1
         and not a.attnotnull
         and c.conrelid::regclass::text = any (v_left)
         and c.confrelid::regclass::text = any (v_tables)
         and not (coalesce(v_defer -> c.conrelid::regclass::text,
                           '[]'::jsonb) ? a.attname)
         and not exists (
           select 1 from jsonb_array_elements_text(
                  coalesce(v_nodefer -> c.conrelid::regclass::text, '[]'::jsonb)) nd
            where nd = a.attname)
         and not exists (
           select 1 from pg_constraint cc
            where cc.conrelid = c.conrelid
              and cc.contype = 'c'
              and pg_get_constraintdef(cc.oid) like '%' || a.attname || '%')
       order by (select count(*) from pg_constraint k
                  where k.conrelid = c.confrelid and k.contype = 'f') desc
       limit 1;

      if v_edge.child is null then
        raise exception 'دورة تبعية مش قابلة للتأجيل: %',
          array_to_string(v_left, ', ') using errcode = '23503';
      end if;

      v_defer := jsonb_set(
        v_defer,
        array[v_edge.child],
        coalesce(v_defer -> v_edge.child, '[]'::jsonb) || to_jsonb(v_edge.col));
    end if;
  end loop;

  if p_debug then
    raise notice 'apply: insert % ms',
      round(extract(epoch from clock_timestamp() - v_ts) * 1000);
  end if;
  v_ts := clock_timestamp();

  -- (4) الأعمدة المؤجلة بترجع من الـstaging.
  for v_rec in select key as tbl, value as cols from jsonb_each(v_defer) loop
    for v_col in select jsonb_array_elements_text(v_rec.cols) loop
      select format_type(a.atttypid, a.atttypmod) into v_col_type
        from pg_attribute a
       where a.attrelid = ('public.' || v_rec.tbl)::regclass
         and a.attname = v_col
         and a.attnum > 0 and not a.attisdropped;

      execute format(
        'update public.%I t set %I = (r.data ->> %L)::%s '
        'from public.backup_stage_rows r '
        'where r.job_id = $1 and r.table_name = $2 '
        '  and t.id = (r.data ->> ''id'')::uuid',
        v_rec.tbl, v_col, v_col, coalesce(v_col_type, 'text'))
        using p_job_id, v_rec.tbl;
    end loop;
  end loop;

  -- (5) هوية الشركة من صف الشركة في الـstaging.
  select s.data into v_rec
    from public.backup_stage_rows s
   where s.job_id = p_job_id and s.table_name = 'companies'
   order by s.row_no limit 1;
  if v_rec.data is not null then
    update public.companies c set
      name                = coalesce(v_rec.data ->> 'name', c.name),
      legal_name          = v_rec.data ->> 'legal_name',
      tax_number          = v_rec.data ->> 'tax_number',
      commercial_register = v_rec.data ->> 'commercial_register',
      phone               = v_rec.data ->> 'phone',
      email               = v_rec.data ->> 'email',
      address             = v_rec.data ->> 'address',
      currency            = coalesce(v_rec.data ->> 'currency', c.currency),
      timezone            = coalesce(v_rec.data ->> 'timezone', c.timezone),
      logo_url            = v_rec.data ->> 'logo_url',
      updated_at          = now()
     where c.id = v_job.company_id;
  end if;

  -- (6) أرصدة العملاء من المستندات.
  if to_regclass('public.customers') is not null then
    update public.customers c
       set balance = public.customer_balance_expected(c.id)
     where c.company_id = v_job.company_id;
  end if;

  -- (7) مطابقة الأعداد مع الملف.
  for v_rec in
    select key as tbl, value as cnt
      from jsonb_each(coalesce(v_job.row_counts, '{}'::jsonb))
  loop
    continue when to_regclass('public.' || v_rec.tbl) is null;
    select * into v_edge from public.backup_company_tables() b
     where b.table_name = v_rec.tbl;
    continue when not found;

    if v_edge.role = 'tenant' then
      execute format('select count(*) from public.%I where id = $1', v_rec.tbl)
        into v_actual using v_job.company_id;
    elsif v_edge.role = 'indirect' then
      execute format(
        'select count(*) from public.%I t where t.%I in '
        '(select p.id from public.%I p where p.company_id = $1)',
        v_rec.tbl, v_edge.child_column, v_edge.parent_table)
        into v_actual using v_job.company_id;
    else
      execute format('select count(*) from public.%I where company_id = $1', v_rec.tbl)
        into v_actual using v_job.company_id;
    end if;

    if v_actual <> (v_rec.cnt)::bigint then
      v_mismatch := v_mismatch || jsonb_build_object(v_rec.tbl,
        jsonb_build_object('file', (v_rec.cnt)::bigint, 'db', v_actual));
    end if;
  end loop;

  if v_mismatch <> '{}'::jsonb then
    raise exception 'أعداد مش مطابقة: %', v_mismatch::text using errcode = '23503';
  end if;

  -- (8) التريجرات ترجع، والـstaging بيتـمسح.
  foreach v_t in array v_tables loop
    execute format('alter table public.%I enable trigger user', v_t);
  end loop;
  if to_regclass('public.inventory_balances') is not null then
    execute 'alter table public.inventory_balances enable trigger user';
  end if;

  delete from public.backup_stage_rows s where s.job_id = p_job_id;

  update public.backup_restore_jobs j
     set phase = 'done', status = 'done', error = null,
         applied_at = now(), applied_rows = v_applied, updated_at = now()
   where j.id = p_job_id;

  if p_debug then
    raise notice 'apply: total % ms',
      round(extract(epoch from clock_timestamp() - v_ts) * 1000);
  end if;

  return jsonb_build_object(
    'job_id', p_job_id,
    'phase',  'done',
    'applied', v_applied);
end;
$function$;

-- الصلاحيات زي ما هي على الحي بالظبط: صاحب الدالة + authenticated + service_role.
-- مفيش anon ومفيش public (اتأكدت من proacl على الحي).
revoke all on function public.company_backup_restore_apply(uuid, boolean) from public, anon;
grant execute on function public.company_backup_restore_apply(uuid, boolean) to authenticated, service_role;

-- md5(prosrc) على الحي: 22bc49433e65439c2a8562824a50b29e
