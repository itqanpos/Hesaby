-- 202612140108_company_backup_restore.sql
--
-- استرجاع نسخة احتياطية لشركة واحدة، في معاملة واحدة.
--
-- القرار اللي الملف ده بيبني عليه (knowledge/decisions/hesaby-backup-restore):
-- النسخة بترجع على نفس الشركة بس، وبتستبدل بياناتها (مش بتدمج).
--
-- اللي بيعمله:
--   1) company_backup_restore_preview: قراءة بس (STABLE). بترجّع لكل جدول
--      مصدر عدد الصفوف في الملف وفي القاعدة دلوقتي، والأرصدة اللي هتتبني،
--      وتحذيرات. الشاشة بتعرضها قبل أي تأكيد.
--   2) company_backup_restore: المالك بس، ونفس الشركة بس. بتمسح صفوف الشركة
--      من جداول المصدر بترتيب معاكس للتبعية، وترجّع تدخلها من الملف بترتيب
--      التبعية الصح، وبعدها بتعيد بناء الأرصدة من حركات المخزون.
--
-- ليه الأرصدة مش بتتدخل من الملف: `inventory_balances` جدول مشتق، مصدره
-- `stock_movements`. لو دخلناه زي ما هو من الملف، أي حركة قديمة متسجلة غلط أو
-- ناقصة بتفضل غلط للأبد. عشان كده بنمسح الأرصدة وبنسيب تريجر
-- `apply_stock_movement` يبنيها من الحركات المسترجعة، زي ما بيحصل في أي حركة
-- حقيقية.
--
-- اللي **مش** بيحصل هنا: مفيش لمس لجداول excluded في backup_registry
-- (members, notifications, device_tokens, audit_logs)، ومفيش أي تعديل على
-- companies.
--
-- ⚠️ حد معروف في النسخة الحالية: جداول القيود المحاسبية (gl / journal) مش
-- مسجلة في backup_registry، يعني مش جوّه ملف النسخة. لو الشركة عندها قيود
-- مرحّلة، الاسترجاع مش بيمسحها ولا بيرجعها — والتحذير بيظهر في الـpreview.
-- سدّ الفجوة دي محتاج توسيع الـregistry، وده شغل منفصل.

begin;

-- ---------------------------------------------------------------------------
-- 0) ترتيب التبعية في backup_registry
-- ---------------------------------------------------------------------------
-- المسح لازم يمشي من المستندات للأساسيات، والإدخال بالعكس. الترتيب ده هو
-- نفسه المستخدم في الاتنين، ومكتوب صريح عشان يتراجع بسهولة.

alter table public.backup_registry
  add column if not exists sort_order integer not null default 1000;

update public.backup_registry r
   set sort_order = v.ord
  from (values
    ('branches', 10), ('categories', 20), ('units', 30), ('products', 40),
    ('product_units', 50), ('customers', 60), ('suppliers', 70),
    ('employees', 80), ('advances', 90), ('salaries', 100),
    ('expenses', 110), ('company_settings', 120), ('cash_shifts', 130),
    ('sales', 140), ('sale_items', 150), ('sale_payments', 160),
    ('sale_returns', 170), ('sale_return_items', 180),
    ('customer_payments', 190), ('purchases', 200), ('purchase_items', 210),
    ('stock_count_sessions', 220), ('stock_count_items', 230),
    ('cash_transactions', 240), ('branch_members', 250),
    ('stock_movements', 900)
  ) as v(tbl, ord)
 where r.table_name = v.tbl;

comment on column public.backup_registry.sort_order is
  'Dependency order for restore: insert ascending, delete descending.';

-- ---------------------------------------------------------------------------
-- 1) معاينة: قراءة بس
-- ---------------------------------------------------------------------------

create or replace function public.company_backup_restore_preview(
  p_company_id uuid,
  p_payload    jsonb
)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public', 'pg_temp'
as $function$
declare
  v_tbl        record;
  v_in_file    int;
  v_in_db      int;
  v_tables     jsonb := '[]'::jsonb;
  v_warnings   jsonb := '[]'::jsonb;
  v_file_co    text;
  v_gl_rows    int := 0;
begin
  if not public.has_company_role(p_company_id, array['owner']) then
    raise exception 'الاسترجاع للمالك بس' using errcode = '42501';
  end if;

  if p_payload is null or p_payload->'tables' is null then
    raise exception 'الملف مفيهوش جداول' using errcode = '22023';
  end if;

  v_file_co := p_payload->'manifest'->>'company_id';
  if v_file_co is null then
    raise exception 'الملف مفيهوش بيانات الشركة' using errcode = '22023';
  end if;
  if v_file_co <> p_company_id::text then
    raise exception 'النسخة دي لشركة تانية: %', v_file_co using errcode = '22023';
  end if;

  for v_tbl in
    select table_name, tenant_column
      from public.backup_registry
     where role = 'source'
     order by sort_order, table_name
  loop
    v_in_file := jsonb_array_length(
      coalesce(p_payload->'tables'->v_tbl.table_name, '[]'::jsonb));

    if v_tbl.tenant_column is null then
      v_in_db := 0;
    else
      execute format('select count(*) from public.%I where %I = $1',
                     v_tbl.table_name, v_tbl.tenant_column)
        into v_in_db
        using p_company_id;
    end if;

    v_tables := v_tables || jsonb_build_object(
      'table',   v_tbl.table_name,
      'in_file', v_in_file,
      'in_db',   v_in_db
    );
  end loop;

  -- القيود المحاسبية: مش جوّه النسخة. لو موجودة، لازم تظهر كتحذير.
  if to_regclass('public.journal_entries') is not null then
    execute 'select count(*) from public.journal_entries where company_id = $1'
      into v_gl_rows using p_company_id;
    if v_gl_rows > 0 then
      v_warnings := v_warnings || to_jsonb(
        'الشركة عندها ' || v_gl_rows ||
        ' قيد محاسبي، والقيود مش جوّه النسخة: هتفضل زي ما هي ومش هتترجع.');
    end if;
  end if;

  v_warnings := v_warnings || to_jsonb(
    'أرصدة المخزون هتتبني من حركات المخزون اللي في النسخة، مش هتتدخل زي ما هي.');

  return jsonb_build_object(
    'company_id',     p_company_id,
    'file_company',   v_file_co,
    'exported_at',    p_payload->'manifest'->>'created_at',
    'tables',         v_tables,
    'rebuilds',       jsonb_build_array('inventory_balances'),
    'warnings',       v_warnings
  );
end;
$function$;

comment on function public.company_backup_restore_preview(uuid, jsonb) is
  'Read-only preview of a company backup restore: per-table row counts in the '
  'file vs the live database, derived tables that will be rebuilt, warnings.';

-- ---------------------------------------------------------------------------
-- 2) الاسترجاع
-- ---------------------------------------------------------------------------

create or replace function public.company_backup_restore(
  p_company_id uuid,
  p_payload    jsonb
)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $function$
declare
  v_tbl      record;
  v_tables   text[] := '{}';
  v_tenants  text[] := '{}';
  v_inserted jsonb  := '{}'::jsonb;
  v_count    int;
  v_file_co  text;
  v_manifest_ver int;
  v_db_ver   int;
begin
  if not public.has_company_role(p_company_id, array['owner']) then
    raise exception 'الاسترجاع للمالك بس' using errcode = '42501';
  end if;

  v_file_co := p_payload->'manifest'->>'company_id';
  if v_file_co is null or v_file_co <> p_company_id::text then
    raise exception 'النسخة دي مش للشركة دي (%)', coalesce(v_file_co, 'فاضي')
      using errcode = '22023';
  end if;

  -- نسخة من إصدار registry أحدث من القاعدة: بنرفض بدل ما نخمّن.
  v_manifest_ver := coalesce(
    (p_payload->'manifest'->>'registry_version')::int, 1);
  select coalesce(max(registry_version), 1) into v_db_ver
    from public.backup_registry;
  if v_manifest_ver > v_db_ver then
    raise exception 'النسخة دي اتعملت على إصدار أحدث من قاعدة البيانات (% > %)',
      v_manifest_ver, v_db_ver using errcode = '22023';
  end if;

  for v_tbl in
    select table_name, tenant_column
      from public.backup_registry
     where role = 'source'
     order by sort_order, table_name
  loop
    v_tables  := v_tables  || v_tbl.table_name;
    v_tenants := v_tenants || coalesce(v_tbl.tenant_column, '');
  end loop;

  if coalesce(array_length(v_tables, 1), 0) = 0 then
    raise exception 'backup_registry فاضي: مفيش جداول مصدر' using errcode = '22023';
  end if;

  -- (أ) الأرصدة المشتقة تتشال، وحركة المخزون هي اللي هتبنيها من جديد.
  if to_regclass('public.inventory_balances') is not null then
    delete from public.inventory_balances where company_id = p_company_id;
  end if;

  -- (ب) مسح بترتيب معاكس (المستندات قبل الأساسيات).
  for i in reverse array_length(v_tables, 1)..1 loop
    continue when v_tenants[i] = '';
    execute format('delete from public.%I where %I = $1',
                   v_tables[i], v_tenants[i])
      using p_company_id;
  end loop;

  -- (ج) إدخال بترتيب التبعية. حركة المخزون آخر حاجة عشان التريجر يبني
  --     الأرصدة على التاريخ الصح.
  for i in 1..array_length(v_tables, 1) loop
    continue when v_tables[i] = 'stock_movements';

    execute format(
      'insert into public.%I select * from jsonb_populate_recordset(null::public.%I, $1)',
      v_tables[i], v_tables[i])
      using coalesce(p_payload->'tables'->v_tables[i], '[]'::jsonb);
    get diagnostics v_count = row_count;
    v_inserted := v_inserted || jsonb_build_object(v_tables[i], v_count);
  end loop;

  if 'stock_movements' = any (v_tables) then
    execute $sql$
      insert into public.stock_movements
      select * from jsonb_populate_recordset(
               null::public.stock_movements, $1)
       order by created_at nulls last
    $sql$
      using coalesce(p_payload->'tables'->'stock_movements', '[]'::jsonb);
    get diagnostics v_count = row_count;
    v_inserted := v_inserted || jsonb_build_object('stock_movements', v_count);
  end if;

  return jsonb_build_object(
    'company_id', p_company_id,
    'inserted',   v_inserted
  );
end;
$function$;

comment on function public.company_backup_restore(uuid, jsonb) is
  'Replaces one company''s data with a backup file, in one transaction. '
  'Owner only. Derived inventory_balances is rebuilt from the restored '
  'stock_movements by the normal trigger.';

revoke all on function public.company_backup_restore(uuid, jsonb)
  from public, anon;
revoke all on function public.company_backup_restore_preview(uuid, jsonb)
  from public, anon;
grant execute on function public.company_backup_restore(uuid, jsonb)
  to authenticated, service_role;
grant execute on function public.company_backup_restore_preview(uuid, jsonb)
  to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 3) تحقق
-- ---------------------------------------------------------------------------

do $$
declare
  v_n int;
begin
  select count(*) into v_n
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public'
     and p.proname in ('company_backup_restore',
                       'company_backup_restore_preview');
  if v_n <> 2 then
    raise exception 'expected 2 restore functions, found %', v_n;
  end if;

  if has_function_privilege('anon',
       'public.company_backup_restore(uuid,jsonb)', 'execute') then
    raise exception 'anon can execute company_backup_restore';
  end if;

  select count(*) into v_n
    from public.backup_registry where role = 'source';
  if v_n < 20 then
    raise exception 'backup_registry looks incomplete: % source tables', v_n;
  end if;

  raise notice 'backup restore ready: % source tables', v_n;
end $$;

notify pgrst, 'reload schema';

commit;
