-- 202612191400_member_rest_weekday.sql
--
-- يوم الراحة الأسبوعي بقى لكل عضو، مش إعداد عام للشركة.
-- المحل شغال كل يوم وكل موظف ليه يومه (قرار محمد 19 ديسمبر).
--
-- * company_members.rest_weekday: 1 = الاثنين … 7 = الأحد (نفس ترقيم
--   DateTime.weekday في التطبيق)، null = مفيش يوم راحة.
-- * company_settings.rest_weekday بيفضل موجود كافتراضي للموظف الجديد بس
--   (مش بيتقرا في الحضور لما العضو عنده يوم).
--
-- إضافي وآمن: عمود جديد nullable + check constraint. مفيش أي تعديل على
-- بيانات موجودة ولا على أي دالة.

begin;

alter table public.company_members
  add column if not exists rest_weekday smallint;

comment on column public.company_members.rest_weekday is
  'يوم الراحة الأسبوعي للعضو: 1 = الاثنين … 7 = الأحد، NULL = مفيش. '
  'بيتحسب في الحضور كيوم راحة مش غياب.';

do $guard$
begin
  if not exists (
    select 1
      from pg_constraint
     where conname = 'company_members_rest_weekday_range'
       and conrelid = 'public.company_members'::regclass
  ) then
    alter table public.company_members
      add constraint company_members_rest_weekday_range
      check (rest_weekday is null or (rest_weekday between 1 and 7));
  end if;
end
$guard$;

commit;
