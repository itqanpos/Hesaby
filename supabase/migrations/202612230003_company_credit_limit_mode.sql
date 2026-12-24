-- وضع حد الائتمان على مستوى الشركة: تحذير (warn) أو منع (block).
--
-- الافتراضي 'warn' = نفس السلوك الحالي بالحرف: نقطة البيع بتحذّر الكاشير
-- والبيع بيكمل لو الكاشير أكّد. 'block' = نقطة البيع ترفض البيع اللي يعدّي
-- حد الائتمان.
--
-- العمود ده إعداد بس. مفيش أي منطق في القاعدة: التطبيق هو اللي بيقراه
-- وينفّذ التحذير أو المنع. مفيش trigger ولا قيد بيمنع بيع — القرار في الكود
-- عشان يبان في الشاشة برسالة مفهومة، ويتغيّر من الإعدادات من غير ميجريشن.
--
-- ملاحظة: العمود ده كان موجود على الإنتاج من غير ميجريشن في الريبو (انحراف
-- سكيما، اتقفل ٢٤ ديسمبر). الميجريشن مكتوب idempotent عشان يشتغل على الحي
-- اللي فيه العمود والقيد خلاص، وعلى أي بيئة جديدة فيها ولا حاجة.
begin;

alter table public.companies
  add column if not exists credit_limit_mode text not null default 'warn';

do $$
begin
  if not exists (
    select 1 from pg_constraint
     where conrelid = 'public.companies'::regclass
       and conname = 'companies_credit_limit_mode_valid'
  ) then
    alter table public.companies
      add constraint companies_credit_limit_mode_valid
        check (credit_limit_mode in ('warn', 'block'));
  end if;
end
$$;

comment on column public.companies.credit_limit_mode is
  'وضع حد الائتمان في نقطة البيع: warn = تحذير بس (الافتراضي)، block = منع البيع اللي يعدّي الحد.';

commit;
