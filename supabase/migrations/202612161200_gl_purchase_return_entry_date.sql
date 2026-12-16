begin;

create or replace function public.gl_post_purchase_return(p_return_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_return public.purchase_returns%rowtype;
begin
  select * into v_return from public.purchase_returns where id = p_return_id;
  if v_return.id is null or v_return.status <> 'confirmed' then
    return null;
  end if;
  if not public.gl_ready(v_return.company_id) then
    return null;
  end if;
  return public._gl_post_entry_core(
    v_return.company_id,
    (v_return.return_date::timestamp) at time zone 'Africa/Cairo',
    'purchase_return',
    v_return.id, public.gl_purchase_return_lines(v_return),
    'مرتجع شراء ' || coalesce(v_return.return_number, left(v_return.id::text, 8)),
    null
  );
end;
$function$;

commit;
