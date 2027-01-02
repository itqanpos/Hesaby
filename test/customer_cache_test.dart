// test/customer_cache_test.dart
//
// قايمة العملاء على الجهاز.
//
// البيع الآجل أوفلاين محتاج عميل يختاره، والتحصيل من شاشة العميل مابيبدأش من
// غير القايمة. الاختبارات بتثبّت إن الحقول كلها بترجع زي ما هي (خصوصًا حد
// الائتمان: `null` = مفيش حد، مش صفر) وإن الشركات ما بتتسرّبش لبعض.

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hesabi/core/cache/json_local_cache.dart';
import 'package:hesabi/features/sales/data/customer_cache.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';

Customer _customer({String id = 'cust-1', double? creditLimit}) => Customer(
      id: id,
      companyId: 'c-1',
      name: 'أحمد',
      code: 'C-1',
      phone: '01000000000',
      email: 'a@example.com',
      address: 'المنصورة',
      notes: 'ملاحظة',
      latitude: 31.04,
      longitude: 31.38,
      balance: 125.5,
      isActive: true,
      creditLimit: creditLimit,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 12, 1),
    );

Future<JsonLocalCache> _cache() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  return JsonLocalCache(await SharedPreferences.getInstance());
}

void main() {
  test('كل الحقول بترجع زي ما هي', () async {
    final JsonLocalCache cache = await _cache();
    final Customer customer = _customer(creditLimit: 5000);

    await saveCachedCustomers(
      cache,
      companyId: 'c-1',
      customers: <Customer>[customer],
    );

    final List<Customer>? back = loadCachedCustomers(cache, companyId: 'c-1');

    expect(back, <Customer>[customer]);
    expect(back!.single.balance, 125.5);
    expect(back.single.creditLimit, 5000);
    expect(back.single.phone, '01000000000');
  });

  test('حد الائتمان الفاضي بيفضل فاضي مش صفر', () async {
    final JsonLocalCache cache = await _cache();

    await saveCachedCustomers(
      cache,
      companyId: 'c-1',
      customers: <Customer>[_customer()],
    );

    final Customer back = loadCachedCustomers(cache, companyId: 'c-1')!.single;

    expect(back.creditLimit, isNull);
    expect(back.hasCreditLimit, isFalse);
  });

  test('شركة تانية مالهاش نسخة', () async {
    final JsonLocalCache cache = await _cache();

    await saveCachedCustomers(
      cache,
      companyId: 'c-1',
      customers: <Customer>[_customer()],
    );

    expect(loadCachedCustomers(cache, companyId: 'c-2'), isNull);
  });
}
