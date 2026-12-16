-- ============================================================================
-- Migration : 202612160930_balance_snapshot_failure_is_logged.sql
-- Purpose   : snapshot الرصيد بيتسقط في صمت لما الحساب يفشل.
--
--             202612130055 كتبت الـexception صح: `raise warning` برقم الفاتورة
--             وكود الخطأ ونصه. 202612150111 أعادت كتابة الدالة (لإضافة
--             customer_balance_adjustments) ورجّعت الـexception لـ
--             `when others then return new` — يعني التتبّع اللي اتضاف في 13-12
--             اتمسح في 15-12، ومحدش يعرف إن فاتورة اتأكدت من غير snapshot.
--
--             التغيير: بلوك الـexception بس. البيع لسه مش بيتفشل (ده قرار
--             مقصود)، لكن الفشل بقى مسجّل. مفيش أي تغيير في الحساب نفسه ولا
--             في الأرقام ولا في التريجر ولا في الصلاحيات.
--
-- آمنة تتكرر.
-- ============================================================================

begin;

create or replace function public.write_sale_balance_snapshot()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'auth'
as $function$
    declare
      v_prev numeric(15,4);
      v_paid numeric(15,4);
    begin
      if new.status <> 'confirmed'
         or new.customer_id is null
         or new.balance_snapshot_at is not null then
        return new;
      end if;

      begin
        select coalesce(sum(x.effect), 0)
          into v_prev
          from (
            select (s.total - s.paid_amount)::numeric as effect
              from public.sales s
             where s.customer_id = new.customer_id
               and s.status = 'confirmed'
               and s.sale_date < new.sale_date
            union all
            select (-p.amount)::numeric
              from public.customer_payments p
             where p.customer_id = new.customer_id
               and p.created_at < new.sale_date
            union all
            select (-r.total)::numeric
              from public.sale_returns r
             where r.customer_id = new.customer_id
               and r.status = 'confirmed'
               and r.refund_method = 'credit_note'
               and r.return_date::timestamptz < new.sale_date
            union all
            -- تعديلات الرصيد (رصيد افتتاحي، تسوية، خصم، غرامة). الدالة الرسمية
            -- اللي بتعيد حساب customers.balance بتجمعها، فلازم الـsnapshot
            -- يجمعها بنفس الإشارة وإلا الإيصال يخالف كشف الحساب.
            select (a.amount)::numeric
              from public.customer_balance_adjustments a
             where a.customer_id = new.customer_id
               and a.created_at < new.sale_date
          ) x;

        select coalesce(sum(sp.amount), 0)
          into v_paid
          from public.sale_payments sp
         where sp.sale_id = new.id;

        if v_paid = 0 then
          v_paid := coalesce(new.paid_amount, 0);
        end if;

        update public.sales
           set previous_balance = v_prev,
               total_required = v_prev + new.total,
               paid_at_sale = v_paid,
               new_balance = v_prev + new.total - v_paid,
               balance_snapshot_at = now()
         where id = new.id;
      exception
        when others then
          -- الفشل مش بيمنع البيع: الكاشير اللي مش قادر يقفل فاتورة أسوأ من
          -- snapshot ناقص. بس مفيش صمت: التحذير بيتسجل في لوج Postgres برقم
          -- الفاتورة وكود الخطأ ونصه، فالرقم الناقص بيتلاقى بعدين.
          raise warning
            'write_sale_balance_snapshot: snapshot فشل للفاتورة % (SQLSTATE %): %',
            new.id, sqlstate, sqlerrm;
      end;

      return new;
    end;
    $function$;

-- تحقق مضاد: التحذير موجود، والحساب اللي في 150111 ما اتغيّرش.
do $$
declare
  v_def text;
begin
  v_def := pg_get_functiondef('public.write_sale_balance_snapshot()'::regprocedure);

  if position('raise warning' in v_def) = 0 then
    raise exception 'the snapshot failure is silent again';
  end if;
  if position('customer_balance_adjustments' in v_def) = 0 then
    raise exception 'write_sale_balance_snapshot lost the balance adjustments';
  end if;
  if position('balance_snapshot_at = now()' in v_def) = 0 then
    raise exception 'write_sale_balance_snapshot no longer writes the snapshot';
  end if;
  if position('new.balance_snapshot_at is not null' in v_def) = 0 then
    raise exception 'write_sale_balance_snapshot lost its already-snapshotted guard';
  end if;

  raise notice 'snapshot failures are logged now';
end $$;

commit;
