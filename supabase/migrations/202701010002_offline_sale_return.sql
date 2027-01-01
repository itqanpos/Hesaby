-- ============================================================================
-- 202701010002_offline_sale_return.sql
--
-- مرتجع بيتم أوفلاين ويتزامن لوحده.
--
-- المشكلة: شاشة المرتجعات بتعمل المسودة بـ`create_sale_return_draft` وبعدها
-- تأكيد بتحديث `status = 'confirmed'`. الاتنين محتاجين نت، فالكاشير في الشارع
-- ما يقدرش يرجّع صنف لعميل دفع.
--
-- الحل: دالة واحدة بتمنع التكرار بـ`client_uuid` (العمود موجود على
-- `sale_returns` وفيه فهرس فريد `uq_sale_returns_client_uuid` على
-- `(company_id, client_uuid)`)، وبتعمل **المسودة والتأكيد في نفس المعاملة** —
-- عشان التريجرات (المخزون، رصيد العميل، الخزنة) تسجّل كل حاجة مع بعض، وما
-- يبقاش فيه مرتجع مسودة عالق لو التطبيق قفل في النص.
--
-- نفس أعمدة `create_sale_return_draft` الحيّة بالحرف (اتقريت من
-- `pg_get_functiondef`)، وزيادة واحدة: `client_uuid`.
--
-- إضافي بالكامل: دالة جديدة بس، مفيش تعديل على أي دالة موجودة، ولا على
-- الجداول، ولا على الصلاحيات القديمة.
-- ============================================================================

begin;

create or replace function public.create_offline_sale_return(
  p_company_id uuid,
  p_client_uuid uuid,
  p_payload jsonb
)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_existing  uuid;
  v_return_id uuid;
  v_item      jsonb;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  if not exists (
    select 1 from public.company_members
     where company_id = p_company_id
       and user_id = auth.uid()
  ) then
    raise exception 'Permission denied: not a member of company %',
      p_company_id
      using errcode = '42501';
  end if;

  -- منع التكرار: نفس المفتاح اللي التطبيق ولّده بيرجع نفس المرتجع.
  select id into v_existing
    from public.sale_returns
   where company_id = p_company_id
     and client_uuid = p_client_uuid
   limit 1;

  if v_existing is not null then
    return v_existing;
  end if;

  insert into public.sale_returns (
    company_id, branch_id, sale_id, customer_id,
    return_date, refund_method, notes, created_by, client_uuid
  )
  values (
    p_company_id,
    (p_payload->>'branch_id')::uuid,
    nullif(p_payload->>'sale_id', '')::uuid,
    nullif(p_payload->>'customer_id', '')::uuid,
    coalesce(nullif(p_payload->>'return_date', '')::date, current_date),
    coalesce(nullif(btrim(coalesce(p_payload->>'refund_method', '')), ''),
             'credit_note'),
    nullif(btrim(coalesce(p_payload->>'notes', '')), ''),
    auth.uid(),
    p_client_uuid
  )
  returning id into v_return_id;

  for v_item in
    select * from jsonb_array_elements(
      coalesce(p_payload->'items', '[]'::jsonb)
    )
  loop
    insert into public.sale_return_items (
      company_id, return_id, sale_item_id, product_id, unit_id,
      quantity, unit_price, line_total, notes
    )
    values (
      p_company_id,
      v_return_id,
      nullif(v_item->>'sale_item_id', '')::uuid,
      (v_item->>'product_id')::uuid,
      (v_item->>'unit_id')::uuid,
      (v_item->>'quantity')::numeric,
      (v_item->>'unit_price')::numeric,
      (v_item->>'line_total')::numeric,
      nullif(btrim(coalesce(v_item->>'notes', '')), '')
    );
  end loop;

  -- التأكيد في نفس المعاملة: نفس اللي الشاشة بتعمله بعد إنشاء المسودة.
  -- التريجرات بتقرا البنود وتكتب المخزون والرصيد والخزنة، فلو حصل رفض
  -- (وردية مقفولة مثلًا) المعاملة كلها بترجع، والمرتجع يفضل في طابور الجهاز
  -- برسالة مفهومة بدل ما يتسجل نص مرتجع.
  update public.sale_returns
     set status = 'confirmed'
   where id = v_return_id;

  return v_return_id;
end;
$function$;

comment on function public.create_offline_sale_return(uuid, uuid, jsonb) is
  'Creates and confirms a sale return in one transaction, idempotent on (company_id, client_uuid). Offline counterpart of create_sale_return_draft + confirm.';

revoke all on function public.create_offline_sale_return(uuid, uuid, jsonb) from public;
revoke all on function public.create_offline_sale_return(uuid, uuid, jsonb) from anon;
grant execute on function public.create_offline_sale_return(uuid, uuid, jsonb) to authenticated;

commit;

-- ============================================================================
-- تحقّق بعد التنفيذ (قراءة بس):
--
--   select proname from pg_proc
--    where proname = 'create_offline_sale_return';
--
--   -- لازم يرجّع 0 قبل أي محاولة، و1 بعد أول عملية بمفتاح جديد:
--   select count(*) from public.sale_returns where client_uuid is not null;
-- ============================================================================
