-- ============================================================================
-- 202612201600_treasury_balance_by_account.sql
--
-- المشكلة: شاشتين بيقروا نفس الفلوس برقمين.
--   * شاشة الخزائن: `admin_list_treasuries` → view `treasury_balances`، والـview
--     بيجمع `cash_transactions` على `ct.treasury_id = t.id`.
--   * تقرير النقد في الدرج وقفل الوردية: بيجمعوا على `ct.account_id` مع
--     `cash_accounts` (والدرج بيتحدد بـ`ca.type = 'cash'`).
-- أي حركة على حساب الخزنة بـ`treasury_id` فاضي (أو مربوط بخزنة تانية) بتظهر
-- في التقرير وتغيب عن الخزنة: شركه مصر فرقها 33,095 والأمانة 244.45.
--
-- الحل: الخزنة بتتبع حسابها. `treasuries.cash_account_id` هو الربط الوحيد،
-- فرصيد الخزنة = مجموع حركات حسابها، بنفس منطق الإشارة اللي التقرير بيستخدمه.
--
-- مفيش لمس داتا: الـview بيتعاد تعريفه بس، و`admin_list_treasuries` بيقرا منه
-- زي ما هو. أعمدة الـview وأسماؤها وأنواعها زي ما هي بالحرف عشان
-- `create or replace view` يعدّي.
--
-- الميجريشن ده بيغيّر أرقام شاشة الخزنة في أي شركة عندها حركات بـ
-- `treasury_id` ناقص أو مختلف — محتاج موافقة محمد قبل التطبيق.
-- ============================================================================

do $guard$
declare
  v_def     text;
  v_opts    text;
  v_body    text;
begin
  select pg_get_viewdef('public.treasury_balances'::regclass, true) into v_def;

  -- الحارس: لازم تكون النسخة الحية هي نسخة «الجمع بالـtreasury_id».
  if v_def is null or v_def not like '%ct.treasury_id = t.id%' then
    raise exception 'نسخة treasury_balances على القاعدة مختلفة — وقف ومتكمّلش';
  end if;

  -- بنحافظ على خصائص الـview الحالية (زي security_invoker) زي ما هي.
  select array_to_string(c.reloptions, ', ') into v_opts
    from pg_class c
   where c.oid = 'public.treasury_balances'::regclass;

  v_body := $view$
 SELECT t.id AS treasury_id,
    t.company_id,
    t.branch_id,
    t.kind,
    t.sales_rep_id,
    t.name,
    COALESCE(sum(
        CASE
            WHEN ct.direction = 'in'::text THEN ct.amount
            WHEN ct.direction = 'out'::text THEN - ct.amount
            ELSE 0::numeric
        END), 0::numeric)::numeric(14,2) AS balance,
    count(ct.id) AS movements_count,
    max(ct.transaction_date) AS last_movement_at
   FROM treasuries t
     LEFT JOIN cash_transactions ct
       ON ct.account_id = t.cash_account_id
      AND ct.company_id = t.company_id
  GROUP BY t.id, t.company_id, t.branch_id, t.kind, t.sales_rep_id, t.name
$view$;

  execute format(
    'create or replace view public.treasury_balances%s as %s',
    case when v_opts is null or btrim(v_opts) = '' then ''
         else ' with (' || v_opts || ')' end,
    v_body
  );
end $guard$;
