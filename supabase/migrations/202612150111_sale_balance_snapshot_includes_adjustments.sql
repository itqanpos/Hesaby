-- ============================================================================
-- 202612150111_sale_balance_snapshot_includes_adjustments.sql
--
-- الإيصال المطبوع بيطبع «الرصيد السابق» و«المطلوب» من snapshot الفاتورة
-- (`sales.previous_balance` / `total_required` / `new_balance`)، والـsnapshot
-- بيتحسب في `write_sale_balance_snapshot()` بإعادة بناء حساب العميل.
--
-- المشكلة: إعادة البناء دي بتجمع المبيعات + دفعات العملاء + مرتجعات
-- «إشعار دائن» بس، و**نسيت `customer_balance_adjustments`**. الرصيد الرسمي
-- للعميل (الدالة اللي بتعيد حساب `customers.balance`) بيجمع التعديلات كمان.
-- يعني أي عميل عليه «رصيد افتتاحي» أو تسوية، الإيصال بيطبع له رصيد سابق
-- ناقص بمقدار التعديل، والمطلوب بيطلع أقل من الحقيقي.
--
-- مثال بالأرقام (شركة الاختبار): تعديل رصيد افتتاحي +100، فاتورة 200 مدفوعة 50
--   قبل:  الرصيد السابق 0    المطلوب 200  الرصيد الجديد 150   ← الإيصال
--   بعد:  الرصيد السابق 100  المطلوب 300  الرصيد الجديد 250   ← صح
-- والرصيد الحقيقي في `customers.balance` = 250 في الحالتين، فالإيصال كان
-- بيخالف كشف الحساب على نفس العميل.
--
-- التغيير: بند واحد في الـCTE — `+ sum(customer_balance_adjustments.amount)`
-- بنفس إشارة الدالة الرسمية، وبنفس قاعدة الوقت (`created_at < sale_date`).
-- مفيش تغيير في الجداول ولا في الصلاحيات ولا في أي رقم تاني.
--
-- تحقق بعد التنفيذ (شركة فيها تعديلات):
--   select count(*) filter (where s.previous_balance is distinct from c.v) as mismatches
--     from public.sales s
--     join lateral (
--       select coalesce(sum(x.effect), 0) as v from (
--         select (a.total - a.paid_amount)::numeric as effect from public.sales a
--          where a.customer_id = s.customer_id and a.status = 'confirmed'
--            and a.sale_date < s.sale_date
--         union all
--         select (-p.amount)::numeric from public.customer_payments p
--          where p.customer_id = s.customer_id and p.created_at < s.sale_date
--         union all
--         select (-r.total)::numeric from public.sale_returns r
--          where r.customer_id = s.customer_id and r.status = 'confirmed'
--            and r.refund_method = 'credit_note'
--            and r.return_date::timestamptz < s.sale_date
--         union all
--         select (adj.amount)::numeric from public.customer_balance_adjustments adj
--          where adj.customer_id = s.customer_id and adj.created_at < s.sale_date
--       ) x
--     ) c on true
--    where s.company_id = '<company uuid>' and s.customer_id is not null
--      and s.balance_snapshot_at is not null;
--   ============================================================================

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
          return new;
      end;

      return new;
    end;
    $function$;

commit;
