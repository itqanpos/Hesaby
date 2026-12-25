-- ============================================================================
-- 202612252800_gl_opening_backfill.sql
--
-- **ملاحظة المحاسب (2026-12-25):** `_seed_main_treasury` بيكتب حركة `opening`
-- في `cash_transactions` من غير قيد محاسبي. النتيجة: الميزانية طالعة
-- **−103,141** — الخزنة ظاهرة في الأصول ومفيش الطرف المقابل في حقوق الملكية.
--
-- الملف ده بيعمل حاجتين:
--   ١) `_seed_main_treasury` بقت تربط القيد المقابل بعد الإدراج، عن طريق
--      `_gl_link_drawer_opening_core` الموجود (مدين الخزنة / دائن رأس المال).
--      لو القيد فشل، الزرع بيكمّل والخطأ بيتسجل في `gl_posting_errors`.
--   ٢) ترحيل للشركات الموجودة: كل حركة `opening` من غير قيد بتتربط، مرة
--      واحدة لكل شركة (الدالة بترفض لو الشركة عندها قيد افتتاحي بالفعل).
--
-- **بيمس داتا موجودة** — كل قيد بيتسجل في `gl_opening_backfill_20261225`
-- عشان الرول‌باك يرجّعه بالحرف.
--
-- «قبل» (شغّلها وسجّل الأرقام قبل التنفيذ):
--   select count(*) filter (where ct.source_id is null) as unlinked,
--          coalesce(sum(ct.amount) filter (where ct.source_id is null), 0) as unlinked_amount
--     from public.cash_transactions ct
--    where ct.source_type = 'opening' and ct.direction = 'in';
--   -- وقيد الميزانية الحالي:
--   select sum(debit) - sum(credit) as net from public.gl_journal_lines l
--     join public.gl_journal_entries e on e.id = l.entry_id where e.reversal_of is null;
--
-- «بعد»: `unlinked` لازم يبقى صفر، والميزانية متوازنة (مدين = دائن).
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- ١) الدالة: قيد مقابل للافتتاحي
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
  v_tx_id uuid;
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
     'opening', v_ref::text, p_notes, auth.uid(), now())
  returning id into v_tx_id;

  -- القيد المقابل: من غير السطر ده حركة الافتتاحي بتتكتب في الخزنة ومفيش
  -- قيد ليها، فالميزانية بتطلع بالسالب بمقدار الرصيد الافتتاحي (ملاحظة
  -- المحاسب 2026-12-25). القيد نفسه من `_gl_link_drawer_opening_core` —
  -- مش بنكتب قيد جديد هنا.
  begin
    perform public._gl_link_drawer_opening_core(p_company_id, v_tx_id, null);
  exception
    when others then
      -- القيد مايفشلش عملية الزرع، بس مايسكتش: بيتسجل في gl_posting_errors.
      perform public.gl_record_error(p_company_id, 'opening', v_tx_id, SQLERRM);
  end;

  return jsonb_build_object('reference', v_ref, 'amount', p_amount,
                             'treasury_id', v_main);
end $function$
;

-- ----------------------------------------------------------------------------
-- ٢) ترحيل الشركات الموجودة
-- ----------------------------------------------------------------------------
create table if not exists public.gl_opening_backfill_20261225 (
  entry_id           uuid primary key,
  company_id         uuid not null,
  cash_transaction_id uuid not null,
  created_at         timestamptz not null default now()
);

do $do$
declare
  r record;
  v_entry uuid;
begin
  for r in
    select ct.id, ct.company_id
      from public.cash_transactions ct
     where ct.source_type = 'opening'
       and ct.direction = 'in'
       and ct.source_id is null
       and public.gl_ready(ct.company_id)
       and not exists (
         select 1 from public.gl_journal_entries e
          where e.company_id = ct.company_id
            and e.source_type = 'opening'
            and e.reversal_of is null
       )
     order by ct.company_id, ct.transaction_date
  loop
    begin
      v_entry := public._gl_link_drawer_opening_core(r.company_id, r.id, null);
      if v_entry is not null then
        insert into public.gl_opening_backfill_20261225
          (entry_id, company_id, cash_transaction_id)
        values (v_entry, r.company_id, r.id)
        on conflict (entry_id) do nothing;
      end if;
    exception
      when others then
        perform public.gl_record_error(r.company_id, 'opening', r.id, SQLERRM);
    end;
  end loop;
end;
$do$;

commit;
