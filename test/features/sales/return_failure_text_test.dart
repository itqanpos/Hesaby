// test/features/sales/return_failure_text_test.dart
//
// مسار فلوس بيفشل لازم يقول السبب. الشاشة كانت بتكتب «تعذّر تأكيد المرتجع.»
// وترمي الخطأ، فالقاعدة تقول السبب والمستخدم مايشوفهوش.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/sales/domain/repositories/sales_repository.dart';
import 'package:hesabi/features/sales/presentation/widgets/return_failure_text.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('نوع معروف', () {
    test('الكمية أكبر من المتاح', () {
      expect(
        returnFailureText(
          const ReturnException(type: ReturnFailureType.excessiveQuantity),
        ),
        'الكمية المطلوبة أكبر من المتاح للإرجاع لهذا المنتج.',
      );
    });

    test('قيمة المرتجع أكبر من المدفوع', () {
      expect(
        returnFailureText(
          const ReturnException(type: ReturnFailureType.refundExceedsCollected),
        ),
        contains('أكبر من المدفوع'),
      );
    });

    test('وردية مفتوحة من يوم سابق', () {
      expect(
        returnFailureText(
          const ReturnException(type: ReturnFailureType.shiftPreviousDayOpen),
        ),
        contains('يوم سابق'),
      );
    });
  });

  group('نوع مش معروف', () {
    test('مفيش نص قاعدة خام على الشاشة', () {
      final ReturnException error = ReturnException(
        type: ReturnFailureType.unknown,
        cause: const PostgrestException(
          message:
              'exceeds remaining returnable quantity (product 1f0c, available 0.0000)',
          code: '23514',
        ),
      );

      // المستخدم بيشوف عربي مفهوم، مش UUID وإنجليزي.
      expect(returnFailureText(error), isNot(contains('available')));
      expect(returnFailureText(error), isNot(contains('a30121ba')));
      expect(returnFailureText(error), 'تعذّر إتمام العملية. يرجى المحاولة مرة أخرى.');
      // والتفصيل الحقيقي متاح للوج.
      expect(serverDetail(error.cause), contains('available 0.0000'));
    });

    test('لو مفيش تفصيل بيرجع نص عام', () {
      expect(
        returnFailureText(const ReturnException(type: ReturnFailureType.unknown)),
        'تعذّر إتمام العملية. يرجى المحاولة مرة أخرى.',
      );
    });

    test('خطأ شبكة برضه بيتقال بالعربي', () {
      final String text = returnFailureText(
        const PostgrestException(message: 'permission denied for table sale_returns'),
      );
      expect(text, isNot(contains('permission denied')));
      expect(text, 'تعذّر إتمام العملية. يرجى المحاولة مرة أخرى.');
    });
  });

  test('رسالة طويلة بتتقص', () {
    final String long = 'x' * 500;
    expect(serverDetail(long)!.length, lessThan(210));
    expect(serverDetail(long)!.endsWith('…'), isTrue);
  });
}
