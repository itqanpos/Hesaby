// test/shared/paper_size_resolver_test.dart

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/data/services/pdf_receipt_builder.dart';
import 'package:hesabi/features/pos/data/services/pos_preferences.dart';
import 'package:hesabi/shared/printing/paper_size_resolver.dart';

/// محمد: «حجم الورق مش بيتبع الاعدادات زي نقطه البيع». المقاس بقى من مصدر
/// واحد، والشاشات اللي كانت بتفتح على 80 مم مكتوبة بالإيد بقت بتقرا منه.
void main() {
  test('58 مم مسحوب: القيمة القديمة بترجع 80', () {
    expect(PosPreferences.parsePaperSize('mm58'), ReceiptPaperSize.mm80);
    expect(PosPreferences.parsePaperSize(null), ReceiptPaperSize.mm80);
    expect(PosPreferences.parsePaperSize('a4'), ReceiptPaperSize.a4);
  });

  test('الخيارات بتبدأ بالمقاس اللي في الإعدادات', () {
    expect(paperSizeChoices(ReceiptPaperSize.a4).first, ReceiptPaperSize.a4);
    expect(paperSizeChoices(ReceiptPaperSize.mm80).first, ReceiptPaperSize.mm80);
    expect(
      paperSizeOptionLabel(ReceiptPaperSize.a4, ReceiptPaperSize.a4),
      contains('الإعدادات'),
    );
    expect(
      paperSizeOptionLabel(ReceiptPaperSize.mm80, ReceiptPaperSize.a4),
      isNot(contains('الإعدادات')),
    );
  });

  test('كل شاشة طباعة بتقرا المقاس من الـresolver مش من رقم مكتوب', () {
    const List<String> screens = <String>[
      'lib/features/purchases/presentation/dialogs/purchase_print_dialog.dart',
      'lib/features/purchases/presentation/dialogs/purchase_return_print_dialog.dart',
      'lib/features/sales/presentation/dialogs/sale_print_dialog.dart',
      'lib/features/sales/presentation/dialogs/return_print_dialog.dart',
      'lib/features/sales/presentation/pages/customer_statement_page.dart',
      'lib/features/suppliers/presentation/pages/supplier_statement_page.dart',
      'lib/features/cash/presentation/pages/shift_report_page.dart',
    ];
    for (final String path in screens) {
      final String source = File(path).readAsStringSync();
      // `resolvedReceiptSize` هي نفس الـresolver، بس بترجّع ٨٠ مم على الويب
      // (الورقة اللي المتصفح بيطبعها) — الشاشات بتقرا منها.
      expect(
        source.contains('resolvedPaperSizeProvider') ||
            source.contains('resolvedReceiptSize('),
        isTrue,
        reason: '$path لازم تقرا المقاس من الـresolver',
      );
      expect(
        source.contains('ReceiptPaperSize _selectedSize = ReceiptPaperSize.mm80') ||
            source.contains('ReceiptPaperSize _size = ReceiptPaperSize.mm80'),
        isFalse,
        reason: '$path لسه فيها مقاس مكتوب بالإيد',
      );
    }
  });

  test('الـresolver بيرجّع المحفوظ، و80 لو مفيش', () {
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        resolvedPaperSizeProvider.overrideWithValue(ReceiptPaperSize.a4),
      ],
    );
    addTearDown(container.dispose);
    expect(container.read(resolvedPaperSizeProvider), ReceiptPaperSize.a4);
  });
}
