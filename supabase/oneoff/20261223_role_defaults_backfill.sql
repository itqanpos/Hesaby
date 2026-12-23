-- 20261223_role_defaults_backfill.sql
-- ملف اتجاه واحد: بيطبّق مصفوفة الأدوار على الأعضاء **الموجودين**.
--
-- ليه: التريجر (202612230004) بيشتغل على الإنشاء وعند تغيير الدور بس،
-- فالأعضاء الحاليين قايمة الممنوع بتاعتهم فاضية = كل الصلاحيات.
--
-- القاعدة: **بس اللي قايمته فاضية**. أي عضو قايمته اتعدّلت بإيد (فيها أي
-- كود) مايتلمسش. المالك مايتلمسش أصلًا (قايمته مالهاش معنى).
--
-- تطبيق المصفوفة على الأعضاء الموجودين بيحتاج موافقة صريحة قبل التنفيذ،
-- والملف ده مش بيتشغّل تلقائيًا مع الميجريشنز.
-- مفيش rollback في نفس الملف — لو محتاج ترجع، خُد نسخة من
-- (id, role, denied_permissions) قبل التنفيذ.
--
-- التنفيذ: devops بس، على القاعدة الحية، بعد ميجريشن 202612230004.

begin;

-- نسخة قبل التغيير، عشان الرجوع يبقى ممكن.
create table if not exists public._backup_denied_permissions_20261223 as
select m.id, m.company_id, m.role, m.denied_permissions, now() as taken_at
from public.company_members m
where m.role <> 'owner'
  and (m.denied_permissions is null or cardinality(m.denied_permissions) = 0);

update public.company_members m
set denied_permissions = public.role_denied_permissions(m.role),
    updated_at = now()
where m.role <> 'owner'
  and (m.denied_permissions is null or cardinality(m.denied_permissions) = 0)
  and cardinality(public.role_denied_permissions(m.role)) > 0;

commit;
