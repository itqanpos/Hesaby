-- ============================================================================
-- Test      : balance_snapshot_rep_guard_test.sql
-- Purpose   : يثبت إن snapshot الفاتورة بيتحدّث لما دفعة رصيد تدخل من حساب مندوب
--             **من غير** sales.edit — يعني إن تحديث الـsnapshot بيعدّي حارس
--             aa_sales_permission_guard في معاملة تانية غير معاملة إنشاء البيعة.
--
--             من غير الإصلاح: التحديث بيترفض بـ42501 (تعديل فاتورة مسحوب من
--             حسابك — sales.edit)، والاستثناء بيتبلع في raise warning، فالفاتورة
--             تفضل بأرقام قديمة ومحمد يشوف تحذير في اللوج بس.
--
-- التشغيل
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f balance_snapshot_rep_guard_test.sql
--
-- القواعد
--   * كله جوه transaction وبيترجع بـrollback: مفيش أثر على الداتا.
--   * أي فحص بيفشل بيرمي exception (مش warning).
--   * بيدوّر على فاتورة مؤكدة عندها snapshot ومندوبها مش عنده sales.edit،
--     وبيطبع اللي اختاره قبل ما يبدأ.
-- ============================================================================

\set ON_ERROR_STOP on

begin;

do $$
declare
  v_sale       record;
  v_rep_user   uuid;
  v_before     record;
  v_after      record;
  v_amount     numeric := 0.01;
  v_payment_id uuid;
begin
  -- (1) فاتورة مؤكدة عندها snapshot ومندوب، ودفعة الرصيد بتاعتها لسه مش متسجلة
  --     (client_uuid الفاتورة لسه مش مستخدم في customer_payments — وإلا النداء
  --     هيرجع تكرار 23505 بدل ما يقيس اللي إحنا عايزينه).
  select s.id, s.company_id, s.customer_id, s.client_uuid, s.sales_rep_id
    into v_sale
    from public.sales s
   where s.status = 'confirmed'
     and s.customer_id is not null
     and s.client_uuid is not null
     and s.balance_snapshot_at is not null
     and s.sales_rep_id is not null
     and not exists (
       select 1 from public.customer_payments cp
        where cp.client_uuid = s.client_uuid
     )
   order by s.sale_date desc
   limit 1;

  if v_sale.id is null then
    raise exception 'مفيش فاتورة مؤكدة عندها snapshot ومندوب ودفعة رصيدها لسه مش متسجلة. الاختبار محتاج واحدة عشان يحاكي دفعة رصيد عليها.';
  end if;

  select sr.user_id into v_rep_user
    from public.sales_reps sr
   where sr.id = v_sale.sales_rep_id;

  if v_rep_user is null then
    raise exception 'الفاتورة % مربوطة بمندوب من غير user_id. اختار فاتورة مندوب حقيقي.', v_sale.id;
  end if;

  raise notice 'الفاتورة: % · الشركة: % · المندوب (user): %', v_sale.id, v_sale.company_id, v_rep_user;

  -- (2) نتكلم بهوية المندوب — auth.uid() بيقرا من request.jwt.claims
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_rep_user::text, 'role', 'authenticated')::text, true);

  -- (3) الشرط اللي بيخلي الاختبار له معنى
  if public.has_permission(v_sale.company_id, 'sales.edit') then
    raise exception 'المندوب اللي على الفاتورة عنده sales.edit، فالاختبار مش هيقيس حارس الصلاحيات. اختار مندوب من غير الصلاحية.';
  end if;

  select previous_balance, total_required, paid_at_sale, new_balance
    into v_before
    from public.sales where id = v_sale.id;

  -- (4) نفس نداء التطبيق بالحرف: دفعة رصيد بنفس client_uuid بتاع الفاتورة
  v_payment_id := public.create_rep_customer_payment(
    v_sale.company_id,
    v_sale.client_uuid,
    jsonb_build_object(
      'customer_id', v_sale.customer_id,
      'amount', v_amount,
      'method', 'cash',
      'notes', 'اختبار: دفعة رصيد على فاتورة مؤكدة'
    )
  );

  if v_payment_id is null then
    raise exception 'الدفعة ما اتسجلتش (create_rep_customer_payment رجّع null).';
  end if;

  select previous_balance, total_required, paid_at_sale, new_balance
    into v_after
    from public.sales where id = v_sale.id;

  raise notice 'قبل: مدفوع % · جديد % — بعد: مدفوع % · جديد %',
    v_before.paid_at_sale, v_before.new_balance,
    v_after.paid_at_sale, v_after.new_balance;

  if v_after.paid_at_sale is not distinct from v_before.paid_at_sale then
    raise exception 'الـsnapshot ما اتحدّثش بعد دفعة الرصيد. المتوقع إن paid_at_sale يزيد بـ% (من % لـ%). ده معناه إن تحديث الفاتورة اترفض من حارس aa_sales_permission_guard (sales.edit) واتبلع في raise warning.',
      v_amount, v_before.paid_at_sale, coalesce(v_before.paid_at_sale, 0) + v_amount;
  end if;

  if v_after.paid_at_sale <> coalesce(v_before.paid_at_sale, 0) + v_amount then
    raise exception 'الـsnapshot اتحدّث برقم غلط. المتوقع % واللي طلع %.',
      coalesce(v_before.paid_at_sale, 0) + v_amount, v_after.paid_at_sale;
  end if;

  if v_after.new_balance is distinct from coalesce(v_before.new_balance, 0) - v_amount then
    raise exception 'الرصيد الجديد ما اتحركش صح. المتوقع % واللي طلع %.',
      coalesce(v_before.new_balance, 0) - v_amount, v_after.new_balance;
  end if;

  raise notice 'نجح: تحديث snapshot الفاتورة عدّى تحت هوية مندوب من غير sales.edit.';
end $$;

rollback;
