-- ============================================================================
-- 202612251700_guard_marks.sql
--
-- حزمة واحدة بتقفل أربع حاجات مترابطة:
--
-- ١) العمليات الأوفلاين (بيعة · مصروف · تحصيل) واخدة ورديتها معاها.
--    حركتها النقدية كانت بتتكتب من غير `shift_id`، فحارس الحركة النقدية
--    بيختمها بوردية **اللي بيعمل المزامنة في اللحظة دي** أو يرفضها
--    (`shift_required`) — الفلوس على درج غلط أو العملية عالقة في الطابور.
--
-- ٢) مصروف الأوفلاين كان بيفشل دايمًا: `expenses.description` عمود NOT NULL
--    والدالة مكانتش بتقراه خالص.
--
-- ٣) إعدادات الجلسة `current_setting('hesaby.*')` بقت علامات في جدول مفيش
--    عليه صلاحية للعميل.
--    * `cash_shift_guard`: **ثغرة حقيقية** — أي عميل `authenticated` كان
--      يقدر يعمل `set_config` ويسجّل حركة كاش بـ`shift_id = NULL` خارج أي
--      وردية، فتختفي من إقفال الدرج. اتأكدت على الحي.
--    * `shift_replay`: **ثغرة حقيقية** (اللي حطيتها أنا في النسخة الأولى).
--    * `paid_amount_guard` و`rep_sale`: **مش قابلين للاستغلال** — قيد
--      `purchases_paid_amount_valid` على الجدول أقوى من الحارس، و
--      `sales_fill_rep_id` بيجيب المندوب من `auth.uid()` فالراية بتزوّد فحص
--      مش بتغيّره. اتحوّلوا للتصميم الموحّد **للاتساق بس**.
--    * `demo_seed`: مش متاح للعميل (تغيير باسورد الديمو بيمر بـGoTrue مش
--      بالـREST، و`auth.users` مش مكشوفة)، فتحويله للاتساق برضه.
--
-- ٤) حركة كاش وصلت بعد قفل الوردية (مزامنة متأخرة) بتتحسب على ورديتها الصح،
--    بس أرقام الإقفال المخزّنة مش بتتغيّر — والتقرير بقى بيوري سطر «حركات
--    متأخرة» عشان الفرق ما يبانش من غير سبب.
--
-- الأثر: مفيش أي تغيير على صفوف موجودة. أي عملية من غير `shift_id` في
-- الـpayload (كل الأونلاين، والعمليات القديمة في الطابور) بتشتغل زي الأول.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- 0) الوردية على الصفوف
-- ----------------------------------------------------------------------------
alter table public.sale_payments     add column if not exists shift_id uuid;
alter table public.expenses          add column if not exists shift_id uuid;
alter table public.customer_payments add column if not exists shift_id uuid;

alter table public.sale_payments     drop constraint if exists sale_payments_shift_id_fkey;
alter table public.expenses          drop constraint if exists expenses_shift_id_fkey;
alter table public.customer_payments drop constraint if exists customer_payments_shift_id_fkey;

alter table public.sale_payments
  add constraint sale_payments_shift_id_fkey
  foreign key (shift_id) references public.shifts (id) on delete set null;
alter table public.expenses
  add constraint expenses_shift_id_fkey
  foreign key (shift_id) references public.shifts (id) on delete set null;
alter table public.customer_payments
  add constraint customer_payments_shift_id_fkey
  foreign key (shift_id) references public.shifts (id) on delete set null;

create index if not exists sale_payments_shift_id_idx
  on public.sale_payments (shift_id) where shift_id is not null;
create index if not exists expenses_shift_id_idx
  on public.expenses (shift_id) where shift_id is not null;
create index if not exists customer_payments_shift_id_idx
  on public.customer_payments (shift_id) where shift_id is not null;

comment on column public.sale_payments.shift_id is
  'الوردية اللي الفلوس دي اتقبضت فيها. بتتحدد للبيعات الأوفلاين اللي بتتزامن بعد كده؛ الأونلاين بيسيبها فاضية والحارس بيختمها بوردية اللي بيسجل.';
comment on column public.expenses.shift_id is
  'الوردية اللي المصروف اتصرف منها (أوفلاين).';
comment on column public.customer_payments.shift_id is
  'الوردية اللي التحصيل اتقبض فيها (أوفلاين).';

-- إسقاط مكوّن الإيصالات المؤقت اللي كان بيقفل ثغرة shift_replay قبل توحيد العلامات.
drop table if exists public.shift_replay_grants;

-- ----------------------------------------------------------------------------
-- 1) مكوّن العلامات: بديل `current_setting('hesaby.*')`
--
-- كل حارس كان بيقرا إعداد جلسة، وأي عميل `authenticated` يقدر يعمله
-- `set_config` ويلغيه. الجدول ده مفيش عليه أي صلاحية للعميل (لا grant،
-- RLS مفعّل بصفر policies)، فمحدش يكتب فيه غير دوال SECURITY DEFINER.
-- العلامة مربوطة بالترانزاكشن بـ`pg_current_xact_id()` — نفس القيمة في نفس
-- الترانزاكشن، ومن غير استهلاك xid زي `txid_current()`.
-- ----------------------------------------------------------------------------
create table if not exists public.hesaby_guard_marks (
  tx         xid8 not null default pg_current_xact_id(),
  purpose    text not null,
  created_at timestamptz not null default now(),
  primary key (tx, purpose)
);

revoke all on public.hesaby_guard_marks from anon, authenticated, public;
alter table public.hesaby_guard_marks enable row level security;

comment on table public.hesaby_guard_marks is
  'علامة على مستوى الترانزاكشن إن العملية الحالية مسموح لها تتخطى حارس معيّن (shift_replay / cash_shift_guard / paid_amount_guard / rep_sale / demo_seed). بيكتبها hesaby_guard_mark() من دوال SECURITY DEFINER بس؛ العميل مالوش أي صلاحية.';

create or replace function public.hesaby_guard_mark(p_purpose text)
returns void
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  if p_purpose is null or btrim(p_purpose) = '' then
    raise exception 'purpose is required' using errcode = '22023';
  end if;

  insert into public.hesaby_guard_marks (purpose) values (btrim(p_purpose))
  on conflict (tx, purpose) do nothing;

  -- العلامة عمرها الترانزاكشن، فمفيش داعي نحتفظ بالقديم.
  delete from public.hesaby_guard_marks where created_at < now() - interval '1 day';
end;
$function$;

revoke all on function public.hesaby_guard_mark(text) from anon, authenticated, public;

-- ----------------------------------------------------------------------------
-- 2) حارس الحركة النقدية: العلامة بدل الإعداد، ووضع إعادة التشغيل
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.trg_cash_transactions_require_open_shift()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_account_type   text;
  v_actor          uuid;
  v_shift_id       uuid;
  v_shift_day      date;
  v_today          date;
  v_tz             text;
  v_require_close  boolean := false;
  v_cashier_id     uuid;
begin
  -- 1) تأسيس أو صيانة بتوقف الحارس لنفس الـtransaction. الأول خالص، قبل أي فحص.
  --
  -- الفرع ده كان بيقرا `current_setting('hesaby.cash_shift_guard')`، وأي عميل
  -- `authenticated` كان يقدر يعمله `set_config` ويلغي الحارس كله. بقى علامة
  -- في `hesaby_guard_marks` مفيش عليها أي صلاحية للعميل.
  if exists (select 1 from public.hesaby_guard_marks m where m.tx = pg_current_xact_id() and m.purpose = 'cash_shift_guard') then
    return new;
  end if;

  -- 2) الدرج بس. حركة بطاقة أو بنك أو إنستاباي مش بتتحسب على وردية أصلاً.
  select a.type into v_account_type
    from public.cash_accounts a
   where a.id = new.account_id;

  if coalesce(v_account_type, 'cash') <> 'cash' then
    return new;
  end if;

  v_actor := coalesce(new.recorded_by, auth.uid());

  select coalesce(nullif(btrim(c.timezone), ''), 'Africa/Cairo')
    into v_tz
    from public.companies c
   where c.id = new.company_id;
  v_tz    := coalesce(v_tz, 'Africa/Cairo');
  v_today := (now() at time zone v_tz)::date;

  -- 3) إعداد الشركة: إلزام إغلاق الوردية. مفيش صف إعدادات = مقفول (الافتراضي).
  select coalesce(cs.require_shift_close, false)
    into v_require_close
    from public.company_settings cs
   where cs.company_id = new.company_id;
  v_require_close := coalesce(v_require_close, false);

  -- 4أ) إعادة تشغيل عملية أوفلاين: الوردية جاية من الجهاز وقت ما العملية
  --     حصلت، وممكن تكون اتقفلت بعد كده (المزامنة بتحصل على النت بعدين).
  --     بنقبلها زي ما هي لو بتاعة نفس الشخص ونفس الشركة — الفلوس دي اتقبضت
  --     أو اتصرفت في الدرج ده فعلًا، والمحاسبة لازم تقول كده.
  --     العلامة بتحطها دوال المزامنة بس في جدول مفيش عليه صلاحية للعميل.
  if new.shift_id is not null
     and exists (select 1 from public.hesaby_guard_marks m where m.tx = pg_current_xact_id() and m.purpose = 'shift_replay') then
    select s.id
      into v_shift_id
      from public.shifts s
     where s.id = new.shift_id
       and s.company_id = new.company_id
       and s.user_id = v_actor;

    if v_shift_id is not null then
      return new;
    end if;

    if v_require_close then
      raise exception using
        errcode = 'P0001',
        message = 'shift_required',
        detail  = 'A replayed cash movement sent a shift that is not this person''s shift in this company.',
        hint    = 'Open a shift first, then repeat the operation.';
    end if;

    new.shift_id := null;
  end if;

  -- 4) الوردية جاية من العميل: بنفحصها بدل ما نصدّقها.
  if new.shift_id is not null then
    select s.id,
           coalesce(s.business_date, (s.opened_at at time zone v_tz)::date)
      into v_shift_id, v_shift_day
      from public.shifts s
     where s.id = new.shift_id
       and s.company_id = new.company_id
       and s.user_id = v_actor
       and s.status = 'open';

    if v_shift_id is null then
      -- وردية مش بتاعته أو مش مفتوحة: في الوضع المشدّد دي غلطة، وفي الوضع
      -- المرن بنتجاهلها ونربط الوردية الصح بنفسنا تحت.
      if v_require_close then
        raise exception using
          errcode = 'P0001',
          message = 'shift_required',
          detail  = 'A cash movement sent a shift that is not this person''s open shift in this company.',
          hint    = 'Open a shift first, then repeat the operation.';
      end if;
      new.shift_id := null;
    elsif v_shift_day is not null and v_shift_day < v_today then
      if v_require_close then
        raise exception using
          errcode = 'P0001',
          message = 'shift_previous_day_open',
          detail  = format('The shift sent belongs to %s, which is before today (%s).', v_shift_day, v_today),
          hint    = 'Close the earlier shift first, with counted cash and the variance, then repeat the operation.';
      end if;
      -- مرن: الحركة بتتربط بنفس الوردية القديمة، والتنبيه في الشاشة بيقفلها.
      return new;
    else
      return new;
    end if;
  end if;

  -- 5) مفيش وردية صالحة في الطلب: نربط وردية صاحب الحركة المفتوحة.
  select s.id,
         coalesce(s.business_date, (s.opened_at at time zone v_tz)::date)
    into v_shift_id, v_shift_day
    from public.shifts s
   where s.company_id = new.company_id
     and s.user_id = v_actor
     and s.status = 'open'
   order by s.opened_at desc
   limit 1;

  if v_shift_id is not null then
    if v_shift_day is not null and v_shift_day < v_today and v_require_close then
      raise exception using
        errcode = 'P0001',
        message = 'shift_previous_day_open',
        detail  = format('The open shift belongs to %s, which is before today (%s).', v_shift_day, v_today),
        hint    = 'Close the earlier shift first, with counted cash and the variance, then repeat the operation.';
    end if;
    new.shift_id := v_shift_id;
    return new;
  end if;

  -- 6) مفيش وردية خالص.
  if v_require_close then
    raise exception using
      errcode = 'P0001',
      message = 'shift_required',
      detail  = 'A cash movement was refused because the person recording it has no open shift.',
      hint    = 'Open a shift first, then repeat the operation.';
  end if;

  -- 7) الوضع المرن: بنفتح وردية للكاشير. القفل الاستشاري بيمنع إن عمليتين
  --    متزامنتين (فاتورة وحركة كاش تانية) يفتحوا ورديتين لنفس الشخص؛
  --    والفهرس الفريد `uniq_shifts_open_per_user` هو الحاجز الأخير لو حصل
  --    سباق بره المسار ده.
  perform pg_advisory_xact_lock(
    hashtext('shift_auto_open:' || new.company_id::text || ':' || coalesce(v_actor::text, '?'))
  );

  select s.id
    into v_shift_id
    from public.shifts s
   where s.company_id = new.company_id
     and s.user_id = v_actor
     and s.status = 'open'
   order by s.opened_at desc
   limit 1;

  if v_shift_id is not null then
    new.shift_id := v_shift_id;
    return new;
  end if;

  select cm.id into v_cashier_id
    from public.company_members cm
   where cm.company_id = new.company_id
     and cm.user_id = v_actor
     and cm.is_active
   order by (cm.role = 'owner') desc
   limit 1;

  if v_cashier_id is null then
    -- مستخدم مش عضو في الشركة: مينفعش نفتح وردية باسمه. نفس رسالة الأول.
    raise exception using
      errcode = 'P0001',
      message = 'shift_required',
      detail  = 'A cash movement was refused because the person recording it is not an active member of this company.',
      hint    = 'Open a shift first, then repeat the operation.';
  end if;

  -- الوردية على مستوى الشركة (branch_id فاضي): نفس الخزنة الرئيسية اللي
  -- شاملة الفروع، ومفيش عمود فرع على cash_accounts أصلاً.
  insert into public.shifts (
    company_id, branch_id, cashier_id, user_id, opening_balance, opening_float,
    business_date, status, notes
  ) values (
    new.company_id, null, v_cashier_id, v_actor, 0, 0,
    v_today, 'open', 'وردية اتفتحت تلقائيًا مع أول حركة كاش'
  )
  returning id into v_shift_id;

  new.shift_id := v_shift_id;
  return new;
end;
$function$;


-- ----------------------------------------------------------------------------
-- 4) التريجرات بتمرّر الوردية
-- ----------------------------------------------------------------------------

drop trigger if exists trg_cash_sale_payment_insert on public.sale_payments;
create trigger trg_cash_sale_payment_insert
after insert on public.sale_payments
for each row
execute function public.trg_cash_from_sale_payment();

drop trigger if exists trg_cash_sale_confirm on public.sales;
create trigger trg_cash_sale_confirm
after update on public.sales
for each row
when (old.status = 'draft' and new.status = 'confirmed')
execute function public.trg_cash_on_sale_confirm();

drop trigger if exists trg_cash_expense_insert on public.expenses;
create trigger trg_cash_expense_insert
after insert on public.expenses
for each row
execute function public.trg_cash_from_expense();

drop trigger if exists trg_cash_customer_payment_insert on public.customer_payments;
create trigger trg_cash_customer_payment_insert
after insert on public.customer_payments
for each row
execute function public.trg_cash_from_customer_payment();

CREATE OR REPLACE FUNCTION public.trg_cash_from_sale_payment()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_status text;
begin
  select status into v_status
    from public.sales
   where id = new.sale_id;

  -- A payment recorded on a draft waits for the confirmation. The trigger in
  -- section 4 records it then.
  if v_status is distinct from 'confirmed' then
    return new;
  end if;

  perform public.cash_record_sale_payment(
    new.company_id, new.sale_id, new.id, new.amount, new.payment_method,
    new.created_by, new.shift_id
  );

  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.trg_cash_on_sale_confirm()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_leg  record;
  v_legs int := 0;
begin
  for v_leg in
    select id, company_id, sale_id, amount, payment_method, created_by, shift_id
      from public.sale_payments
     where sale_id = new.id
     order by created_at, id
  loop
    perform public.cash_record_sale_payment(
      v_leg.company_id, v_leg.sale_id, v_leg.id, v_leg.amount,
      v_leg.payment_method, v_leg.created_by, v_leg.shift_id
    );
    v_legs := v_legs + 1;
  end loop;

  if v_legs = 0 and new.paid_amount > 0 then
    raise exception using
      errcode = 'P0001',
      message = 'SALE_PAYMENT_LEGS_MISSING',
      detail  = format('Sale %s has paid_amount %s and no sale_payments rows. Refusing to book it as cash.', new.id, new.paid_amount),
      hint    = 'اكتب أرجل الدفع على الفاتورة (طريقة ومبلغ كل دفعة) قبل التأكيد.';
  end if;

  return null;
end;
$function$;

CREATE OR REPLACE FUNCTION public.trg_cash_from_expense()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_type        text;
  v_account_id  uuid;
begin
  v_type := public.cash_method_to_account_type(new.payment_method);
  v_account_id := public.cash_default_account_id(new.company_id, v_type);
  if v_account_id is null then
    v_account_id := public.cash_default_account_id(new.company_id, 'cash');
  end if;
  if v_account_id is null then
    return new;
  end if;

  insert into public.cash_transactions (
    company_id, branch_id, account_id, category_id, direction, amount,
    source_type, source_id, reference, notes, recorded_by, shift_id
  ) values (
    new.company_id, new.branch_id, v_account_id, new.category_id,
    'out', new.amount,
    'expense', new.id,
    coalesce(new.reference, new.description),
    new.notes,
    coalesce(new.created_by, auth.uid()),
    new.shift_id
  );

  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.trg_cash_from_customer_payment()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_type        text;
  v_treasury_id uuid;
  v_account_id  uuid;
  v_category_id uuid;
begin
  -- تحصيل بواسطة مندوب عهدة: الحركة تروح على خزنة المندوب، مش الرئيسية.
  if new.sales_rep_id is not null then
    select treasury_id into v_treasury_id
      from public.sales_reps
     where id = new.sales_rep_id
       and rep_type = 'custody'
       and is_active = true;
  end if;

  v_type := public.cash_method_to_account_type(coalesce(new.method, 'cash'));
  v_account_id := public.cash_default_account_id(new.company_id, v_type);

  if v_account_id is null then
    raise exception using
      errcode = 'P0001',
      message = v_type || '_account_missing',
      detail  = format(
        'الدفعة بطريقة %s محتاجة حساب خزنة من نوع %s، والشركة %s ماعندهاش حساب بالشكل ده.',
        coalesce(new.method, 'cash'), v_type, new.company_id
      ),
      hint    = 'شغّل ensure_cash_accounts للشركة، أو أضف حساب خزنة من النوع ده من شاشة الخزنة.';
  end if;

  v_category_id := public.cash_category_id(new.company_id, 'دفعة عميل');

  insert into public.cash_transactions (
    company_id, account_id, treasury_id, category_id, direction, amount,
    source_type, source_id, reference, notes, recorded_by, transaction_date,
    shift_id
  ) values (
    new.company_id,
    v_account_id,
    v_treasury_id,
    v_category_id,
    'in',
    new.amount,
    'customer_payment',
    new.id,
    coalesce(new.reference, new.id::text),
    'تحصيل من عميل' ||
      case when v_treasury_id is not null then ' (عهدة مندوب)' else '' end,
    coalesce(new.created_by, auth.uid()),
    now(),
    new.shift_id
  );

  return new;
end;
$function$;


-- ----------------------------------------------------------------------------
-- 5) الحركة النقدية للبيع: الوردية من رجل الدفع
--    التوقيع القديم بيتشال: لو سيبنا النسخة الستة-أرجُل، أي نداء قديم هيفضل
--    يناديها وتختم الحركة بوردية وقت المزامنة — يعني الباج يفضل موجود.
--    والـrevoke بيرجع على التوقيع الجديد (الدالة SECURITY DEFINER).
-- ----------------------------------------------------------------------------
drop function if exists public.cash_record_sale_payment(uuid, uuid, uuid, numeric, text, uuid);

CREATE OR REPLACE FUNCTION public.cash_record_sale_payment(p_company_id uuid, p_sale_id uuid, p_sale_payment_id uuid, p_amount numeric, p_method text, p_created_by uuid, p_shift_id uuid default null)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_type          text;
  v_account_id    uuid;
  v_category_id   uuid;
  v_category_name text;
  v_rep_treasury  uuid;
  v_rep_account   uuid;
begin
  -- Already recorded for this leg: nothing to do.
  if exists (
    select 1 from public.cash_transactions
     where sale_payment_id = p_sale_payment_id
  ) then
    return;
  end if;

  v_type := public.cash_method_to_account_type(p_method);

  -- الحساب بنوع طريقة الدفع بالظبط. مفيش رجوع للكاش: دفع بطاقة على درج
  -- الكاش بيخلي الدرج المتوقع أكبر من اللي فيه فعلاً.
  v_account_id := public.cash_ensure_account(p_company_id, v_type);

  if v_account_id is null then
    raise exception using
      errcode = 'P0001',
      message = 'cash_account_missing',
      detail  = format('No active cash account for company %s.', p_company_id),
      hint    = 'اعمل حساب كاش للشركة من الخزنة قبل تسجيل بيع نقدي.';
  end if;

  -- كاش بيع المندوب بيروح خزنة عهدته، مش خزنة الفرع.
  --
  -- الـtrigger `trg_cash_transactions_fill_treasury` بيحترم `treasury_id` لو
  -- موجود (بيبدأ بـ`if new.treasury_id is null`)، فمش محتاج تعديل. المشكلة
  -- كانت إن الدالة دي عمرها ما حطت `treasury_id`، فالـtrigger كان بيختار
  -- خزنة الفرع الرئيسية.
  --
  -- بيع المندوب النقدي هو نفسه نقدية خزنة عهدته: الوردية بتفتح على رصيد
  -- العهدة، فلو الحركة اتسجلت على خزنة الفرع، إغلاق الوردية ما يتطابقش أبدًا.
  -- البطاقة بتفضل على حساب البطاقة (العهدة نقدية).
  if v_type = 'cash' then
    select t.id, t.cash_account_id
      into v_rep_treasury, v_rep_account
      from public.sales s
      join public.sales_reps sr on sr.id = s.sales_rep_id
      join public.treasuries t  on t.id = sr.treasury_id
     where s.id = p_sale_id
       and s.company_id = p_company_id
       and t.kind = 'rep_custody'
       and t.is_active
     limit 1;

    if v_rep_treasury is not null and v_rep_account is not null then
      v_account_id := v_rep_account;
    end if;
  end if;

  v_category_name := case
    when v_type = 'cash' then 'بيع نقدي'
    else 'بيع بطاقة'
  end;
  v_category_id := public.cash_category_id(p_company_id, v_category_name);

  insert into public.cash_transactions (
    company_id,
    account_id,
    category_id,
    direction,
    amount,
    source_type,
    source_id,
    reference,
    recorded_by,
    sale_payment_id,
    treasury_id,
    shift_id
  ) values (
    p_company_id,
    v_account_id,
    v_category_id,
    'in',
    p_amount,
    'sale',
    p_sale_id,
    'دفعة من بيع',
    coalesce(p_created_by, auth.uid()),
    p_sale_payment_id,
    v_rep_treasury,
    p_shift_id
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.create_offline_sale(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_existing uuid;
  v_sale_id uuid;
  v_subtotal numeric(15,4) := 0;
  v_discount numeric(15,4);
  v_tax numeric(15,4);
  v_paid numeric(15,4);
  v_total numeric(15,4);
  v_payment_method text;
  v_item jsonb;
  v_pay jsonb;
  v_leg numeric(15,4);
  v_qty numeric(15,4);
  v_price numeric(15,4);
  v_branch_id uuid;
  v_customer_id uuid;
  v_product_id uuid;
  v_unit_id uuid;
  v_leg_shift uuid;
begin
  -- Membership check.
  if not exists (
    select 1 from public.company_members cm
     where cm.company_id = p_company_id
       and cm.user_id = auth.uid()
       and cm.is_active = true
  ) then
    raise exception 'Permission denied: not an active member of company %',
      p_company_id
      using errcode = '42501';
  end if;

  -- Idempotency.
  select id into v_existing
  from public.sales
  where company_id = p_company_id
    and client_uuid = p_client_uuid
  limit 1;

  if v_existing is not null then
    return v_existing;
  end if;

  -- الفرع والعميل لازم يكونوا من نفس الشركة.
  v_branch_id := nullif(p_payload->>'branch_id', '')::uuid;
  if v_branch_id is null then
    raise exception 'VALIDATION_FAILED: branch_id مطلوب' using errcode = 'P0001';
  end if;
  if not exists (
    select 1 from public.branches b
     where b.id = v_branch_id and b.company_id = p_company_id
  ) then
    raise exception 'VALIDATION_FAILED: الفرع لا ينتمي للشركة' using errcode = 'P0001';
  end if;

  v_customer_id := nullif(p_payload->>'customer_id', '')::uuid;
  if v_customer_id is not null and not exists (
    select 1 from public.customers c
     where c.id = v_customer_id and c.company_id = p_company_id
  ) then
    raise exception 'VALIDATION_FAILED: العميل لا ينتمي للشركة' using errcode = 'P0001';
  end if;

  -- Extract header values.
  v_discount := coalesce((p_payload->>'discount')::numeric, 0);
  v_tax      := coalesce((p_payload->>'tax_amount')::numeric, 0);
  v_paid     := coalesce((p_payload->>'paid_amount')::numeric, 0);
  v_payment_method := nullif(p_payload->>'payment_method', '');

  -- البنود: مش فاضية، كمية > 0، الصنف والوحدة من الشركة، والسعر جوه الحدود.
  if p_payload->'items' is null
     or jsonb_typeof(p_payload->'items') <> 'array'
     or jsonb_array_length(p_payload->'items') = 0 then
    raise exception 'VALIDATION_FAILED: قائمة العناصر فارغة' using errcode = 'P0001';
  end if;

  for v_item in
    select * from jsonb_array_elements(p_payload->'items')
  loop
    v_product_id := nullif(v_item->>'product_id', '')::uuid;
    v_unit_id    := nullif(v_item->>'unit_id', '')::uuid;
    v_qty        := nullif(v_item->>'quantity', '')::numeric;
    v_price      := nullif(v_item->>'unit_price', '')::numeric;

    if v_qty is null or v_qty <= 0 then
      raise exception 'VALIDATION_FAILED: الكمية يجب أن تكون أكبر من صفر (product=%)', v_product_id
        using errcode = 'P0001';
    end if;

    if v_unit_id is null then
      raise exception 'VALIDATION_FAILED: unit_id مطلوب في كل بند (product=%)', v_product_id
        using errcode = 'P0001';
    end if;

    if not exists (
      select 1 from public.products p
       where p.id = v_product_id and p.company_id = p_company_id
    ) then
      raise exception 'VALIDATION_FAILED: المنتج % لا ينتمي للشركة', v_product_id
        using errcode = 'P0001';
    end if;

    perform public.assert_sale_item_price(
      p_company_id, v_product_id, v_unit_id, v_price
    );

    v_subtotal := v_subtotal + (v_qty * v_price);
  end loop;

  if v_discount < 0 or v_discount > v_subtotal then
    raise exception 'VALIDATION_FAILED: الخصم % خارج 0..%', v_discount, v_subtotal
      using errcode = 'P0001';
  end if;

  if v_tax < 0 then
    raise exception 'VALIDATION_FAILED: الضريبة لا يمكن أن تكون سالبة' using errcode = 'P0001';
  end if;

  if v_paid < 0 then
    raise exception 'VALIDATION_FAILED: المبلغ المدفوع لا يمكن أن يكون سالبًا' using errcode = 'P0001';
  end if;

  v_total := v_subtotal - v_discount + v_tax;

  if v_total < 0 then
    raise exception 'VALIDATION_FAILED: الإجمالي بعد الخصم سالب' using errcode = 'P0001';
  end if;

  -- رسالة مفهومة بدل خرق القيد العام: التطبيق بيعرض رسالة P0001 العربي زي ما هي.
  if v_paid > v_total then
    raise exception 'VALIDATION_FAILED: المبلغ المدفوع % أكبر من إجمالي الفاتورة %',
      v_paid, v_total
      using errcode = 'P0001';
  end if;

  -- المسودة بتتكتب بمدفوع صفر: البنود لسه ما اتكتبتش، وكل بند بيقلّل
  -- `subtotal` المؤقت (تريجر recompute_sale_totals)، فمدفوع مقدماً كان
  -- بيخرق sales_paid_amount_not_exceeding_total من أول بند.
  insert into public.sales (
    company_id, branch_id, customer_id, sale_date, status,
    subtotal, discount, tax_amount, total, paid_amount,
    payment_status, notes, created_by, client_uuid
  )
  values (
    p_company_id,
    v_branch_id,
    v_customer_id,
    coalesce((p_payload->>'sale_date')::timestamptz, now()),
    'draft',
    v_subtotal, v_discount, v_tax, v_total, 0,
    'unpaid',
    nullif(p_payload->>'notes', ''),
    auth.uid(),
    p_client_uuid
  )
  returning id into v_sale_id;

  -- Insert items — كل بند بمعرّف صنفه ووحدته.
  for v_item in
    select * from jsonb_array_elements(p_payload->'items')
  loop
    v_product_id := nullif(v_item->>'product_id', '')::uuid;
    v_unit_id    := nullif(v_item->>'unit_id', '')::uuid;
    v_qty        := coalesce((v_item->>'quantity')::numeric, 0);
    v_price      := coalesce((v_item->>'unit_price')::numeric, 0);

    insert into public.sale_items (
      company_id, sale_id, product_id, unit_id,
      quantity, unit_price, line_total, notes
    )
    values (
      p_company_id,
      v_sale_id,
      v_product_id,
      v_unit_id,
      v_qty, v_price, (v_qty * v_price),
      nullif(v_item->>'notes', '')
    );
  end loop;

  -- Payment legs, still on the draft: the confirmation below records them.
  for v_pay in
    select * from jsonb_array_elements(
      coalesce(p_payload->'payments', '[]'::jsonb)
    )
  loop
    v_leg := coalesce((v_pay->>'amount')::numeric, 0);
    continue when v_leg <= 0;

    -- الوردية اللي الفلوس دي اتقبضت فيها وقت ما البيعة حصلت. الجهاز بيبعتها
    -- في رجل الدفع وهو أوفلاين؛ من غيرها حارس الحركة النقدية بيختمها بوردية
    -- **وقت المزامنة** (أو يرفض البيعة لو مفيش وردية مفتوحة)، فالفلوس تتحسب
    -- على درج غلط أو البيعة تفضل عالقة في الطابور.
    --
    -- مش بنشترط إن الوردية لسه مفتوحة: البيعة الأوفلاين بتتزامن بعد ساعات
    -- وأحيانًا بعد ما الوردية تقفل، والفلوس مكانها الدرج ده.
    v_leg_shift := null;
    if nullif(v_pay->>'shift_id', '') is not null then
      select s.id
        into v_leg_shift
        from public.shifts s
       where s.id = (v_pay->>'shift_id')::uuid
         and s.company_id = p_company_id
         and s.user_id = auth.uid();

      if v_leg_shift is not null then
        perform public.hesaby_guard_mark('shift_replay');
      end if;
    end if;

    insert into public.sale_payments (
      company_id, sale_id, amount, payment_method, created_by, shift_id
    )
    values (
      p_company_id,
      v_sale_id,
      v_leg,
      coalesce(nullif(v_pay->>'payment_method', ''), 'cash'),
      auth.uid(),
      v_leg_shift
    );
  end loop;

  if v_paid > 0 and v_payment_method is not null
     and jsonb_array_length(coalesce(p_payload->'payments', '[]'::jsonb)) = 0 then
    insert into public.sale_payments (
      company_id, sale_id, amount, payment_method, created_by
    )
    values (
      p_company_id,
      v_sale_id,
      v_paid,
      v_payment_method,
      auth.uid()
    );
  end if;

  -- المدفوع بعد ما البنود اتكتبت والإجمالي بقى كامل. تريجر sales بيحسب
  -- payment_status من المدفوع/الإجمالي، فمش محتاجين نكتبها هنا.
  if v_paid > 0 then
    update public.sales
       set paid_amount = v_paid
     where id = v_sale_id;
  end if;

  -- Confirm — fires stock, cash, and customer-balance triggers.
  update public.sales
  set status = 'confirmed',
      confirmed_at = now()
  where id = v_sale_id;

  return v_sale_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.create_offline_expense(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_existing uuid;
  v_id uuid;
  v_amount numeric;
  v_method text;
  v_branch_id uuid;
  v_category_id uuid;
  v_shift_id uuid;
begin
  -- ---- Membership check ------------------------------------------------
  if not exists (
    select 1 from public.company_members
     where company_id = p_company_id
       and user_id    = auth.uid()
       and is_active  = true
  ) then
    raise exception 'Permission denied: not an active member of company %',
      p_company_id
      using errcode = '42501';
  end if;

  -- ---- Permission check -----------------------------------------------
  if not public.has_permission(p_company_id, 'expenses.manage') then
    raise exception 'Permission denied: % lacks expenses.manage',
      auth.uid()
      using errcode = '42501';
  end if;

  -- ---- Idempotency ----------------------------------------------------
  select id into v_existing
    from public.expenses
   where company_id  = p_company_id
     and client_uuid = p_client_uuid
   limit 1;

  if v_existing is not null then
    return v_existing;
  end if;

  -- ---- Input validation -----------------------------------------------
  v_branch_id := nullif(p_payload->>'branch_id', '')::uuid;
  if v_branch_id is null then
    raise exception 'branch_id is required'
      using errcode = '22023';
  end if;

  if not exists (
    select 1 from public.branches
     where id = v_branch_id
       and company_id = p_company_id
  ) then
    raise exception 'Branch % not found in company %',
      v_branch_id, p_company_id
      using errcode = '23503';
  end if;

  v_category_id := nullif(p_payload->>'category_id', '')::uuid;
  if v_category_id is not null then
    if not exists (
      select 1 from public.cash_categories
       where id = v_category_id
         and company_id = p_company_id
    ) then
      raise exception 'Category % not found in company %',
        v_category_id, p_company_id
        using errcode = '23503';
    end if;
  end if;

  v_amount := nullif(p_payload->>'amount', '')::numeric;
  if v_amount is null or v_amount <= 0 then
    raise exception 'amount must be a positive number'
      using errcode = '22023';
  end if;

  v_method := nullif(p_payload->>'payment_method', '');
  if v_method is null
     or v_method not in ('cash', 'card', 'transfer', 'instapay',
                         'bank_transfer', 'other') then
    raise exception 'Invalid payment method: %', v_method
      using errcode = '22023';
  end if;

  -- ---- Shift (offline replay) -----------------------------------------
  -- المصروف ده اتصرف من درج وردية معينة وقت ما حصل، والوردية ممكن تكون
  -- اتقفلت قبل المزامنة. بنقبلها زي ما هي: الفلوس خرجت من الدرج ده فعلًا.
  v_shift_id := null;
  if nullif(p_payload->>'shift_id', '') is not null then
    select s.id
      into v_shift_id
      from public.shifts s
     where s.id = (p_payload->>'shift_id')::uuid
       and s.company_id = p_company_id
       and s.user_id = auth.uid();

    if v_shift_id is not null then
      perform public.hesaby_guard_mark('shift_replay');
    end if;
  end if;

  -- ---- Insert ---------------------------------------------------------
  -- `expenses.description` عمود NOT NULL من غير default، والدالة دي مكانتش
  -- بتقراه خالص — فكل مصروف أوفلاين كان بيتزامن ويفشل بـ
  -- `null value in column "description"`. بنقراه، ولو مش موجود بناخد
  -- `notes`، ولو الاتنين فاضيين قيمة محايدة بدل ما الصف المشروع يفشل.
  insert into public.expenses (
    company_id, branch_id, category_id, description, amount, expense_date,
    payment_method, notes, created_by, client_uuid, shift_id
  )
  values (
    p_company_id,
    v_branch_id,
    v_category_id,
    coalesce(
      nullif(btrim(coalesce(p_payload->>'description', '')), ''),
      nullif(btrim(coalesce(p_payload->>'notes', '')), ''),
      'مصروف'
    ),
    v_amount,
    coalesce((p_payload->>'expense_date')::timestamptz, now()),
    v_method,
    nullif(p_payload->>'notes', ''),
    auth.uid(),
    p_client_uuid,
    v_shift_id
  )
  returning id into v_id;

  return v_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.create_offline_customer_payment(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_existing uuid;
  v_id uuid;
  v_amount numeric;
  v_method text;
  v_customer_id uuid;
  v_shift_id uuid;
begin
  -- ---- Membership check ------------------------------------------------
  if not exists (
    select 1 from public.company_members
     where company_id = p_company_id
       and user_id    = auth.uid()
       and is_active  = true
  ) then
    raise exception 'Permission denied: not an active member of company %',
      p_company_id
      using errcode = '42501';
  end if;

  -- ---- Permission check (deny-list aware) ------------------------------
  if not public.has_permission(
    p_company_id,
    'customers.record_payment'
  ) then
    raise exception 'Permission denied: % lacks customers.record_payment',
      auth.uid()
      using errcode = '42501';
  end if;

  -- ---- Idempotency ----------------------------------------------------
  select id into v_existing
    from public.customer_payments
   where company_id  = p_company_id
     and client_uuid = p_client_uuid
   limit 1;

  if v_existing is not null then
    return v_existing;
  end if;

  -- ---- Input validation -----------------------------------------------
  v_customer_id := nullif(p_payload->>'customer_id', '')::uuid;

  if v_customer_id is null then
    raise exception 'customer_id is required'
      using errcode = '22023';
  end if;

  if not exists (
    select 1 from public.customers
     where id = v_customer_id
       and company_id = p_company_id
  ) then
    raise exception 'Customer % not found in company %',
      v_customer_id, p_company_id
      using errcode = '23503';
  end if;

  v_amount := nullif(p_payload->>'amount', '')::numeric;
  if v_amount is null or v_amount <= 0 then
    raise exception 'amount must be a positive number'
      using errcode = '22023';
  end if;

  v_method := nullif(p_payload->>'method', '');
  if v_method is null
     or v_method not in ('cash', 'card', 'transfer', 'instapay',
                         'bank_transfer', 'other') then
    raise exception 'Invalid payment method: %', v_method
      using errcode = '22023';
  end if;

  -- ---- Shift (offline replay) -----------------------------------------
  -- التحصيل ده اتقبض في درج وردية معينة وقت ما حصل، والوردية ممكن تكون
  -- اتقفلت قبل المزامنة. بنقبلها زي ما هي: الفلوس دخلت الدرج ده فعلًا.
  v_shift_id := null;
  if nullif(p_payload->>'shift_id', '') is not null then
    select s.id
      into v_shift_id
      from public.shifts s
     where s.id = (p_payload->>'shift_id')::uuid
       and s.company_id = p_company_id
       and s.user_id = auth.uid();

    if v_shift_id is not null then
      perform public.hesaby_guard_mark('shift_replay');
    end if;
  end if;

  -- ---- Insert ---------------------------------------------------------
  insert into public.customer_payments (
    company_id, customer_id, amount, method, reference, notes,
    created_by, client_uuid, shift_id
  )
  values (
    p_company_id,
    v_customer_id,
    v_amount,
    v_method,
    nullif(p_payload->>'reference', ''),
    nullif(p_payload->>'notes', ''),
    auth.uid(),
    p_client_uuid,
    v_shift_id
  )
  returning id into v_id;

  return v_id;
end;
$function$;


-- الدالة SECURITY DEFINER وبتكتب حركات كاش، والـdrop+create فوق بيمسح
-- الصلاحيات القديمة. بنرجّع التقييد على التوقيع الجديد — نفس اللي كان
-- على النسخة القديمة، مش معتمدين على default privileges القاعدة.
revoke all on function public.cash_record_sale_payment(uuid, uuid, uuid, numeric, text, uuid, uuid)
  from anon, authenticated, public;

-- ----------------------------------------------------------------------------
-- 6) باقي الحراس: العلامة بدل الإعداد
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.guard_demo_account()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if old.email = 'demo@hesaby.app'
     and new.encrypted_password is distinct from old.encrypted_password
     and not exists (select 1 from public.hesaby_guard_marks m where m.tx = pg_current_xact_id() and m.purpose = 'demo_seed')
  then
    raise exception 'حساب الديمو مشترك، ومينفعش تغيير كلمة مروره من التطبيق';
  end if;
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.sales_fill_rep_id()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.sales_rep_id is null
     and exists (select 1 from public.hesaby_guard_marks m where m.tx = pg_current_xact_id() and m.purpose = 'rep_sale') then
    new.sales_rep_id := public.current_sales_rep_id(new.company_id);
  end if;
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.guard_purchases_paid_amount()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_count int;
  v_sum   numeric(15,4);
begin
  -- إصلاح متعمَّد: الحارس بيقف لنفس الـtransaction بس.
  if exists (select 1 from public.hesaby_guard_marks m where m.tx = pg_current_xact_id() and m.purpose = 'paid_amount_guard') then
    return new;
  end if;

  -- 1) المدفوع مقفول بعد ما الفاتورة تخرج من draft.
  if new.paid_amount is distinct from old.paid_amount
     and old.status <> 'draft' then
    raise exception using
      errcode = 'P0001',
      message = 'paid_amount_locked',
      detail  = format('Purchase %s is %s; paid_amount cannot change from %s to %s.',
                       old.id, old.status, old.paid_amount, new.paid_amount),
      hint    = 'سجّل دفعة مورد بدل ما تعدّل المبلغ.';
  end if;

  -- 2) التحقق عند التأكيد.
  if old.status = 'draft' and new.status = 'confirmed' then
    select count(*), coalesce(sum(sp.amount), 0)
      into v_count, v_sum
      from public.supplier_payments sp
     where sp.purchase_id = new.id;

    if v_count > 0 then
      if coalesce(new.paid_amount, 0) = 0 then
        raise exception using
          errcode = 'P0001',
          message = 'paid_amount_mismatch',
          detail  = format('Purchase %s has %s supplier payment(s) totalling %s but paid_amount is 0.',
                           new.id, v_count, v_sum),
          hint    = 'الفاتورة عليها دفعة مسجلة، المدفوع لازم يطابقها.';
      end if;

      if round(coalesce(new.paid_amount, 0), 4) <> round(v_sum, 4) then
        raise exception using
          errcode = 'P0001',
          message = 'paid_amount_mismatch',
          detail  = format('Purchase %s has supplier payments totalling %s but paid_amount is %s.',
                           new.id, v_sum, new.paid_amount),
          hint    = 'الفاتورة عليها دفعة مسجلة، المدفوع لازم يطابقها.';
      end if;
    end if;
  end if;

  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.notify_send_push()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'net'
AS $function$
declare
  v_key  text;
  v_req  bigint;
  v_demo boolean := exists (select 1 from public.hesaby_guard_marks m where m.tx = pg_current_xact_id() and m.purpose = 'demo_seed');
begin
  -- (أ) بيانات الديمو: الإشعار نفسه بيتسجل عادي (عشان الشاشة تشتغل)،
  --     لكن مفيش إرسال. ده اللي كان بيعمل 34 نداء في ثانية.
  if v_demo then
    insert into public.push_dispatch_log (notification_id, company_id, user_id, state, reason)
    values (new.id, new.company_id, new.user_id, 'skipped', 'demo_seed');
    return new;
  end if;

  -- (ب) السر من الـvault. أي فشل هنا ما يوقفش الـinsert.
  begin
    select decrypted_secret
      into v_key
      from vault.decrypted_secrets
     where name = 'push_dispatch_secret'
     order by created_at desc
     limit 1;
  exception
    when others then
      v_key := null;
  end;

  if v_key is null or btrim(v_key) = '' or v_key like 'PUT_%' then
    insert into public.push_dispatch_log (notification_id, company_id, user_id, state, reason)
    values (new.id, new.company_id, new.user_id, 'skipped', 'no_secret');
    return new;
  end if;

  -- (ج) الإرسال نفسه. 30 ثانية بدل 5.
  begin
    v_req := net.http_post(
      url := 'https://emvqitmpdkkuyjzegyxf.supabase.co/functions/v1/send-push',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'Authorization', 'Bearer ' || v_key
      ),
      body := jsonb_build_object(
        'type', 'INSERT',
        'table', 'notifications',
        'schema', 'public',
        'record', to_jsonb(new),
        'old_record', null
      ),
      timeout_milliseconds := 30000
    );

    insert into public.push_dispatch_log (notification_id, company_id, user_id, request_id, state)
    values (new.id, new.company_id, new.user_id, v_req, 'queued');
  exception
    when others then
      insert into public.push_dispatch_log (notification_id, company_id, user_id, state, reason)
      values (new.id, new.company_id, new.user_id, 'error', left(sqlerrm, 300));
  end;

  return new;
end;
$function$;


-- ----------------------------------------------------------------------------
-- 7) الدوال اللي كانت بتحط الإعدادات
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public._seed_main_treasury(p_company_id uuid, p_amount numeric, p_notes text DEFAULT 'رصيد افتتاحي'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_main uuid;
  v_account uuid;
  v_ref uuid := gen_random_uuid();
begin
  if not has_company_role(p_company_id, array['owner','admin','manager']) then
    raise exception 'Permission denied';
  end if;
  if p_amount is null or p_amount <= 0 then
    raise exception 'Amount must be positive';
  end if;

  v_main := public._custody_main_treasury(p_company_id);

  -- حساب الخزنة الرئيسية نفسها، مش «أول حساب نشط في الشركة»: الأول كان
  -- ممكن يقع على حساب عهدة مندوب لو اتخلق قبلها.
  select t.cash_account_id into v_account
    from public.treasuries t where t.id = v_main;
  if v_account is null then
    raise exception 'Main treasury % has no cash account', v_main;
  end if;

  -- The opening balance of the main treasury is seeded once in the life of a
  -- company, before any shift exists to hold it. The guard is stood down for
  -- this transaction only (is_local = true), which is the accountant's rule:
  -- the opening balance is allowed without a shift, everything after it is not.
  perform public.hesaby_guard_mark('cash_shift_guard');

  insert into cash_transactions
    (company_id, account_id, treasury_id, direction, amount,
     source_type, reference, notes, recorded_by, transaction_date)
  values
    (p_company_id, v_account, v_main, 'in', p_amount,
     'opening', v_ref::text, p_notes, auth.uid(), now());

  return jsonb_build_object('reference', v_ref, 'amount', p_amount,
                             'treasury_id', v_main);
end $function$;

CREATE OR REPLACE FUNCTION public.create_rep_sale(p_company_id uuid, p_client_uuid uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_rep_id uuid; v_rep_branch uuid; v_rep_active boolean; v_sale_id uuid; v_payload jsonb := p_payload;
begin
  select sr.id, sr.branch_id, sr.is_active into v_rep_id, v_rep_branch, v_rep_active
  from public.sales_reps sr where sr.company_id = p_company_id and sr.user_id = auth.uid() limit 1;

  if v_rep_id is null or v_rep_active is distinct from true then
    raise exception 'PERMISSION_DENIED: حساب مندوب غير صالح' using errcode = '42501';
  end if;

  if (v_payload->>'branch_id') is null or (v_payload->>'branch_id') = '' then
    v_payload := jsonb_set(v_payload, '{branch_id}', to_jsonb(v_rep_branch::text));
  end if;

  v_payload := jsonb_set(v_payload, '{sales_rep_id}', to_jsonb(v_rep_id::text));

  -- بيعة مندوب: التريجر aa_sales_fill_rep_id يكتب sales_rep_id، وحركة المخزون
  -- تروح مخزن العهدة.
  perform public.hesaby_guard_mark('rep_sale');

  v_sale_id := public.create_offline_sale(p_company_id, p_client_uuid, v_payload);

  update public.sales set sales_rep_id = v_rep_id where id = v_sale_id and sales_rep_id is null;
  return v_sale_id;
end $function$;

-- `hesaby_reset_demo` اتنقلت لميجريشن 202612251800 (نص 202612211900 حرفيًا + العلامات).


commit;
