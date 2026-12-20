-- 202612200001_backup_full_coverage.sql
--
-- النسخة الاحتياطية والاسترجاع يغطوا كل بيانات الشركة، من غير قايمة بإيد.
--
-- قرار محمد (2026-12-20): النسخ يشمل كل حاجة والاسترجاع يشمل كل حاجة، وأي
-- جدول ناقص من الملف يمنع الاسترجاع بدل ما يعدي بصمت.
--
-- اللي الملف ده بيغيّره:
--   1) backup_company_tables(): مصدر التغطية بقى الكتالوج وقت التشغيل، مش
--      جدول backup_registry. أي جدول public فيه company_id داخل تلقائيًا،
--      والجداول التابعة (notification_reads, ticket_replies) معرّفة صريح،
--      وcompanies بيتصدّر منه
--      بيانات الهوية بس.
--   2) company_backup_export: بتتصدّر كل الجداول دي في بيان واحد (snapshot
--      واحد)، والmanifest بيسجّل قايمة الجداول وأعداد الصفوف.
--   3) company_backup_restore_preview: بترجّع الجداول الناقصة من الملف،
--      والزيادة، والأعداد، وتحذيرات، وblocked.
--   4) company_backup_restore: بترفض لو فيه جدول ناقص، وبتحمّل الصفوف
--      والـtriggers متوقفة (عشان مفيش cash/notifications/أرصدة تتكرر)، وبعدين
--      بترجّع الـtriggers وتبني أرصدة المخزون من الحركات، وتعيد حساب أرصدة
--      العملاء من المستندات، وتتحقق من سلامة المفاتيح الأجنبية قبل الـcommit.
--
-- اللي بره النسخة عن قصد (ومكتوب في الmanifest):
--   * inventory_balances: بيتصدّر ويتسترجع زي ما هو. average_cost بيتحسب
--     لحظة كل حركة، فأي إعادة حساب بترتيب مختلف بتدي رقم مختلف — الملف هو
--     مصدر الحقيقة.
--   * companies: بيانات الهوية بس. حالة الاشتراك والخطة والتجميد بتتدار من
--     لوحة المنصة، ونسخة قديمة ترجّعها معناه إن عميل دافع يخسر اشتراكه.
--   * audit_logs: مفيهوش ربط بشركة (actor/entity بس)، مش بيانات شركة.
--   * الجداول اللي مفيهاش company_id ومش تابعة لجدول فيه company_id (جداول
--     المنصة: app_config, app_releases, admin_*, error_*, perf_samples*،
--     والجداول القديمة اللي شغالة بـtenant_id).
--
-- التشغيل: الـDB agent. الاسترجاع بيوقف triggers المستخدم بـalter table
-- (الدور لازم يكون مالك الجداول؛ postgres على سوبابيس مالك). الملف بيتحقق من
-- ده وقت التنفيذ ويفشل لو مش متحقق.

begin;

-- ---------------------------------------------------------------------------
-- 1) مصدر التغطية: الكتالوج
-- ---------------------------------------------------------------------------
create or replace function public.backup_company_tables()
returns table (
  table_name    text,
  role          text,   -- source | indirect | derived | tenant
  tenant_column text,
  parent_table  text,
  parent_key    text,
  child_column  text,
  reason        text
)
language sql
stable
security definer
set search_path = public, pg_catalog
as $$
  -- كل جدول public فيه company_id
  select c.relname::text,
         'source'::text,
         'company_id'::text,
         null::text, null::text, null::text,
         null::text
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public'
     and c.relkind = 'r'                      -- جداول بس: الـviews ليها
                                              -- company_id في الكتالوج ومش جداول
     -- جداول نسخ يدوية اتعملت مرة ومش بيانات شركة
     and c.relname !~ '_backup_[0-9]{8}$'
     -- telemetry: مش بيانات شركة، وبتكبّر الملف من غير فايدة
     and c.relname not in ('perf_samples', 'error_samples', 'error_groups',
                           'push_dispatch_log', 'backup_restore_jobs')
     and exists (
       select 1 from pg_attribute a
        where a.attrelid = c.oid
          and a.attname  = 'company_id'
          and a.attnum   > 0
          and not a.attisdropped)

  union all

  -- جداول تابعة للشركة من غير company_id: بتوصل من الأب
  select v.t, 'indirect', null, v.p, 'id', v.c, v.why
    from (values
      ('notification_reads', 'notifications',  'notification_id',
       'قراءات إشعارات الشركة، بتوصل من notifications'),
      ('ticket_replies',     'support_tickets', 'ticket_id',
       'ردود تذاكر دعم الشركة، بتوصل من support_tickets')
    ) as v(t, p, c, why)
   where to_regclass('public.' || v.t) is not null
     and to_regclass('public.' || v.p) is not null

  union all

  -- مستبعد بمبرر: telemetry وحالة استرجاع جارية
  select v.t, 'excluded', null, null, null, null, v.why
    from (values
      ('perf_samples',        'قياسات أداء، مش بيانات شركة'),
      ('error_samples',       'عينات أخطاء، مش بيانات شركة'),
      ('error_groups',        'تجميع أخطاء، مش بيانات شركة'),
      ('push_dispatch_log',   'سجل إرسال إشعارات، مش بيانات شركة'),
      ('backup_restore_jobs', 'حالة استرجاع جارٍ، مش بيانات شركة')
    ) as v(t, why)
   where to_regclass('public.' || v.t) is not null

  union all

  -- صف الشركة نفسه: بيانات الهوية بس
  select 'companies', 'tenant', null, null, null, null,
         'بيانات الهوية بس؛ الاشتراك والخطة والتجميد ملك لوحة المنصة';
$$;

comment on function public.backup_company_tables() is
  'تغطية النسخة الاحتياطية: بتتحسب من الكتالوج وقت التشغيل عشان أي جدول جديد '
  'يدخل النسخة تلقائيًا. مصدر واحد للتصدير والمعاينة والاسترجاع.';

revoke all on function public.backup_company_tables() from public, anon;
grant execute on function public.backup_company_tables() to authenticated, service_role;

comment on table public.backup_registry is
  'اتساب للتاريخ بس. التغطية بقت من backup_company_tables() (الكتالوج)، '
  'ومحدش بيقرأ الجدول ده بعد migration 202612200001.';

-- ---------------------------------------------------------------------------
-- 2) التصدير: كل الجداول في بيان واحد
-- ---------------------------------------------------------------------------
-- التوقيع الجديد بيضيف بارامتر، وcreate or replace مش بيستبدل دالة بتوقيع
-- مختلف: كان بيخلي في القاعدة نسختين والنداء القديم يبقى غامض.
drop function if exists public.company_backup_export(uuid);
drop function if exists public.company_backup_export(uuid, text[]);

create or replace function public.company_backup_export(
  p_company_id uuid,
  p_tables     text[] default null,
  p_offset     int    default 0,
  p_limit      int    default null
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, auth, pg_catalog
as $function$
declare
  v_name     text;
  v_parts    text[] := array[]::text[];
  v_counts   text[] := array[]::text[];
  v_fp       text[] := array[]::text[];
  v_tables   text[] := array[]::text[];
  v_skipped  jsonb  := '{}'::jsonb;
  v_gaps     jsonb  := '{}'::jsonb;
  v_rec      record;
  v_order_col text;
  v_result   jsonb;
begin
  if not public.has_company_role(p_company_id, array['owner']) then
    raise exception 'النسخة الاحتياطية الكاملة للمالك بس'
      using errcode = '42501';
  end if;

  -- تصدير شركة كبيرة بيعدّي مهلة الـ8 ثواني الافتراضية.
  perform set_config('statement_timeout', '300s', true);

  select c.name into v_name from public.companies c where c.id = p_company_id;
  if v_name is null then
    raise exception 'company not found' using errcode = '22023';
  end if;

  for v_rec in
    select * from public.backup_company_tables() order by table_name
  loop
    -- تصدير على دفعات: بناخد الجداول المطلوبة بس في النداء الواحد.
    if p_tables is not null and not (v_rec.table_name = any (p_tables)) then
      continue;
    end if;

    if v_rec.role in ('derived', 'excluded') then
      v_skipped := v_skipped || jsonb_build_object(
        v_rec.table_name, v_rec.reason);
      continue;
    end if;

    if to_regclass('public.' || v_rec.table_name) is null then
      v_gaps := v_gaps || jsonb_build_object(
        v_rec.table_name, 'الجدول مش موجود في القاعدة دي');
      continue;
    end if;

    v_tables := v_tables || v_rec.table_name;

    if v_rec.role = 'tenant' then
      v_parts := v_parts || format(
        'select %L as k, (select jsonb_build_array(jsonb_build_object('
        '''name'', c.name, ''legal_name'', c.legal_name, '
        '''tax_number'', c.tax_number, '
        '''commercial_register'', c.commercial_register, '
        '''phone'', c.phone, ''email'', c.email, ''address'', c.address, '
        '''currency'', c.currency, ''timezone'', c.timezone, '
        '''logo_url'', c.logo_url)) '
        'from public.companies c where c.id = $1) as v',
        v_rec.table_name);
      v_counts := v_counts || format(
        'select %L as k, to_jsonb((select count(*) from public.companies c where c.id = $1)) as v',
        v_rec.table_name);

    elsif v_rec.role = 'indirect' then
      v_parts := v_parts || format(
        'select %L as k, coalesce((select jsonb_agg(to_jsonb(t)) from public.%I t '
        'where t.%I in (select p.id from public.%I p where p.company_id = $1)), ''[]''::jsonb) as v',
        v_rec.table_name, v_rec.table_name, v_rec.child_column,
        v_rec.parent_table);
      v_counts := v_counts || format(
        'select %L as k, to_jsonb((select count(*) from public.%I t where t.%I in '
        '(select p.id from public.%I p where p.company_id = $1))) as v',
        v_rec.table_name, v_rec.table_name, v_rec.child_column,
        v_rec.parent_table);

    elsif p_limit is not null then
      -- صفحة من جدول واحد: كل نداء لازم يخلص في ثواني، مش 30.
      -- id لو موجود (ترتيب ثابت)، وإلا ctid.
      v_order_col := case when exists (
        select 1 from pg_attribute a
         where a.attrelid = ('public.' || v_rec.table_name)::regclass
           and a.attname = 'id' and a.attnum > 0 and not a.attisdropped)
        then 'id' else 'ctid' end;

      v_parts := v_parts || format(
        'select %L as k, coalesce((select jsonb_agg(to_jsonb(x)) from '
        '(select * from public.%I t where t.company_id = $1 '
        'order by %s limit %s offset %s) x), ''[]''::jsonb) as v',
        v_rec.table_name, v_rec.table_name, v_order_col, p_limit, p_offset);
      v_counts := v_counts || format(
        'select %L as k, to_jsonb((select count(*) from '
        '(select 1 from public.%I t where t.company_id = $1 '
        'limit %s offset %s) s)) as v',
        v_rec.table_name, v_rec.table_name, p_limit, p_offset);
    else
      v_parts := v_parts || format(
        'select %L as k, coalesce((select jsonb_agg(to_jsonb(t)) from public.%I t '
        'where t.company_id = $1), ''[]''::jsonb) as v',
        v_rec.table_name, v_rec.table_name);
      v_counts := v_counts || format(
        'select %L as k, to_jsonb((select count(*) from public.%I t where t.company_id = $1)) as v',
        v_rec.table_name, v_rec.table_name);
    end if;
  end loop;

  -- مراسي مطابقة، بتتحسب من نفس البيان عشان الاسترجاع يتحقق بالحساب مش بالثقة.
  if to_regclass('public.stock_movements') is not null then
    v_fp := v_fp ||
      ('select ''stock_movements'' as k, (select jsonb_build_object(''rows'', count(*), '
      '''quantity'', coalesce(sum(m.quantity), 0), '
      '''pairs'', count(distinct (m.branch_id, m.product_id)))
        from public.stock_movements m where m.company_id = $1) as v')::text;
  end if;
  if to_regclass('public.sales') is not null then
    v_fp := v_fp ||
      ('select ''sales'' as k, (select jsonb_build_object(''rows'', count(*), '
      '''total'', coalesce(sum(s.total), 0), '
      '''paid'', coalesce(sum(s.paid_amount), 0))
        from public.sales s where s.company_id = $1) as v')::text;
  end if;
  if to_regclass('public.customers') is not null then
    v_fp := v_fp ||
      ('select ''customers'' as k, (select jsonb_build_object(''rows'', count(*), '
      '''balance'', coalesce(sum(c.balance), 0))
        from public.customers c where c.company_id = $1) as v')::text;
  end if;
  if to_regclass('public.cash_transactions') is not null then
    v_fp := v_fp ||
      ('select ''cash_transactions'' as k, (select jsonb_build_object(''rows'', count(*), '
      '''amount'', coalesce(sum(c.amount), 0))
        from public.cash_transactions c where c.company_id = $1) as v')::text;
  end if;

  -- jsonb_build_object بتاخد 50 زوج كحد أقصى، والتغطية بتكبر. فكل جدول
  -- صف (k, v) والجمع بـjsonb_object_agg.
  execute format(
    'select jsonb_build_object('
      '''tables'', coalesce((select jsonb_object_agg(k, v) from (%s) x), ''{}''::jsonb), '
      '''row_counts'', coalesce((select jsonb_object_agg(k, v) from (%s) y), ''{}''::jsonb), '
      '''fingerprint'', coalesce((select jsonb_object_agg(k, v) from (%s) z), ''{}''::jsonb))',
    array_to_string(v_parts, ' union all '),
    array_to_string(v_counts, ' union all '),
    array_to_string(v_fp, ' union all '))
    into v_result
    using p_company_id;

  -- في وضع الدفعات الـmanifest بيتبني في التطبيق من plan + الدفعات، عشان
  -- كل نداء يفضل تحت مهلة القاعدة.
  if p_tables is not null then
    return jsonb_build_object(
      'tables', v_result -> 'tables',
      'row_counts', v_result -> 'row_counts',
      'fingerprint', v_result -> 'fingerprint');
  end if;

  return jsonb_build_object(
    'manifest', jsonb_build_object(
      'format_version', 2,
      'coverage_version', 1,
      'coverage_source', 'catalog',
      'mode', 'single-statement',
      'company_id', p_company_id,
      'company_name', v_name,
      'exported_at', now(),
      'tables', to_jsonb(v_tables),
      'row_counts', v_result -> 'row_counts',
      'fingerprint', v_result -> 'fingerprint',
      'skipped_tables', v_skipped,
      'gap_tables', v_gaps,
      'unregistered_tables', '[]'::jsonb),
    'tables', v_result -> 'tables');
end;
$function$;

comment on function public.company_backup_export(uuid, text[], int, int) is
  'نسخة كاملة لشركة واحدة في بيان واحد: كل جدول فيه company_id + الجداول '
  'التابعة + بيانات هوية الشركة. المالك بس.';

revoke all on function public.company_backup_export(uuid, text[], int, int) from public, anon;
grant execute on function public.company_backup_export(uuid, text[], int, int) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 2ب) خطة النسخة: أعداد الصفوف لكل جدول قبل التصدير
-- ---------------------------------------------------------------------------
-- التطبيق بيستخدمها عشان يقسّم التصدير على دفعات كل واحدة تحت مهلة القاعدة،
-- ويقارن أعداد الدفعات بالخطة قبل ما يكتب الملف.
create or replace function public.company_backup_plan(p_company_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, auth, pg_catalog
as $function$
declare
  v_rows  jsonb := '[]'::jsonb;
  v_skip  jsonb := '{}'::jsonb;
  v_gaps  jsonb := '{}'::jsonb;
  v_rec   record;
  v_n     bigint;
  v_name  text;
begin
  if not public.has_company_role(p_company_id, array['owner']) then
    raise exception 'النسخة الاحتياطية الكاملة للمالك بس' using errcode = '42501';
  end if;

  perform set_config('statement_timeout', '300s', true);

  select c.name into v_name from public.companies c where c.id = p_company_id;
  if v_name is null then
    raise exception 'company not found' using errcode = '22023';
  end if;

  for v_rec in select * from public.backup_company_tables() order by table_name
  loop
    if v_rec.role in ('derived', 'excluded') then
      v_skip := v_skip || jsonb_build_object(v_rec.table_name, v_rec.reason);
      continue;
    end if;

    if to_regclass('public.' || v_rec.table_name) is null then
      v_gaps := v_gaps || jsonb_build_object(
        v_rec.table_name, 'الجدول مش موجود في القاعدة دي');
      continue;
    end if;

    if v_rec.role = 'tenant' then
      v_n := case when exists (
        select 1 from public.companies c where c.id = p_company_id) then 1 else 0 end;
    elsif v_rec.role = 'indirect' then
      execute format(
        'select count(*) from public.%I t where t.%I in '
        '(select p.id from public.%I p where p.company_id = $1)',
        v_rec.table_name, v_rec.child_column, v_rec.parent_table)
        into v_n using p_company_id;
    else
      execute format('select count(*) from public.%I where company_id = $1',
                     v_rec.table_name)
        into v_n using p_company_id;
    end if;

    v_rows := v_rows || jsonb_build_object(
      'table', v_rec.table_name, 'role', v_rec.role, 'rows', v_n);
  end loop;

  return jsonb_build_object(
    'company_id',     p_company_id,
    'company_name',   v_name,
    'tables',         v_rows,
    'total_rows',     (select coalesce(sum((x ->> 'rows')::bigint), 0)
                         from jsonb_array_elements(v_rows) x),
    'skipped_tables', v_skip,
    'gap_tables',     v_gaps);
end;
$function$;

comment on function public.company_backup_plan(uuid) is
  'خطة النسخة: كل جدول شركة وعدد صفوفه، عشان التطبيق يصدّر على دفعات.';

revoke all on function public.company_backup_plan(uuid) from public, anon;
grant execute on function public.company_backup_plan(uuid)
  to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 3) المعاينة: قراءة بس، وبتقول إيه الناقص
-- ---------------------------------------------------------------------------
-- بتقرا من الـmanifest بس (قايمة الجداول وأعداد الصفوف)، عشان الشاشة ما ترفعش
-- الملف كامل مرتين: مرة للمعاينة ومرة للاسترجاع.
create or replace function public.company_backup_restore_preview(
  p_company_id uuid,
  p_payload    jsonb
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, auth, pg_catalog
as $function$
declare
  v_rec       record;
  v_in_file   int;
  v_in_db     int;
  v_tables    jsonb := '[]'::jsonb;
  v_missing   text[] := array[]::text[];
  v_extra     text[] := array[]::text[];
  v_warn      jsonb := '[]'::jsonb;
  v_file_co   text;
  v_file_tabs jsonb;
  v_counts    jsonb;
  v_rows_file bigint := 0;
  v_rows_db   bigint := 0;
begin
  if not public.has_company_role(p_company_id, array['owner']) then
    raise exception 'الاسترجاع للمالك بس' using errcode = '42501';
  end if;

  perform set_config('statement_timeout', '300s', true);

  if p_payload is null or p_payload -> 'manifest' is null then
    raise exception 'الملف مفيهوش بيانات النسخة' using errcode = '22023';
  end if;

  v_file_co := p_payload -> 'manifest' ->> 'company_id';
  if v_file_co is null then
    raise exception 'الملف مفيهوش بيانات الشركة' using errcode = '22023';
  end if;
  if v_file_co <> p_company_id::text then
    raise exception 'النسخة دي لشركة تانية: %', v_file_co using errcode = '22023';
  end if;

  -- قايمة جداول الملف = اتحاد (مفاتيح tables) و(مفاتيح row_counts) و
  -- (عناصر manifest.tables). التطبيق بيبعت للـpreview الـmanifest بس
  -- (عشان الملف كامل يترفع مرة واحدة وقت الاسترجاع)، فالاعتماد على
  -- p_payload->'tables' لوحده كان بيطلع كل الجداول ناقصة.
  v_file_tabs := coalesce((
    select jsonb_agg(k order by k)
      from (
        select jsonb_object_keys(coalesce(p_payload -> 'tables', '{}'::jsonb)) as k
        union
        select jsonb_object_keys(coalesce(p_payload -> 'manifest' -> 'row_counts',
                                          '{}'::jsonb))
        union
        select jsonb_array_elements_text(
                 coalesce(p_payload -> 'manifest' -> 'tables', '[]'::jsonb))
      ) u
     where k is not null
  ), '[]'::jsonb);
  v_counts    := coalesce(p_payload -> 'manifest' -> 'row_counts', '{}'::jsonb);

  for v_rec in select * from public.backup_company_tables() order by table_name
  loop
    continue when v_rec.role in ('derived', 'excluded');

    v_in_file := case
      when jsonb_typeof(p_payload -> 'tables' -> v_rec.table_name) = 'array'
        then jsonb_array_length(p_payload -> 'tables' -> v_rec.table_name)
      else coalesce((v_counts ->> v_rec.table_name)::int, 0)
    end;

    if v_rec.role = 'tenant' then
      v_in_db := case when exists (
        select 1 from public.companies c where c.id = p_company_id) then 1 else 0 end;
    elsif v_rec.role = 'indirect' then
      execute format(
        'select count(*) from public.%I t where t.%I in '
        '(select p.id from public.%I p where p.company_id = $1)',
        v_rec.table_name, v_rec.child_column, v_rec.parent_table)
        into v_in_db using p_company_id;
    else
      execute format('select count(*) from public.%I where company_id = $1',
                     v_rec.table_name)
        into v_in_db using p_company_id;
    end if;

    if not (v_file_tabs ? v_rec.table_name) then
      v_missing := v_missing || v_rec.table_name;
    end if;

    v_rows_file := v_rows_file + v_in_file;
    v_rows_db   := v_rows_db   + v_in_db;

    v_tables := v_tables || jsonb_build_object(
      'table',   v_rec.table_name,
      'role',    v_rec.role,
      'in_file', v_in_file,
      'in_db',   v_in_db);
  end loop;

  -- جداول في الملف ومش في القاعدة دي (جدول اتشال أو اتغيّر اسمه).
  select coalesce(array_agg(k order by k), array[]::text[]) into v_extra
    from jsonb_array_elements_text(v_file_tabs) as k
   where not exists (
     select 1 from public.backup_company_tables() t where t.table_name = k);

  if array_length(v_missing, 1) > 0 then
    v_warn := v_warn || to_jsonb((
      'النسخة ناقصة جداول: ' || array_to_string(v_missing, '، ') ||
      '. الاسترجاع مش هيكمل.')::text);
  end if;
  if array_length(v_extra, 1) > 0 then
    v_warn := v_warn || to_jsonb((
      'في الملف جداول مش موجودة في القاعدة دي: ' ||
      array_to_string(v_extra, '، ') || '.')::text);
  end if;
  if coalesce((p_payload -> 'manifest' ->> 'format_version')::int, 1) < 2 then
    v_warn := v_warn || to_jsonb((
      'النسخة دي قديمة: اتعملت قبل تغطية كل الجداول، وناقصها بيانات. ' ||
      'لازم تتاخد نسخة جديدة بعد التحديث.')::text);
  end if;

  v_warn := v_warn || to_jsonb(
    'أرصدة المخزون بترجع زي ما هي من الملف، وأرصدة العملاء بتتحسب من المستندات.'::text);
  v_warn := v_warn || to_jsonb(
    'الاشتراك والخطة وحالة التجميد مش هتترجع؛ بيانات هوية الشركة بس.'::text);

  return jsonb_build_object(
    'company_id',     p_company_id,
    'file_company',   v_file_co,
    'exported_at',    p_payload -> 'manifest' ->> 'exported_at',
    'format_version', coalesce((p_payload -> 'manifest' ->> 'format_version')::int, 1),
    'tables',         v_tables,
    'missing_tables', to_jsonb(v_missing),
    'extra_tables',   to_jsonb(v_extra),
    'rows_in_file',   v_rows_file,
    'rows_in_db',     v_rows_db,
    'rebuilds',       jsonb_build_array('customers.balance'),
    'warnings',       v_warn,
    'blocked',        array_length(v_missing, 1) > 0);
end;
$function$;

comment on function public.company_backup_restore_preview(uuid, jsonb) is
  'معاينة الاسترجاع من الـmanifest بس: أعداد كل جدول في الملف وفي القاعدة، '
  'والجداول الناقصة، وتحذيرات، وblocked لو الملف مش مغطي كل جداول الشركة.';

revoke all on function public.company_backup_restore_preview(uuid, jsonb)
  from public, anon;
grant execute on function public.company_backup_restore_preview(uuid, jsonb)
  to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 4) الاسترجاع
-- ---------------------------------------------------------------------------
drop function if exists public.company_backup_restore(uuid, jsonb);

create or replace function public.company_backup_restore(
  p_company_id uuid,
  p_payload    jsonb,
  p_debug      boolean default false
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, auth, pg_catalog
as $function$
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

comment on function public.company_backup_restore(uuid, jsonb, boolean) is
  'استرجاع نسخة كاملة على نفس الشركة، في معاملة واحدة. المالك بس. بترفض لو '
  'الملف ناقص جدول. triggers المستخدم بتتوقف على كل الجداول، والمسح والإدخال '
  'بيمشوا بترتيب التبعية من شبكة المفاتيح الأجنبية، والدورات بتتفك بعمود '
  'اختياري بيتحدّث بعدين. بعدها الأرصدة بتتبني من الحركات والمستندات.';

revoke all on function public.company_backup_restore(uuid, jsonb, boolean) from public, anon;
grant execute on function public.company_backup_restore(uuid, jsonb, boolean)
  to authenticated, service_role;


-- ---------------------------------------------------------------------------
-- 4ب) استرجاع على مراحل: begin → delete × N → chunk × N → finish
-- ---------------------------------------------------------------------------
-- PostgREST بيقطع أي نداء طويل (57014 statement timeout)، و
-- set_config('statement_timeout') جوه الدالة مش بيعيد تسليح تايمر الاستعلام
-- الحالي. فبنقسّم الاسترجاع لنداءات قصيرة، وحالته في جدول:
--   begin         : تحقق من الملف، توقيف التريجرات، فتح job، وحساب التأجيل
--                   لكل جداول الاسترجاع مرة واحدة.
--   delete_chunk  : مسح مجموعة جداول (الأبناء قبل الآباء).
--   chunk         : إدخال مجموعة جداول، أو شريحة صفوف من جدول واحد كبير.
--   finish        : الأعمدة المؤجلة، أرصدة العملاء، التريجرات، ومطابقة الأعداد.
-- كل نداء معاملة لوحده، فأي قطع (timeout) بيلغي النداء بس.

create table if not exists public.backup_restore_jobs (
  id              uuid primary key default gen_random_uuid(),
  company_id      uuid not null references public.companies(id) on delete cascade,
  owner_id        uuid,
  created_by      uuid,
  started_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  status          text not null default 'running',
  tables_total    text[] not null default '{}'::text[],
  tables_deleted  text[] not null default '{}'::text[],
  tables_done     text[] not null default '{}'::text[],
  deferred        jsonb  not null default '{}'::jsonb,
  defer           jsonb  not null default '{}'::jsonb,
  progress        jsonb  not null default '{}'::jsonb,
  row_counts      jsonb  not null default '{}'::jsonb,
  stats           jsonb  not null default '{}'::jsonb,
  error           text,
  constraint backup_restore_jobs_status_chk
    check (status in ('running', 'done', 'failed', 'canceled'))
);

-- نسخ v30/v31 اشتغلت على القاعدة قبل كده: الأعمدة الجديدة تتضاف.
alter table public.backup_restore_jobs
  add column if not exists owner_id uuid,
  add column if not exists tables_deleted text[] not null default '{}'::text[],
  add column if not exists defer jsonb not null default '{}'::jsonb,
  add column if not exists progress jsonb not null default '{}'::jsonb,
  add column if not exists row_counts jsonb not null default '{}'::jsonb;

create index if not exists backup_restore_jobs_company_idx
  on public.backup_restore_jobs (company_id, started_at desc);

alter table public.backup_restore_jobs enable row level security;
revoke all on public.backup_restore_jobs from public, anon, authenticated;

comment on table public.backup_restore_jobs is
  'حالة استرجاع جارٍ: الجداول اللي اتمسحت ودخلت، تقدّم كل جدول، وخريطة الأعمدة '
  'المؤجلة وقيمها. owner_id لقطة مالك وقت البداية — التحقق في النداءات الجاية '
  'عليه، لأن company_members نفسها بتتمسح في البداية.';

-- ترجيع تريجرات الشركة. آمن لو اتنادى أكتر من مرة.
create or replace function public.backup_restore_triggers_on()
returns void
language plpgsql
volatile
security definer
set search_path = public, pg_catalog
as $function$
declare
  v_t text;
begin
  for v_t in
    select t.table_name from public.backup_company_tables() t
     where t.role in ('source', 'indirect')
  loop
    execute format('alter table public.%I enable trigger user', v_t);
  end loop;
  if to_regclass('public.inventory_balances') is not null then
    execute 'alter table public.inventory_balances enable trigger user';
  end if;
end;
$function$;

revoke all on function public.backup_restore_triggers_on() from public, anon;
grant execute on function public.backup_restore_triggers_on() to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- begin: تجهيز الاسترجاع (من غير مسح — المسح على نداءات)
-- ---------------------------------------------------------------------------
create or replace function public.company_backup_restore_begin(
  p_company_id uuid,
  p_manifest   jsonb,
  p_debug      boolean default false
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, auth, pg_catalog
as $function$
declare
  v_edge     record;
  v_missing  text[] := array[]::text[];
  v_tables   text[] := array[]::text[];
  v_t        text;
  v_job      uuid;
  v_order    text[];
  v_del      text[];
  v_old      record;
  v_cyclic   text[] := array[]::text[];
  v_nodefer  jsonb := '{}'::jsonb;
  v_defer    jsonb := '{}'::jsonb;
  v_uid      uuid := auth.uid();
  v_ts       timestamptz := clock_timestamp();
begin
  -- المالك بس. ولو company_members نفسها ناقصة من استرجاع سابق اتقطع،
  -- صاحب الاسترجاع اللي قبله يقدر يكمّل — وإلا الشركة بتقفل على نفسها.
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

  select coalesce(array_agg(distinct t.table_name), array[]::text[])
    into v_tables
    from public.backup_company_tables() t
   where t.role in ('source', 'indirect');

  -- استرجاع سابق سايب job مفتوح: تريجراته لازم ترجع قبل أي حاجة.
  for v_old in
    select j.id from public.backup_restore_jobs j
     where j.company_id = p_company_id and j.status = 'running'
  loop
    update public.backup_restore_jobs j
       set status = 'failed', updated_at = now(),
           error = coalesce(j.error, 'اتفتح استرجاع جديد')
     where j.id = v_old.id;
  end loop;
  perform public.backup_restore_triggers_on();

  -- تريجرات المستخدم بتتوقف لكل مدة الاسترجاع (بترجع في finish).
  foreach v_t in array v_tables loop
    execute format('alter table public.%I disable trigger user', v_t);
  end loop;
  if to_regclass('public.inventory_balances') is not null then
    execute 'alter table public.inventory_balances disable trigger user';
  end if;

  -- أعمدة ممنوع تأجيلها: تصفيرها بيكسر unique index بدل ما يصلّحه
  -- (شرط الفهرس «<العمود> is null» أو تعبير فريد زي COALESCE).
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

  -- التأجيل بيتحسب على **كل** جداول الاسترجاع، مش على جداول النداء: دورة
  -- زي sales_reps ↔ warehouses بتتقطع لو الجدولين في نداءين مختلفين، لأن
  -- العمود لازم يتأجل قبل ما الجدول يتدخل من الأول.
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
      if p_debug then
        raise notice 'begin: defer % . %', v_edge.child, v_edge.col;
      end if;
    end loop;
  end if;

  v_order := public.backup_table_order(v_tables);
  -- المسح بترتيب محسوب من الـFK: الأبناء قبل الآباء.
  v_del := public.backup_delete_order(v_tables);

  insert into public.backup_restore_jobs (company_id, owner_id, created_by,
                                          tables_total, row_counts, defer, stats)
  values (p_company_id, v_uid, v_uid, v_tables,
          coalesce(p_manifest -> 'row_counts', '{}'::jsonb), v_defer,
          jsonb_build_object('began_at', now()))
  returning id into v_job;

  if p_debug then
    raise notice 'restore begin: % ms, tables %, defer %',
      round(extract(epoch from clock_timestamp() - v_ts) * 1000),
      array_length(v_tables, 1), v_defer;
  end if;

  return jsonb_build_object(
    'job_id',       v_job,
    'company_id',   p_company_id,
    'tables',       to_jsonb(v_order),
    'delete_order', to_jsonb(v_del),
    'deferred',     v_defer,
    'row_counts',   coalesce(p_manifest -> 'row_counts', '{}'::jsonb),
    'ms',           round(extract(epoch from clock_timestamp() - v_ts) * 1000));
end;
$function$;

comment on function public.company_backup_restore_begin(uuid, jsonb, boolean) is
  'بداية استرجاع: تحقق من الملف، توقيف التريجرات، وفتح job. بترجع job_id '
  'وترتيب الإدخال وترتيب المسح وخريطة الأعمدة المؤجلة (محسوبة على كل الجداول).';

revoke all on function public.company_backup_restore_begin(uuid, jsonb, boolean) from public, anon;
grant execute on function public.company_backup_restore_begin(uuid, jsonb, boolean)
  to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- delete_chunk: مسح مجموعة جداول
-- ---------------------------------------------------------------------------
create or replace function public.company_backup_restore_delete_chunk(
  p_job_id     uuid,
  p_tables     text[],
  p_company_id uuid default null,
  p_debug      boolean default false
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, auth, pg_catalog
as $function$
declare
  v_job      record;
  v_rec      record;
  v_edge     record;
  v_tables   text[] := array[]::text[];
  v_left     text[] := array[]::text[];
  v_pass     text[] := array[]::text[];
  v_done     text[] := array[]::text[];
  v_t        text;
  v_n        bigint;
  v_progress boolean;
  v_broke    boolean;
  v_guard    int := 0;
  v_ts       timestamptz := clock_timestamp();
begin
  select * into v_job from public.backup_restore_jobs j where j.id = p_job_id for update;
  if not found then
    raise exception 'الاسترجاع مش موجود' using errcode = '22023';
  end if;
  if v_job.owner_id is not null and auth.uid() is not null
     and v_job.owner_id <> auth.uid() then
    raise exception 'الاسترجاع ده مش بتاعك' using errcode = '42501';
  end if;
  if v_job.status <> 'running' then
    raise exception 'الاسترجاع خلص أو اتقفل (%)', v_job.status using errcode = '22023';
  end if;
  if p_company_id is not null and p_company_id <> v_job.company_id then
    raise exception 'الاسترجاع ده لشركة تانية (%)', v_job.company_id
      using errcode = '22023';
  end if;

  v_done := v_job.tables_deleted;
  v_tables := array(
    select x
      from unnest(coalesce(p_tables, array[]::text[])) x
     where x = any (v_job.tables_total)
       and not (x = any (v_done)));

  v_left := v_tables;
  while coalesce(array_length(v_left, 1), 0) > 0 loop
    v_guard := v_guard + 1;
    if v_guard > 30 then
      exit;
    end if;
    v_progress := false;
    v_pass := v_left;
    foreach v_t in array v_pass loop
      -- ميزانية وقت للنداء: الباقي يرجع pending لنداء تاني.
      exit when clock_timestamp() - v_ts > interval '3 seconds';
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
        v_done := v_done || v_t;
        v_progress := true;
      exception when integrity_constraint_violation then
        null;  -- لسه فيه صف تابع: بيتأجل للدورة اللي بعدها
      end;
    end loop;

    exit when coalesce(array_length(v_left, 1), 0) = 0;
    exit when clock_timestamp() - v_ts > interval '3 seconds';

    if not v_progress then
      -- دورة حقيقية: بنفكها بصف عمود اختياري بيشاور على جدول لسه فيه صفوف.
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
        exception when others then
          null;
        end;
      end loop;

      if not v_broke then
        exit;  -- مفيش تقدم: الجداول دي تروح لنداء تاني
      end if;
    end if;
  end loop;

  update public.backup_restore_jobs j
     set tables_deleted = (select coalesce(array_agg(distinct x), array[]::text[])
                             from unnest(j.tables_deleted || v_done) x),
         updated_at = now()
   where j.id = p_job_id;

  if p_debug then
    raise notice 'delete chunk: done %, pending %, % ms',
      array_length(v_done, 1), array_length(v_left, 1),
      round(extract(epoch from clock_timestamp() - v_ts) * 1000);
  end if;

  return jsonb_build_object(
    'job_id',  p_job_id,
    'done',    to_jsonb(v_done),
    'pending', to_jsonb(v_left),
    'ms',      round(extract(epoch from clock_timestamp() - v_ts) * 1000));
end;
$function$;

comment on function public.company_backup_restore_delete_chunk(uuid, text[], uuid, boolean) is
  'مسح مجموعة جداول من بيانات الشركة في نداء واحد (الأبناء قبل الآباء). '
  'بترجع اللي اتمسح واللي مستني نداء تاني (pending).';

revoke all on function public.company_backup_restore_delete_chunk(uuid, text[], uuid, boolean) from public, anon;
grant execute on function public.company_backup_restore_delete_chunk(uuid, text[], uuid, boolean)
  to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- chunk: إدخال مجموعة جداول، أو شريحة صفوف من جدول واحد كبير
-- ---------------------------------------------------------------------------
drop function if exists public.company_backup_restore_chunk(uuid, jsonb, uuid, boolean);

create or replace function public.company_backup_restore_chunk(
  p_job_id     uuid,
  p_tables     jsonb,
  p_company_id uuid default null,
  p_limit      int  default null,
  p_offset     int  default null,
  p_debug      boolean default false
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, auth, pg_catalog
as $function$
declare
  v_job      record;
  v_edge     record;
  v_tables   text[] := array[]::text[];
  v_left     text[] := array[]::text[];
  v_pass     text[] := array[]::text[];
  v_order    text[] := array[]::text[];
  v_done     text[] := array[]::text[];
  v_pending  text[] := array[]::text[];
  v_deferred text[] := array[]::text[];
  v_t        text;
  v_col      text;
  v_cols     text;
  v_vals     jsonb;
  v_count    int;
  v_sofar    int;
  v_expected int;
  v_guard    int := 0;
  v_progress boolean;
  v_slice    boolean := p_limit is not null;
  v_inserted jsonb := '{}'::jsonb;
  v_defer    jsonb := '{}'::jsonb;
  v_nodefer  jsonb := '{}'::jsonb;
  v_last_err text := '';
  v_profile  jsonb;
  v_tbl_ts   timestamptz;
  v_ts       timestamptz := clock_timestamp();
begin
  select * into v_job from public.backup_restore_jobs j where j.id = p_job_id for update;
  if not found then
    raise exception 'الاسترجاع مش موجود' using errcode = '22023';
  end if;
  if v_job.owner_id is not null and auth.uid() is not null
     and v_job.owner_id <> auth.uid() then
    raise exception 'الاسترجاع ده مش بتاعك' using errcode = '42501';
  end if;
  if v_job.status <> 'running' then
    raise exception 'الاسترجاع خلص أو اتقفل (%)', v_job.status using errcode = '22023';
  end if;
  if p_company_id is not null and p_company_id <> v_job.company_id then
    raise exception 'الاسترجاع ده لشركة تانية (%)', v_job.company_id
      using errcode = '22023';
  end if;

  v_done := v_job.tables_done;
  -- خريطة التأجيل محسوبة على كل جداول الاسترجاع وقت begin.
  v_defer := coalesce(v_job.defer, '{}'::jsonb);

  v_tables := array(
    select k
      from jsonb_object_keys(coalesce(p_tables, '{}'::jsonb)) k
     where k = any (v_job.tables_total)
       and not (k = any (v_done)));

  if v_slice and coalesce(array_length(v_tables, 1), 0) <> 1 then
    raise exception 'التقسيم بالصفوف لجدول واحد في النداء' using errcode = '22023';
  end if;

  if coalesce(array_length(v_tables, 1), 0) > 0 then
    -- أعمدة ممنوع تأجيلها (نفس حساب begin، للاحتياط في التأجيل الديناميكي).
    select coalesce(jsonb_object_agg(x.tbl, x.cols), '{}'::jsonb) into v_nodefer
      from (
        select c.conrelid::regclass::text as tbl,
               array_agg(distinct a.attname) as cols
          from pg_constraint c
          join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
         where c.contype = 'f'
           and array_length(c.conkey, 1) = 1
           and not a.attnotnull
           and c.conrelid::regclass::text = any (v_job.tables_total)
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

    v_order := public.backup_table_order(v_tables);
    v_left := v_order;

    while coalesce(array_length(v_left, 1), 0) > 0 loop
      v_guard := v_guard + 1;
      if v_guard > 60 then
        exit;
      end if;
      v_progress := false;
      v_pass := v_left;
      foreach v_t in array v_pass loop
        -- ميزانية وقت للنداء: الباقي يرجع pending لنداء تاني.
        exit when clock_timestamp() - v_ts > interval '3 seconds';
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
               coalesce(p_tables -> v_t -> 0, '{}'::jsonb)))
           and not (a.attname = any (v_deferred));

        v_tbl_ts := clock_timestamp();
        begin
          -- جدول فاضي: بيتسجل خلص على طول، وإلا finish بيرفض يقفل.
          if v_cols is null then
            v_left := array_remove(v_left, v_t);
            v_done := v_done || v_t;
            v_progress := true;
            if p_debug then
              raise notice 'skip empty table %', v_t;
            end if;
            continue;
          end if;

          if v_slice then
            execute format(
              'insert into public.%I (%s) select %s from '
              'jsonb_populate_recordset(null::public.%I, $1) offset $2 limit $3',
              v_t, v_cols, v_cols, v_t)
              using coalesce(p_tables -> v_t, '[]'::jsonb),
                    coalesce(p_offset, 0), p_limit;
          else
            execute format(
              'insert into public.%I (%s) select %s from '
              'jsonb_populate_recordset(null::public.%I, $1)',
              v_t, v_cols, v_cols, v_t)
              using coalesce(p_tables -> v_t, '[]'::jsonb);
          end if;
          get diagnostics v_count = row_count;
          v_inserted := v_inserted || jsonb_build_object(v_t, v_count);
          if p_debug then
            raise notice 'insert %: % rows % ms (offset %)', v_t, v_count,
              round(extract(epoch from clock_timestamp() - v_tbl_ts) * 1000),
              coalesce(p_offset, 0);
          end if;

          -- قيم الأعمدة المؤجلة بتتحفظ في الـjob عشان finish يرجّعها.
          if coalesce(array_length(v_deferred, 1), 0) > 0 then
            foreach v_col in array v_deferred loop
              execute format(
                'select coalesce(jsonb_agg(jsonb_build_object(''id'', r.id, '
                '''v'', to_jsonb(r) -> %L)), ''[]''::jsonb) from '
                '(select * from jsonb_populate_recordset(null::public.%I, $1) '
                'offset $2 limit $3) r', v_col, v_t)
                into v_vals
                using coalesce(p_tables -> v_t, '[]'::jsonb),
                      coalesce(p_offset, 0), coalesce(p_limit, 2147483647);
              v_job.deferred := jsonb_set(
                coalesce(v_job.deferred, '{}'::jsonb),
                array[v_t],
                coalesce(v_job.deferred -> v_t, '{}'::jsonb)
                  || jsonb_build_object(v_col, coalesce(v_vals, '[]'::jsonb)),
                true);
            end loop;
          end if;

          v_expected := coalesce(nullif((v_job.row_counts ->> v_t)::int, 0),
                                 jsonb_array_length(
                                   coalesce(p_tables -> v_t, '[]'::jsonb)));
          v_sofar := coalesce((v_job.progress ->> v_t)::int, 0) + v_count;
          v_job.progress := jsonb_set(
            coalesce(v_job.progress, '{}'::jsonb),
            array[v_t], to_jsonb(v_sofar), true);

          -- الشريحة ما بتقفلش الجدول غير لما يوصل عدده، أو لما تخلص صفوفه.
          v_left := array_remove(v_left, v_t);
          if not v_slice or v_sofar >= v_expected or v_count = 0 then
            v_done := v_done || v_t;
          end if;
          v_progress := true;
        exception when integrity_constraint_violation then
          v_last_err := v_last_err || format('%s: %s; ', v_t, sqlerrm);
          if p_debug then
            raise notice 'insert % failed: %', v_t, sqlerrm;
          end if;
        end;
      end loop;

      exit when coalesce(array_length(v_left, 1), 0) = 0;
      exit when clock_timestamp() - v_ts > interval '3 seconds';

      if not v_progress then
        -- دورة: نأجّل عمود اختياري واحد ونعيد (وبيتسجل في الـjob).
        select c.conrelid::regclass::text as child, a.attname as col
          into v_edge
          from pg_constraint c
          join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
         where c.contype = 'f'
           and array_length(c.conkey, 1) = 1
           and not a.attnotnull
           and c.conrelid::regclass::text = any (v_left)
           and c.confrelid::regclass::text = any (v_job.tables_total)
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
          exit;  -- مفيش حل جوّه النداء ده: الجداول دي تروح لنداء تاني
        end if;

        v_defer := jsonb_set(
          v_defer,
          array[v_edge.child],
          coalesce(v_defer -> v_edge.child, '[]'::jsonb) || to_jsonb(v_edge.col));
        if p_debug then
          raise notice 'defer % . %', v_edge.child, v_edge.col;
        end if;
      end if;
    end loop;

    v_pending := v_left;
  end if;

  -- صف الشركة: بيانات الهوية بس. الشركة نفسها مش في جداول النسخ (tenant)،
  -- فالتطبيق بيبعته مع أول نداء وبنكتبه هنا.
  if p_tables ? 'companies' then
    v_profile := p_tables -> 'companies' -> 0;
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
       where c.id = v_job.company_id;
    end if;
  end if;

  update public.backup_restore_jobs j
     set tables_done = (select coalesce(array_agg(distinct x), array[]::text[])
                          from unnest(j.tables_done || v_done) x),
         deferred    = coalesce(v_job.deferred, '{}'::jsonb),
         defer       = coalesce(v_defer, '{}'::jsonb),
         progress    = coalesce(v_job.progress, '{}'::jsonb),
         stats       = j.stats || v_inserted,
         updated_at  = now(),
         error       = nullif(v_last_err, '')
   where j.id = p_job_id;

  return jsonb_build_object(
    'job_id',   p_job_id,
    'inserted', v_inserted,
    'done',     to_jsonb(v_done),
    'pending',  to_jsonb(v_pending),
    'deferred', coalesce(v_job.deferred, '{}'::jsonb),
    'progress', coalesce(v_job.progress, '{}'::jsonb),
    'ms',       round(extract(epoch from clock_timestamp() - v_ts) * 1000));
end;
$function$;

comment on function public.company_backup_restore_chunk(uuid, jsonb, uuid, int, int, boolean) is
  'إدخال مجموعة جداول من ملف النسخة في نداء واحد، أو شريحة صفوف (p_limit/p_offset) '
  'من جدول واحد كبير. بترجع اللي دخل، واللي خلص، واللي مستني نداء تاني (pending)، '
  'وتقدّم كل جدول، والأعمدة المؤجلة وقيمها.';

revoke all on function public.company_backup_restore_chunk(uuid, jsonb, uuid, int, int, boolean) from public, anon;
grant execute on function public.company_backup_restore_chunk(uuid, jsonb, uuid, int, int, boolean)
  to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- finish: الأعمدة المؤجلة، أرصدة العملاء، التريجرات، ومطابقة الأعداد
-- ---------------------------------------------------------------------------
create or replace function public.company_backup_restore_finish(
  p_job_id     uuid,
  p_company_id uuid default null,
  p_debug      boolean default false
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, auth, pg_catalog
as $function$
declare
  v_job      record;
  v_rec      record;
  v_col      text;
  v_col_type text;
  v_n        int;
  v_missing  text[];
  v_ts       timestamptz := clock_timestamp();
begin
  select * into v_job from public.backup_restore_jobs j where j.id = p_job_id for update;
  if not found then
    raise exception 'الاسترجاع مش موجود' using errcode = '22023';
  end if;
  if v_job.owner_id is not null and auth.uid() is not null
     and v_job.owner_id <> auth.uid() then
    raise exception 'الاسترجاع ده مش بتاعك' using errcode = '42501';
  end if;
  if v_job.status <> 'running' then
    raise exception 'الاسترجاع خلص أو اتقفل (%)', v_job.status using errcode = '22023';
  end if;
  if p_company_id is not null and p_company_id <> v_job.company_id then
    raise exception 'الاسترجاع ده لشركة تانية (%)', v_job.company_id
      using errcode = '22023';
  end if;

  select coalesce(array_agg(x), array[]::text[]) into v_missing
    from unnest(v_job.tables_total) x
   where not (x = any (v_job.tables_deleted));
  if coalesce(array_length(v_missing, 1), 0) > 0 then
    raise exception 'فاضل جداول ما اتمسحتش: %',
      array_to_string(v_missing, ', ') using errcode = '22023';
  end if;

  select coalesce(array_agg(x), array[]::text[]) into v_missing
    from unnest(v_job.tables_total) x
   where not (x = any (v_job.tables_done));
  if coalesce(array_length(v_missing, 1), 0) > 0 then
    raise exception 'فاضل جداول ما دخلتش: %',
      array_to_string(v_missing, ', ') using errcode = '22023';
  end if;

  -- الأعمدة المؤجلة: القيم محفوظة في الـjob، مش محتاجين الملف تاني.
  for v_rec in
    select key as tbl, value as cols
      from jsonb_each(coalesce(v_job.deferred, '{}'::jsonb))
  loop
    for v_col in select key from jsonb_each(v_rec.cols) loop
      select format_type(a.atttypid, a.atttypmod) into v_col_type
        from pg_attribute a
       where a.attrelid = ('public.' || v_rec.tbl)::regclass
         and a.attname = v_col
         and a.attnum > 0 and not a.attisdropped;

      execute format(
        'update public.%I t set %I = (r ->> ''v'')::%s '
        'from jsonb_array_elements($1) r '
        'where t.id = (r ->> ''id'')::uuid',
        v_rec.tbl, v_col, coalesce(v_col_type, 'text'))
        using v_rec.cols -> v_col;
      get diagnostics v_n = row_count;
      if p_debug then
        raise notice 'deferred % . % : % rows', v_rec.tbl, v_col, v_n;
      end if;
    end loop;
  end loop;

  if p_debug then
    raise notice 'restore: deferred updates % ms',
      round(extract(epoch from clock_timestamp() - v_ts) * 1000);
  end if;
  v_ts := clock_timestamp();

  -- أرصدة العملاء من المستندات، مش من العمود المنسوخ.
  if to_regclass('public.customers') is not null then
    update public.customers c
       set balance = public.customer_balance_expected(c.id)
     where c.company_id = v_job.company_id;
  end if;

  if p_debug then
    raise notice 'restore: customer balances % ms',
      round(extract(epoch from clock_timestamp() - v_ts) * 1000);
  end if;

  -- الأعداد لازم تساوي أعداد الملف. الفرق معناه استرجاع ناقص، والـjob
  -- بيتقفل failed عشان التطبيق يقول للمستخدم يعيد من الأول.
  declare
    v_rec2  record;
    v_rec3  record;
    v_actual bigint;
    v_mismatch jsonb := '{}'::jsonb;
  begin
    for v_rec2 in
      select key as tbl, value as cnt
        from jsonb_each(coalesce(v_job.row_counts, '{}'::jsonb))
    loop
      continue when to_regclass('public.' || v_rec2.tbl) is null;
      select * into v_rec3 from public.backup_company_tables() b
       where b.table_name = v_rec2.tbl;
      continue when not found;

      if v_rec3.role = 'tenant' then
        execute format('select count(*) from public.%I where id = $1', v_rec2.tbl)
          into v_actual using v_job.company_id;
      elsif v_rec3.role = 'indirect' then
        execute format(
          'select count(*) from public.%I t where t.%I in '
          '(select p.id from public.%I p where p.company_id = $1)',
          v_rec2.tbl, v_rec3.child_column, v_rec3.parent_table)
          into v_actual using v_job.company_id;
      else
        execute format('select count(*) from public.%I where company_id = $1', v_rec2.tbl)
          into v_actual using v_job.company_id;
      end if;

      if v_actual <> (v_rec2.cnt)::bigint then
        v_mismatch := v_mismatch || jsonb_build_object(v_rec2.tbl,
          jsonb_build_object('file', (v_rec2.cnt)::bigint, 'db', v_actual));
      end if;
    end loop;

    -- التريجرات ترجع آخر حاجة، بعد كل الكتابة.
    perform public.backup_restore_triggers_on();

    update public.backup_restore_jobs j
       set status = case when v_mismatch = '{}'::jsonb then 'done' else 'failed' end,
           updated_at = now(),
           error = case when v_mismatch = '{}'::jsonb then null
                        else 'أعداد مش مطابقة: ' || v_mismatch::text end
     where j.id = p_job_id;

    return jsonb_build_object(
      'job_id',     p_job_id,
      'status',     case when v_mismatch = '{}'::jsonb then 'done' else 'failed' end,
      'company_id', v_job.company_id,
      'counts_ok',  v_mismatch = '{}'::jsonb,
      'mismatches', v_mismatch,
      'inserted',   v_job.stats,
      'deferred',   v_job.deferred);
  end;
end;
$function$;

comment on function public.company_backup_restore_finish(uuid, uuid, boolean) is
  'قفل الاسترجاع: يرجّع قيم الأعمدة المؤجلة، يعيد حساب أرصدة العملاء، '
  'ويرجّع تريجرات الشركة، ويطابق أعداد كل جدول مع الملف.';

revoke all on function public.company_backup_restore_finish(uuid, uuid, boolean) from public, anon;
grant execute on function public.company_backup_restore_finish(uuid, uuid, boolean)
  to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- cancel: قفل استرجاع اتقطع في النص (تريجراته ترجع)
-- ---------------------------------------------------------------------------
create or replace function public.company_backup_restore_cancel(p_job_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, auth, pg_catalog
as $function$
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

  perform public.backup_restore_triggers_on();

  update public.backup_restore_jobs j
     set status = case when j.status = 'running' then 'canceled' else j.status end,
         updated_at = now()
   where j.id = p_job_id;

  return jsonb_build_object('job_id', p_job_id, 'status',
    case when v_job.status = 'running' then 'canceled' else v_job.status end);
end;
$function$;

comment on function public.company_backup_restore_cancel(uuid) is
  'إلغاء استرجاع اتقطع: يرجّع تريجرات الشركة ويقفل الـjob.';

revoke all on function public.company_backup_restore_cancel(uuid) from public, anon;
grant execute on function public.company_backup_restore_cancel(uuid)
  to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 5ب) فهرس ناقص: notification_deliveries
-- ---------------------------------------------------------------------------
do $$
begin
  if to_regclass('public.notification_deliveries') is not null then
    execute 'create index if not exists notification_deliveries_company_id_idx '
            'on public.notification_deliveries (company_id)';
  end if;
end $$;


-- ---------------------------------------------------------------------------
-- 4ب) إعادة بناء أرصدة المخزون ببيان واحد
-- ---------------------------------------------------------------------------
-- نفس حساب تريجر apply_stock_movement بالظبط (متوسط متحرك: الخروج ما
-- بيغيّرش المتوسط، والدخول بيعمل متوسط مرجّح)، لكن من غير صف-صف على الجدول:
-- الحركات بتتقرا مرتبة بـ(الفرع، الصنف، التاريخ)، والحساب في متغيرات، وصف
-- واحد لكل (فرع، صنف) في الآخر. مخازن العهدة مش داخلة (التريجر بيتخطاها).
create or replace function public.rebuild_inventory_balances(p_company_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = public, pg_catalog
as $function$
declare
  v_branch  uuid;
  v_product uuid;
  v_qty     numeric := 0;
  v_avg     numeric := 0;
  v_in_cost numeric;
  v_new_qty numeric;
  v_rec     record;
  v_rows    int := 0;
begin
  delete from public.inventory_balances where company_id = p_company_id;

  for v_rec in
    select m.branch_id, m.product_id, m.quantity, m.unit_cost
      from public.stock_movements m
      left join public.warehouses w on w.id = m.warehouse_id
     where m.company_id = p_company_id
       and coalesce(w.kind, '') <> 'rep_custody'
     order by m.branch_id, m.product_id, m.created_at nulls last, m.id
  loop
    if v_branch is distinct from v_rec.branch_id
       or v_product is distinct from v_rec.product_id then
      if v_product is not null then
        insert into public.inventory_balances
          (company_id, branch_id, product_id, quantity_on_hand, average_cost,
           last_movement_at)
        values (p_company_id, v_branch, v_product, v_qty, v_avg, now());
      end if;
      v_branch  := v_rec.branch_id;
      v_product := v_rec.product_id;
      v_qty     := 0;
      v_avg     := 0;
    end if;

    if v_rec.quantity < 0 then
      -- الخروج: المتوسط ثابت. التقريب 4 خانات زي عمود numeric(15,4) في
      -- inventory_balances — من غيره النتيجة بتفرق في آخر خانة.
      v_qty := round(v_qty + v_rec.quantity, 4);
    else
      v_in_cost := coalesce(v_rec.unit_cost, nullif(v_avg, 0), 0);
      v_new_qty := v_qty + v_rec.quantity;
      v_avg := case when v_new_qty = 0 then 0
                    else round((v_qty * v_avg + v_rec.quantity * v_in_cost)
                               / v_new_qty, 4)
               end;
      v_qty := round(v_new_qty, 4);
    end if;

    v_rows := v_rows + 1;
  end loop;

  if v_product is not null then
    insert into public.inventory_balances
      (company_id, branch_id, product_id, quantity_on_hand, average_cost,
       last_movement_at)
    values (p_company_id, v_branch, v_product, v_qty, v_avg, now());
  end if;
end;
$function$;

comment on function public.rebuild_inventory_balances(uuid) is
  'أداة فحص: بتبني أرصدة المخزون من الحركات بنفس حساب apply_stock_movement. '
  'مش جزء من الاسترجاع — الأرصدة بترجع من الملف، والدالة دي بتتقارن بيها '
  'الكميات كفحص سلامة.';

revoke all on function public.rebuild_inventory_balances(uuid) from public, anon;
grant execute on function public.rebuild_inventory_balances(uuid)
  to authenticated, service_role;


-- ---------------------------------------------------------------------------
-- 4ج) ترتيب التبعية: مرة واحدة، قبل الإدخال
-- ---------------------------------------------------------------------------
-- المسح والإدخال كانوا بيعيدوا المحاولة لحد ما يلاقوا ترتيب شغال، وده كان
-- بيكلّف عشرات الثواني في محاولات فاشلة. الترتيب هنا بيتحسب مرة واحدة من
-- شبكة المفاتيح الأجنبية (Kahn): الأب قبل الابن. الجداول اللي في دورات
-- بتتحط في الآخر وبعدها مسار التأجيل بيتعامل معاها.
create or replace function public.backup_table_order(p_tables text[])
returns text[]
language plpgsql
stable
security definer
set search_path = public, pg_catalog
as $function$
declare
  v_order text[] := array[]::text[];
  v_left  text[] := p_tables;
  v_ready text[];
  v_round int := 0;
begin
  -- مدخلات فاضية من التكرار: تكرار جدول في الترتيب معناه إدخاله مرتين.
  v_left := array(select distinct x from unnest(v_left) as x);

  while coalesce(array_length(v_left, 1), 0) > 0 and v_round < 200 loop
    v_round := v_round + 1;

    select array_agg(distinct t order by t) into v_ready
      from unnest(v_left) as t
     where not exists (
       select 1
         from pg_constraint c
        where c.contype = 'f'
          and c.conrelid::regclass::text  = t
          and c.confrelid::regclass::text = any (v_left)
          and c.confrelid::regclass::text <> t);

    exit when v_ready is null;

    v_order := v_order || v_ready;
    v_left  := array(select x from unnest(v_left) as x where x <> all (v_ready));
  end loop;

  -- الباقي في دورات: بيتحط في الآخر، ومسار التأجيل بيتعامل معاه.
  if coalesce(array_length(v_left, 1), 0) > 0 then
    v_order := v_order || v_left;
  end if;

  return v_order;
end;
$function$;

comment on function public.backup_table_order(text[]) is
  'ترتيب إدخال الجداول: الأب قبل الابن، من شبكة المفاتيح الأجنبية. جداول '
  'الدورات بترجع في آخر القايمة.';

revoke all on function public.backup_table_order(text[]) from public, anon;
grant execute on function public.backup_table_order(text[]) to authenticated, service_role;


-- ---------------------------------------------------------------------------
-- 4د) جداول الدورات: بتتعرف قبل الإدخال
-- ---------------------------------------------------------------------------
-- الجداول اللي بتفضل بعد الترتيب التوبولوجي هي اللي في دورات (أو بتشاور على
-- نفسها). دي بتدخل بمسار التأجيل من الأول بدل ما تحاول وتفشل وتتعاد.
create or replace function public.backup_cyclic_tables(p_tables text[])
returns text[]
language plpgsql
stable
security definer
set search_path = public, pg_catalog
as $function$
declare
  v_left  text[] := p_tables;
  v_ready text[];
  v_round int := 0;
begin
  v_left := array(select distinct x from unnest(v_left) as x);

  while coalesce(array_length(v_left, 1), 0) > 0 and v_round < 200 loop
    v_round := v_round + 1;

    select array_agg(distinct t) into v_ready
      from unnest(v_left) as t
     where not exists (
       select 1
         from pg_constraint c
        where c.contype = 'f'
          and c.conrelid::regclass::text  = t
          and c.confrelid::regclass::text = any (v_left)
          and c.confrelid::regclass::text <> t);

    exit when v_ready is null;
    v_left := array(select x from unnest(v_left) as x where x <> all (v_ready));
  end loop;

  -- جدول بيشاور على نفسه كمان بيتعامل كدورة: صفوفه ممكن تشاور على صفوف لاحقة
  -- في نفس البيان.
  return coalesce(v_left, array[]::text[]) || coalesce((
    select array_agg(t.table_name order by t.table_name)
      from public.backup_company_tables() t
     where t.table_name = any (p_tables)
       and exists (select 1 from pg_constraint c
                    where c.contype = 'f'
                      and c.conrelid::regclass::text = t.table_name
                      and c.confrelid::regclass::text = t.table_name)
  ), array[]::text[]);
end;
$function$;

comment on function public.backup_cyclic_tables(text[]) is
  'الجداول اللي في دورات مفاتيح أجنبية (أو بتشاور على نفسها) — بتدخل بمسار '
  'التأجيل من الأول.';

revoke all on function public.backup_cyclic_tables(text[]) from public, anon;
grant execute on function public.backup_cyclic_tables(text[]) to authenticated, service_role;


-- ---------------------------------------------------------------------------
-- 4هـ) ترتيب المسح: الأبناء قبل الآباء (من الـFK، مش عكس ترتيب الإدخال)
-- ---------------------------------------------------------------------------
-- عكس ترتيب الإدخال بيحط جداول الدورات في مكان غلط: warehouses قبل
-- stock_movements، فمسح warehouses بيعمل update على كل حركة (ON DELETE SET
-- NULL) وبياخد ثواني. الترتيب هنا: الجدول ما يتمسحش غير لما كل جدول لسه
-- بيشاور عليه يكون اتمسح. القيود الاختيارية (عمود واحد + nullable) بتتعدى
-- الأولوية دايمًا للابن: الجدول ما يتمسحش غير لما كل اللي بيشاور عليه يتمسح،
-- والقيد الاختياري بيتصفّر بس لما تكون دورة مقفولة فعلاً.
create or replace function public.backup_delete_order(p_tables text[])
returns text[]
language plpgsql
stable
security definer
set search_path = public, pg_catalog
as $function$
declare
  v_left  text[] := array(select distinct x from unnest(coalesce(p_tables, array[]::text[])) x);
  v_out   text[] := array[]::text[];
  v_ready text[];
  v_pick  text;
  v_round int := 0;
begin
  while coalesce(array_length(v_left, 1), 0) > 0 and v_round < 200 loop
    v_round := v_round + 1;

    -- جاهز للمسح: مفيش جدول فاضل بيشاور عليه بقيد مش قابل للكسر.
    select array_agg(t order by t) into v_ready
      from unnest(v_left) t
     where not exists (
       select 1
         from pg_constraint c
         join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
        where c.contype = 'f'
          and c.confrelid = ('public.' || t)::regclass
          and c.conrelid::regclass::text = any (v_left)
          and c.conrelid::regclass::text <> t);

    if coalesce(array_length(v_ready, 1), 0) = 0 then
      -- دورة مقفولة: بنكسرها بأول جدول، وقيده الاختياري بيتصفّر وقت المسح.
      select t into v_pick from unnest(v_left) t order by t limit 1;
      v_ready := array[v_pick];
    end if;

    v_out := v_out || v_ready;
    v_left := array(select x from unnest(v_left) x where not (x = any (v_ready)));
  end loop;

  return v_out;
end;
$function$;

comment on function public.backup_delete_order(text[]) is
  'ترتيب مسح بيانات الشركة: الأبناء قبل الآباء، محسوب من المفاتيح الأجنبية. '
  'بيمنع مسح جدول أب قبل ابنه فيتولّد update ضخم على صفوف الابن.';

revoke all on function public.backup_delete_order(text[]) from public, anon;
grant execute on function public.backup_delete_order(text[]) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 5) تحقق
-- ---------------------------------------------------------------------------
-- كل دالة لازم تكون موجودة بالتوقيع اللي الملف بيستخدمه، وصلاحياتها متظبطة.
-- أي عدم تطابق بيوقف التنفيذ هنا بدل ما يظهر على الإنتاج.
do $$
declare
  v_n     int;
  v_src   int;
  v_missing text[] := array[]::text[];
  v_fn    record;
begin
  -- (أ) وجود كل دالة بالتوقيع الصح
  for v_fn in
    select * from (values
      ('public.backup_company_tables()'),
      ('public.company_backup_plan(uuid)'),
      ('public.company_backup_export(uuid,text[],integer,integer)'),
      ('public.company_backup_restore_preview(uuid,jsonb)'),
      ('public.company_backup_restore(uuid,jsonb,boolean)'),
      ('public.company_backup_restore_begin(uuid,jsonb,boolean)'),
      ('public.company_backup_restore_chunk(uuid,jsonb,uuid,integer,integer,boolean)'),
      ('public.company_backup_restore_delete_chunk(uuid,text[],uuid,boolean)'),
      ('public.company_backup_restore_finish(uuid,uuid,boolean)'),
      ('public.company_backup_restore_cancel(uuid)'),
      ('public.backup_restore_triggers_on()'),
      ('public.rebuild_inventory_balances(uuid)'),
      ('public.backup_table_order(text[])'),
      ('public.backup_cyclic_tables(text[])'),
      ('public.backup_delete_order(text[])')
    ) as f(sig)
  loop
    if to_regprocedure(v_fn.sig) is null then
      v_missing := v_missing || v_fn.sig;
    end if;
  end loop;

  if array_length(v_missing, 1) > 0 then
    raise exception 'دوال ناقصة أو بتوقيع مختلف: %',
      array_to_string(v_missing, ', ');
  end if;

  -- (ب) مفيش نسخة قديمة من التصدير بالتوقيع القديم
  if to_regprocedure('public.company_backup_export(uuid)') is not null
     or to_regprocedure('public.company_backup_export(uuid,text[])') is not null then
    raise exception 'لسه فيه نسخة قديمة من company_backup_export';
  end if;

  -- (ج) الصلاحيات
  if has_function_privilege('anon',
       'public.company_backup_restore(uuid,jsonb,boolean)', 'execute') then
    raise exception 'anon يقدر ينفّذ company_backup_restore';
  end if;
  if has_function_privilege('anon',
       'public.company_backup_export(uuid,text[],integer,integer)', 'execute') then
    raise exception 'anon يقدر ينفّذ company_backup_export';
  end if;
  if has_function_privilege('anon',
       'public.company_backup_plan(uuid)', 'execute') then
    raise exception 'anon يقدر ينفّذ company_backup_plan';
  end if;
  if has_function_privilege('anon',
       'public.company_backup_restore_begin(uuid,jsonb,boolean)', 'execute')
     or has_function_privilege('anon',
       'public.company_backup_restore_chunk(uuid,jsonb,uuid,integer,integer,boolean)', 'execute')
     or has_function_privilege('anon',
       'public.company_backup_restore_delete_chunk(uuid,text[],uuid,boolean)', 'execute')
     or has_function_privilege('anon',
       'public.company_backup_restore_finish(uuid,uuid,boolean)', 'execute')
     or has_function_privilege('anon',
       'public.company_backup_restore_cancel(uuid)', 'execute') then
    raise exception 'anon يقدر ينفّذ دوال الاسترجاع على مراحل';
  end if;
  if not has_function_privilege('authenticated',
       'public.company_backup_export(uuid,text[],integer,integer)', 'execute') then
    raise exception 'authenticated مش قادر ينفّذ company_backup_export';
  end if;

  -- (د) التغطية
  select count(*) into v_src from public.backup_company_tables() where role = 'source';
  if v_src < 40 then
    raise exception 'التغطية شكلها ناقصة: % جدول بس', v_src;
  end if;

  select count(*) into v_n from public.backup_company_tables() where role = 'tenant';
  if v_n <> 1 then
    raise exception 'صف الشركة لازم يكون واحد في التغطية، لقيت %', v_n;
  end if;

  -- (هـ) كل الدوال اللي بتاخد set_config لازم تكون volatile
  for v_fn in
    select p.proname, p.provolatile
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and p.proname in ('company_backup_export', 'company_backup_plan',
                         'company_backup_restore', 'company_backup_restore_preview')
  loop
    if v_fn.provolatile <> 'v' then
      raise exception 'الدالة % مش volatile', v_fn.proname;
    end if;
  end loop;

  -- (و) الاسترجاع بيوقف triggers، فالدور لازم يكون مالك الجداول
  select count(*) into v_n
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public'
     and c.relkind = 'r'
     and c.relowner <> current_user::regrole
     and exists (select 1 from pg_attribute a
                  where a.attrelid = c.oid and a.attname = 'company_id'
                    and a.attnum > 0 and not a.attisdropped);
  if v_n > 0 then
    raise exception 'فيه % جدول شركة مش مملوك للدور اللي بينفّذ الملف: الاسترجاع مش هيقدر يوقف الـtriggers', v_n;
  end if;

  raise notice 'backup coverage ready: % source tables', v_src;
end $$;

notify pgrst, 'reload schema';

commit;
