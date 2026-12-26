-- ============================================================================
-- 202612261800_gl_custody_unpaired_error
--
-- المشكلة: تحويل العهدة بيترحّل بس لما `gl_post_cash_transfer` يلاقي الرجل
-- التانية (نفس reference واتجاه معاكس). لو مالقاهاش، الدالة بترجع null
-- بهدوء: الفلوس اتحركت في الخزنة، ومفيش قيد، ومفيش أي سطر في
-- gl_posting_errors — والنوع معروف فمش بيدخل في تسجيل «نوع من غير مسار».
--
-- التغيير: بلوك واحد. لما النوع عهدة ومالقاش الزوج، بنسجّل صف في
-- gl_posting_errors فيه الحركة والمبلغ والحساب والـreference.
--
-- وبلوك تاني صغير: لما الزوج يتلاقى والقيد يترحّل، بنشيل سطر الخطأ اللي
-- كان اتكتب للحركة دي (التريجر بيشتغل بعد كل رجل، فأول رجل بتمر على حالة
-- «مفيش زوج»). من غير التنضيف ده السجل بيتملي false positives على كل تحويل
-- سليم. **منطق الترحيل نفسه ما اتلمسش** — نفس الشروط، نفس القيد، نفس
-- المفاتيح.
--
-- جسم الدالة منقول من 202612200003_gl_engine_from_live.sql (النسخة المأخوذة
-- من الحي). ديفوبس يقارن بـpg_get_functiondef قبل التطبيق، ولو الحي مختلف
-- يبني من الحي ويحط نفس البلوك.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.gl_post_cash_transfer(p_cash_transaction_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row       public.cash_transactions%rowtype;
  v_pair      public.cash_transactions%rowtype;
  v_out       public.cash_transactions%rowtype;
  v_in        public.cash_transactions%rowtype;
  v_code_out  text;
  v_code_in   text;
  v_is_custody boolean;
  v_entry_type text;
  v_entry_key uuid;
  v_pair_type text;
begin
  select * into v_row from public.cash_transactions
   where id = p_cash_transaction_id;

  if v_row.id is null then
    return null;
  end if;
  if v_row.source_type not in ('transfer', 'custody_transfer_in', 'custody_transfer_out') then
    return null;
  end if;
  if coalesce(v_row.amount, 0) <= 0 then
    return null;
  end if;
  if not public.gl_ready(v_row.company_id) then
    return null;
  end if;

  v_is_custody := v_row.source_type in ('custody_transfer_in', 'custody_transfer_out');
  v_pair_type  := case when v_is_custody then v_row.source_type
                       else 'transfer' end;
  v_entry_type := case when v_is_custody then 'custody_transfer'
                       else 'transfer' end;

  -- الطرف التاني:
  --   تحويل عادي: نفس `source_id` (زي الأول بالحرف).
  --   تحويل عهدة: نفس `reference` (الرجلين بيتكتبوا بـv_ref واحد، والـid
  --   مختلف على كل رجل) — ومن غير reference بنرجع لـsource_id.
  if v_is_custody and v_row.reference is not null then
    select * into v_pair
      from public.cash_transactions ct
     where ct.company_id = v_row.company_id
       and ct.source_type in ('custody_transfer_in', 'custody_transfer_out')
       and ct.reference = v_row.reference
       and ct.direction <> v_row.direction
       and ct.id <> v_row.id
     order by abs(extract(epoch from (ct.transaction_date - v_row.transaction_date))),
              ct.id
     limit 1;
  elsif v_row.source_id is not null then
    select * into v_pair
      from public.cash_transactions ct
     where ct.company_id = v_row.company_id
       and ct.source_type = v_pair_type
       and ct.source_id = v_row.source_id
       and ct.direction <> v_row.direction
       and ct.id <> v_row.id
     order by abs(extract(epoch from (ct.transaction_date - v_row.transaction_date))),
              ct.id
     limit 1;
  end if;

  if v_pair.id is null then
    -- لسه ما اتكتبش (أو التحويل اتسجل بحركة واحدة). مش بنرحّل حاجة،
    -- والحركة بتظهر في gl_unpaired_cash_movements للمراجعة.
    --
    -- تحويل عهدة من غير رجل تانية = فلوس اتحركت في الخزنة ومفيش قيد.
    -- بنسجّلها في gl_posting_errors عشان تبان، بدل ما تختفي بصمت. النوع
    -- معروف ومستثنى من تسجيل «نوع من غير مسار» فوق، فالسطر ده هو الشبكة.
    if v_is_custody then
      perform public.gl_record_error(
        v_row.company_id,
        v_row.source_type,
        v_row.id,
        format('حركة عهدة من غير رجل مقابلة: %s بمبلغ %s على حساب %s · reference=%s',
               v_row.source_type, v_row.amount, v_row.account_id,
               coalesce(v_row.reference, '(null)'))
      );
    end if;
    return null;
  end if;

  -- الزوج بقى موجود: بنشيل أي سطر خطأ اتكتب للحركتين قبل ما الرجل التانية
  -- تتكتب (التريجر بيشتغل بعد كل رجل، فأول رجل بتمر على الحالة «مفيش زوج»).
  -- ده تنضيف للسجل بس — الترحيل زي ما هو.
  delete from public.gl_posting_errors
   where company_id = v_row.company_id
     and source_type in ('custody_transfer_in', 'custody_transfer_out')
     and source_id in (v_row.id, v_pair.id);

  v_out := case when v_row.direction = 'out' then v_row else v_pair end;
  v_in  := case when v_row.direction = 'in' then v_row else v_pair end;

  v_code_out := public.gl_cash_code_for_cash_account(v_row.company_id, v_out.account_id);
  v_code_in  := public.gl_cash_code_for_cash_account(v_row.company_id, v_in.account_id);

  if v_code_out = v_code_in then
    -- الخزنتين على نفس حساب الدفتر: مفيش أثر محاسبي، ومفيش قيد صفري.
    return null;
  end if;

  -- مفتاح القيد: id رجل الـout. نداء الـtrigger من أي رجل بيحسب نفس المفتاح،
  -- فالحماية من التكرار بتخلي القيد واحد.
  v_entry_key := case when v_is_custody then v_out.id
                      else coalesce(v_row.source_id, v_out.id) end;

  return public._gl_post_entry_core(
    v_row.company_id,
    coalesce(v_in.transaction_date, v_row.transaction_date, now()),
    v_entry_type,
    v_entry_key,
    jsonb_build_array(
      jsonb_build_object('account', v_code_in, 'debit', v_in.amount, 'credit', 0,
                         'memo', case when v_is_custody then 'عهدة واردة' else 'تحويل وارد' end),
      jsonb_build_object('account', v_code_out, 'debit', 0, 'credit', v_out.amount,
                         'memo', case when v_is_custody then 'عهدة صادرة' else 'تحويل صادر' end)
    ),
    case when v_is_custody
         then 'تحويل عهدة: ' else 'تحويل بين خزنتين: ' end
      || coalesce(v_row.reference, ''),
    null
  );
end;
$function$;
