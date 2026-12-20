-- ============================================================================
-- Migration : 202612201800_grant_rep_custody_cash_account.sql
-- Purpose   : تفعيل العهدة يشتغل تاني — الخزنة بقت محتاجة حساب نقدي.
--
-- المشكلة: `treasuries.cash_account_id` على القاعدة الحية NOT NULL ومفيش عليه
-- default، و`admin_grant_rep_custody` بتعمل:
--     insert into treasuries (company_id, name, kind, sales_rep_id) …
-- من غير cash_account_id → `null value in column "cash_account_id" … violates
-- not-null constraint` → التطبيق يعرضها «حدث خطأ غير متوقع.» (المترجم مكانش
-- يعرف النص الخام). النتيجة: زر «تفعيل العهدة» مكسور لأي مندوب جديد.
--
-- الحل: نفس نمط `admin_upsert_treasury` بالحرف — حساب نقدي واحد لكل خزنة،
-- نوعه 'cash' واسمه نفس اسم الخزنة، وبعدين الخزنة تتكتب بالحساب ده.
-- مطابق للـ3 خزائن الموجودة (عهدة مندوب تجربة / عهدة احمد / عهدة خالد
-- إبراهيم): حساب cash بنفس الاسم و gl_code = 1203.
--
-- gl_code = '1203' بيتحط بس لو الكود موجود في دليل حسابات الشركة و نوعه
-- asset/debit (تريجر cash_accounts_validate_gl_code بيرفض غير كده). لو الشركة
-- مش عندها الكود، الحساب بيتعمل من غير gl_code بدل ما التفعيل يفشل.
--
-- آمنة للتشغيل أكتر من مرة: بتعيد استخدام الخزنة/الحساب/المخزن الموجودين.
-- بتعمل صفوف (cash_accounts / treasuries / warehouses) — مش بتلمس أي حركة أو
-- رصيد موجود. خزائن العهد الحالية branch_id = NULL وسايبينها زي ما هي.
-- ============================================================================

create or replace function public.admin_grant_rep_custody(
  p_company_id uuid,
  p_rep_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $function$
declare
  v_treasury_id    uuid;
  v_warehouse_id   uuid;
  v_cash_account_id uuid;
  v_rep_name       text;
  v_branch_id      uuid;
  v_treasury_name  text;
  v_warehouse_name text;
  v_gl_code        text;
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied';
  end if;

  if not exists (
    select 1 from sales_reps
     where id = p_rep_id and company_id = p_company_id
  ) then
    raise exception 'sales_rep % not found for company %', p_rep_id, p_company_id;
  end if;

  select coalesce(nullif(btrim(p.full_name), ''), 'مندوب'), sr.branch_id
    into v_rep_name, v_branch_id
    from sales_reps sr
    left join profiles p on p.user_id = sr.user_id
   where sr.id = p_rep_id;

  v_treasury_name  := 'عهدة ' || v_rep_name;
  v_warehouse_name := 'مخزن عهدة ' || v_rep_name;

  -- كود GL بتاع حساب العهدة: نفس الموجود على الخزائن التلاتة، وبس لو الكود
  -- متاح في الشركة و نوعه صح (التريجر بيرفض غير كده).
  select case when exists (
           select 1 from gl_accounts
            where company_id = p_company_id
              and code = '1203'
              and kind = 'asset'
              and normal_side = 'debit'
         ) then '1203' else null end
    into v_gl_code;

  -- 1) الخزنة (أو اللي موجودة أصلًا)
  select t.id, t.cash_account_id
    into v_treasury_id, v_cash_account_id
    from treasuries t
   where t.company_id = p_company_id
     and t.kind = 'rep_custody'
     and t.sales_rep_id = p_rep_id;

  if v_cash_account_id is null then
    -- حساب نقدي باسم الخزنة، ولو موجود من محاولة سابقة بنعيد استخدامه.
    select id into v_cash_account_id
      from cash_accounts
     where company_id = p_company_id
       and name = v_treasury_name
       and type = 'cash'
     order by created_at
     limit 1;

    if v_cash_account_id is null then
      insert into cash_accounts (company_id, name, type, gl_code)
      values (p_company_id, v_treasury_name, 'cash', v_gl_code)
      returning id into v_cash_account_id;
    end if;
  end if;

  if v_treasury_id is null then
    insert into treasuries (company_id, name, kind, sales_rep_id, cash_account_id)
    values (p_company_id, v_treasury_name, 'rep_custody', p_rep_id, v_cash_account_id)
    returning id into v_treasury_id;
  elsif v_cash_account_id is not null then
    -- خزنة قديمة من غير حساب: نربطها بالحساب.
    update treasuries
       set cash_account_id = v_cash_account_id
     where id = v_treasury_id
       and cash_account_id is null;
  end if;

  -- 2) المخزن
  select id into v_warehouse_id
    from warehouses
   where company_id = p_company_id
     and kind = 'rep_custody'
     and sales_rep_id = p_rep_id;

  if v_warehouse_id is null then
    -- اسم المخزن عليه unique(company_id, name). لو الاسم محجوز لمندوب تاني
    -- (مندوب قديم/صف تاني) بنضيف لاحقة بدل ما نفشل بخطأ قيد خام.
    if exists (
      select 1 from warehouses
       where company_id = p_company_id and name = v_warehouse_name
    ) then
      v_warehouse_name := v_warehouse_name || ' (' || left(p_rep_id::text, 4) || ')';
    end if;

    insert into warehouses (company_id, name, kind, sales_rep_id, branch_id)
    values (p_company_id, v_warehouse_name, 'rep_custody', p_rep_id, v_branch_id)
    returning id into v_warehouse_id;
  end if;

  update sales_reps
     set rep_type = 'custody',
         treasury_id = v_treasury_id,
         warehouse_id = v_warehouse_id
   where id = p_rep_id
     and company_id = p_company_id;

  return jsonb_build_object(
    'sales_rep_id', p_rep_id,
    'treasury_id', v_treasury_id,
    'cash_account_id', v_cash_account_id,
    'warehouse_id', v_warehouse_id
  );
end
$function$;

revoke all on function public.admin_grant_rep_custody(uuid, uuid) from public, anon;
grant execute on function public.admin_grant_rep_custody(uuid, uuid) to authenticated, service_role;

-- ============================================================================
-- تحقق (قراءة فقط) — يتشغّل بعد الميجريشن:
--
--   select t.name as treasury, ca.name as account, ca.type, ca.gl_code, t.branch_id
--     from public.treasuries t
--     join public.cash_accounts ca on ca.id = t.cash_account_id
--    where t.kind = 'rep_custody'
--    order by t.created_at;
--
--   -- تفعيل مندوب في معاملة بترجع لورا (مفيش أثر):
--   begin;
--   select public.admin_grant_rep_custody('<company_id>', '<rep_id>');
--   rollback;
-- ============================================================================
