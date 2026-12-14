-- 202612140098_notify_return_confirmed.sql

begin;
--
-- الحدث 2: مرتجع مبيعات مؤكد → المالك والمدير، مش اللي عمل المرتجع.
--
-- نفس قاعدة الفاتورة (096): الإشعار على **التأكيد** مش على الإنشاء، لأن
-- `sale_returns.status` بيبدأ 'draft'. إشعار على مسودة = إشعار على حاجة
-- لسه مش موجودة.
--
-- الأعمدة من تعريف الإنتاج:
--   status text not null default 'draft' check in ('draft','confirmed','cancelled')
--   refund_method text not null default 'credit_note'
--     check in ('cash','card','credit_note','none')
--   created_by uuid null, total numeric, return_number text,
--   cash_refund_amount numeric, credit_amount numeric, confirmed_at timestamptz

create or replace function public.notify_return_confirmed()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $function$
declare
  v_number text;
  v_method text;
  v_body   text;
begin
  if new.status <> 'confirmed' then
    return new;
  end if;
  if tg_op = 'UPDATE' and old.status is not distinct from 'confirmed' then
    return new;
  end if;

  v_number := coalesce(nullif(btrim(new.return_number), ''), left(new.id::text, 8));

  v_method := case lower(coalesce(new.refund_method, 'none'))
                when 'cash' then 'استرداد نقدي'
                when 'card' then 'استرداد على البطاقة'
                when 'credit_note' then 'خصم من رصيد العميل'
                else 'بدون استرداد'
              end;

  v_body := 'إجمالي ' || to_char(coalesce(new.total, 0), 'FM999G999G990D00') || ' — ' || v_method;

  perform public.notify_managers_except(
    p_company_id    => new.company_id,
    p_actor_user_id => new.created_by,
    p_type          => 'return_created',
    p_severity      => 'warning',
    p_title         => 'مرتجع جديد ' || v_number,
    p_body          => v_body,
    -- مفيش مسار للمرتجعات في جدول التنقّل، فالحقل فاضي بدل اختراع مسار.
    p_route         => null,
    p_entity_id     => new.id,
    p_dedupe_prefix => 'return:' || new.id::text
  );

  return new;
exception
  when others then
    -- إشعار ما يفشّلش حفظ المرتجع أبداً.
    return new;
end;
$function$;

comment on function public.notify_return_confirmed() is
  'Notifies the company owner, admins and managers (never the user who created the '
  'return) when a sale return becomes confirmed. Dedupe key return:<id>:<user>.';

revoke all on function public.notify_return_confirmed() from public;
revoke all on function public.notify_return_confirmed() from anon;
revoke all on function public.notify_return_confirmed() from authenticated;

drop trigger if exists trg_notify_return_confirmed on public.sale_returns;
create trigger trg_notify_return_confirmed
  after insert or update of status on public.sale_returns
  for each row
  execute function public.notify_return_confirmed();

commit;
