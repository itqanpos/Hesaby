-- ============================================================================
-- Migration : 202612221200_gl_skip_zero_total_documents.sql
-- Purpose   : مستند إجماليه صفر ومفيش فيه ضريبة ولا فلوس اتحركت — المرحّل
--             يتخطاه بهدوء ويسجّل سطر واحد في لوج، وميتحسبش «خطأ ترحيل».
--             يغطي: فاتورة شراء · مرتجع شراء · فاتورة بيع · مرتجع بيع.
--
-- قرار 22 ديسمبر 2026 (عن طريق CEO):
--   «فاتورة إجماليها صفر مفيش فيها قيمة تترحّل — مش نقص في الدفاتر ولا حركة
--    مالية ضايعة. تعليمها كخطأ ترحيل بيولّد ضجة على حاجة مفيش فيها رقم.»
--   والاستثناء: «لو فيه حالة إجماليها صفر بس فيها ضريبة أو شحن فدي مش صفر
--   فعليًا» — الحالات دي بتفضل زي ما هي، والبوابات تحت بتستثنيها صريح.
--
-- شرط التخطي بالظبط (كل الأربعة لازم يتحققوا):
--   total = 0  و  tax_amount = 0  و  paid_amount = 0  و  مفيش أي دفعة مسجّلة
--   على المستند. المرتجعات: نفس الفكرة على أعمدة الاسترداد بتاعتها.
--   أي مستند فيه ضريبة، أو فيه فلوس اتحركت، مش صفر فعليًا: بيتخطاش من البوابة
--   ويفضل يترحّل عادي، ولو مش قادر يترحّل بيفضل ظاهر كخطأ — وده المطلوب.
--
-- اللي بيتغير:
--   1) جدول لوج داخلي جديد: gl_posting_skips (سطر واحد لكل مستند).
--   2) gl_record_skip(...) — التسجيل مع منع التكرار.
--   3) الأربع دوال ترحيل: نفس جسم الإنتاج حرف بحرف + بلوك بوابة الصفر.
--   4) شيل صفوف gl_posting_errors الخاصة بالمستندات الصفرية الموجودة، ومنها
--      02bca5a0-5a6a-4ec2-a9af-abd6dc4890d4 في «شركه مصر».
--
-- اللي مبيتغيرش:
--   * مفيش أي قيد يومية أو بند بيتلمس — الفحص في الآخر بيرفض التشغيل لو
--     عددهم اتغير.
--   * مفيش تغيير في أي دالة تانية، ولا في gl_document_has_value، ولا في
--     gl_retry_posting (اللي أصلاً بيمسح الخطأ ويرجع null للمستند اللي مفيش
--     فيه قيمة).
--
-- مصدر الأجسام: نسخة الإنتاج 2026-12-20
--   (202612200003_gl_engine_from_live.sql + 202612161400) — الدوال الأربعة
--   مش من الـ15 اللي كانت مختلفة عن الريبو في المقارنة دي.
--   لو الإنتاج اتغير بعد كده، قارن pg_get_functiondef قبل التشغيل
--   (الاستعلام رقم 1 في before_checks).
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 0) صورة قبل — عشان نتأكد إن مفيش قيد اتلمس
-- ---------------------------------------------------------------------------
create temp table _gl_before on commit drop as
  select (select count(*) from public.gl_journal_entries) as entries,
         (select count(*) from public.gl_journal_lines)   as lines,
         (select count(*) from public.gl_posting_errors)  as errors;

-- ---------------------------------------------------------------------------
-- 1) لوج التخطي (داخلي)
-- ---------------------------------------------------------------------------
create table if not exists public.gl_posting_skips (
  id          uuid primary key default gen_random_uuid(),
  company_id  uuid not null references public.companies (id) on delete cascade,
  source_type text not null,
  source_id   uuid not null,
  reason      text not null,
  total       numeric(15,4),
  tax_amount  numeric(15,4),
  created_at  timestamptz not null default now()
);

comment on table public.gl_posting_skips is
  'سطر واحد لكل مستند اتخطاه المرحّل لأنه مفيش فيه قيمة (إجمالي صفر). مش أخطاء ترحيل.';

create index if not exists gl_posting_skips_company_idx
  on public.gl_posting_skips (company_id, created_at desc);

alter table public.gl_posting_skips enable row level security;
revoke all on table public.gl_posting_skips from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 2) تسجيل سطر واحد — التكرار ممنوع: مستند واحد = سطر واحد مهما اتعاد الترحيل
-- ---------------------------------------------------------------------------
create or replace function public.gl_record_skip(
  p_company_id uuid,
  p_source_type text,
  p_source_id uuid,
  p_reason text,
  p_total numeric,
  p_tax numeric
)
returns void
language sql
security definer
set search_path = public
as $function$
  insert into public.gl_posting_skips
    (company_id, source_type, source_id, reason, total, tax_amount)
  select p_company_id, p_source_type, p_source_id,
         left(coalesce(p_reason, '?'), 400), p_total, p_tax
   where p_source_id is not null
     and not exists (
       select 1
         from public.gl_posting_skips s
        where s.company_id = p_company_id
          and s.source_type = p_source_type
          and s.source_id = p_source_id
     );
$function$;

revoke all on function public.gl_record_skip(uuid, text, uuid, text, numeric, numeric)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 3) gl_post_purchase — جسم الإنتاج + بوابة الصفر
-- ---------------------------------------------------------------------------
create or replace function public.gl_post_purchase(p_purchase_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_purchase public.purchases%rowtype;
begin
  select * into v_purchase from public.purchases where id = p_purchase_id;
  if v_purchase.id is null or v_purchase.status <> 'confirmed' then
    return null;
  end if;
  if not public.gl_ready(v_purchase.company_id) then
    return null;
  end if;

  -- قرار 22 ديسمبر: مفيش قيمة تترحّل. سطر لوج واحد وخلاص، مش خطأ ترحيل.
  if coalesce(v_purchase.total, 0) = 0
     and coalesce(v_purchase.tax_amount, 0) = 0
     and coalesce(v_purchase.paid_amount, 0) = 0
     and not exists (
       select 1 from public.supplier_payments sp
        where sp.purchase_id = v_purchase.id
          and coalesce(sp.amount, 0) <> 0
     ) then
    perform public.gl_record_skip(
      v_purchase.company_id, 'purchase', v_purchase.id,
      'فاتورة شراء بإجمالي صفر — مفيش قيمة تترحّل',
      v_purchase.total, v_purchase.tax_amount);
    return null;
  end if;

  return public._gl_post_entry_core(
    v_purchase.company_id, v_purchase.purchase_date::timestamptz, 'purchase',
    v_purchase.id, public.gl_purchase_lines(v_purchase),
    'فاتورة شراء ' || coalesce(v_purchase.invoice_number, left(v_purchase.id::text, 8)),
    null
  );
end;
$function$;

-- ---------------------------------------------------------------------------
-- 4) gl_post_purchase_return — جسم الإنتاج + بوابة الصفر
--    (جدول المرتجعات مفيش فيه عمود ضريبة، فالإجمالي لوحده بيكفي)
-- ---------------------------------------------------------------------------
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

  if coalesce(v_return.total, 0) = 0 then
    perform public.gl_record_skip(
      v_return.company_id, 'purchase_return', v_return.id,
      'مرتجع شراء بإجمالي صفر — مفيش قيمة تترحّل',
      v_return.total, 0);
    return null;
  end if;

  return public._gl_post_entry_core(
    v_return.company_id,
    (v_return.return_date::timestamp) at time zone 'UTC',
    'purchase_return',
    v_return.id, public.gl_purchase_return_lines(v_return),
    'مرتجع شراء ' || coalesce(v_return.return_number, left(v_return.id::text, 8)),
    null
  );
end;
$function$;

-- ---------------------------------------------------------------------------
-- 5) gl_post_sale — جسم الإنتاج + بوابة الصفر
-- ---------------------------------------------------------------------------
create or replace function public.gl_post_sale(p_sale_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_sale public.sales%rowtype;
begin
  select * into v_sale from public.sales where id = p_sale_id;
  if v_sale.id is null or v_sale.status <> 'confirmed' then
    return null;
  end if;
  if not public.gl_ready(v_sale.company_id) then
    return null;
  end if;

  -- قرار 22 ديسمبر (بيغطي المبيعات كمان): مفيش قيمة تترحّل.
  -- أي دفعة على الفاتورة بتخرجها من البوابة — الفلوس دي حركة ليها قيد.
  if coalesce(v_sale.total, 0) = 0
     and coalesce(v_sale.tax_amount, 0) = 0
     and coalesce(v_sale.paid_amount, 0) = 0
     and not exists (
       select 1 from public.sale_payments sp
        where sp.sale_id = v_sale.id
          and coalesce(sp.amount, 0) <> 0
     ) then
    perform public.gl_record_skip(
      v_sale.company_id, 'sale', v_sale.id,
      'فاتورة بيع بإجمالي صفر — مفيش قيمة تترحّل',
      v_sale.total, v_sale.tax_amount);
    return null;
  end if;

  return public._gl_post_entry_core(
    v_sale.company_id, v_sale.sale_date, 'sale', v_sale.id,
    public.gl_sale_lines(v_sale),
    'فاتورة بيع ' || coalesce(v_sale.invoice_number, left(v_sale.id::text, 8)),
    null
  );
end;
$function$;

-- ---------------------------------------------------------------------------
-- 6) gl_post_sale_return — جسم الإنتاج + بوابة الصفر
-- ---------------------------------------------------------------------------
create or replace function public.gl_post_sale_return(p_return_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_return public.sale_returns%rowtype;
begin
  select * into v_return from public.sale_returns where id = p_return_id;
  if v_return.id is null or v_return.status <> 'confirmed' then
    return null;
  end if;
  if not public.gl_ready(v_return.company_id) then
    return null;
  end if;

  -- مرتجع فيه استرداد نقدي أو رصيد دائن مش صفر فعليًا، فبيترحّل عادي.
  if coalesce(v_return.total, 0) = 0
     and coalesce(v_return.tax_amount, 0) = 0
     and coalesce(v_return.cash_refund_amount, 0) = 0
     and coalesce(v_return.credit_amount, 0) = 0 then
    perform public.gl_record_skip(
      v_return.company_id, 'sale_return', v_return.id,
      'مرتجع بيع بإجمالي صفر — مفيش قيمة تترحّل',
      v_return.total, v_return.tax_amount);
    return null;
  end if;

  return public._gl_post_entry_core(
    v_return.company_id, v_return.return_date::timestamptz, 'sale_return',
    v_return.id, public.gl_sale_return_lines(v_return),
    'مرتجع بيع ' || coalesce(v_return.return_number, left(v_return.id::text, 8)),
    null
  );
end;
$function$;

-- ---------------------------------------------------------------------------
-- 7) شيل أخطاء الترحيل القديمة الخاصة بالمستندات الصفرية
--    (مفيش أي قيد بيتلمس هنا — الجدول ده سجل رسائل بس)
-- ---------------------------------------------------------------------------
create temp table _gl_zero_errors on commit drop as
  select e.id, e.company_id, e.source_type, e.source_id, e.message
    from public.gl_posting_errors e
   where (e.source_type = 'purchase'
          and exists (select 1 from public.purchases p
                       where p.id = e.source_id
                         and coalesce(p.total, 0) = 0
                         and coalesce(p.tax_amount, 0) = 0
                         and coalesce(p.paid_amount, 0) = 0
                         and not exists (select 1 from public.supplier_payments sp
                                          where sp.purchase_id = p.id
                                            and coalesce(sp.amount, 0) <> 0)))
      or (e.source_type = 'purchase_return'
          and exists (select 1 from public.purchase_returns r
                       where r.id = e.source_id
                         and coalesce(r.total, 0) = 0))
      or (e.source_type = 'sale'
          and exists (select 1 from public.sales s
                       where s.id = e.source_id
                         and coalesce(s.total, 0) = 0
                         and coalesce(s.tax_amount, 0) = 0
                         and coalesce(s.paid_amount, 0) = 0
                         and not exists (select 1 from public.sale_payments sp
                                          where sp.sale_id = s.id
                                            and coalesce(sp.amount, 0) <> 0)))
      or (e.source_type = 'sale_return'
          and exists (select 1 from public.sale_returns r
                       where r.id = e.source_id
                         and coalesce(r.total, 0) = 0
                         and coalesce(r.tax_amount, 0) = 0
                         and coalesce(r.cash_refund_amount, 0) = 0
                         and coalesce(r.credit_amount, 0) = 0));

-- سطر لوج لكل واحد قبل الحذف — مفيش معلومة بتضيع
insert into public.gl_posting_skips
  (company_id, source_type, source_id, reason, total, tax_amount)
select z.company_id, z.source_type, z.source_id,
       left('اتشال من أخطاء الترحيل: ' || z.message, 400), null, null
  from _gl_zero_errors z
 where not exists (
   select 1 from public.gl_posting_skips s
    where s.company_id = z.company_id
      and s.source_type = z.source_type
      and s.source_id = z.source_id
 );

delete from public.gl_posting_errors
 where id in (select id from _gl_zero_errors);

create temp table _gl_deleted_errors (
  id uuid, source_type text, source_id uuid, message text
) on commit drop;

insert into _gl_deleted_errors (id, source_type, source_id, message)
select id, source_type, source_id, message from _gl_zero_errors;

-- الصف اللي محمد شافه بعينه — يتشال لو مستنده فعلاً صفري بمفهوم البوابة.
delete from public.gl_posting_errors e
 where e.id = '02bca5a0-5a6a-4ec2-a9af-abd6dc4890d4'
   and e.source_type = 'purchase'
   and exists (
     select 1 from public.purchases p
      where p.id = e.source_id
        and coalesce(p.total, 0) = 0
        and coalesce(p.tax_amount, 0) = 0
        and coalesce(p.paid_amount, 0) = 0
        and not exists (select 1 from public.supplier_payments sp
                         where sp.purchase_id = p.id
                           and coalesce(sp.amount, 0) <> 0)
   );

-- ---------------------------------------------------------------------------
-- 8) التحقق — أي فشل هنا بيرجّع كل حاجة زي ما كانت
-- ---------------------------------------------------------------------------
do $$
declare
  v_def           text;
  v_fn            text;
  v_left          int;
  v_entries       bigint;
  v_lines         bigint;
  v_deleted       int;
  v_still         int;
  v_fns           text[] := array[
    'gl_post_purchase(uuid)', 'gl_post_purchase_return(uuid)',
    'gl_post_sale(uuid)', 'gl_post_sale_return(uuid)'
  ];
begin
  -- 8.1 الجدول موجود
  if to_regclass('public.gl_posting_skips') is null then
    raise exception 'gl_posting_skips لسه مش موجود';
  end if;

  -- 8.2 البوابة اتحطت في الأربع دوال
  foreach v_fn in array v_fns loop
    v_def := pg_get_functiondef(('public.' || v_fn)::regprocedure);
    if position('gl_record_skip' in v_def) = 0 then
      raise exception '% مفيهوش بوابة الصفر', v_fn;
    end if;
  end loop;

  -- 8.3 مفيش خطأ ترحيل متبقي على مستند صفري
  select count(*) into v_left from public.gl_posting_errors e
   where exists (select 1 from public.purchases p
                  where e.source_type = 'purchase' and p.id = e.source_id
                    and coalesce(p.total, 0) = 0 and coalesce(p.tax_amount, 0) = 0
                    and coalesce(p.paid_amount, 0) = 0
                    and not exists (select 1 from public.supplier_payments sp
                                     where sp.purchase_id = p.id and coalesce(sp.amount,0) <> 0))
      or exists (select 1 from public.purchase_returns r
                  where e.source_type = 'purchase_return' and r.id = e.source_id
                    and coalesce(r.total, 0) = 0)
      or exists (select 1 from public.sales s
                  where e.source_type = 'sale' and s.id = e.source_id
                    and coalesce(s.total, 0) = 0 and coalesce(s.tax_amount, 0) = 0
                    and coalesce(s.paid_amount, 0) = 0
                    and not exists (select 1 from public.sale_payments sp
                                     where sp.sale_id = s.id and coalesce(sp.amount,0) <> 0))
      or exists (select 1 from public.sale_returns r
                  where e.source_type = 'sale_return' and r.id = e.source_id
                    and coalesce(r.total, 0) = 0 and coalesce(r.tax_amount, 0) = 0
                    and coalesce(r.cash_refund_amount, 0) = 0
                    and coalesce(r.credit_amount, 0) = 0);
  if v_left > 0 then
    raise exception 'لسه فيه % خطأ ترحيل على مستند صفري', v_left;
  end if;

  -- 8.4 الصف المحدد اللي محمد شافه اتشال فعلًا
  select count(*) into v_still
    from public.gl_posting_errors
   where id = '02bca5a0-5a6a-4ec2-a9af-abd6dc4890d4';
  if v_still > 0 then
    raise exception 'الصف 02bca5a0 لسه موجود — مستنده مش صفري بمفهوم البوابة، محتاج قرار تاني';
  end if;

  -- 8.5 مفيش قيد يومية اتلمس
  select count(*) into v_entries from public.gl_journal_entries;
  select count(*) into v_lines   from public.gl_journal_lines;
  if v_entries <> (select entries from _gl_before)
     or v_lines <> (select lines from _gl_before) then
    raise exception 'القيود اتغيرت! entries % → % · lines % → %',
      (select entries from _gl_before), v_entries,
      (select lines from _gl_before), v_lines;
  end if;

  -- 8.6 تقرير
  select count(*) into v_deleted from _gl_deleted_errors;
  raise notice 'اتشال % صف خطأ ترحيل (قبل: %، بعد: %)',
    v_deleted,
    (select errors from _gl_before),
    (select count(*) from public.gl_posting_errors);
  raise notice 'القيود زي ما هي: % قيد · % بند', v_entries, v_lines;
end $$;

commit;

-- ============================================================================
-- ROLLBACK (لو احتاجنا نرجع)
-- ============================================================================
-- begin;
--   -- 1) رجّع أجسام الدوال الأربعة من تعريفها الحي (before_checks استعلام 1
--   --    بيطلعه)، أو من الملفين 202612140072 / 202612161400 في الريبو.
--   -- 2) drop table if exists public.gl_posting_skips;
--   --    drop function if exists public.gl_record_skip(uuid, text, uuid, text, numeric, numeric);
--   -- 3) أخطاء الترحيل اللي اتشالت مش هترجع لوحدها؛ نصها محفوظ في
--   --    gl_posting_skips.reason، وgl_retry_posting هيولّدها تاني لو المستند
--   --    اترحّل من جديد.
-- commit;
-- ============================================================================
