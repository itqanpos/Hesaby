-- ============================================================================
-- ROLLBACK — ترجيع write_sale_balance_snapshot لنسخة 202612161000 (اللي بتقرا
-- الصف من الجدول وبتنادي recompute_sale_balance_snapshot).
--
-- تحذير: الترجيع بيرجّع الباج — لو التريجر BEFORE، الفواتير هتتأكد من غير
-- snapshot. متستخدمهوش غير لو الإصلاح نفسه كسر حاجة أوضح.
-- آمن يتكرر.
-- ============================================================================

begin;

create or replace function public.write_sale_balance_snapshot()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'auth'
as $function$
begin
  if new.status <> 'confirmed'
     or new.customer_id is null
     or new.balance_snapshot_at is not null then
    return new;
  end if;

  begin
    perform public.recompute_sale_balance_snapshot(new.id);
  exception
    when others then
      -- الفشل مش بيمنع البيع، بس مفيش صمت: التحذير بيتسجل في لوج Postgres
      -- برقم الفاتورة وكود الخطأ ونصه.
      raise warning
        'write_sale_balance_snapshot: snapshot فشل للفاتورة % (SQLSTATE %): %',
        new.id, sqlstate, sqlerrm;
  end;

  return new;
end;
$function$;

commit;
