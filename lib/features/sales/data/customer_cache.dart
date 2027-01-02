// lib/features/sales/data/customer_cache.dart
//
// قايمة العملاء على الجهاز.
//
// البيع الآجل أوفلاين محتاج الكاشير يختار عميل. `customersProvider` كانت قراءة
// شبكة صافية، فأوفلاين القايمة فاضية → مفيش اختيار عميل → البيع الآجل واقف،
// والتحصيل من شاشة العميل مابيبدأش أصلًا.
//
// نفس قاعدة باقي الكاش: قراءة ناجحة بتتحفظ، وفشل شبكة بيرجّع آخر نسخة لنفس
// الشركة. مفيش نسخة = الخطأ زي الأول — مفيش عميل مخترع.

import '../../../core/cache/json_local_cache.dart';
import '../domain/entities/sale_entities.dart';

/// بادئة كاش العملاء في [JsonLocalCache].
const String customersCachePrefix = 'customers';

Future<void> saveCachedCustomers(
  JsonLocalCache cache, {
  required String companyId,
  required List<Customer> customers,
}) =>
    cache.saveList(
      prefix: customersCachePrefix,
      companyId: companyId,
      items: customers.map(encodeCustomer).toList(growable: false),
    );

List<Customer>? loadCachedCustomers(
  JsonLocalCache cache, {
  required String companyId,
}) {
  final List<Map<String, dynamic>>? rows = cache.loadList(
    prefix: customersCachePrefix,
    companyId: companyId,
  );
  if (rows == null) return null;
  return rows
      .map(decodeCustomer)
      .where((Customer c) => c.id.isNotEmpty)
      .toList(growable: false);
}

Map<String, Object?> encodeCustomer(Customer customer) => <String, Object?>{
      'id': customer.id,
      'company_id': customer.companyId,
      'name': customer.name,
      'code': customer.code,
      'phone': customer.phone,
      'email': customer.email,
      'address': customer.address,
      'notes': customer.notes,
      'latitude': customer.latitude,
      'longitude': customer.longitude,
      'balance': customer.balance,
      'is_active': customer.isActive,
      'credit_limit': customer.creditLimit,
      'created_at': customer.createdAt.toIso8601String(),
      'updated_at': customer.updatedAt.toIso8601String(),
    };

Customer decodeCustomer(Map<String, dynamic> row) => Customer(
      id: (row['id'] as String?) ?? '',
      companyId: (row['company_id'] as String?) ?? '',
      name: (row['name'] as String?) ?? '',
      code: row['code'] as String?,
      phone: row['phone'] as String?,
      email: row['email'] as String?,
      address: row['address'] as String?,
      notes: row['notes'] as String?,
      latitude: (row['latitude'] as num?)?.toDouble(),
      longitude: (row['longitude'] as num?)?.toDouble(),
      balance: (row['balance'] as num?)?.toDouble() ?? 0,
      isActive: row['is_active'] != false,
      creditLimit: (row['credit_limit'] as num?)?.toDouble(),
      createdAt: _date(row['created_at']),
      updatedAt: _date(row['updated_at']),
    );

DateTime _date(Object? value) =>
    DateTime.tryParse((value as String?) ?? '') ??
    DateTime.fromMillisecondsSinceEpoch(0);
