-- ============================================================================
-- rollback: 202612253500_shift_opening_cash_movement
--
-- بيرجّع:
--   * gl_post_other_cash لجسمها الحي بالحرف (shift_opening ترجع نوع مش معروف).
--   * تريجر trg_gl_cash_other لقائمة الأنواع الأصلية.
--   * قيد gl_journal_entries.source_type للـ17 قيمة — **بس لو مفيش ولا قيد
--     مستخدم بالقيمة الجديدة**. لو فيه، القيمة بتفضل (شيلها معناه حذف بيانات).
--   * بيشيل تريجر ودالة افتتاحي الوردية.
-- ============================================================================

begin;

drop trigger if exists trg_shifts_opening_cash on public.shifts;
drop function if exists public.trg_shifts_opening_cash();

drop trigger if exists trg_gl_cash_other on public.cash_transactions;
create trigger trg_gl_cash_other
  after insert on public.cash_transactions
  for each row
  when (new.source_type = any (array[
    'transfer', 'custody_transfer_in', 'custody_transfer_out', 'manual'
  ]::text[]))
  execute function public.gl_trigger_cash_other();

CREATE OR REPLACE FUNCTION public.gl_post_other_cash(p_cash_transaction_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row         public.cash_transactions%rowtype;
  v_counterpart text;
  v_source_type text;
  v_memo        text;
begin
  select * into v_row from public.cash_transactions
   where id = p_cash_transaction_id;
  if v_row.id is null then
    return null;
  end if;
  if coalesce(v_row.amount, 0) <= 0 then
    return null;
  end if;
  if not public.gl_ready(v_row.company_id) then
    return null;
  end if;

  case v_row.source_type
    when 'manual' then
      -- الطرف المقابل: اللي الشاشة بعتته، وإلا 1299 زي قبل كده بالحرف.
      -- coalesce + nullif + btrim بتغطي الحالات التلاتة: NULL، سلسلة فاضية،
      -- ومسافات بس.
      v_counterpart := coalesce(
        nullif(btrim(coalesce(v_row.counterpart_code, '')), ''),
        '1299'
      );
      v_source_type := 'cash_manual';
      v_memo := 'حركة خزنة يدوية';
    else
      -- الأنواع دي ليها مسار ترحيل تاني، فمش خطأ إنها توصل هنا:
      --   transfer / custody_transfer_*  → gl_post_cash_transfer
      --   advance                        → gl_post_advance_cash
      --   opening                        → قيد الأرصدة الافتتاحية للشركة
      --   sale / purchase / …            → الترحيل من المستند نفسه
      if v_row.source_type in (
           'transfer', 'custody_transfer_in', 'custody_transfer_out',
           'advance', 'opening',
           'sale', 'sale_return', 'purchase', 'purchase_return',
           'supplier_payment', 'supplier_refund',
           'customer_payment', 'customer_refund',
           'expense', 'salary'
         ) then
        return null;
      end if;

      -- نوع مش معروف: مش هيترحّل في أي مكان. بنسجّله بدل ما يختفي.
      perform public.gl_record_error(
        v_row.company_id,
        coalesce(v_row.source_type, '(null)'),
        v_row.id,
        format('نوع حركة نقدية من غير مسار ترحيل: % (مبلغ %s · حساب %s)',
               coalesce(v_row.source_type, '(null)'), v_row.amount, v_row.account_id)
      );
      return null;
  end case;

  perform public.gl_ensure_cash_movement_accounts(v_row.company_id);

  return public._gl_post_entry_core(
    v_row.company_id,
    coalesce(v_row.transaction_date, now()),
    v_source_type,
    v_row.id,
    public.gl_other_cash_lines(
      v_row.company_id, v_row.account_id, coalesce(v_row.direction, 'out'),
      v_row.amount, v_counterpart,
      coalesce(v_row.reference, v_row.notes, v_memo)
    ),
    v_memo || ': ' || coalesce(v_row.reference, v_row.notes, ''),
    null
  );
end;
$function$;

do $$
begin
  if exists (select 1 from public.gl_journal_entries where source_type = 'shift_opening') then
    raise notice 'فيه قيود shift_opening — قيد gl_journal_entries.source_type بيسيب القيمة الجديدة زي ما هي.';
  else
    alter table public.gl_journal_entries
      drop constraint if exists gl_journal_entries_source_type_check;
    alter table public.gl_journal_entries
      add constraint gl_journal_entries_source_type_check
      check (source_type = any (array[
        'sale', 'sale_return', 'purchase', 'purchase_return',
        'customer_payment', 'supplier_payment', 'expense',
        'payroll', 'payroll_payment', 'stock_adjustment',
        'opening', 'manual', 'advance', 'payroll_advance_offset',
        'transfer', 'custody_transfer', 'cash_manual'
      ]::text[]));
  end if;
end;
$$;

commit;
