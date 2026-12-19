-- ============================================================================
-- 202612191300_company_settings_rest_day.sql
--
-- قرار محمد (19 ديسمبر): لكل شركة **يوم راحة أسبوعي** اختياري، وشاشة الحضور
-- مش بتحسبه غياب.
--
--   * عمود واحد nullable على `company_settings`: `rest_weekday` (1 = الاثنين
--     … 7 = الأحد، نفس ترقيم DateTime.weekday). NULL = مفيش يوم راحة —
--     وده الافتراضي، فمفيش أي تغيير سلوك لحد ما الشركة تختار.
--   * مفيش داتا بتتلمس، ومفيش backfill.
--   * الحساب نفسه في التطبيق (شاشة الحضور) مش في القاعدة، فمفيش دالة هنا.
--
-- Idempotent — آمن يتنفذ أكتر من مرة.
-- ============================================================================

begin;

alter table public.company_settings
  add column if not exists rest_weekday smallint;

comment on column public.company_settings.rest_weekday is
  'يوم الراحة الأسبوعي للشركة: 1 = الاثنين … 7 = الأحد (نفس ترقيم DateTime.weekday). NULL = مفيش يوم راحة. الحضور مش بيحسبه غياب.';

-- القيد: 1..7 أو NULL. بنضيفه مرة واحدة بس (مفيش drop).
do $guard$
begin
  if not exists (
    select 1 from pg_constraint
     where conname = 'company_settings_rest_weekday_check'
       and conrelid = 'public.company_settings'::regclass
  ) then
    alter table public.company_settings
      add constraint company_settings_rest_weekday_check
      check (rest_weekday is null or rest_weekday between 1 and 7);
  end if;
end;
$guard$;

commit;
