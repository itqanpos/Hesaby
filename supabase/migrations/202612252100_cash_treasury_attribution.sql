-- ============================================================================
-- 202612252100_cash_treasury_attribution.sql
--
-- **حاجتين في ميجريشن واحد، بترتيب مقصود:** (١) وقف النزيف، (٢) تنظيف الصفوف
-- القديمة. التنظيف مبني على أرقام الحي اللي اتأكدت قبل التنفيذ.
--
-- المشكلة: التريجر `cash_transactions_default_treasury` كان بيحط `treasury_id`
-- بتاع خزنة النقدية على أي صف ناقص، حتى لو `account_id` بتاعه حساب بطاقة أو
-- بنك.
--
-- **اللي بيتأثر فعليًا:** الـview `treasury_balances` بيجمع بالـ`account_id`
-- (مش بالـ`treasury_id`)، فشاشات الخزائن والعهد اللي بتقرا منه سليمة. اللي
-- بيقرا `treasury_id` فعلًا هما `admin_get_rep_ledger_cash` و
-- `get_rep_custody_ledger_cash` — كشف عهدة المندوب، وحركات البطاقة كانت
-- بتظهر فيه كأنها فلوس عهدة.
--
-- أرقام الحي وقت الكتابة (للمراجعة قبل التنفيذ):
--   ٧ صفوف على مستوى القاعدة، منهم ٤ في شركة الديمو، و٢ في QA TEST 922،
--   و١ في QA Day Test، و**صفر في شركة حقيقية**.
--   بالـ`source_type`: sale 5 (311.20) · customer_payment 1 (1.00) · opening 1 (500.00).
--
-- (١) التريجر: `treasury_id` مايتحطش إلا لو `new.account_id` هو
--     `treasuries.cash_account_id` بتاع الخزنة اللي اتختارت. مفيش أي سلوك تاني
--     اتغيّر، ومفيش صف موجود بيتلمس.
-- (٢) التنظيف: نفس الشرط على الصفوف الموجودة، بنسخة احتياطية دقيقة وبفحص
--     بعد التنفيذ. مفيش عمود تاني بيتلمس ومفيش صف بيتحذف.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- ١) وقف النزيف
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.cash_transactions_default_treasury()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.treasury_id is not null then
    return new;
  end if;

  select t.id
    into new.treasury_id
    from public.treasuries t
   where t.company_id = new.company_id
     and t.kind = 'main'
     and t.is_active
     and t.branch_id is null
   order by t.created_at, t.id
   limit 1;

  if new.treasury_id is null and new.branch_id is not null then
    select t.id
      into new.treasury_id
      from public.treasuries t
     where t.company_id = new.company_id
       and t.kind = 'main'
       and t.is_active
       and t.branch_id = new.branch_id
     order by t.created_at, t.id
     limit 1;
  end if;

  if new.treasury_id is null then
    select t.id
      into new.treasury_id
      from public.treasuries t
     where t.company_id = new.company_id
       and t.kind = 'main'
       and t.is_active
     order by t.created_at, t.id
     limit 1;
  end if;

  -- فلوس حساب مش تابع للخزنة (بطاقة/بنك/إنستاباي) مش في الدرج: بنسيب
  -- `treasury_id` فاضي بدل ما نلزقه بخزنة النقدية. الـview `treasury_balances`
  -- بيجمع بالـ`account_id` فمش بيتأثر، لكن كشف عهدة المندوب
  -- (`admin_get_rep_ledger_cash` و`get_rep_custody_ledger_cash`) بيفلتر
  -- بـ`treasury_id`، ولازم الرقم ده يعني «الفلوس دي في الدرج ده» فعلًا.
  if new.treasury_id is not null
     and new.account_id is not null
     and exists (
       select 1 from public.treasuries t
        where t.id = new.treasury_id
          and t.cash_account_id is not null
          and t.cash_account_id <> new.account_id
     ) then
    new.treasury_id := null;
  end if;

  return new;
end;
$function$;

-- ----------------------------------------------------------------------------
-- ٢) تنظيف الصفوف القديمة
-- ----------------------------------------------------------------------------
-- نسخة احتياطية دقيقة للرجوع: رقم الصف والخزنة اللي كانت عليه.
create table if not exists public.cash_treasury_attribution_backup_20261225 as
select ct.id, ct.company_id, ct.treasury_id
  from public.cash_transactions ct
 where ct.treasury_id is not null
   and ct.account_id is not null
   and exists (
     select 1 from public.treasuries t
      where t.id = ct.treasury_id
        and t.cash_account_id is not null
        and t.cash_account_id <> ct.account_id
   );

update public.cash_transactions ct
   set treasury_id = null
 where ct.id in (select b.id from public.cash_treasury_attribution_backup_20261225 b);

-- تحقق بعد التنفيذ: مفيش صف باقي على خزنة مش بتاعته.
do $do$
declare
  v_left int;
begin
  select count(*) into v_left
    from public.cash_transactions ct
   where ct.treasury_id is not null
     and ct.account_id is not null
     and exists (
       select 1 from public.treasuries t
        where t.id = ct.treasury_id
          and t.cash_account_id is not null
          and t.cash_account_id <> ct.account_id
     );

  if v_left > 0 then
    raise exception 'CLEANUP_INCOMPLETE: % rows still attributed to a treasury they do not belong to', v_left;
  end if;
end;
$do$;

commit;

-- بعد ما صاحب الحساب يشوف الأرقام الجديدة ويوافق، الجدول الاحتياطي بيتشال
-- يدويًا:  drop table public.cash_treasury_attribution_backup_20261225;
