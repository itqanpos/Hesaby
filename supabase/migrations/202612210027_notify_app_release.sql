-- 202612210027_notify_app_release.sql
-- ٣ منطقها مختلف — notify_app_release()
--
-- مسحوبة من القاعدة الحية (pg_get_functiondef) بتاريخ 2026-12-21 — مش من snapshot.
-- الملف متطابق مع الحي وقت السحب. محدش يشغّله غير محمد، ومفيش أي كتابة اتعملت من الوكيل.

CREATE OR REPLACE FUNCTION public.notify_app_release()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_url   text := nullif(btrim(coalesce(new.download_url, '')), '');
  v_title text;
  v_body  text;
  v_key   text;
  r       record;
begin
  if new.build_number is null or new.build_number <= 0 then
    return new;
  end if;

  v_title := (case when coalesce(new.is_mandatory, false)
                   then 'تحديث إجباري: الإصدار '
                   else 'تحديث جديد متوفر: الإصدار ' end)
             || coalesce(new.version_name, new.build_number::text);

  v_body := coalesce(
    nullif(btrim(coalesce(new.release_notes, '')), ''),
    'اضغط لتحميل التحديث الجديد.'
  );

  if v_url is not null then
    v_body := v_body || ' · ' || v_url;
  end if;

  v_body := left(v_body, 950);

  v_key := 'app_release:' || new.build_number::text;

  for r in select c.id from public.companies c loop
    perform public.notify_company(
      r.id, 'app_update', 'info', v_title, v_body, null, new.id, v_key
    );
  end loop;

  return new;
exception
  when others then
    return new;
end;
$function$;

-- md5(prosrc) على الحي: 15576374ef194a4e848d0e666af56299
