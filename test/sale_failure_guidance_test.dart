// test/sale_failure_guidance_test.dart
//
// ليه البيعة المرفوضة اترفضت، وبيعمل إيه عشان تترفع.
//
// محمد قرر (١ يناير): البيعة المرفوضة تفضل في «عمليات معلّقة» وتترفع بعد ما
// السبب يتصلح. الاختبار بيثبّت إن كل رفض معروف بيطلع بسبب مفهوم وخطوة إصلاح،
// وإن الرفض غير المفهوم بيعلّم نفسه كده (عشان الشاشة تعرض النص الأصلي كمان).

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/sales/domain/sale_failure_guidance.dart';

void main() {
  group('مخزون', () {
    test('الكمية مش كافية — نص الـcheck constraint', () {
      final SaleFailureGuidance g = saleFailureGuidance(
        'new row for relation "inventory_balances" violates check constraint '
        '(Insufficient stock for branch x, product y: current 2, attempted 5)',
      );

      expect(g.title, 'الكمية مش كافية في المخزون');
      expect(g.hint, contains('إعادة المحاولة'));
      expect(g.known, isTrue);
    });

    test('عهدة المندوب بتتصنّف نفس التصنيف', () {
      expect(
        saleFailureGuidance('insufficient custody stock').title,
        'الكمية مش كافية في المخزون',
      );
    });
  });

  group('وردية وصلاحيات', () {
    test('وردية', () {
      expect(
        saleFailureGuidance('shift_required').title,
        'مفيش وردية مفتوحة',
      );
    });

    test('صلاحية بكود Postgres', () {
      expect(
        saleFailureGuidance('42501 permission denied').title,
        'مش مسموح لك تسجّل البيعة دي',
      );
    });

    test('RLS', () {
      expect(
        saleFailureGuidance('new row violates row level security policy').title,
        'مش مسموح لك تسجّل البيعة دي',
      );
    });
  });

  group('بيانات اتغيرت', () {
    test('صنف اتشال من النظام — محتاج تدخل', () {
      final SaleFailureGuidance g = saleFailureGuidance(
        'insert or update on table "sale_items" violates foreign key '
        'constraint "sale_items_product_company_fk"',
      );

      expect(g.title, 'الصنف أو الوحدة اتشالوا من النظام');
      expect(g.known, isFalse, reason: 'الشاشة لازم تعرض النص الأصلي كمان');
    });

    test('رقم فاتورة مستخدم', () {
      expect(
        saleFailureGuidance('duplicate key value violates unique constraint '
                'uniq_sales_company_invoice_number')
            .title,
        'رقم الفاتورة اتستخدم قبل كده',
      );
    });
  });

  group('شبكة', () {
    test('قطع اتصال', () {
      expect(
        saleFailureGuidance('SocketException: Connection closed').title,
        'الشبكة قطعت أثناء الإرسال',
      );
    });

    test('مهلة', () {
      expect(
        saleFailureGuidance('TimeoutException after 0:00:20').title,
        'الشبكة قطعت أثناء الإرسال',
      );
    });
  });

  group('غير معروف', () {
    test('نص غريب بيعلّم نفسه كده', () {
      final SaleFailureGuidance g = saleFailureGuidance('something new');

      expect(g.known, isFalse);
      expect(g.title, 'السيرفر رفض البيعة');
      expect(g.hint, contains('دعم'));
    });

    test('نص فاضي', () {
      expect(saleFailureGuidance(null).known, isFalse);
      expect(saleFailureGuidance('   ').known, isFalse);
    });
  });
}
