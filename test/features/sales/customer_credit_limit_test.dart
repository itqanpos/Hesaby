// test/features/sales/customer_credit_limit_test.dart
//
// حد الائتمان: قراية العمود من الخريطة، والقراءات اللي الشاشات بتستخدمها
// (عدّى / قرّب / المتبقي)، والتحذير في نقطة البيع.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/companies/data/models/company_model.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/pos/pos_payment_split.dart';
import 'package:hesabi/features/sales/data/models/sale_models.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';

Customer _customer({double balance = 0, double? creditLimit}) {
  return Customer(
    id: 'c1',
    companyId: 'co1',
    name: 'عميل',
    balance: balance,
    creditLimit: creditLimit,
    isActive: true,
    createdAt: DateTime.utc(2026, 1, 1),
    updatedAt: DateTime.utc(2026, 1, 1),
  );
}

void main() {
  group('قراية العمود من الخريطة', () {
    test('credit_limit بيوصل للكيان', () {
      final CustomerModel model = CustomerModel.fromMap(<String, dynamic>{
        'id': 'c1',
        'company_id': 'co1',
        'name': 'عميل',
        'balance': 1500,
        'credit_limit': 5000,
        'is_active': true,
        'created_at': '2026-01-01T00:00:00Z',
        'updated_at': '2026-01-01T00:00:00Z',
      });
      final Customer customer = model.toEntity();
      expect(customer.creditLimit, 5000);
      expect(customer.hasCreditLimit, isTrue);
      expect(customer.creditRemaining, 3500);
    });

    test('عمود فاضي = مفيش حد، مش صفر', () {
      final CustomerModel model = CustomerModel.fromMap(<String, dynamic>{
        'id': 'c1',
        'company_id': 'co1',
        'name': 'عميل',
        'balance': 9000,
        'credit_limit': null,
        'is_active': true,
        'created_at': '2026-01-01T00:00:00Z',
        'updated_at': '2026-01-01T00:00:00Z',
      });
      final Customer customer = model.toEntity();
      expect(customer.creditLimit, isNull);
      expect(customer.hasCreditLimit, isFalse);
      expect(customer.isOverCreditLimit, isFalse);
      expect(customer.isNearCreditLimit, isFalse);
      expect(customer.creditRemaining, isNull);
    });
  });

  group('قراءات الحد', () {
    test('صفر مش حد — الرصيد مايتقفلش بيه', () {
      final Customer customer = _customer(balance: 100, creditLimit: 0);
      expect(customer.hasCreditLimit, isFalse);
      expect(customer.isOverCreditLimit, isFalse);
    });

    test('الرصيد أقل من الحد', () {
      final Customer customer = _customer(balance: 7000, creditLimit: 10000);
      expect(customer.isOverCreditLimit, isFalse);
      expect(customer.isNearCreditLimit, isFalse);
      expect(customer.creditRemaining, 3000);
    });

    test('٨٠٪ = قرّب من الحد', () {
      final Customer customer = _customer(balance: 8000, creditLimit: 10000);
      expect(customer.isNearCreditLimit, isTrue);
      expect(customer.isOverCreditLimit, isFalse);
    });

    test('الرصيد على الحد بالظبط لسه مش عادي', () {
      final Customer customer = _customer(balance: 10000, creditLimit: 10000);
      expect(customer.isOverCreditLimit, isFalse);
      expect(customer.isNearCreditLimit, isTrue);
      expect(customer.creditRemaining, 0);
    });

    test('جنيه زيادة = عدّى الحد', () {
      final Customer customer = _customer(balance: 10001, creditLimit: 10000);
      expect(customer.isOverCreditLimit, isTrue);
      expect(customer.isNearCreditLimit, isFalse);
      expect(customer.creditRemaining, -1);
    });

    test('رصيد سالب (عليه هو) مايتحسبش عدّى', () {
      final Customer customer = _customer(balance: -2000, creditLimit: 5000);
      expect(customer.isOverCreditLimit, isFalse);
      expect(customer.creditRemaining, 7000);
    });
  });

  group('التحذير في نقطة البيع', () {
    double afterSale({required double balance, required double sale}) {
      return PosPaymentSplit.of(
        saleTotal: sale,
        previousBalance: balance,
        totalPaid: 0,
        hasCustomer: true,
      ).resultingBalance;
    }

    test('فاتورة كاش بتزود الرصيد وتعدّي الحد', () {
      expect(afterSale(balance: 4500, sale: 1000), 5500);
    });

    test('دفع كامل على الفاتورة مايزودش الرصيد', () {
      final PosPaymentSplit split = PosPaymentSplit.of(
        saleTotal: 1000,
        previousBalance: 4500,
        totalPaid: 1000,
        hasCustomer: true,
      );
      expect(split.resultingBalance, 4500);
    });

    test('سداد الرصيد القديم بينزّل الرصيد', () {
      final PosPaymentSplit split = PosPaymentSplit.of(
        saleTotal: 1000,
        previousBalance: 4500,
        totalPaid: 5500,
        hasCustomer: true,
      );
      expect(split.resultingBalance, 0);
    });
  });
  group('وضع الشركة: تحذير ولا منع', () {
    Company company({required String mode}) => Company(
          id: 'co1',
          name: 'شركة',
          currency: 'EGP',
          timezone: 'Africa/Cairo',
          isActive: true,
          createdAt: DateTime.utc(2026, 1, 1),
          updatedAt: DateTime.utc(2026, 1, 1),
          creditLimitMode: mode,
        );

    test('الافتراضي تحذير', () {
      final Company c = Company(
        id: 'co1',
        name: 'شركة',
        currency: 'EGP',
        timezone: 'Africa/Cairo',
        isActive: true,
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      );
      expect(c.creditLimitMode, 'warn');
      expect(c.blocksOverCreditLimit, isFalse);
    });

    test('block = منع البيع', () {
      expect(company(mode: 'block').blocksOverCreditLimit, isTrue);
      expect(company(mode: 'warn').blocksOverCreditLimit, isFalse);
    });

    test('العمود بيتقرا من خريطة الشركة، وفاضي = تحذير', () {
      Map<String, dynamic> row(String? mode) => <String, dynamic>{
            'id': 'co1',
            'name': 'شركة',
            'currency': 'EGP',
            'timezone': 'Africa/Cairo',
            'is_active': true,
            'created_at': '2026-01-01T00:00:00Z',
            'updated_at': '2026-01-01T00:00:00Z',
            if (mode != null) 'credit_limit_mode': mode,
          };

      expect(CompanyModel.fromMap(row('block')).toEntity().creditLimitMode,
          'block');
      expect(CompanyModel.fromMap(row(null)).toEntity().creditLimitMode,
          'warn');
    });
  });
}
