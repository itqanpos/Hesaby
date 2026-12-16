-- ============================================================================
-- ROLLBACK — ترجيع snapshot الرصيد لنسخة 150111:
--   - التريجر بيرجع للجسم القديم (بمجموع الأرجل من غير سقف، ومن غير دفعة الرصيد).
--   - تريجر دفعة الرصيد والدوال الثلاثة الجديدة بيتشالوا.
--
-- تحذير: الترجيع بيرجّع باج الكاش المزدوج (الجزء اللي بيتحسب مرتين).
-- آمن يتكرر.
-- ============================================================================

begin;

drop trigger if exists trg_customer_payments_refresh_snapshot on public.customer_payments;
drop function if exists public.refresh_sale_snapshot_after_balance_payment();
drop function if exists public.recompute_sale_balance_snapshot(uuid);
drop function if exists public.sale_snapshot_figures(numeric, numeric, numeric, numeric);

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
          return new;
      end;

      return new;
    end;
    $function$;

commit;
