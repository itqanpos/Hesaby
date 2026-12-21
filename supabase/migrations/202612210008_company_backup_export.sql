-- 202612210008_company_backup_export.sql
-- ٢ توقيعها اتغيّر — company_backup_export(p_company_id uuid, p_tables text[], p_offset integer, p_limit integer)
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

-- التوقيع القديم اللي في الريبو مش موجود على الحي. لازم يتشال الأول،
-- وإلا هيفضل overload قديم شغال جنب الجديد.
drop function if exists public.company_backup_export(p_company_id uuid, p_tables text[] DEFAULT NULL::text[], p_offset integer DEFAULT 0, p_limit integer DEFAULT NULL::integer);

CREATE OR REPLACE FUNCTION public.company_backup_export(p_company_id uuid, p_tables text[] DEFAULT NULL::text[], p_offset integer DEFAULT 0, p_limit integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_catalog'
AS $function$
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

-- الصلاحيات زي ما هي على الحي بالظبط: صاحب الدالة + authenticated + service_role.
-- مفيش anon ومفيش public (اتأكدت من proacl على الحي).
revoke all on function public.company_backup_export(uuid, text[], integer, integer) from public, anon;
grant execute on function public.company_backup_export(uuid, text[], integer, integer) to authenticated, service_role;

-- md5(prosrc) على الحي: 5b4475957d972b71ac24f7aecaa863ac
