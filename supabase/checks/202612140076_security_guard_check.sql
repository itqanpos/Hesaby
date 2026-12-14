-- Read-only فحص قبل/بعد 202612140076: بيوريك الحالات اللي الحارس الجديد هيمنعها.
-- شغّله في Supabase SQL editor. مفيش أي كتابة.

-- 1) أعضاء admin/manager نشطين — دول اللي كانوا يقدروا يرقّوا نفسهم owner.
select cm.company_id, cm.user_id, cm.role
  from public.company_members cm
 where cm.is_active
   and cm.role in ('admin', 'manager')
 order by cm.company_id, cm.role;

-- 2) شركات فيها أكتر من owner (مسموح، بس للعلم).
select company_id, count(*) as owners
  from public.company_members
 where role = 'owner' and is_active
 group by company_id
having count(*) > 1;

-- 3) ورديات مفتوحة لشخص وشركة، للتأكد إن الإغلاق هيلاقي صاحبها.
select s.id, s.company_id, s.user_id, s.status, s.opened_at
  from public.shifts s
 where s.status = 'open'
 order by s.opened_at desc
 limit 50;
