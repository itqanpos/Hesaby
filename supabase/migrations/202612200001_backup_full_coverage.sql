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
--      وinventory_balances مشتق بيتبني مش بيتنسخ، وcompanies بيتصدّر منه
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
--   * inventory_balances: مشتق من stock_movements، بيتبني من جديد.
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
     and c.relname <> 'inventory_balances'
     -- جداول نسخ يدوية اتعملت مرة ومش بيانات شركة
     and c.relname !~ '_backup_[0-9]{8}$'
     -- telemetry: مش بيانات شركة، وبتكبّر الملف من غير فايدة
     and c.relname not in ('perf_samples', 'error_samples', 'error_groups',
                           'push_dispatch_log')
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

  -- مستبعد بمبرر: telemetry
  select v.t, 'excluded', null, null, null, null, v.why
    from (values
      ('perf_samples',      'قياسات أداء، مش بيانات شركة'),
      ('error_samples',     'عينات أخطاء، مش بيانات شركة'),
      ('error_groups',      'تجميع أخطاء، مش بيانات شركة'),
      ('push_dispatch_log', 'سجل إرسال إشعارات، مش بيانات شركة')
    ) as v(t, why)
   where to_regclass('public.' || v.t) is not null

  union all

  -- مشتق: بيتبني من الحركات
  select 'inventory_balances', 'derived', 'company_id', null, null, null,
         'بيتبني من stock_movements، مش بيتنسخ'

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
  v_order    text;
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
      v_order := case when exists (
        select 1 from pg_attribute a
         where a.attrelid = ('public.' || v_rec.table_name)::regclass
           and a.attname = 'id' and a.attnum > 0 and not a.attisdropped)
        then 'id' else 'ctid' end;

      v_parts := v_parts || format(
        'select %L as k, coalesce((select jsonb_agg(to_jsonb(x)) from '
        '(select * from public.%I t where t.company_id = $1 '
        'order by %s limit %s offset %s) x), ''[]''::jsonb) as v',
        v_rec.table_name, v_rec.table_name, v_order, p_limit, p_offset);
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

  -- الجداول بتتقرا من الملف نفسه (مفاتيح tables)، مش من الـmanifest: ملفات
  -- كتير اتكتبت من التطبيق والـmanifest بتاعها مش فيه قايمة جداول، وكانت
  -- بتتقري كأنها فاضية وكل الجداول تطلع ناقصة.
  v_file_tabs := coalesce(
    (select jsonb_agg(k order by k)
       from jsonb_object_keys(coalesce(p_payload -> 'tables', '{}'::jsonb)) k),
    '[]'::jsonb);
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
    'أرصدة المخزون هتتبني من حركات المخزون، وأرصدة العملاء هتتحسب من المستندات.'::text);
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
    'rebuilds',       jsonb_build_array('inventory_balances', 'customers.balance'),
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
create or replace function public.company_backup_restore(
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
  v_rec      record;
  v_edge     record;
  v_missing  text[] := array[]::text[];
  v_extra    text[] := array[]::text[];
  v_tables   text[] := array[]::text[];
  v_left     text[] := array[]::text[];
  v_pass     text[] := array[]::text[];
  v_disabled text[] := array[]::text[];
  v_deferred text[] := array[]::text[];
  v_t        text;
  v_col      text;
  v_cols     text;
  v_progress boolean;
  v_broke    boolean;
  v_guard    int := 0;
  v_defer    jsonb  := '{}'::jsonb;
  v_count    int;
  v_inserted jsonb  := '{}'::jsonb;
  v_file_co  text;
  v_profile  jsonb;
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

  select coalesce(array_agg(t.table_name order by t.table_name), array[]::text[])
    into v_tables
    from public.backup_company_tables() t where t.role in ('source', 'indirect');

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

  -- (ب) الإدخال: الأساسيات قبل المستندات، وحركات المخزون آخر حاجة.
  v_left := array_remove(v_tables, 'stock_movements');
  v_guard := 0;
  while coalesce(array_length(v_left, 1), 0) > 0 loop
    v_guard := v_guard + 1;
    if v_guard > 200 then
      raise exception 'الإدخال مش بيتقدم بعد 200 دورة. الجداول الفاضلة: %',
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
             coalesce(p_payload -> 'tables' -> v_t -> 0, '{}'::jsonb)))
         and not (a.attname = any (v_deferred));

      begin
        if v_cols is null then
          v_left := array_remove(v_left, v_t);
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
        v_left := array_remove(v_left, v_t);
        v_progress := true;
      exception when integrity_constraint_violation then
        -- الأب لسه ما دخلش، أو قيد بيمنع الصف زي ما هو. الجدول بيتأجل.
        null;
      end;
    end loop;

    exit when coalesce(array_length(v_left, 1), 0) = 0;

    if not v_progress then
      -- دورة في الإدخال: بنأجّل عمود اختياري (nullable) ونحدّثه بعدين.
      select c.conrelid::regclass::text as child, a.attname as col
        into v_edge
        from pg_constraint c
        join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
        join pg_type ty on ty.oid = a.atttypid
       where c.contype = 'f'
         and array_length(c.conkey, 1) = 1
         and not a.attnotnull
         and ty.typname = 'uuid'
         and c.conrelid::regclass::text = any (v_left)
         and c.confrelid::regclass::text = any (v_left)
         and not (coalesce(v_defer -> c.conrelid::regclass::text,
                           '[]'::jsonb) ? a.attname)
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

      -- الجدول الواحد ممكن يحتاج أكتر من عمود مؤجّل (الدورة الثلاثية
      -- warehouses ↔ sales_reps ↔ treasuries)، فبنجمع على المصفوفة.
      v_defer := jsonb_set(
        v_defer,
        array[v_edge.child],
        coalesce(v_defer -> v_edge.child, '[]'::jsonb) || to_jsonb(v_edge.col));
    end if;
  end loop;

  -- الأعمدة اللي اتأجلت بترجع لقيمها من الملف.
  for v_rec in select key as tbl, value as cols from jsonb_each(v_defer) loop
    for v_col in select jsonb_array_elements_text(v_rec.cols) loop
      execute format(
        'update public.%I t set %I = (r ->> %L)::uuid '
        'from jsonb_array_elements($1) r '
        'where t.id = (r ->> ''id'')::uuid',
        v_rec.tbl, v_col, v_col)
        using coalesce(p_payload -> 'tables' -> v_rec.tbl, '[]'::jsonb);
    end loop;
  end loop;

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

  -- (ج) الـtriggers ترجع.
  foreach v_t in array v_disabled loop
    execute format('alter table public.%I enable trigger user', v_t);
  end loop;
  if to_regclass('public.inventory_balances') is not null then
    execute 'alter table public.inventory_balances enable trigger user';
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

    if exists (select 1 from pg_trigger
                where tgname = 'notify_stock_threshold'
                  and tgrelid = 'public.inventory_balances'::regclass
                  and not tgisinternal) then
      execute 'alter table public.inventory_balances disable trigger notify_stock_threshold';
    end if;

    execute format(
      'insert into public.stock_movements (%s) select %s from '
      'jsonb_populate_recordset(null::public.stock_movements, $1) '
      'order by created_at nulls last',
      v_cols, v_cols)
      using coalesce(p_payload -> 'tables' -> 'stock_movements', '[]'::jsonb);
    get diagnostics v_count = row_count;
    v_inserted := v_inserted || jsonb_build_object('stock_movements', v_count);

    if exists (select 1 from pg_trigger
                where tgname = 'notify_stock_threshold'
                  and tgrelid = 'public.inventory_balances'::regclass
                  and not tgisinternal) then
      execute 'alter table public.inventory_balances enable trigger notify_stock_threshold';
    end if;
  end if;

  -- (هـ) أرصدة العملاء من المستندات، مش من العمود المنسوخ.
  update public.customers c
     set balance = public.customer_balance_expected(c.id)
   where c.company_id = p_company_id;

  return jsonb_build_object(
    'company_id', p_company_id,
    'inserted',   v_inserted,
    'deferred_columns', v_defer,
    'extra_tables_in_file', to_jsonb(v_extra));
end;
$function$;

comment on function public.company_backup_restore(uuid, jsonb) is
  'استرجاع نسخة كاملة على نفس الشركة، في معاملة واحدة. المالك بس. بترفض لو '
  'الملف ناقص جدول. triggers المستخدم بتتوقف على كل الجداول، والمسح والإدخال '
  'بيمشوا بترتيب التبعية من شبكة المفاتيح الأجنبية، والدورات بتتفك بعمود '
  'اختياري بيتحدّث بعدين. بعدها الأرصدة بتتبني من الحركات والمستندات.';

revoke all on function public.company_backup_restore(uuid, jsonb) from public, anon;
grant execute on function public.company_backup_restore(uuid, jsonb)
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
      ('public.company_backup_restore(uuid,jsonb)')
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
       'public.company_backup_restore(uuid,jsonb)', 'execute') then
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
