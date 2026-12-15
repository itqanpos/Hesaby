// test/features/sales/sales_list_pagination_test.dart
//
// قايمة الفواتير بتتقري صفحة ورا صفحة. الاختبار ده بيثبّت قاعدتين:
//   1) الصفحة بتتضاف على المحمّل؛ مش بتنزّل القايمة كلها تاني.
//   2) زر «تحميل المزيد» بيختفي عند آخر صفحة (صفحة أقصر من حجم الصفحة)،
//      وده اللي كان مستحيل قبل كده: السيرفر بيرجع 1000 صف كحد أقصى، فالزر
//      كان بيفضل ظاهر وكل ضغطة بترجع نفس الصفحة.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';

final DateTime _at = DateTime(2026, 12, 15, 10);

Sale _sale(String id) => Sale(
      id: id,
      companyId: 'company-1',
      branchId: 'branch-1',
      saleDate: _at,
      status: SaleStatus.confirmed,
      subtotal: 100,
      discount: 0,
      taxAmount: 0,
      total: 100,
      paidAmount: 100,
      paymentStatus: PaymentStatus.paid,
      createdAt: _at,
      updatedAt: _at,
    );

List<Sale> _page(int from, int count) =>
    <Sale>[for (int i = 0; i < count; i++) _sale('sale-${from + i}')];

void main() {
  test('a full page keeps "load more" available', () {
    final SalesPageAppend appended = appendSalesPage(
      current: _page(0, salesListPageSize),
      page: _page(salesListPageSize, salesListPageSize),
      pageSize: salesListPageSize,
    );

    expect(appended.items.length, salesListPageSize * 2);
    expect(appended.hasMore, isTrue);
  });

  test('a short page is the last one and hides "load more"', () {
    final SalesPageAppend appended = appendSalesPage(
      current: _page(0, salesListPageSize),
      page: _page(salesListPageSize, 40),
      pageSize: salesListPageSize,
    );

    expect(appended.items.length, salesListPageSize + 40);
    expect(appended.hasMore, isFalse);
  });

  test('an empty page ends the list without duplicating anything', () {
    final List<Sale> loaded = _page(0, salesListPageSize);
    final SalesPageAppend appended = appendSalesPage(
      current: loaded,
      page: const <Sale>[],
      pageSize: salesListPageSize,
    );

    expect(appended.items.length, loaded.length);
    expect(appended.hasMore, isFalse);
  });

  test('re-asking the same offset does not duplicate invoices', () {
    final List<Sale> loaded = _page(0, salesListPageSize);
    final SalesPageAppend appended = appendSalesPage(
      current: loaded,
      // نفس الصفحة الأولى (إعادة محاولة بعد فشل): لازم تتجاهل المكرر.
      page: _page(0, salesListPageSize),
      pageSize: salesListPageSize,
    );

    expect(appended.items.length, salesListPageSize);
    expect(
      appended.items.map((Sale s) => s.id).toSet().length,
      salesListPageSize,
    );
  });
}
