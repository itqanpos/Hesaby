-- 202612130065_sales_fill_rep_id_on_insert.sql
--
-- المشكلة: البيع من تطبيق المندوب بيسجّل الفاتورة من غير sales_rep_id،
-- فتريجر حركة المخزون (aa_stock_movements_fill_warehouse) بيقرا
-- sales.sales_rep_id **باستعلام** وقت إدخال الحركة، ويلاقيه فاضي، فيخصم من
-- مخزن الفرع بدل عهدة المندوب. الدليل: فواتير علي 0140 و0141 نقّصت المخزن
-- الرئيسي، وعهدته زي ما هي.
--
-- ليه تريجر مش تعديل جسم create_offline_sale؟
--   * create_offline_sale و create_rep_sale مش موجودين في المستودع، فمفيش نسخة
--     موثوقة نعدّل عليها. إعادة كتابة دالة بيع مش شايفها مخاطرة على البيع نفسه.
--   * التريجر بيغطي كل المسارات اللي بتعمل INSERT أو UPDATE على sales.
--   * الاسم بيبدأ بـ`aa_` عن قصد: التريجرات من نفس النوع بتشتغل بالترتيب
--     الأبجدي، فلازم يسبق assign_sale_invoice_number_on_confirm و
--     trg_sales_guard_insert عشان الصف يدخل بالمندوب قبل أي منطق تاني.
--   * بما إنه BEFORE، والحركة بتتكتب في تريجر AFTER (بيقرا الصف باستعلام)،
--     فالصف بيكون متسجل بالمندوب قبل الحركة بضمانة الترتيب.
--
-- BEFORE INSERT بس: create_offline_sale بتعمل INSERT للـdraft وبعدها UPDATE
-- للحالة، فالصف بيدخل بالمندوب خلاص والـUPDATE مش محتاج يلمسه. وملء الصفوف
-- القديمة عند أي تعديل نسبة غلط بلا مقابل.
--
-- اللي مش بيتعمل هنا: مفيش أي تصحيح لبيانات قديمة. الفواتير اللي اتحسبت على
-- مخزن الفرع غلط محتاجة قرار من صاحب الشركة وتصحيح أرصدة منفصل.

begin;

create or replace function public.sales_fill_rep_id()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  if new.sales_rep_id is null then
    new.sales_rep_id := public.current_sales_rep_id(new.company_id);
  end if;
  return new;
end;
$function$;

drop trigger if exists aa_sales_fill_rep_id on public.sales;
create trigger aa_sales_fill_rep_id
  before insert on public.sales
  for each row
  execute function public.sales_fill_rep_id();

-- تحقق 1: التريجر موجود، BEFORE، وبيشتغل على INSERT بس.
do $$
declare
  v_type int;
begin
  select t.tgtype::int into v_type
  from pg_trigger t
  join pg_class c on c.oid = t.tgrelid
  join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public'
    and c.relname = 'sales'
    and t.tgname = 'aa_sales_fill_rep_id'
    and not t.tgisinternal;

  if v_type is null then
    raise exception 'trigger aa_sales_fill_rep_id is missing on public.sales';
  end if;

  -- 2 = BEFORE, 4 = INSERT, 16 = UPDATE
  if (v_type & 2) <> 2 then
    raise exception 'aa_sales_fill_rep_id is not BEFORE (tgtype=%)', v_type;
  end if;
  if (v_type & 4) <> 4 then
    raise exception 'aa_sales_fill_rep_id does not fire on INSERT (tgtype=%)', v_type;
  end if;
  if (v_type & 16) = 16 then
    raise exception 'aa_sales_fill_rep_id fires on UPDATE (tgtype=%), it must be INSERT only', v_type;
  end if;

  raise notice 'aa_sales_fill_rep_id is BEFORE INSERT on public.sales';
end $$;

-- تحقق 2: الاسم بيسبق تريجرات sales التانية أبجديًا، فالترتيب مضمون.
do $$
begin
  if 'aa_sales_fill_rep_id' >= 'assign_sale_invoice_number_on_confirm' then
    raise exception 'aa_sales_fill_rep_id does not sort before assign_sale_invoice_number_on_confirm';
  end if;
  if 'aa_sales_fill_rep_id' >= 'trg_sales_guard_insert' then
    raise exception 'aa_sales_fill_rep_id does not sort before trg_sales_guard_insert';
  end if;
  raise notice 'aa_sales_fill_rep_id runs before the other sales triggers';
end $$;

-- تحقق 3: العمود اللي التريجر بيكتبه موجود، والدالة اللي بتجيب المندوب موجودة.
do $$
begin
  if not exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'sales'
      and column_name = 'sales_rep_id'
  ) then
    raise exception 'public.sales.sales_rep_id does not exist';
  end if;

  if to_regprocedure('public.current_sales_rep_id(uuid)') is null then
    raise exception 'public.current_sales_rep_id(uuid) does not exist';
  end if;

  raise notice 'sales.sales_rep_id and current_sales_rep_id(uuid) are in place';
end $$;

commit;
