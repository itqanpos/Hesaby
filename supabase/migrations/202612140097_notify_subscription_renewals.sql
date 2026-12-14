-- 202612140097_notify_subscription_renewals.sql

begin;

-- الحدث 4: تذكير تجديد الاشتراك للمالك.
--
--   v_days < 0  → «اشتراكك انتهى»        (مرة واحدة لكل تاريخ انتهاء)
--   v_days = 0  → «اشتراكك بينتهي النهاردة»
--   v_days = 3  → «اشتراكك بيتجدد بعد 3 أيام»
--   1 و2        → مفيش إشعار (القرار: 3 أيام + يوم الانتهاء بس)
--
-- تاريخ الانتهاء = coalesce(subscribed_until, subscription_end): الأول هو
-- المسار الحقيقي، والتاني بيتكتب من دالة تجديد واحدة. فيه شركة عندها التاني
-- بس، فقراءة الأول لوحده كانت هتعتبرها منتهية وهي مدفوعة.
--
-- الدالة **مش مجدولة** على حاجة: الجدولة job يومي (04:00 UTC) والقرار
-- تشغيلي. الدالة idempotent فالتشغيل المتكرر آمن.

create or replace function public.notify_subscription_renewals()
returns integer
language plpgsql
security definer
set search_path = public, auth
as $function$
declare
  v_count   integer := 0;
  v_today   date;
  v_due     date;
  v_days    integer;
  v_tz      text;
  v_key     text;
  v_title   text;
  v_body    text;
  r         record;
begin
  for r in
    select c.id,
           c.name,
           c.timezone,
           c.subscribed_until,
           c.subscription_end
      from public.companies c
     where coalesce(c.is_lifetime, false) = false
       and coalesce(c.subscribed_until, c.subscription_end) is not null
  loop
    -- كل شركة في بلوك لوحدها: `timezone` عمود نص حر، وشركة واحدة بتوقيت
    -- بايظ (أو أي خطأ غير متوقع) ما توقفش التقرير لباقي الشركات.
    begin
      v_tz := coalesce(nullif(btrim(r.timezone), ''), 'Africa/Cairo');

      -- توقيت الشركة، مش UTC: الساعة ١١ مساءً في القاهرة لسه «النهاردة»،
      -- وUTC لسه في اليوم اللي قبله.
      v_today := (now() at time zone v_tz)::date;
      v_due   := (coalesce(r.subscribed_until, r.subscription_end) at time zone v_tz)::date;
      v_days  := v_due - v_today;

      if v_days > 3 then
        continue;
      end if;

      if v_days < 0 then
        -- الشركة منتهية من زمان: إشعار واحد لكل تاريخ انتهاء، مش كل يوم.
        -- والحد الأدنى -30 يوم عشان أول تشغيل ما يبعتش لكل المتوقفين القدام
        -- مرة واحدة.
        if v_days < -30 then
          continue;
        end if;
        v_title := 'اشتراكك انتهى';
        v_body  := 'الاشتراك انتهى يوم ' || to_char(v_due, 'YYYY/MM/DD') || '.';
        v_key   := 'renewal:' || r.id::text || ':expired:' || to_char(v_due, 'YYYY-MM-DD');
      elsif v_days = 0 then
        v_title := 'اشتراكك بينتهي النهاردة';
        v_body  := 'الاشتراك بينتهي يوم ' || to_char(v_due, 'YYYY/MM/DD') || '.';
        v_key   := 'renewal:' || r.id::text || ':0:' || to_char(v_today, 'YYYY-MM-DD');
      elsif v_days = 3 then
        v_title := 'اشتراكك بيتجدد بعد 3 أيام';
        v_body  := 'الاشتراك بينتهي يوم ' || to_char(v_due, 'YYYY/MM/DD') || '.';
        v_key   := 'renewal:' || r.id::text || ':3:' || to_char(v_today, 'YYYY-MM-DD');
      else
        -- فاضل يوم أو يومين: مفيش إشعار.
        continue;
      end if;

      v_count := v_count + public.notify_roles(
        p_company_id    => r.id,
        p_roles         => array['owner'],
        p_type          => 'subscription_renewal',
        p_severity      => case when v_days <= 0 then 'critical' else 'warning' end,
        p_title         => v_title,
        p_body          => v_body,
        p_route         => 'subscription',
        p_entity_id     => r.id,
        p_dedupe_prefix => v_key
      );
    exception
      when others then
        continue;
    end;
  end loop;

  return v_count;
end;
$function$;

comment on function public.notify_subscription_renewals() is
  'Sends the subscription renewal reminder to company owners: 3 days before '
  'expiry and on the day itself, plus one "expired" notice per expiry date '
  '(no repeats, floor of 30 days back). Expiry date is '
  'coalesce(subscribed_until, subscription_end), read in the company timezone. '
  'Idempotent per company/stage/day; safe to run more than once a day.';

-- بتتندى من مجدول (service_role) أو من SQL مباشرة، مش من التطبيق.
revoke all on function public.notify_subscription_renewals() from public;
revoke all on function public.notify_subscription_renewals() from anon;
revoke all on function public.notify_subscription_renewals() from authenticated;
grant execute on function public.notify_subscription_renewals() to service_role;

-- التحقق اليدوي (بدون إرسال): كم شركة مستحقة النهاردة؟
--   select c.id, c.name,
--          (coalesce(c.subscribed_until, c.subscription_end) at time zone c.timezone)::date
--            - (now() at time zone c.timezone)::date as days_left
--     from public.companies c
--    where coalesce(c.is_lifetime,false) = false
--      and coalesce(c.subscribed_until, c.subscription_end) is not null;

commit;
