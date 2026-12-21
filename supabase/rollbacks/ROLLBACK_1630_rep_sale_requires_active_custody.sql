-- ============================================================================
-- Rollback : ROLLBACK_1630_rep_sale_requires_active_custody.sql
-- Purpose  : يرجّع `sales_fill_rep_id` لنسخة 202612211300 بالحرف — يعني مندوب
--            العهدة اللي لسه ماتفعّلش يرجع يبيع من مخزن الفرع بالصمت (السلوك
--            القديم). مفيش أي داتا بتتغير: دالة بس.
--            استخدمه لو الرفع الجديد وقف بيع حساب شغال.
-- ============================================================================

begin;

create or replace function public.sales_fill_rep_id()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'auth'
as $function$
declare
  v_role     text;
  v_rep_id   uuid;
  v_rep_type text;
  v_rep_wh   uuid;
  v_wh_kind  text;
begin
  if new.sales_rep_id is not null then
    return new;
  end if;

  -- 1. تطبيق المندوب: زي ما هو بالحرف.
  if coalesce(current_setting('hesaby.rep_sale', true), 'off') = 'on' then
    new.sales_rep_id := public.current_sales_rep_id(new.company_id);
    return new;
  end if;

  -- 2. التطبيق الرئيسي: مندوب عهدة حقيقي بس.
  select cm.role into v_role
    from public.company_members cm
   where cm.company_id = new.company_id
     and cm.user_id = auth.uid()
   limit 1;

  -- مالك/أدمن/مدير بيسيبوا مسار الفرع حتى لو عندهم سجل مندوب.
  if v_role is null or v_role in ('owner', 'admin', 'manager') then
    return new;
  end if;

  select sr.id, sr.rep_type, sr.warehouse_id
    into v_rep_id, v_rep_type, v_rep_wh
    from public.sales_reps sr
   where sr.company_id = new.company_id
     and sr.user_id = auth.uid()
     and sr.is_active = true
   limit 1;

  if v_rep_id is null
     or v_rep_type <> 'custody'
     or v_rep_wh is null then
    return new;
  end if;

  select w.kind into v_wh_kind
    from public.warehouses w
   where w.id = v_rep_wh;

  if v_wh_kind is distinct from 'rep_custody' then
    return new;
  end if;

  new.sales_rep_id := v_rep_id;
  return new;
end;
$function$;

comment on function public.sales_fill_rep_id() is
  'بيملا sales_rep_id: تطبيق المندوب بالـGUC، والتطبيق الرئيسي لمندوب عهدة '
  'حقيقي بس (دور مش owner/admin/manager + rep_type=custody + مخزن rep_custody).';

commit;
