-- 202612150116_gl_purchase_return_trigger_from_row_state.sql
--
-- بلاغ DevOps 2026-12-15: `create_purchase_return` بتدخل الرأس `confirmed`
-- والإجمالي صفر، فتريجر `gl_purchase_returns_post` (after insert or update)
-- بيرحّل فورًا ببنود فاضية وقيمة صفر، وتحديث الإجمالي بعدها مش بيعيد الترحيل.
--
-- المحاولات اللي اتلغت قبل كده:
--   * 114: الرأس `draft` — مرفوضة، قيد `purchase_returns_status_valid` بيسمح
--     بـconfirmed وcancelled بس.
--   * 115: علامة في إعداد الجلسة — مرفوضة، أي مستخدم authenticated عنده كتابة
--     على الجدول يقدر يفعّلها ويتخطى الترحيل والعكس.
--
-- الحل هنا: **مفيش أي تغيير في `create_purchase_return` ولا في الجداول.**
-- التريجر بقى يقرر من حالة الصف، وعلى الانتقالات بس:
--
--   إدخال (INSERT):
--     * confirmed و total > 0 ومفيش قيد للمصدر → رحّل.
--     * غير كده → مفيش حاجة.
--
--   تحديث (UPDATE):
--     * confirmed و total > 0 ومفيش قيد، وواحد من الاتنين:
--         - الحالة القديمة مش confirmed، أو
--         - الإجمالي القديم أصغر من أو يساوي صفر والإجمالي الجديد موجب
--       → رحّل.
--     * confirmed → cancelled والقيد موجود → اعكس.
--     * أي حاجة تانية → مفيش حاجة.
--
-- شرط الانتقال مش زيادة: تحديث ملاحظات مرتجع قديم مؤكد مالوش أي أثر محاسبي،
-- وما ينفعش يبقى هو اللي بيرحّل قيد متأخر. ونفس الشيء في العكس: عكس القيد
-- بيسيب القيد الأصلي موجود، فـ«القيد موجود» لوحده كان هيعكس مرتين.
--
-- السيناريو اللي بيغطيه: الإدخال confirmed بإجمالي 0 → التريجر بيتخطى، البنود
-- بتتكتب، تحديث الإجمالي (0 → موجب) هو اللي بيشغّل الترحيل بالقيد الكامل.
--
-- الجسم منقول حرفيًا من 140101 مع تغيير منطق القرار بس، وبلوك حراسة بيرفض
-- التنفيذ لو النسخة اللايف مختلفة.
-- ============================================================================

begin;

do $$
declare
  v_def text;
begin
  select pg_get_functiondef('public.gl_trigger_purchase_return()'::regprocedure) into v_def;
  if v_def is null
     or position('gl_post_purchase_return' in v_def) = 0
     or position('gl_reverse_source' in v_def) = 0 then
    raise exception
      'gl_trigger_purchase_return has a definition this migration was not built on.';
  end if;

  -- القيد لازم يسمح بالحالتين اللي المنطق بيعتمد عليهم.
  select pg_get_constraintdef(oid) into v_def
    from pg_constraint
   where conname = 'purchase_returns_status_valid'
     and conrelid = 'public.purchase_returns'::regclass;
  if v_def is null or position('confirmed' in v_def) = 0 then
    raise exception 'purchase_returns_status_valid مش زي ما المنطق متوقع: %', v_def;
  end if;

  -- التريجر لازم يشتغل على التحديث كمان، وإلا فرع الانتقال ما بيتنفذش أبدًا
  -- والترحيل يفضل على الإدخال بإجمالي صفر — نفس الباج بالظبط.
  select pg_get_triggerdef(t.oid) into v_def
    from pg_trigger t
   where t.tgrelid = 'public.purchase_returns'::regclass
     and t.tgname = 'gl_purchase_returns_post'
     and not t.tgisinternal;
  if v_def is null then
    raise exception 'تريجر gl_purchase_returns_post مش موجود على purchase_returns.';
  end if;
  if position('INSERT' in upper(v_def)) = 0 or position('UPDATE' in upper(v_def)) = 0 then
    raise exception 'gl_purchase_returns_post مش شغال على INSERT و UPDATE الاتنين: %', v_def;
  end if;
end $$;

create or replace function public.gl_trigger_purchase_return()
returns trigger
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_posted   boolean;
  v_is_new   boolean := tg_op = 'INSERT';
  v_post_now boolean;
begin
  begin
    -- القرار من حالة الصف نفسه، مش من إعداد جلسة: أي مستخدم authenticated
    -- يقدر يظبط إعداد جلسة، فما ينفعش يبقى الإعداد حارس للترحيل.
    select exists (
      select 1
        from public.gl_journal_entries je
       where je.company_id = new.company_id
         and je.source_type = 'purchase_return'
         and je.source_id = new.id
    ) into v_posted;

    if v_is_new then
      -- الإدخال: بس لو الرأس داخل جاهز (confirmed بإجمالي موجب).
      v_post_now := new.status = 'confirmed' and coalesce(new.total, 0) > 0;
    else
      -- التحديث: لازم يكون انتقال فعلي، مش مجرد تعديل على صف مؤكد قديم.
      v_post_now := new.status = 'confirmed'
                    and coalesce(new.total, 0) > 0
                    and (
                      old.status is distinct from 'confirmed'
                      or (coalesce(old.total, 0) <= 0 and new.total > 0)
                    );
    end if;

    if v_post_now and not v_posted then
      perform public.gl_post_purchase_return(new.id);

    elsif not v_is_new
          and new.status = 'cancelled'
          and old.status is distinct from 'cancelled'
          and v_posted then
      -- عكس القيد بيسيب القيد الأصلي، فشرط الانتقال هو اللي بيمنع العكس
      -- المكرر لو الصف الملغي اتحدّث تاني.
      perform public.gl_reverse_source(new.company_id, 'purchase_return', new.id);
    end if;

  exception when others then
    perform public.gl_record_error(new.company_id, 'purchase_return', new.id, sqlerrm);
  end;
  return null;
end;
$function$;
-- ============================================================================
-- تحقق فعلي قبل الـCOMMIT: على البيانات الموجودة دلوقتي
--   1) مفيش مصدر مرتجع له أكتر من قيد واحد.
--   2) كل قيد مرتجع متوازن (مدين = دائن).
-- لو أي واحد فيهم مرفوض، الميجريشن بيرجع بلا تنفيذ.
-- ============================================================================
do $$
declare
  v_dup   integer;
  v_unbal integer;
  v_zeros integer;
begin
  select count(*) into v_dup
    from (
      select je.company_id, je.source_id
        from public.gl_journal_entries je
       where je.source_type = 'purchase_return'
         and je.source_id is not null
       group by je.company_id, je.source_id
      having count(*) > 1
    ) d;

  if v_dup > 0 then
    raise exception
      'فيه % مصدر مرتجع بأكتر من قيد — التريجر الجديد ما بيعالجش تكرار موجود.', v_dup;
  end if;

  select count(*) into v_unbal
    from (
      select je.id
        from public.gl_journal_entries je
        join public.gl_journal_lines l on l.entry_id = je.id
       where je.source_type = 'purchase_return'
       group by je.id
      having sum(l.debit) <> sum(l.credit)
    ) u;

  if v_unbal > 0 then
    raise exception 'فيه % قيد مرتجع مش متوازن قبل التنفيذ.', v_unbal;
  end if;

  -- القيود الصفرية الموجودة من الباج القديم: بنبلّغ عنها، وما بنمسحهاش من هنا.
  select count(*) into v_zeros
    from (
      select je.id
        from public.gl_journal_entries je
        left join public.gl_journal_lines l on l.entry_id = je.id
       where je.source_type = 'purchase_return'
       group by je.id
      having coalesce(sum(l.debit), 0) = 0
    ) z;

  raise notice
    'تحقق قبل COMMIT: 0 تكرار، 0 قيد مش متوازن، و% قيد مرتجع بقيمة صفر (من الباج القديم — محتاج قرار منفصل).',
    v_zeros;
end $$;

commit;

-- ============================================================================
-- تحقق بعد التنفيذ:
--   select position('v_post_now' in pg_get_functiondef(
--            'public.gl_trigger_purchase_return()'::regprocedure)) > 0 as row_state_logic,
--          position('tg_op = ''INSERT''' in pg_get_functiondef(
--            'public.gl_trigger_purchase_return()'::regprocedure)) > 0 as splits_insert_update;
--   -- المتوقع: true, true
-- ============================================================================
