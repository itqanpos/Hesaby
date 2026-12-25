-- ============================================================================
-- rollback: 202612252900_gl_custody_account_link.sql
--
--   * بيمسح قيود تحويل العهدة اللي الملف ده أنشأها بس (المسجّلة في
--     `gl_custody_link_20261225`) — أي قيد تاني مش بيتلمس.
--   * بيرجّع `cash_accounts.gl_code` لـNULL على حسابات العهدة.
--   * **مش بيمسح 1203 من الدليل** — الحساب نفسه صح وممكن يكون مستخدم.
-- ============================================================================

begin;

-- رجوع القيود
do $do$
declare
  r record;
begin
  if to_regclass('public.gl_custody_link_20261225') is null then
    return;
  end if;

  for r in select entry_id, cash_transaction_id from public.gl_custody_link_20261225 loop
    delete from public.gl_journal_lines where entry_id = r.entry_id;
    delete from public.gl_journal_entries where id = r.entry_id;
    update public.cash_transactions set source_id = null where id = r.cash_transaction_id;
  end loop;

  delete from public.gl_custody_link_20261225;
end;
$do$;

-- رجوع الربط
update public.cash_accounts ca
   set gl_code = null
 where ca.gl_code = '1203'
   and exists (
     select 1 from public.treasuries t
      where t.cash_account_id = ca.id
        and t.kind = 'rep_custody'
   );

commit;
