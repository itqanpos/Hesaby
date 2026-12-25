-- ============================================================================
-- rollback: 202612253000_seed_company_units.sql
--
-- بيشيل التريجر والدالتين. **الوحدات اللي اتزرعت بتفضل** — أي شركة اتعملت
-- بعد التنفيذ عندها وحدات، وممكن أصناف مربوطة بيها؛ مسحها هيكسر الأصناف.
-- ============================================================================

begin;

drop trigger if exists zz_seed_company_units_on_company on public.companies;
drop function if exists public.zz_seed_company_units_on_company();
drop function if exists public.seed_company_units(uuid);

commit;
