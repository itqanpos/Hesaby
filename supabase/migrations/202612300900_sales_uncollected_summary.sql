-- 202612300900_sales_uncollected_summary.sql
--
-- شاشة «فواتير البيع» بتفتح بنداءين على نفس الدالة:
--   sales_uncollected_total(company, branch, from: بداية الشهر, to: نهاية الشهر)
--   sales_uncollected_total(company, branch)                    -- كل الفترات
-- والاتنين بيرجعوا في نفس الكارت (رقم الشهر + سطر «فيه مستحق قديم»).
--
-- الدالة دي بتجمعهم في نداء واحد. مش بتغيّر أي منطق: بتنادي نفس الدالة
-- الموجودة مرتين جوه القاعدة، فالأرقام هي هي بالحرف.
--
-- المكسب المتوقع: طلب شبكة أقل على شاشة الفواتير (8 → 7). القياس الحالي من
-- `perf_samples`: كل نداء RPC على أندرويد ~650-950ms، والطلبات بتتبعت مع بعض
-- فالمكسب في زمن الانتظار الفعلي محدود (اللي بيوصل متأخر هو اللي بيحدد)،
-- لكن بيقلل الازدحام على نفس الاتصال (سوبابيز بيفتح عدد محدود من الطلبات
-- المتوازية، فالزيادة بتصطف ورا بعضها وتستنى RTT كامل إضافي).
--
-- آمنة تتطبّق لوحدها: `create or replace` لدالة جديدة، مفيش أي تغيير على
-- الجداول أو الدالة القديمة، والتطبيق القديم بيكمل شغال زي ما هو.

create or replace function public.sales_uncollected_summary(
  p_company_id uuid,
  p_branch_id uuid default null,
  p_month_from timestamptz default null,
  p_month_to timestamptz default null
)
returns jsonb
language sql
stable
set search_path to 'public'
as $function$
  select jsonb_build_object(
    'month',
    public.sales_uncollected_total(
      p_company_id,
      p_branch_id,
      null,
      null,
      p_month_from,
      p_month_to
    ),
    'all_time',
    public.sales_uncollected_total(
      p_company_id,
      p_branch_id
    )
  );
$function$;

comment on function public.sales_uncollected_summary(uuid, uuid, timestamptz, timestamptz) is
  '«غير المحصل» لشهر معيّن وكل الفترات في نداء واحد — بيوفّر رحلة شبكة على شاشة فواتير البيع.';

-- نفس صلاحيات الدالة الأصلية: التنفيذ للي داخلين بس، والـRLS شغال جواها
-- لأنها SECURITY INVOKER زي sales_uncollected_total.
revoke all on function public.sales_uncollected_summary(uuid, uuid, timestamptz, timestamptz) from public;
grant execute on function public.sales_uncollected_summary(uuid, uuid, timestamptz, timestamptz) to authenticated;
