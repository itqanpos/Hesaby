-- ============================================================================
-- 202612252900_gl_custody_account_link.sql
--
-- **نتيجة 202612252700 على الحي:** تحويلات العهدة بترجع بدون قيد لأن حساب
-- الكاش بتاع العهدة مش مربوط بحساب **1203 «عهد وأمانات الموظفين»** — وجود
-- 1203 في الدليل مش كفاية. الحجم اللي اتقاس: **٥ تحويلات** من غير قيد في ٣
-- شركات (سوبر ماركت الأمانة 5,000 · شركه مصر 200 · QA Load Test 20).
--
-- الملف ده بيعمل تلات حاجات بالترتيب:
--   ١) يتأكد إن 1203 موجود في دليل كل شركة عندها حساب عهدة مندوب.
--   ٢) يربط حساب العهدة بحساب 1203 (`cash_accounts.gl_code`).
--   ٣) يعيد ترحيل تحويلات العهدة اللي من غير قيد. `_gl_post_entry_core`
--      بيمنع التكرار بمفتاح رجل الـout، فالنداء آمن لو القيد موجود.
--
-- **بيمس داتا:** بيضيف قيود لتحويلات كانت بدون قيد، وبيغيّر `gl_code` على
-- حسابات العهدة. مفيش صف بيتحذف.
--
-- **استثناء صريح: شركة محمد `b81c68cb…` مش بتتلمس خالص** — لا دليل حسابات،
-- ولا ربط، ولا قيود. ربط `gl_code` عندها بيغيّر سلوك تحويلاتها **المستقبلية**
-- (هتبقى تعمل قيود مكان ما كانت مش بتعمل)، وده تغيير في دفاتره محتاج موافقته.
-- الشرط `company_id::text not like 'b81c68cb%'` مكتوب في التلاتة. لو وافق،
-- بيتشال في ميجريشن تالي.
--
-- «قبل»:
--   select ct.company_id, count(*) as legs,
--          sum(case when ct.direction='out' then ct.amount else 0 end) as out_amount
--     from public.cash_transactions ct
--    where ct.source_type in ('custody_transfer_in','custody_transfer_out')
--      and not exists (select 1 from public.gl_journal_entries e
--                       where e.company_id = ct.company_id
--                         and e.source_type = 'custody_transfer'
--                         and e.source_id = ct.id)
--    group by 1 order by 2 desc;
--   select count(*) from public.cash_accounts ca
--    where ca.gl_code is null
--      and exists (select 1 from public.treasuries t
--                   where t.cash_account_id = ca.id and t.kind = 'rep_custody');
--
-- «بعد»: التانية لازم ترجع صفر.
-- الأولانية بتفضل ترجع **رجل واحدة لكل تحويل، وهي دايمًا `custody_transfer_in`** —
-- وده صح: القيد بيتسجّل على رجل الـ`out` بس (تحويل = قيد واحد بطرفين)، فرجل
-- الـ`in` مالهاش قيد مستقل بالتصميم. المعيار الصح:
--   ... and ct.direction = 'out'
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- ١) 1203 في دليل كل شركة عندها عهدة
-- ----------------------------------------------------------------------------
insert into public.gl_accounts (company_id, code, name, kind, normal_side)
select distinct t.company_id, '1203', 'عهد وأمانات الموظفين', 'asset', 'debit'
  from public.treasuries t
 where t.kind = 'rep_custody'
   and t.cash_account_id is not null
   and t.company_id::text not like 'b81c68cb%'
on conflict (company_id, code) do nothing;

-- ----------------------------------------------------------------------------
-- ٢) ربط حساب العهدة بـ1203
-- ----------------------------------------------------------------------------
update public.cash_accounts ca
   set gl_code = '1203'
 where ca.gl_code is null
   and ca.company_id::text not like 'b81c68cb%'
   and exists (
     select 1 from public.treasuries t
      where t.cash_account_id = ca.id
        and t.kind = 'rep_custody'
   );

-- ----------------------------------------------------------------------------
-- ٣) إعادة ترحيل تحويلات العهدة اللي من غير قيد
-- ----------------------------------------------------------------------------
create table if not exists public.gl_custody_link_20261225 (
  entry_id            uuid primary key,
  company_id          uuid not null,
  cash_transaction_id uuid not null,
  created_at          timestamptz not null default now()
);

do $do$
declare
  r record;
  v_entry uuid;
begin
  for r in
    select ct.id
      from public.cash_transactions ct
     where ct.source_type in ('custody_transfer_in', 'custody_transfer_out')
       and coalesce(ct.amount, 0) > 0
       and public.gl_ready(ct.company_id)
       and ct.company_id::text not like 'b81c68cb%'
       and not exists (
         select 1 from public.gl_journal_entries e
          where e.company_id = ct.company_id
            and e.source_type = 'custody_transfer'
            and e.source_id = ct.id
       )
     order by ct.company_id, ct.transaction_date
  loop
    begin
      v_entry := public.gl_post_cash_transfer(r.id);
      if v_entry is not null then
        insert into public.gl_custody_link_20261225
          (entry_id, company_id, cash_transaction_id)
        select v_entry, ct.company_id, ct.id
          from public.cash_transactions ct where ct.id = r.id
        on conflict (entry_id) do nothing;
      end if;
    exception
      when others then
        perform public.gl_record_error(
          (select company_id from public.cash_transactions where id = r.id),
          'custody_transfer', r.id, SQLERRM
        );
    end;
  end loop;
end;
$do$;

commit;
