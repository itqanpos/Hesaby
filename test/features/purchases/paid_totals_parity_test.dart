// test/features/purchases/paid_totals_parity_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/purchases/domain/purchase_paid_totals.dart';
import 'package:hesabi/features/sales/domain/sale_paid_totals.dart';

/// الشاشتين بيقروا نفس البيانات، فلازم يطلعوا نفس رقم «المدفوع».
///
/// ده الاختبار اللي بيثبت إن الفرق اللي كان بيظهر (شاشة المشتريات: مدفوع
/// بالكامل / شاشة الموردين: مستحق بالكامل) مابقاش ممكن: التعريف واحد في
/// الـdomain، والاتنين بيقروا منه.
void main() {
  group('المشتريات والموردين', () {
    // مورد واحد عليه فاتورتين:
    //  • p1 جديدة: مدفوعة 400 وقت الإنشاء (فيها صف supplier_payments بنفس
    //    المبلغ وبالعلامة) + دفعة مورد 100 بعد كده.
    //  • p2 قديمة: paid_amount = 200 بدون صف مطابق + دفعة 50 بعد كده.
    const List<({String purchaseId, String supplierId, double paidAmount})>
        purchases = <({String purchaseId, String supplierId, double paidAmount})>[
      (purchaseId: 'p1', supplierId: 's1', paidAmount: 400),
      (purchaseId: 'p2', supplierId: 's1', paidAmount: 200),
    ];

    const List<
            ({
              String? purchaseId,
              String supplierId,
              double amount,
              String? notes,
            })>
        payments = <({
      String? purchaseId,
      String supplierId,
      double amount,
      String? notes,
    })>[
      // نسخة paid_amount — مش دفعة إضافية.
      (
        purchaseId: 'p1',
        supplierId: 's1',
        amount: 400,
        notes: initialSupplierPaymentMarker,
      ),
      (purchaseId: 'p1', supplierId: 's1', amount: 100, notes: null),
      (purchaseId: 'p2', supplierId: 's1', amount: 50, notes: null),
      // دفعة على الحساب مش مربوطة بفاتورة.
      (purchaseId: null, supplierId: 's1', amount: 75, notes: 'دفعة مقدمة'),
    ];

    test('المدفوع على الفواتير = المدفوع على المورد', () {
      final Map<String, double> byPurchase = paidTotalsByPurchase(
        purchases: <({String purchaseId, double paidAmount})>[
          for (final ({
                String purchaseId,
                String supplierId,
                double paidAmount
              }) row in purchases)
            (purchaseId: row.purchaseId, paidAmount: row.paidAmount),
        ],
        payments: <({String? purchaseId, double amount, String? notes})>[
          for (final ({
                String? purchaseId,
                String supplierId,
                double amount,
                String? notes
              }) row in payments)
            (
              purchaseId: row.purchaseId,
              amount: row.amount,
              notes: row.notes,
            ),
        ],
      );

      final Map<String, double> bySupplier = paidTotalsBySupplier(
        purchases: <
            ({String purchaseId, String supplierId, double paidAmount})>[
          for (final ({
                String purchaseId,
                String supplierId,
                double paidAmount
              }) row in purchases)
            (
              purchaseId: row.purchaseId,
              supplierId: row.supplierId,
              paidAmount: row.paidAmount,
            ),
        ],
        payments: <
            ({
              String supplierId,
              String? purchaseId,
              double amount,
              String? notes,
            })>[
          for (final ({
                String? purchaseId,
                String supplierId,
                double amount,
                String? notes
              }) row in payments)
            (
              supplierId: row.supplierId,
              purchaseId: row.purchaseId,
              amount: row.amount,
              notes: row.notes,
            ),
        ],
      );

      // المدفوع على الفاتورة = الأعلى بين `paid_amount` ومجموع دفعاتها
      // المربوطة: p1 = max(400, 400+100) = 500، p2 = max(200, 50) = 200.
      expect(byPurchase['p1'], 500);
      expect(byPurchase['p2'], 200);

      // شاشة الموردين: نفس المبلغ، والدفعة على الحساب لوحدها.
      expect(bySupplier['s1'], 500 + 200 + 75);

      // والفرق الوحيد بينهم هو الدفعة اللي مش مربوطة بفاتورة.
      final double purchaseTotal =
          byPurchase.values.fold<double>(0, (double a, double b) => a + b);
      expect(bySupplier['s1']! - purchaseTotal, 75);
    });

    test('دفعة مربوطة بفاتورة ما بتتحسبش مرتين على المورد', () {
      // فاتورة paid_amount = 400، وفيها صفوف دفعات مربوطة بإجمالي 400
      // (400 أولية + 0) + صف مربوط إضافي 100 — الداتابيز بتقول إن paid_amount
      // شامل المربوط كله. والدفعة المستقلة 75 مكانها مع المورد بس.
      final Map<String, double> bySupplier = paidTotalsBySupplier(
        purchases: const <
            ({String purchaseId, String supplierId, double paidAmount})>[
          (purchaseId: 'p1', supplierId: 's1', paidAmount: 400),
        ],
        payments: const <
            ({
              String supplierId,
              String? purchaseId,
              double amount,
              String? notes,
            })>[
          (
            supplierId: 's1',
            purchaseId: 'p1',
            amount: 400,
            notes: initialSupplierPaymentMarker,
          ),
          (supplierId: 's1', purchaseId: 'p1', amount: 100, notes: null),
          (supplierId: 's1', purchaseId: null, amount: 75, notes: 'على الحساب'),
        ],
      );

      // max(400, 400+100) = 500 + 75 مستقلة — مش 400 + 400 + 100 + 75.
      expect(bySupplier['s1'], 575);
      expect(bySupplier['s1'], isNot(975));
    });

    test('الدفعة الأولى ما بتتحسبش مرتين', () {
      final Map<String, double> byPurchase = paidTotalsByPurchase(
        purchases: const <({String purchaseId, double paidAmount})>[
          (purchaseId: 'p1', paidAmount: 400),
        ],
        payments: const <({String? purchaseId, double amount, String? notes})>[
          (
            purchaseId: 'p1',
            amount: 400,
            notes: initialSupplierPaymentMarker,
          ),
        ],
      );

      expect(byPurchase['p1'], 400);
      expect(byPurchase['p1'], isNot(800));
    });

    test('المتبقي = الإجمالي − المدفوع − المرتجعات المؤكدة', () {
      expect(
        remainingForPurchase(
          total: 1000,
          paidAmount: 500,
          payments: 0,
          returns: 100,
        ),
        400,
      );
      // قرار محمد (18 ديسمبر): المتبقي على الفاتورة بيقف عند صفر، وأثر
      // المرتجع بينزل على رصيد المورد (اللي ممكن يبقى سالب).
      expect(
        remainingForPurchase(
          total: 1000,
          paidAmount: 1000,
          payments: 0,
          returns: 250,
        ),
        0,
      );
    });
  });

  group('المبيعات وتفاصيل الفاتورة', () {
    test('paid_amount ومجموع الدفعات ما بيتجمعوش مرتين', () {
      // البيع بيكتب paid_amount من مجموع الدفعات نفسه، فالرقم واحد.
      expect(
        paidTotalForSale(paidAmount: 300, payments: 300),
        300,
      );
      // فاتورة قديمة عندها paid_amount بدون صفوف دفعات.
      expect(
        paidTotalForSale(paidAmount: 300, payments: 0),
        300,
      );
      // فاتورة عندها دفعات مسجلة وpaid_amount قديم (صفر).
      expect(
        paidTotalForSale(paidAmount: 0, payments: 300),
        300,
      );
    });

    test('شاشة الفواتير وشاشة التفاصيل بيطلعوا نفس «المدفوع»', () {
      // صفوف خام كما هي في قاعدة البيانات.
      const List<({String saleId, double paidAmount})> sales =
          <({String saleId, double paidAmount})>[
        (saleId: 's1', paidAmount: 300),
        (saleId: 's2', paidAmount: 0),
        (saleId: 's3', paidAmount: 150),
      ];
      const List<({String saleId, double amount})> legs =
          <({String saleId, double amount})>[
        (saleId: 's1', amount: 200),
        (saleId: 's1', amount: 100),
        (saleId: 's2', amount: 300),
        (saleId: 's3', amount: 150),
      ];

      final Map<String, double> listScreen = paidTotalsBySale(
        sales: sales,
        payments: legs,
      );

      // شاشة التفاصيل بتحسب لنفس الفاتورة من صفوفها هي.
      for (final ({String saleId, double paidAmount}) sale in sales) {
        final double detailScreen = paidTotalForSale(
          paidAmount: sale.paidAmount,
          payments: legs
              .where((({String saleId, double amount}) leg) =>
                  leg.saleId == sale.saleId)
              .fold<double>(
                0,
                (double sum, ({String saleId, double amount}) leg) =>
                    sum + leg.amount,
              ),
        );
        expect(listScreen[sale.saleId], detailScreen,
            reason: 'الفاتورة ${sale.saleId}');
      }

      expect(listScreen['s1'], 300);
      expect(listScreen['s2'], 300);
      expect(listScreen['s3'], 150);
    });

    test('المتبقي على البيع بيخصم المرتجعات المؤكدة', () {
      expect(
        remainingForSale(
          total: 500,
          paidAmount: 500,
          payments: 500,
          returns: 120,
        ),
        -120,
      );
    });
  });
}
