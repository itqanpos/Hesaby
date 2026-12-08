// test/features/sales/statement_empty_period_test.dart
//
// A period with no movements must produce an empty statement, not a failure.
//
// The live report was: picking a date range in which the customer had no
// movement showed «تعذّر تحميل كشف الحساب» (the unknown-failure message) even
// though every request came back 200 with an empty body. This test pins the
// repository side of that: five empty answers must build an empty statement.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/sales/data/datasources/sales_remote_datasource.dart';
import 'package:hesabi/features/sales/data/models/customer_adjustment_model.dart';
import 'package:hesabi/features/sales/data/models/customer_payment_model.dart';
import 'package:hesabi/features/sales/data/models/sale_models.dart';
import 'package:hesabi/features/sales/data/models/sale_return_model.dart';
import 'package:hesabi/features/sales/data/repositories/customer_repository_impl.dart';
import 'package:hesabi/features/sales/domain/entities/customer_statement.dart';

/// Answers every statement query with an empty list, exactly like the live
/// database did for the empty periods.
class _EmptyRemote extends SalesRemoteDataSource {
  const _EmptyRemote() : super(null);

  @override
  Future<CustomerModel> getCustomer(String customerId) async => CustomerModel(
        id: customerId,
        companyId: 'company-1',
        name: 'عميل اختبار',
        balance: 0,
        isActive: true,
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      );

  @override
  Future<List<SaleModel>> listCustomerSales(
    String customerId, {
    DateTime? fromDate,
  }) async =>
      const <SaleModel>[];

  @override
  Future<List<CustomerPaymentModel>> listCustomerPayments(
    String customerId, {
    int? limit,
    DateTime? fromDate,
  }) async =>
      const <CustomerPaymentModel>[];

  @override
  Future<List<CustomerAdjustmentModel>> listCustomerAdjustments(
    String customerId, {
    DateTime? fromDate,
    DateTime? toDate,
  }) async =>
      const <CustomerAdjustmentModel>[];

  @override
  Future<List<SaleReturnModel>> listCustomerReturns(
    String customerId, {
    DateTime? fromDate,
  }) async =>
      const <SaleReturnModel>[];

  @override
  Future<List<Map<String, dynamic>>> listSalePaymentsForSales(
    List<String> saleIds,
  ) async =>
      const <Map<String, dynamic>>[];
}

void main() {
  group('statement for a period with no movements', () {
    test('builds an empty statement instead of failing', () async {
      const CustomerRepositoryImpl repository =
          CustomerRepositoryImpl(_EmptyRemote());

      final CustomerStatement statement = await repository.buildStatement(
        customerId: 'customer-1',
        fromDate: DateTime.utc(2026, 12, 8),
        toDate: DateTime.utc(2026, 12, 9, 23, 59, 59),
      );

      expect(statement.entries, isEmpty);
      expect(statement.openingBalance, 0);
      expect(statement.closingBalance.toDouble(), 0);
      expect(statement.fromDate, DateTime.utc(2026, 12, 8));
      expect(statement.toDate, DateTime.utc(2026, 12, 9, 23, 59, 59));
    });
  });
}
