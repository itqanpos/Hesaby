-- ============================================================================
-- Migration : 202612161030_balance_snapshot_trigger_from_new.sql
-- Purpose   : snapshot الرصيد ما بقاش بيتكتب على الفواتير الجديدة بعد 202612161000.
--
--   السبب: 202612161000 نقلت الحساب من جسم التريجر لدالة منفصلة
--   (`recompute_sale_balance_snapshot`) بتقرا الصف من الجدول:
--       select * into v_sale from public.sales where id = p_sale_id;
--       if v_sale.status <> 'confirmed' ... then return; end if;
--   ولو التريجر BEFORE، الصف في الجدول لسه draft وقت القراءة → الدالة بترجع
--   من غير ما تكتب حاجة، والفاتورة تتأكد من غير snapshot (والسطر الأحمر في
--   التطبيق). النسخة القديمة (150111) كانت بتحسب من `new` مباشرة، فمكنتش
--   بتعتمد على حالة الصف في الجدول.
--
--   الإصلاح: التريجر بيحسب من `new` (زي 150111) وبيسلّم الأربعة أرقام لـ
--   `sale_snapshot_figures` (نفس صيغة 202612161000: الأرجل مسقوفة عند إجمالي
--   الفاتورة + دفعة الرصيد بنفس client_uuid)، وبعدين:
--     - لو التريجر BEFORE: بيكتب الأرقام في new نفسه ويرجّعه (مفيش update
--       تاني على نفس الصف، فالبيانات مش بتتكتب مرتين ومش بتتضارب مع
--       aa_sales_permission_guard).
--     - لو التريجر AFTER: بيعمل update للصف بالمعرّف، زي 202612161000.
--   يعني التريجر بيشتغل في الحالتين، من غير اعتماد على حالة الصف.
--
--   `recompute_sale_balance_snapshot` فضلت زي ما هي لمسار دفعة الرصيد
--   (customer_payments)، لأن الفاتورة هناك مؤكدة ومقروءة من الجدول فعلاً.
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
  v_prev         numeric;
  v_legs         numeric;
  v_balance_paid numeric;
  v_fig          record;
  v_created_here text;
begin
  if new.status <> 'confirmed'
     or new.customer_id is null
     or new.balance_snapshot_at is not null then
    return new;
  end if;

  begin
    -- الرصيد السابق: نفس مصادر 150111 بالحرف، بس من `new` مش من الجدول.
    select coalesce(sum(x.effect), 0)
      into v_prev
      from (
        select (s.total - s.paid_amount)::numeric as effect
          from public.sales s
         where s.customer_id = new.customer_id
           and s.status = 'confirmed'
           and s.sale_date < new.sale_date
           and s.id <> new.id
        union all
        select (-p.amount)::numeric
          from public.customer_payments p
         where p.customer_id = new.customer_id
           and p.created_at < new.sale_date
           and (new.client_uuid is null
                or p.client_uuid is distinct from new.client_uuid)
        union all
        select (-r.total)::numeric
          from public.sale_returns r
         where r.customer_id = new.customer_id
           and r.status = 'confirmed'
           and r.refund_method = 'credit_note'
           and r.return_date::timestamptz < new.sale_date
        union all
        select (a.amount)::numeric
          from public.customer_balance_adjustments a
         where a.customer_id = new.customer_id
           and a.created_at < new.sale_date
      ) x;

    select coalesce(sum(sp.amount), 0)
      into v_legs
      from public.sale_payments sp
     where sp.sale_id = new.id;
    if v_legs = 0 then
      v_legs := coalesce(new.paid_amount, 0);
    end if;

    select coalesce(sum(cp.amount), 0)
      into v_balance_paid
      from public.customer_payments cp
     where new.client_uuid is not null
       and cp.client_uuid = new.client_uuid;

    select * into v_fig
      from public.sale_snapshot_figures(v_prev, new.total, v_legs, v_balance_paid);

    if tg_when = 'BEFORE' then
      -- BEFORE: الصف لسه ما اتكتبش، فالأرقام بتتحط في new وخلاص. مفيش update
      -- تاني على نفس الصف (كان هيترمي بعد كده لأن كتابة الصف الأصلي بتغطيه).
      new.previous_balance   := v_fig.previous_balance;
      new.total_required     := v_fig.total_required;
      new.paid_at_sale       := v_fig.paid_at_sale;
      new.new_balance        := v_fig.new_balance;
      new.balance_snapshot_at := now();
      return new;
    end if;

    -- AFTER: الصف اتكتب خلاص، فبنحدّثه. حارس الفواتير بيرفض أي تحديث من غير
    -- تغيير حالة من حساب مندوب من غير sales.edit، إلا لو app.sale_created_here
    -- مضبوط على رقم نفس الفاتورة — وده اللي بنعمله هنا ونرجّعه بعدين.
    v_created_here := coalesce(current_setting('app.sale_created_here', true), '');
    begin
      perform set_config('app.sale_created_here', new.id::text, true);
      update public.sales
         set previous_balance   = v_fig.previous_balance,
             total_required     = v_fig.total_required,
             paid_at_sale       = v_fig.paid_at_sale,
             new_balance        = v_fig.new_balance,
             balance_snapshot_at = now()
       where id = new.id;
    exception
      when others then
        perform set_config('app.sale_created_here', v_created_here, true);
        raise;
    end;
    perform set_config('app.sale_created_here', v_created_here, true);
  exception
    when others then
      raise warning
        'write_sale_balance_snapshot: snapshot فشل للفاتورة % (SQLSTATE %): %',
        new.id, sqlstate, sqlerrm;
  end;

  return new;
end;
$function$;

-- تحقق مضاد: الدالة بتحسب من new، وبتغطي الحالتين، ومفيش قراءة لحالة الصف.
do $$
declare
  v_def text;
begin
  v_def := pg_get_functiondef('public.write_sale_balance_snapshot()'::regprocedure);

  if position('tg_when' in v_def) = 0 then
    raise exception 'تريجر snapshot الرصيد مش بيفرّق بين BEFORE وAFTER. المتوقع: يكتب في new لو BEFORE، وupdate لو AFTER — وإلا الفواتير هتتأكد من غير snapshot.';
  end if;
  if position('new.previous_balance' in v_def) = 0 then
    raise exception 'تريجر snapshot الرصيد مش بيكتب الأرقام في new. المتوقع: new.previous_balance / total_required / paid_at_sale / new_balance / balance_snapshot_at.';
  end if;
  if position('sale_snapshot_figures' in v_def) = 0 then
    raise exception 'تريجر snapshot الرصيد مش بيستخدم sale_snapshot_figures — يعني الصيغة مش من مصدر واحد.';
  end if;
  if position('v_sale' in v_def) > 0 then
    raise exception 'تريجر snapshot الرصيد لسه بيقرا الصف في متغيّر v_sale. المتوقع: يحسب من new بس.';
  end if;
  if position('raise warning' in v_def) = 0 then
    raise exception 'تريجر snapshot الرصيد رجع صامت. المتوقع: raise warning عند الفشل.';
  end if;

  raise notice 'تريجر snapshot الرصيد بيحسب من new وبيشتغل BEFORE وAFTER. الاختبار الحقيقي: supabase/tests/balance_snapshot_writes_test.sql (بيعة فعلية في معاملة وترجيع).';
end $$;

commit;
