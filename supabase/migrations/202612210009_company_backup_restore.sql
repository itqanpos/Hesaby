-- 202612210009_company_backup_restore.sql
-- ٢ توقيعها اتغيّر — company_backup_restore(p_company_id uuid, p_payload jsonb, p_debug boolean)
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

-- التوقيع القديم اللي في الريبو مش موجود على الحي. لازم يتشال الأول،
-- وإلا هيفضل overload قديم شغال جنب الجديد.
drop function if exists public.company_backup_restore(p_company_id uuid, p_payload jsonb, p_debug boolean DEFAULT false);

CREATE OR REPLACE FUNCTION public.company_backup_restore(p_company_id uuid, p_payload jsonb, p_debug boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_catalog'
AS $function$
declare
  v_rec      record;
  v_edge     record;
  v_missing  text[] := array[]::text[];
  v_extra    text[] := array[]::text[];
  v_tables   text[] := array[]::text[];
  v_left     text[] := array[]::text[];
  v_order    text[] := array[]::text[];
  v_cyclic   text[] := array[]::text[];
  v_pass     text[] := array[]::text[];
  v_disabled text[] := array[]::text[];
  v_deferred text[] := array[]::text[];
  v_col_type text;
  v_last_err text := '';
  v_done     text[] := array[]::text[];
  v_try      int;
  v_try_map  jsonb := '{}'::jsonb;
  v_attempts int := 0;
  v_t        text;
  v_tg       text;
  v_tg_list  text;
  v_col      text;
  v_cols     text;
  v_progress boolean;
  v_broke    boolean;
  v_guard    int := 0;
  v_defer    jsonb  := '{}'::jsonb;
  v_nodefer  jsonb  := '{}'::jsonb;
  v_tbl_ts   timestamptz := clock_timestamp();
  v_count    int;
  v_inserted jsonb  := '{}'::jsonb;
  v_file_co  text;
  v_profile  jsonb;
  v_t0       timestamptz := clock_timestamp();
  v_ts       timestamptz := clock_timestamp();
begin
  if not public.has_company_role(p_company_id, array['owner']) then
    raise exception 'الاسترجاع للمالك بس' using errcode = '42501';
  end if;

  perform set_config('statement_timeout', '300s', true);

  v_file_co := p_payload -> 'manifest' ->> 'company_id';
  if v_file_co is null or v_file_co <> p_company_id::text then
    raise exception 'النسخة دي مش للشركة دي (%)',
      coalesce(v_file_co, 'فاضي') using errcode = '22023';
  end if;

  -- كل جدول شركة لازم يكون في الملف.
  select coalesce(array_agg(t.table_name order by t.table_name), array[]::text[])
    into v_missing
    from public.backup_company_tables() t
   where t.role not in ('derived', 'excluded')
     and not (coalesce(p_payload -> 'tables', '{}'::jsonb) ? t.table_name);

  if array_length(v_missing, 1) > 0 then
    raise exception 'النسخة ناقصة جداول: %',
      array_to_string(v_missing, ', ') using errcode = '22023';
  end if;

  select coalesce(array_agg(k order by k), array[]::text[]) into v_extra
    from jsonb_object_keys(coalesce(p_payload -> 'tables', '{}'::jsonb)) as k
   where not exists (
     select 1 from public.backup_company_tables() t where t.table_name = k);

  select coalesce(array_agg(distinct t.table_name order by t.table_name),
                  array[]::text[])
    into v_tables
    from public.backup_company_tables() t where t.role in ('source', 'indirect');

  -- أعمدة ممنوع تأجيلها: تأجيلها بيصفّر العمود، وده بيكسر قيد بدل ما يصلّحه.
  --   1. عمود FK داخل unique index شرطه «<العمود> is null» — تصفيره بيدخّل
  --      صفوف زيادة في الفهرس فتصطدم بأصلها (gl_journal_entries.reversal_of:
  --      الفهرس الجزئي بيستثني صفوف العكس بـ«reversal_of is null»، فتصفير
  --      العمود كان بيدخّل العكس والقيد يشتكي duplicate key).
  --   2. عمود FK داخل تعبير فريد زي COALESCE(عمود, sentinel) — تصفيره
  --      بيجمّع صفوف مختلفة على نفس القيمة (rep_target_settings.sales_rep_id).
  -- ملاحظة: تصفير عمود FK بيشاور على نفس الجدول آمن (العمود مش في الفهرس)،
  -- فبيتأجل عادي وترجع قيمته في مرحلة التحديث المؤجل.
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

  if p_debug and v_nodefer <> '{}'::jsonb then
    raise notice 'no-defer columns: %', v_nodefer;
  end if;

  -- triggers المستخدم بتتوقف مرة واحدة على كل الجداول: من غير كده كل دفعة
  -- بتولّد حركة خزنة وإشعار من جديد، والأرصدة تتعدّل مرتين. قيود المفاتيح
  -- الأجنبية **مش** triggers من نوع user، فبتفضل شغالة — عشان كده المسح
  -- والإدخال بيمشوا بترتيب التبعية اللي بيتحسب تحت.
  foreach v_t in array v_tables loop
    execute format('alter table public.%I disable trigger user', v_t);
    v_disabled := v_disabled || v_t;
  end loop;
  if to_regclass('public.inventory_balances') is not null then
    execute 'alter table public.inventory_balances disable trigger user';
  end if;

  -- (أ) المسح: المستندات قبل الأساسيات. المحاولة بتتكرر، والجدول اللي عليه
  --     طفل لسه موجود بيتأجل للدورة اللي بعدها.
  if to_regclass('public.inventory_balances') is not null then
    delete from public.inventory_balances where company_id = p_company_id;
  end if;

  v_left := v_tables;
  while coalesce(array_length(v_left, 1), 0) > 0 loop
    v_guard := v_guard + 1;
    if v_guard > 200 then
      raise exception 'المسح مش بيتقدم بعد 200 دورة. الجداول الفاضلة: %',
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
            using p_company_id;
        else
          execute format('delete from public.%I where company_id = $1', v_t)
            using p_company_id;
        end if;
        v_left := array_remove(v_left, v_t);
        v_progress := true;
      exception when integrity_constraint_violation then
        -- لسه فيه صف تابع، أو قيد ON DELETE SET NULL بيحاول يفضي عمود
        -- NOT NULL أو عمود عليه CHECK (زي warehouses.sales_rep_id).
        -- الجدول بيتأجل للدورة اللي بعدها.
        null;
      end;
    end loop;

    exit when coalesce(array_length(v_left, 1), 0) = 0;

    if not v_progress then
      -- دورة حقيقية: بنفكها بصف عمود اختياري (nullable) بيشاور على جدول لسه
      -- موجود. الحالة المعروفة: sales_reps.warehouse_id ↔ warehouses.sales_rep_id.
      v_broke := false;
      for v_edge in
        select c.conrelid::regclass::text as child, a.attname as col
          from pg_constraint c
          join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
         where c.contype = 'f'
           and array_length(c.conkey, 1) = 1
           and not a.attnotnull
           and c.conrelid::regclass::text = any (v_left)
           and c.confrelid::regclass::text = any (v_left)
           and not exists (
             select 1 from pg_constraint cc
              where cc.conrelid = c.conrelid
                and cc.contype = 'c'
                and pg_get_constraintdef(cc.oid) like '%' || a.attname || '%')
      loop
        begin
          execute format('update public.%I set %I = null where company_id = $1',
                         v_edge.child, v_edge.col)
            using p_company_id;
          v_broke := true;
        exception when others then
          null;  -- زي قيد بيقول إن العمود ما ينفعش يكون null
        end;
      end loop;

      if not v_broke then
        raise exception 'دورة تبعية مش قابلة للكسر: %',
          array_to_string(v_left, ', ') using errcode = '23503';
      end if;
    end if;
  end loop;

  if p_debug then
    raise notice 'restore: delete phase % ms', round(extract(epoch from clock_timestamp() - v_ts) * 1000);
  end if;
  v_ts := clock_timestamp();


  if p_debug then
    raise notice 'restore: delete loop done, tables %', array_length(v_tables, 1);
  end if;

  -- (أ-٢) مسحة تحقق: أي صف فضل بعد المسح بيتشال بتفريغ أعمدة self-FK الأول،
  -- ولو فضل برضه بنرفض — الاستمرار معناه مفاتيح مكررة عند الإدخال.
  declare
    v_n bigint;
    v_selfcol text;
  begin
    foreach v_t in array v_tables loop
      if exists (select 1 from public.backup_company_tables() b
                  where b.table_name = v_t and b.role = 'indirect') then
        select * into v_rec from public.backup_company_tables() b
         where b.table_name = v_t;
        execute format(
          'select count(*) from public.%I t where t.%I in '
          '(select p.id from public.%I p where p.company_id = $1)',
          v_t, v_rec.child_column, v_rec.parent_table)
          into v_n using p_company_id;
      else
        execute format('select count(*) from public.%I where company_id = $1', v_t)
          into v_n using p_company_id;
      end if;

      continue when v_n = 0;

      if p_debug then
        raise notice 'leftover after delete: % = %', v_t, v_n;
      end if;

      -- تفريغ أي عمود self-FK اختياري قبل المحاولة التانية.
      for v_selfcol in
        select a.attname
          from pg_constraint c
          join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
         where c.contype = 'f'
           and c.conrelid = c.confrelid
           and c.conrelid::regclass::text = v_t
           and not a.attnotnull
      loop
        begin
          execute format('update public.%I set %I = null where company_id = $1',
                         v_t, v_selfcol)
            using p_company_id;
        exception when others then null;
        end;
      end loop;

      begin
        if exists (select 1 from public.backup_company_tables() b
                    where b.table_name = v_t and b.role = 'indirect') then
          select * into v_rec from public.backup_company_tables() b
           where b.table_name = v_t;
          execute format(
            'delete from public.%I t where t.%I in '
            '(select p.id from public.%I p where p.company_id = $1)',
            v_t, v_rec.child_column, v_rec.parent_table)
            using p_company_id;
        else
          execute format('delete from public.%I where company_id = $1', v_t)
            using p_company_id;
        end if;
      exception when others then null;
      end;

      if exists (select 1 from public.backup_company_tables() b
                  where b.table_name = v_t and b.role = 'indirect') then
        select * into v_rec from public.backup_company_tables() b
         where b.table_name = v_t;
        execute format(
          'select count(*) from public.%I t where t.%I in '
          '(select p.id from public.%I p where p.company_id = $1)',
          v_t, v_rec.child_column, v_rec.parent_table)
          into v_n using p_company_id;
      else
        execute format('select count(*) from public.%I where company_id = $1', v_t)
          into v_n using p_company_id;
      end if;
      if v_n > 0 then
        raise exception 'جدول ما اتمسحش (% صف): %', v_n, v_t
          using errcode = '23503';
      end if;
    end loop;
  end;

  -- (ب) الإدخال: الأساسيات قبل المستندات، وحركات المخزون آخر حاجة.
  -- ترتيب محسوب مرة واحدة: الأب قبل الابن.
  v_left := array_remove(v_tables, 'stock_movements');
  v_order := public.backup_table_order(v_left);

  -- جداول الدورات بتتعالج من الأول: أعمدة الربط الاختيارية بتتأجل قبل
  -- الإدخال، فالصف بيدخل من غير ما يحاول ويفشل. القيم بترجع بعد كل الجداول.
  v_cyclic := public.backup_cyclic_tables(v_left);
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
      if p_debug then
        raise notice 'cycle: defer % . %', v_edge.child, v_edge.col;
      end if;
    end loop;
  end if;

  v_left := array[]::text[];
  v_guard := 0;
  while coalesce(array_length(v_order, 1), 0) > 0 loop
    v_guard := v_guard + 1;
    if v_guard > 200 then
      raise exception 'الإدخال مش بيتقدم بعد 200 دورة. الجداول الفاضلة: %',
        array_to_string(v_order, ', ') using errcode = '23503';
    end if;
    v_progress := false;
    v_pass := v_order;
    foreach v_t in array v_pass loop
      -- الجدول اللي دخل خلاص مايتحاولش تاني، مهما حصل في الترتيب.
      continue when v_t = any (v_done);

      v_attempts := v_attempts + 1;
      v_try := coalesce((v_try_map ->> v_t)::int, 0) + 1;
      v_try_map := jsonb_set(v_try_map, array[v_t], to_jsonb(v_try));
      if v_try > 2 then
        raise exception 'الجدول % اتحاول % مرات: %', v_t, v_try, v_last_err
          using errcode = '23503';
      end if;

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
             coalesce(p_payload -> 'tables' -> v_t -> 0, '{}'::jsonb)))
         and not (a.attname = any (v_deferred));

      v_tbl_ts := clock_timestamp();
      begin
        if v_cols is null then
          v_order := array_remove(v_order, v_t);
          v_progress := true;
          continue;
        end if;

        execute format(
          'insert into public.%I (%s) select %s from '
          'jsonb_populate_recordset(null::public.%I, $1)',
          v_t, v_cols, v_cols, v_t)
          using coalesce(p_payload -> 'tables' -> v_t, '[]'::jsonb);
        get diagnostics v_count = row_count;
        v_inserted := v_inserted || jsonb_build_object(v_t, v_count);
        if p_debug and v_count > 0 then
          raise notice 'insert %: % rows % ms', v_t, v_count,
            round(extract(epoch from clock_timestamp() - v_tbl_ts) * 1000);
        end if;
        v_done := v_done || v_t;
        v_order := array_remove(v_order, v_t);
        v_progress := true;
      exception when integrity_constraint_violation then
        -- جدول في دورة أو قيد بيمنع الصف زي ما هو: بيروح لقايمة الإعادة.
        v_last_err := v_last_err || format('%s: %s; ', v_t, sqlerrm);
        if p_debug then
          raise notice 'insert % failed: %', v_t, sqlerrm;
        end if;
        v_left := v_left || v_t;
        v_order := array_remove(v_order, v_t);
      end;
    end loop;

    if coalesce(array_length(v_order, 1), 0) = 0
       and coalesce(array_length(v_left, 1), 0) > 0 then
      -- اللي فشل في الترتيب المحسوب بيرجع للدورة العادية بتاعة التأجيل.
      v_order := array(select x from unnest(v_left) as x where x <> all (v_done));
      v_left := array[]::text[];
    end if;

    exit when coalesce(array_length(v_order, 1), 0) = 0;

    if not v_progress then
      -- دورة في الإدخال: بنأجّل عمود اختياري (nullable) ونحدّثه بعدين.
      select c.conrelid::regclass::text as child, a.attname as col
        into v_edge
        from pg_constraint c
        join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
       where c.contype = 'f'
         and array_length(c.conkey, 1) = 1
         and not a.attnotnull
         and c.conrelid::regclass::text = any (v_order)
         and c.confrelid::regclass::text = any (v_order)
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
        raise exception 'دورة تبعية مش قابلة للتأجيل: %. الأخطاء: %',
          array_to_string(v_order, ', '), v_last_err using errcode = '23503';
      end if;

      -- الجدول الواحد ممكن يحتاج أكتر من عمود مؤجّل (الدورة الثلاثية
      -- warehouses ↔ sales_reps ↔ treasuries)، فبنجمع على المصفوفة.
      v_defer := jsonb_set(
        v_defer,
        array[v_edge.child],
        coalesce(v_defer -> v_edge.child, '[]'::jsonb) || to_jsonb(v_edge.col));
    end if;
  end loop;

  if p_debug then
    raise notice 'restore: insert phase % ms', round(extract(epoch from clock_timestamp() - v_ts) * 1000);
  end if;
  v_ts := clock_timestamp();

  -- الأعمدة اللي اتأجلت بترجع لقيمها من الملف.
  for v_rec in select key as tbl, value as cols from jsonb_each(v_defer) loop
    for v_col in select jsonb_array_elements_text(v_rec.cols) loop
      -- النوع بيتقري من العمود نفسه، مش مفترض uuid.
      select format_type(a.atttypid, a.atttypmod) into v_col_type
        from pg_attribute a
       where a.attrelid = ('public.' || v_rec.tbl)::regclass
         and a.attname = v_col
         and a.attnum > 0 and not a.attisdropped;

      execute format(
        'update public.%I t set %I = (r ->> %L)::%s '
        'from jsonb_array_elements($1) r '
        'where t.id = (r ->> ''id'')::uuid',
        v_rec.tbl, v_col, v_col, coalesce(v_col_type, 'text'))
        using coalesce(p_payload -> 'tables' -> v_rec.tbl, '[]'::jsonb);
    end loop;
  end loop;

  if p_debug then
    raise notice 'restore: deferred updates % ms', round(extract(epoch from clock_timestamp() - v_ts) * 1000);
  end if;
  v_ts := clock_timestamp();

  -- هوية الشركة: الحقول دي بس.
  v_profile := p_payload -> 'tables' -> 'companies' -> 0;
  if v_profile is not null then
    update public.companies c set
      name                = coalesce(v_profile ->> 'name', c.name),
      legal_name          = v_profile ->> 'legal_name',
      tax_number          = v_profile ->> 'tax_number',
      commercial_register = v_profile ->> 'commercial_register',
      phone               = v_profile ->> 'phone',
      email               = v_profile ->> 'email',
      address             = v_profile ->> 'address',
      currency            = coalesce(v_profile ->> 'currency', c.currency),
      timezone            = coalesce(v_profile ->> 'timezone', c.timezone),
      logo_url            = v_profile ->> 'logo_url',
      updated_at          = now()
     where c.id = p_company_id;
  end if;

  -- (د) حركات المخزون بالترتيب الزمني، وتريجر المخزون يبني الأرصدة زي أي
  --     حركة حقيقية. تنبيهات النواقص بتتوقف وقتها عشان الاسترجاع ما يبعتش
  --     إشعار لكل صنف تحت الحد.
  if 'stock_movements' = any (v_tables) then
    select string_agg(format('%I', a.attname), ', ' order by a.attnum)
      into v_cols
      from pg_attribute a
     where a.attrelid = 'public.stock_movements'::regclass
       and a.attnum > 0
       and not a.attisdropped
       and a.attname in (
         select jsonb_object_keys(
           coalesce(p_payload -> 'tables' -> 'stock_movements' -> 0,
                    '{}'::jsonb)));

    -- كل triggers الحركات بتتأكد إنها متوقفة قبل الإدخال، بالاسم الحقيقي من
    -- الكتالوج (اسم التريجر مش اسم الدالة: trg_stock_movements_apply بتشغّل
    -- apply_stock_movement). لو اشتغلت، كل حركة بتضيف على الأرصدة المسترجعة
    -- فبتتضاعف، وset_stock_movement_cost_from_average بيكتب unit_cost من
    -- المتوسط الحالي بدل القيمة المسترجعة.
    for v_tg in
      select t.tgname
        from pg_trigger t
       where t.tgrelid = 'public.stock_movements'::regclass
         and not t.tgisinternal
         and t.tgenabled <> 'D'
    loop
      execute format('alter table public.stock_movements disable trigger %I', v_tg);
    end loop;
    if to_regclass('public.inventory_balances') is not null then
      for v_tg in
        select t.tgname
          from pg_trigger t
         where t.tgrelid = 'public.inventory_balances'::regclass
           and not t.tgisinternal
           and t.tgenabled <> 'D'
      loop
        execute format('alter table public.inventory_balances disable trigger %I', v_tg);
      end loop;
    end if;

    if p_debug then
      select string_agg(format('%s=%s', t.tgname, t.tgenabled), ', ')
        into v_tg_list
        from pg_trigger t
       where t.tgrelid = 'public.stock_movements'::regclass
         and not t.tgisinternal;
      raise notice 'stock_movements triggers before insert: % (D = متوقف)',
        coalesce(v_tg_list, '(none)');
    end if;

    execute format(
      'insert into public.stock_movements (%s) select %s from '
      'jsonb_populate_recordset(null::public.stock_movements, $1) '
      'order by created_at nulls last',
      v_cols, v_cols)
      using coalesce(p_payload -> 'tables' -> 'stock_movements', '[]'::jsonb);
    get diagnostics v_count = row_count;
    v_inserted := v_inserted || jsonb_build_object('stock_movements', v_count);

    -- الأرصدة بترجع من الملف زي ما هي (مش بتتحسب): average_cost بيتحسب
    -- لحظة كل حركة، فأي إعادة حساب بترتيب تاني بتدي رقم مختلف. التريجر
    -- بيفضل متوقف وقت إدخال الحركات عشان ما يعدّل الأرصدة المسترجعة.

  end if;

  if p_debug then
    raise notice 'restore: stock movements % ms', round(extract(epoch from clock_timestamp() - v_ts) * 1000);
  end if;
  v_ts := clock_timestamp();

  -- (هـ) أرصدة العملاء من المستندات، مش من العمود المنسوخ.
  update public.customers c
     set balance = public.customer_balance_expected(c.id)
   where c.company_id = p_company_id;

  if p_debug then
    raise notice 'restore: customer balances % ms', round(extract(epoch from clock_timestamp() - v_ts) * 1000);
  end if;

  -- (و) الـtriggers ترجع آخر حاجة، بعد كل الكتابة. أي تريجر يشتغل قبل كده
  --     بيعدّل الأرصدة أو المستندات المسترجعة (ده اللي ضاعف quantity_on_hand).
  foreach v_t in array v_disabled loop
    execute format('alter table public.%I enable trigger user', v_t);
  end loop;
  if to_regclass('public.inventory_balances') is not null then
    execute 'alter table public.inventory_balances enable trigger user';
  end if;

  if p_debug then
    raise notice 'restore: TOTAL % ms', round(extract(epoch from clock_timestamp() - v_t0) * 1000);
  end if;

  return jsonb_build_object(
    'company_id', p_company_id,
    'inserted',   v_inserted,
    'deferred_columns', v_defer,
    'extra_tables_in_file', to_jsonb(v_extra));
end;
$function$;

-- الصلاحيات زي ما هي على الحي بالظبط: صاحب الدالة + authenticated + service_role.
-- مفيش anon ومفيش public (اتأكدت من proacl على الحي).
revoke all on function public.company_backup_restore(uuid, jsonb, boolean) from public, anon;
grant execute on function public.company_backup_restore(uuid, jsonb, boolean) to authenticated, service_role;

-- md5(prosrc) على الحي: bda8350f28e131e3176a01c5ec090947
