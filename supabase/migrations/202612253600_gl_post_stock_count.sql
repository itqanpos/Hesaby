-- ============================================================================
-- 202612253600_gl_post_stock_count.sql
--
-- **عيب حقيقي (المحاسب، ٢٥ ديسمبر):** الجرد بيتأكد، وحركات المخزون بتتكتب،
-- ومفيش أي قيد بيتعمل. الشركة الجديدة طلعت بـ1301 دائن 200 والمخزون في
-- الميزانية سالب ورأس المال صفر — يعني رصيد المخزون الافتتاحي مش موجود في
-- الدفاتر أصلًا.
--
-- القيد:
--   * **الجرد الافتتاحي** (أول جرد مؤكد للشركة):
--       Dr 1301 المخزون / Cr 3101 رأس المال   (الوارد)
--       Dr 3101 / Cr 1301                     (الصادر)
--   * **أي جرد بعده** (تسوية): الطرف المقابل 1302 فروق الجرد.
--
-- التقييم من `stock_movements` بتاعة الجلسة نفسها: `quantity × unit_cost`.
-- التكلفة بقت موجودة على الحركة من 202612253400، فمفيش تقدير ولا صفر بالغلط.
--
-- التعريف المستخدم لـ«افتتاحي»: أقدم جلسة جرد مؤكدة للشركة (بالـconfirmed_at).
-- الشرط مكتوب في مكان واحد (`v_is_opening`) عشان يتغيّر لو محمد عايز تعريف
-- تاني، ومكتوب بشكل يشتغل في التأكيد العادي وفي الباكتفيل زي بعض.
--
-- التريجر بيشتغل على تحويل الحالة لـ`confirmed` — بعد ما الحركات اتكتبت،
-- وقبل ما أي حد يقرا الجلسة كمعتمدة.
-- ============================================================================

begin;

create or replace function public.gl_post_stock_count(p_session_id uuid)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_session   public.stock_count_sessions%rowtype;
  v_in        numeric(15,4) := 0;
  v_out       numeric(15,4) := 0;
  v_counter   text;
  v_is_opening boolean;
  v_lines     jsonb;
begin
  select * into v_session
    from public.stock_count_sessions
   where id = p_session_id;

  if v_session.id is null then
    return null;
  end if;
  if v_session.status <> 'confirmed' then
    return null;
  end if;
  if not public.gl_ready(v_session.company_id) then
    return null;
  end if;

  select
    coalesce(sum(case when sm.quantity > 0
                      then sm.quantity * coalesce(sm.unit_cost, 0) else 0 end), 0),
    coalesce(sum(case when sm.quantity < 0
                      then -sm.quantity * coalesce(sm.unit_cost, 0) else 0 end), 0)
    into v_in, v_out
    from public.stock_movements sm
   where sm.company_id = v_session.company_id
     and sm.reference_type = 'stock_count'
     and sm.reference_id = p_session_id;

  if v_in <= 0 and v_out <= 0 then
    return null;  -- جرد مفيش فيه فرق: مفيش قيد
  end if;

  -- الافتتاحي: **أقدم** جلسة جرد مؤكدة للشركة (بالـconfirmed_at).
  -- الشرط مش «مفيش جلسة تانية مؤكدة»، لأن ده بيبوظ في الباكتفيل: كل الجلسات
  -- بتبقى مؤكدة ساعتها، فمفيش واحدة هتتحسب افتتاحية. الأقدم واحدة بس،
  -- وده نفس النتيجة وقت التأكيد العادي.
  select v_session.id = (
    select s2.id
      from public.stock_count_sessions s2
     where s2.company_id = v_session.company_id
       and s2.status = 'confirmed'
     order by coalesce(s2.confirmed_at, s2.created_at), s2.id
     limit 1
  ) into v_is_opening;

  v_counter := case when v_is_opening then '3101' else '1302' end;

  v_lines := '[]'::jsonb;
  if v_in > 0 then
    v_lines := v_lines || jsonb_build_array(
      jsonb_build_object('account', '1301', 'debit', v_in, 'credit', 0,
                         'memo', 'جرد: زيادة مخزون'),
      jsonb_build_object('account', v_counter, 'debit', 0, 'credit', v_in)
    );
  end if;
  if v_out > 0 then
    v_lines := v_lines || jsonb_build_array(
      jsonb_build_object('account', v_counter, 'debit', v_out, 'credit', 0,
                         'memo', 'جرد: عجز مخزون'),
      jsonb_build_object('account', '1301', 'debit', 0, 'credit', v_out)
    );
  end if;

  return public._gl_post_entry_core(
    v_session.company_id,
    coalesce(v_session.confirmed_at, now()),
    'stock_adjustment',
    p_session_id,
    v_lines,
    case when v_is_opening
         then 'الجرد الافتتاحي للمخزون'
         else 'تسوية جرد المخزون' end,
    null
  );
end;
$function$;

comment on function public.gl_post_stock_count(uuid) is
  'بترحّل قيمة فرق الجرد: أول جرد للشركة مقابل 3101 رأس المال، وأي جرد بعده مقابل 1302 فروق الجرد. التقييم من stock_movements (quantity × unit_cost).';

create or replace function public.trg_gl_stock_count()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  begin
    perform public.gl_post_stock_count(new.id);
  exception when others then
    perform public.gl_record_error(new.company_id, 'stock_adjustment', new.id, sqlerrm);
  end;
  return null;
end;
$function$;

drop trigger if exists trg_gl_stock_count on public.stock_count_sessions;
create trigger trg_gl_stock_count
  after update on public.stock_count_sessions
  for each row
  when (new.status = 'confirmed' and old.status is distinct from 'confirmed')
  execute function public.trg_gl_stock_count();

commit;
