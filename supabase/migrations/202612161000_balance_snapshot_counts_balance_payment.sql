-- ============================================================================
-- Migration : 202612161000_balance_snapshot_counts_balance_payment.sql
-- Purpose   : snapshot الرصيد بيحسب جزء الرصيد القديم مرتين، أو بينساه.
--
--   المشكلة اللي ظهرت في INV-2026-0148: تطبيق المندوب بيبعت أرجل الدفع بمبالغها
--   الكاملة (413.50 = فاتورة 334.52 + رصيد قديم 78.98) و`paid_amount` مسقوف عند
--   إجمالي الفاتورة (334.52)، وبعدها بيسجل الجزء الزايد كدفعة رصيد في
--   customer_payments. التريجر كان بياخد paid_at_sale = مجموع الأرجل = 413.50،
--   فالكاش بيتسجل مرتين (413.50 + 78.98 = 492.48 على تحصيل 413.50).
--
--   ولو التطبيق قص الأرجل عند إجمالي الفاتورة (زي التطبيق الرئيسي)، التريجر
--   هيفضل شايف 334.52 بس ومش هيعد دفعة الرصيد، فnew_balance هيطلع 78.98 على
--   عميل سدد رصيده.
--
--   الحل: الأرجل بتتسقف عند إجمالي الفاتورة، ودفعة الرصيد اللي بنفس client_uuid
--   بتتضاف لوحدها. الصيغة واحدة في الحالتين:
--     paid_at_sale = least(sum(sale_payments), total) + sum(customer_payments
--                                                          بنفس client_uuid)
--     previous_balance / total_required زي 150111 بالحرف
--     new_balance = previous_balance + total - paid_at_sale
--
--   الحالة (أ) تطبيق قديم: least(413.50, 334.52) + 78.98 = 413.50 → new 0.00
--   الحالة (ب) تطبيق جديد: least(334.52, 334.52) + 78.98 = 413.50 → new 0.00
--
--   ودفعة الرصيد بتتسجل بعد الفاتورة بثانية تقريبًا، فالتريجر وقت التأكيد مش
--   شايفها: تريجر صغير على customer_payments بيعيد حساب snapshot الفاتورة
--   المؤكدة اللي بنفس client_uuid بعد ما الدفعة تدخل.
--
--   الفواتير القديمة: النمط عندها سليم (أرجل = paid_amount) والصيغة بترجّع نفس
--   أرقامها، فمفيش أي backfill ومفيش أي صف بيتغيّر.
--
--   ملاحظة: البلوك ده بيعيد كتابة write_sale_balance_snapshot كاملة، فهو بيشيل
--   معاه التحذير اللي في 202612160930 (raise warning) — الاتنين نفس السلوك.
--
--   وحارس الفواتير: aa_sales_permission_guard (BEFORE INSERT OR UPDATE على
--   sales) بيرفض أي تحديث من غير تغيير حالة بحساب مندوب من غير sales.edit، إلا
--   لو app.sale_created_here = رقم الفاتورة. عشان كده إعادة الحساب بتضبط الإعداد
--   ده حوالين الـupdate وترجّعه. من غير كده، تحديث الـsnapshot كان بيترفض
--   بصمت في مسار دفعة الرصيد (معاملة تانية بعد التأكيد) ويفضل رقم قديم.
--
-- آمنة تتكرر.
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) الحساب الخالص في دالة واحدة: التريجر والتحقق بيستخدموا نفس الكود
-- ---------------------------------------------------------------------------
create or replace function public.sale_snapshot_figures(
  p_previous_balance numeric,
  p_sale_total numeric,
  p_payment_legs numeric,
  p_balance_payments numeric
)
returns table (
  previous_balance numeric,
  total_required numeric,
  paid_at_sale numeric,
  new_balance numeric
)
language sql
immutable
set search_path = public
as $function$
  select
    coalesce(p_previous_balance, 0),
    coalesce(p_previous_balance, 0) + coalesce(p_sale_total, 0),
    -- الأرجل مسقوفة عند إجمالي الفاتورة: أي زيادة عليها هي سداد رصيد قديم،
    -- وبتتسجل كدفعة رصيد لوحدها. من غير السقف الجزء ده بيتحسب مرتين في الكاش.
    least(coalesce(p_payment_legs, 0), coalesce(p_sale_total, 0))
      + coalesce(p_balance_payments, 0),
    coalesce(p_previous_balance, 0) + coalesce(p_sale_total, 0)
      - (least(coalesce(p_payment_legs, 0), coalesce(p_sale_total, 0))
         + coalesce(p_balance_payments, 0))
$function$;

-- ---------------------------------------------------------------------------
-- 2) إعادة حساب snapshot فاتورة واحدة
-- ---------------------------------------------------------------------------
create or replace function public.recompute_sale_balance_snapshot(p_sale_id uuid)
returns void
language plpgsql
security definer
set search_path to 'public', 'auth'
as $function$
declare
  v_sale         public.sales%rowtype;
  v_prev         numeric;
  v_legs         numeric;
  v_balance_paid numeric;
  v_fig          record;
  v_created_here text;
begin
  select * into v_sale from public.sales where id = p_sale_id;
  if v_sale.id is null
     or v_sale.status <> 'confirmed'
     or v_sale.customer_id is null then
    return;
  end if;

  -- الرصيد السابق: نفس مصادر 150111 بالحرف (مبيعات + دفعات عملاء + مرتجعات
  -- إشعار دائن + تعديلات رصيد)، مع استبعاد دفعة الرصيد بتاعة الفاتورة دي نفسها
  -- عشان ما تتحسبش مرتين (مرة في الرصيد السابق ومرة في المدفوع).
  select coalesce(sum(x.effect), 0)
    into v_prev
    from (
      select (s.total - s.paid_amount)::numeric as effect
        from public.sales s
       where s.customer_id = v_sale.customer_id
         and s.status = 'confirmed'
         and s.sale_date < v_sale.sale_date
      union all
      select (-p.amount)::numeric
        from public.customer_payments p
       where p.customer_id = v_sale.customer_id
         and p.created_at < v_sale.sale_date
         and (v_sale.client_uuid is null
              or p.client_uuid is distinct from v_sale.client_uuid)
      union all
      select (-r.total)::numeric
        from public.sale_returns r
       where r.customer_id = v_sale.customer_id
         and r.status = 'confirmed'
         and r.refund_method = 'credit_note'
         and r.return_date::timestamptz < v_sale.sale_date
      union all
      select (a.amount)::numeric
        from public.customer_balance_adjustments a
       where a.customer_id = v_sale.customer_id
         and a.created_at < v_sale.sale_date
    ) x;

  select coalesce(sum(sp.amount), 0)
    into v_legs
    from public.sale_payments sp
   where sp.sale_id = p_sale_id;
  -- فاتورة قديمة اتدفعت من غير أرجل: paid_amount هو المصدر.
  if v_legs = 0 then
    v_legs := coalesce(v_sale.paid_amount, 0);
  end if;

  -- سداد الرصيد القديم اللي اتسجل كدفعة مستقلة لنفس البيعة (نفس client_uuid).
  select coalesce(sum(cp.amount), 0)
    into v_balance_paid
    from public.customer_payments cp
   where v_sale.client_uuid is not null
     and cp.client_uuid = v_sale.client_uuid;

  select * into v_fig
    from public.sale_snapshot_figures(v_prev, v_sale.total, v_legs, v_balance_paid);

  -- aa_sales_permission_guard (BEFORE INSERT OR UPDATE على sales) بيعتبر أي
  -- تحديث من غير تغيير حالة «تعديل فاتورة» وبيطلب sales.edit — إلا لو الإعداد
  -- app.sale_created_here مضبوط على رقم نفس الفاتورة، وده اللي بيحصل جوه معاملة
  -- إنشاء البيعة. تحديث الـsnapshot هنا جزء من حياة البيعة نفسها، وبيحصل كمان
  -- في معاملة تانية (لما دفعة الرصيد تدخل بعد التأكيد بثانية)، فبنضبط الإعداد
  -- بنفس الصيغة اللي المنصة بتستخدمها وبعدين بنرجّعه زي ما كان عشان ما يفضلش
  -- مفتوح لباقي المعاملة.
  --
  -- الباب مقفول: الدالة SECURITY DEFINER ومسحوبة من authenticated/anon، فمفيش
  -- عميل يقدر يناديها ويكتب الإعداد ده بنفسه.
  v_created_here := coalesce(current_setting('app.sale_created_here', true), '');
  begin
    perform set_config('app.sale_created_here', p_sale_id::text, true);
    update public.sales
       set previous_balance   = v_fig.previous_balance,
           total_required     = v_fig.total_required,
           paid_at_sale       = v_fig.paid_at_sale,
           new_balance        = v_fig.new_balance,
           balance_snapshot_at = coalesce(balance_snapshot_at, now())
     where id = p_sale_id;
  exception
    when others then
      perform set_config('app.sale_created_here', v_created_here, true);
      raise;
  end;
  perform set_config('app.sale_created_here', v_created_here, true);
end;
$function$;

-- ---------------------------------------------------------------------------
-- 3) التريجر بتاع التأكيد: بيسقط الفشل بصوت مسموع، ومش بيمنع البيع
-- ---------------------------------------------------------------------------
create or replace function public.write_sale_balance_snapshot()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'auth'
as $function$
begin
  if new.status <> 'confirmed'
     or new.customer_id is null
     or new.balance_snapshot_at is not null then
    return new;
  end if;

  begin
    perform public.recompute_sale_balance_snapshot(new.id);
  exception
    when others then
      -- الفشل مش بيمنع البيع، بس مفيش صمت: التحذير بيتسجل في لوج Postgres
      -- برقم الفاتورة وكود الخطأ ونصه.
      raise warning
        'write_sale_balance_snapshot: snapshot فشل للفاتورة % (SQLSTATE %): %',
        new.id, sqlstate, sqlerrm;
  end;

  return new;
end;
$function$;

-- ---------------------------------------------------------------------------
-- 4) دفعة الرصيد بتوصل بعد التأكيد: أعِد حساب snapshot الفاتورة اللي بنفس المعرّف
-- ---------------------------------------------------------------------------
create or replace function public.refresh_sale_snapshot_after_balance_payment()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'auth'
as $function$
declare
  v_sale_id uuid;
begin
  if new.client_uuid is null then
    return new;
  end if;

  for v_sale_id in
    select s.id
      from public.sales s
     where s.company_id = new.company_id
       and s.client_uuid = new.client_uuid
       and s.status = 'confirmed'
       and s.balance_snapshot_at is not null
  loop
    begin
      perform public.recompute_sale_balance_snapshot(v_sale_id);
    exception
      when others then
        raise warning
          'refresh_sale_snapshot_after_balance_payment: فشل للفاتورة % (SQLSTATE %): %',
          v_sale_id, sqlstate, sqlerrm;
    end;
  end loop;

  return new;
end;
$function$;

drop trigger if exists trg_customer_payments_refresh_snapshot on public.customer_payments;
create trigger trg_customer_payments_refresh_snapshot
after insert on public.customer_payments
for each row
execute function public.refresh_sale_snapshot_after_balance_payment();

-- الدوال دي داخلية للتريجرات: مفيش عميل بيناديها.
revoke all on function public.sale_snapshot_figures(numeric, numeric, numeric, numeric) from public, anon, authenticated;
revoke all on function public.recompute_sale_balance_snapshot(uuid) from public, anon, authenticated;
revoke all on function public.refresh_sale_snapshot_after_balance_payment() from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 5) تحقق: الصيغة بتطلع الأرقام الصح في الحالتين + التريجرات مركّبة
-- ---------------------------------------------------------------------------
do $$
declare
  r     record;
  v_def text;
begin
  -- أول سطر مقصود: لو التنفيذ وقف على أي رسالة تحت، دي الحماية شغالة مش عطل.
  raise notice 'الفحص الذاتي شغال — لو التنفيذ وقف هنا، ده معناه إن الحماية شغالة مش إن فيه خطأ. صوّر الرسالة دي وابعتها.';

  -- (أ) التطبيق القديم: رجل واحدة 413.50 (فاتورة 334.52 + رصيد 78.98) + دفعة رصيد 78.98
  select * into r from public.sale_snapshot_figures(78.98, 334.52, 413.50, 78.98);
  if r.previous_balance <> 78.98
     or r.total_required <> 413.50
     or r.paid_at_sale <> 413.50
     or r.new_balance <> 0.00 then
    raise exception 'الحالة (أ) «تطبيق قديم — أرجل غير مسقوفة» ما طلعتش صح. المتوقع: رصيد سابق 78.98 · مطلوب 413.50 · مدفوع 413.50 · رصيد جديد 0.00. اللي طلع: %', row_to_json(r);
  end if;

  -- (ب) التطبيق الجديد: أرجل مسقوفة 334.52 + دفعة رصيد 78.98
  select * into r from public.sale_snapshot_figures(78.98, 334.52, 334.52, 78.98);
  if r.previous_balance <> 78.98
     or r.total_required <> 413.50
     or r.paid_at_sale <> 413.50
     or r.new_balance <> 0.00 then
    raise exception 'الحالة (ب) «تطبيق جديد — أرجل مسقوفة» ما طلعتش صح. المتوقع: رصيد سابق 78.98 · مطلوب 413.50 · مدفوع 413.50 · رصيد جديد 0.00. اللي طلع: %', row_to_json(r);
  end if;

  -- (ج) بيعة آجلة: ولا أرجل ولا دفعة رصيد → الرصيد الجديد = إجمالي الفاتورة
  select * into r from public.sale_snapshot_figures(0, 100, 0, 0);
  if r.paid_at_sale <> 0 or r.new_balance <> 100 then
    raise exception 'الحالة (ج) «بيع آجل» ما طلعتش صح. المتوقع: مدفوع 0.00 · رصيد جديد 100.00. اللي طلع: %', row_to_json(r);
  end if;

  -- (د) بيعة نقدية من غير رصيد قديم
  select * into r from public.sale_snapshot_figures(0, 100, 100, 0);
  if r.total_required <> 100 or r.paid_at_sale <> 100 or r.new_balance <> 0 then
    raise exception 'الحالة (د) «بيع نقدي» ما طلعتش صح. المتوقع: مطلوب 100.00 · مدفوع 100.00 · رصيد جديد 0.00. اللي طلع: %', row_to_json(r);
  end if;

  -- (هـ) دفع جزئي: 40 من 100
  select * into r from public.sale_snapshot_figures(0, 100, 40, 0);
  if r.paid_at_sale <> 40 or r.new_balance <> 60 then
    raise exception 'الحالة (هـ) «دفع جزئي» ما طلعتش صح. المتوقع: مدفوع 40.00 · رصيد جديد 60.00. اللي طلع: %', row_to_json(r);
  end if;

  -- (و) سداد زيادة عن المطلوب: 150 على 100 → الـsnapshot بيسقف عند 100،
  -- والزيادة (50) بتتسجل كدفعة رصيد مستقلة مش جوه الفاتورة.
  select * into r from public.sale_snapshot_figures(0, 100, 150, 0);
  if r.paid_at_sale <> 100 or r.new_balance <> 0 then
    raise exception 'الحالة (و) «دفع زيادة» ما طلعتش صح. المتوقع: مدفوع 100.00 · رصيد جديد 0.00 (الزيادة بتتسجل كدفعة رصيد مستقلة). اللي طلع: %', row_to_json(r);
  end if;

  -- التريجرات والدوال مركّبة
  if position('recompute_sale_balance_snapshot' in
       pg_get_functiondef('public.write_sale_balance_snapshot()'::regprocedure)) = 0 then
    raise exception 'تريجر write_sale_balance_snapshot مش بينادي دالة الحساب recompute_sale_balance_snapshot — يعني الحساب مش من مصدر واحد. المتوقع: التريجر ينادي الدالة.';
  end if;
  if position('raise warning' in
       pg_get_functiondef('public.write_sale_balance_snapshot()'::regprocedure)) = 0 then
    raise exception 'تريجر write_sale_balance_snapshot رجع صامت. المتوقع: raise warning موجود جوه بلوك الـexception عشان أي فشل يتسجل.';
  end if;
  if not exists (
    select 1 from pg_trigger
     where tgrelid = 'public.customer_payments'::regclass
       and tgname = 'trg_customer_payments_refresh_snapshot'
       and not tgisinternal
  ) then
    raise exception 'تريجر تحديث snapshot بعد دفعة الرصيد (trg_customer_payments_refresh_snapshot) مش مركّب على customer_payments. المتوقع: التريجر موجود ومفعّل.';
  end if;

  -- التحديث لازم يعدّي حارس aa_sales_permission_guard تحت هوية مندوب من غير
  -- sales.edit: الإعداد بيتضبط جوه الدالة قبل الـupdate وبيترجع بعدها.
  v_def := pg_get_functiondef('public.recompute_sale_balance_snapshot(uuid)'::regprocedure);
  if position('set_config(''app.sale_created_here''' in v_def) = 0 then
    raise exception 'دالة إعادة الحساب مش بتضبط app.sale_created_here. المتوقع: تضبطه قبل الـupdate، وإلا حارس الفواتير هيرفض التحديث من حساب مندوب من غير sales.edit ويرجع snapshot ناقص.';
  end if;
  if position('update public.sales' in v_def) = 0
     or position('set_config(''app.sale_created_here''' in v_def)
        > position('update public.sales' in v_def) then
    raise exception 'الإعداد app.sale_created_here بيتضبط بعد الـupdate أو الـupdate مش موجود. المتوقع: الإعداد الأول وبعده التحديث.';
  end if;

  -- حارس الفواتير لسه بيعتمد على نفس الإعداد: لو العقد ده اتغيّر، الفحص اللي فوق
  -- مالوش معنى.
  if position('app.sale_created_here' in
       pg_get_functiondef('public.guard_sale_permissions()'::regprocedure)) = 0 then
    raise exception 'حارس الفواتير guard_sale_permissions مابقاش بيعتمد على app.sale_created_here. المتوقع: لسه بيعتمد عليه — لو اتغيّر، وقف وابلغ قبل التنفيذ.';
  end if;

  -- والباب لازم يفضل مقفول: مفيش عميل بينادي دالة إعادة الحساب.
  if has_function_privilege('authenticated',
       'public.recompute_sale_balance_snapshot(uuid)'::regprocedure, 'EXECUTE')
     or has_function_privilege('anon',
       'public.recompute_sale_balance_snapshot(uuid)'::regprocedure, 'EXECUTE') then
    raise exception 'دالة إعادة الحساب مفتوحة لعميل. المتوقع: مسحوبة من authenticated وanon، لأنها بتضبط الإعداد اللي بيعدّي حارس الصلاحيات.';
  end if;

  raise notice 'كل الحالات عدّت: الأرجل مسقوفة عند إجمالي الفاتورة، ودفعة الرصيد بتتحسب، والتريجرات مركّبة، وتحديث الـsnapshot بيعدّي حارس الفواتير تحت هوية مندوب. لو التنفيذ وقف قبل الرسالة دي، صوّر الرسالة اللي وقف عندها وابعتها.';
end $$;

commit;
