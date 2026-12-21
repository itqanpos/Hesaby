-- 202612210019_get_sync_overview.sql
-- ٣ منطقها مختلف — get_sync_overview()
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.get_sync_overview()
 RETURNS TABLE(devices_total integer, devices_active_24h integer, devices_active_7d integer, devices_stale_30d integer, devices_never_synced integer, invoices_with_device integer, invoices_synced integer, invoices_pending integer, computed_at timestamp with time zone, devices json)
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
DECLARE
    v_computed_at timestamptz := now();
BEGIN
    -- التحقق من صلاحية أدمن المنصة
    IF NOT EXISTS (
        SELECT 1 FROM public.profiles 
        WHERE user_id = auth.uid() AND is_platform_admin = true
    ) THEN
        RAISE EXCEPTION 'Access denied. Platform admin only.' USING ERRCODE = '42501';
    END IF;

    RETURN QUERY
    WITH device_stats AS (
        -- نستخدم client_uuid كمعرف للجهاز، و updated_at كوقت للمزامنة
        SELECT
            COALESCE(s.client_uuid::text, 'unknown') AS device_id,
            c.name AS company_name,
            count(s.id)::int AS invoices_count,
            max(s.updated_at) AS last_sync_at,
            max(s.created_at) AS last_activity_at
        FROM public.sales s
        LEFT JOIN public.companies c ON c.id = s.company_id
        WHERE s.client_uuid IS NOT NULL
        GROUP BY s.client_uuid, c.name
    ),
    device_list AS (
        SELECT
            ds.device_id,
            ds.company_name,
            ds.invoices_count,
            ds.last_sync_at,
            ds.last_activity_at
        FROM device_stats ds
    )
    SELECT
        -- إحصائيات الأجهزة
        (SELECT count(*)::int FROM device_list) AS devices_total,
        (SELECT count(*)::int FROM device_list WHERE last_sync_at >= v_computed_at - interval '24 hours') AS devices_active_24h,
        (SELECT count(*)::int FROM device_list WHERE last_sync_at >= v_computed_at - interval '7 days') AS devices_active_7d,
        (SELECT count(*)::int FROM device_list WHERE last_sync_at < v_computed_at - interval '30 days') AS devices_stale_30d,
        0 AS devices_never_synced, -- لا يوجد عمود لمعرفة إذا لم يزامن أبداً
        -- إحصائيات الفواتير
        (SELECT count(*)::int FROM public.sales WHERE client_uuid IS NOT NULL) AS invoices_with_device,
        (SELECT count(*)::int FROM public.sales WHERE client_uuid IS NOT NULL AND status = 'confirmed') AS invoices_synced,
        (SELECT count(*)::int FROM public.sales WHERE client_uuid IS NOT NULL AND status != 'confirmed') AS invoices_pending,
        -- وقت الحساب
        v_computed_at AS computed_at,
        -- قائمة الأجهزة
        COALESCE(
            json_agg(
                json_build_object(
                    'device_id', dl.device_id,
                    'company_name', dl.company_name,
                    'invoices_count', dl.invoices_count,
                    'last_sync_at', dl.last_sync_at,
                    'last_activity_at', dl.last_activity_at
                )
            ) FILTER (WHERE dl.device_id IS NOT NULL),
            '[]'::json
        ) AS devices
    FROM device_list dl;
END;
$function$;

-- md5(prosrc) على الحي: 9ceae570489fea73a291f1de21428ab0
