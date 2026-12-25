-- ============================================================================
-- rollback: 202612253400_stock_count_item_cost
--
-- بيرجّع `confirm_stock_count_session` لجسمها الحي (المسحوب من القاعدة في
-- نفس جلسة الشغل، مش من نسخة قديمة) وبعدين بيشيل العمود.
-- ============================================================================

begin;

create or replace function public.confirm_stock_count_session(p_session_id uuid)
returns integer
language plpgsql
security definer
set search_path to 'public', 'extensions'
as $function$
declare
  v_company_id  uuid;
  v_branch_id   uuid;
  v_status      text;
  v_item        record;
  v_variance    numeric;
  v_movement    text;
  v_count       integer := 0;
  v_created_by  uuid := auth.uid();
begin
  -- ✅ الإصلاح: إضافة FOR UPDATE لقفل الصف ومنع التزامن
  select company_id, branch_id, status
    into v_company_id, v_branch_id, v_status
  from public.stock_count_sessions
  where id = p_session_id
  for update;

  if v_company_id is null then
    raise exception 'Not found: stock_count_session %', p_session_id
      using errcode = 'P0002';
  end if;

  if public.is_company_member(v_company_id) is distinct from true then
    raise exception 'Permission denied: not a member'
      using errcode = '42501';
  end if;

  if public.has_permission(v_company_id, 'inventory.adjust') is distinct from true then
    raise exception 'Permission denied: inventory.adjust'
      using errcode = '42501';
  end if;

  if v_status <> 'draft' then
    raise exception 'Validation failed: session is %, not draft', v_status
      using errcode = '22023';
  end if;

  for v_item in
    select
      sci.id,
      sci.product_id,
      sci.unit_id,
      sci.expected_quantity,
      sci.actual_quantity
    from public.stock_count_items sci
    where sci.session_id = p_session_id
      and sci.actual_quantity is not null
  loop
    v_variance := v_item.actual_quantity - v_item.expected_quantity;
    if v_variance = 0 then
      continue;
    end if;

    v_movement := case
      when v_variance > 0 then 'adjustment_in'
      else 'adjustment_out'
    end;

    insert into public.stock_movements (
      company_id, branch_id, product_id,
      movement_type, quantity, unit_id,
      reference_type, reference_id,
      notes, created_by
    ) values (
      v_company_id,
      v_branch_id,
      v_item.product_id,
      v_movement,
      v_variance,
      v_item.unit_id,
      'stock_count',
      p_session_id,
      'تسوية جرد',
      v_created_by
    );

    v_count := v_count + 1;
  end loop;

  update public.stock_count_sessions
  set status = 'confirmed',
      confirmed_at = now(),
      updated_at = now()
  where id = p_session_id;

  return v_count;
end;
$function$;

alter table public.stock_count_items
  drop constraint if exists stock_count_items_unit_cost_not_negative;

alter table public.stock_count_items
  drop column if exists unit_cost;

commit;
