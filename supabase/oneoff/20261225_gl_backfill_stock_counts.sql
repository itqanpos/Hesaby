-- ============================================================================
-- 20261225_gl_backfill_stock_counts.sql  —  باكتفيل ترحيل الجرد (202612253600)
--
-- التريجر بيرحّل الجرد **وقت التأكيد**. أي جلسة اتأكدت قبل الميجريشن مالهاش
-- قيد، وده حال كل الشركات اللي اشتغلت قبل النهاردة — ومنهم `ef44acdd`.
-- السكربت ده بيرحّل الجلسات المؤكدة اللي مالهاش قيد، **بالترتيب**، فالأقدم
-- بتتحسب افتتاحي (3101) والباقي تسويات (1302).
--
-- التشغيل (dry-run الأول — مفيش أي كتابة):
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -v company_id=<uuid> \
--        -v apply=false -f 20261225_gl_backfill_stock_counts.sql
-- وبعد المراجعة:
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -v company_id=<uuid> \
--        -v apply=true -f 20261225_gl_backfill_stock_counts.sql
--
-- في الـdry-run كله بيترجع بـrollback، فمفيش أثر حتى لو apply غلط.
-- ============================================================================

\set ON_ERROR_STOP on
\pset pager off

\if :{?company_id}
\else
  \set company_id ef44acdd-12f7-42e0-b62b-e4669c691497
\endif
\if :{?apply}
\else
  \set apply false
\endif

begin;

select set_config('backfill.company_id', :'company_id', true);
select set_config('backfill.apply', :'apply', true);

\echo '=== معاينة: كل جلسات الجرد المؤكدة وقيمتها وحالة القيد ==='
select s.id,
       coalesce(s.confirmed_at, s.created_at) as confirmed_at,
       (select coalesce(sum(case when sm.quantity > 0
                                 then sm.quantity * coalesce(sm.unit_cost, 0)
                                 else 0 end), 0)
          from public.stock_movements sm
         where sm.reference_type = 'stock_count' and sm.reference_id = s.id) as value_in,
       (select coalesce(sum(case when sm.quantity < 0
                                 then -sm.quantity * coalesce(sm.unit_cost, 0)
                                 else 0 end), 0)
          from public.stock_movements sm
         where sm.reference_type = 'stock_count' and sm.reference_id = s.id) as value_out,
       exists (select 1 from public.gl_journal_entries e
                where e.company_id = s.company_id
                  and e.source_type = 'stock_adjustment'
                  and e.source_id = s.id
                  and e.reversal_of is null
                  and e.reversed_by is null) as has_entry
  from public.stock_count_sessions s
 where s.company_id = current_setting('backfill.company_id')::uuid
   and s.status = 'confirmed'
 order by coalesce(s.confirmed_at, s.created_at), s.id;

\echo '=== الترحيل ==='
do $$
declare
  v_company uuid := current_setting('backfill.company_id')::uuid;
  v_apply   boolean := current_setting('backfill.apply')::boolean;
  v_row     record;
  v_entry   uuid;
  v_done    int := 0;
  v_skip    int := 0;
begin
  for v_row in
    select s.id, coalesce(s.confirmed_at, s.created_at) as at
      from public.stock_count_sessions s
     where s.company_id = v_company
       and s.status = 'confirmed'
       and not exists (
         select 1 from public.gl_journal_entries e
          where e.company_id = s.company_id
            and e.source_type = 'stock_adjustment'
            and e.source_id = s.id
            and e.reversal_of is null
            and e.reversed_by is null
       )
     order by coalesce(s.confirmed_at, s.created_at), s.id
  loop
    if v_apply then
      v_entry := public.gl_post_stock_count(v_row.id);
      if v_entry is null then
        v_skip := v_skip + 1;
        raise notice 'اتخطت % (مفيش فرق أو مفيش دليل حسابات)', v_row.id;
      else
        v_done := v_done + 1;
        raise notice 'اترحّلت % → القيد %', v_row.id, v_entry;
      end if;
    else
      raise notice 'dry-run: هترحّل الجلسة % (%)', v_row.id, v_row.at;
    end if;
  end loop;

  if v_apply then
    raise notice 'خلص: % قيد اتعمل، % اتخطت', v_done, v_skip;
  else
    raise notice 'dry-run خلص — مفيش أي كتابة';
  end if;
end;
$$;

\if :apply
commit;
\else
rollback;
\endif
