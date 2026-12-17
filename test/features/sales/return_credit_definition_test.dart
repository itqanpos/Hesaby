// test/features/sales/return_credit_definition_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/sales/data/datasources/sales_remote_datasource.dart';
import 'package:hesabi/features/sales/data/models/customer_adjustment_model.dart';
import 'package:hesabi/features/sales/data/models/customer_payment_model.dart';
import 'package:hesabi/features/sales/data/models/sale_models.dart';
import 'package:hesabi/features/sales/data/models/sale_return_model.dart';
import 'package:hesabi/features/sales/data/repositories/customer_repository_impl.dart';
import 'package:hesabi/features/sales/domain/entities/customer_statement.dart';

/// الجزء الدائن هو اللي بيلمس رصيد العميل، مش إجمالي المرتجع:
/// «خصم من الرصيد» = الإجمالي، ومرتجع الكاش = الزيادة عن اللي اتحصّل.
/// ده نفس اللي تريجر `apply_sale_return_status_change` بيكتبه في
/// `customers.balance`، وكشف الحساب لازم يقول نفس الرقم.
class _FakeReturnsRemote extends SalesRemoteDataSource {
  _FakeReturnsRemote(this.returns) : super(null);

  final List<SaleReturnModel> returns;

  @override
  Future<CustomerModel> getCustomer(String customerId) async => CustomerModel(
        id: customerId,
        companyId: 'company-1',
        name: 'عميل تجريبي',
        balance: 0,
        isActive: true,
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      );

  @override
  Future<List<SaleModel>> listCustomerSales(
    String customerId, {
    DateTime? fromDate,
    DateTime? toDate,
  }) async =>
      const <SaleModel>[];

  @override
  Future<List<CustomerPaymentModel>> listCustomerPayments(
    String customerId, {
    int? limit,
    DateTime? fromDate,
    DateTime? toDate,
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
      returns;
}

SaleReturnModel _return({
  required String id,
  required String refundMethod,
  required double total,
  required double credit,
  String status = 'confirmed',
}) {
  return SaleReturnModel(
    id: id,
    companyId: 'company-1',
    branchId: 'branch-1',
    customerId: 'customer-1',
    returnDate: DateTime.utc(2026, 3, 1),
    status: status,
    subtotal: total,
    discount: 0,
    taxAmount: 0,
    total: total,
    refundMethod: refundMethod,
    cashRefundAmount: total - credit,
    creditAmount: credit,
    createdAt: DateTime.utc(2026, 3, 1),
    updatedAt: DateTime.utc(2026, 3, 1),
  );
}

void main() {
  Future<double> creditOf(List<SaleReturnModel> returns) async {
    final CustomerStatement statement =
        await CustomerRepositoryImpl(_FakeReturnsRemote(returns))
            .buildStatement(customerId: 'customer-1');
    return statement.entries
        .where((CustomerStatementEntry e) => e.credit > 0)
        .fold<double>(0, (double sum, CustomerStatementEntry e) => sum + e.credit);
  }

  test('إشعار دائن بيخصم إجمالي المرتجع', () async {
    expect(
      await creditOf(<SaleReturnModel>[
        _return(id: 'r1', refundMethod: 'credit_note', total: 829.45, credit: 829.45),
      ]),
      829.45,
    );
  });

  test('مرتجع كاش على فاتورة مش مدفوعة بيتخصم بجزئه الدائن كله', () async {
    // فاتورة 1000 مش مدفوعة، مرتجع 300 كاش: مفيش كاش خرج، فالـ300 رصيد.
    expect(
      await creditOf(<SaleReturnModel>[
        _return(id: 'r2', refundMethod: 'cash', total: 300, credit: 300),
      ]),
      300,
    );
  });

  test('مرتجع كاش مدفوع بالكامل مابيلمسش الرصيد', () async {
    expect(
      await creditOf(<SaleReturnModel>[
        _return(id: 'r3', refundMethod: 'cash', total: 10, credit: 0),
      ]),
      0,
    );
  });

  test('مرتجع «بدون استرداد» مابيلمسش الرصيد', () async {
    expect(
      await creditOf(<SaleReturnModel>[
        _return(id: 'r4', refundMethod: 'none', total: 50, credit: 0),
      ]),
      0,
    );
  });
}
