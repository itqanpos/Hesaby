// test/features/pos/drawer_pulse_test.dart
//
// نبضة درج النقود: البيع الأول والمرتجع بيفتحوا الدرج، وإعادة الطباعة
// والكشوف والتقارير لأ. النبضة بتتقرر من غير محرّك رسم ولا طابعة — بنتأكد من
// البايتات نفسها اللي بتتبعت للطابعة.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/pos/data/services/cash_drawer.dart';
import 'package:hesabi/features/pos/data/services/esc_pos_receipt_builder.dart';
import 'package:hesabi/features/pos/data/services/thermal_pdf_printer.dart';

/// هل أمر الدرج موجود في البايتات؟ (مش لازم يكون في الآخر — التست بيغطي
/// الحالتين: موجود في الآخر، ومش موجود خالص.)
bool _hasKick(List<int> bytes) {
  const List<int> kick = CashDrawer.kickBytes;
  for (int i = 0; i + kick.length <= bytes.length; i++) {
    bool same = true;
    for (int j = 0; j < kick.length; j++) {
      if (bytes[i + j] != kick[j]) {
        same = false;
        break;
      }
    }
    if (same) return true;
  }
  return false;
}

bool _endsWithKick(List<int> bytes) {
  const List<int> kick = CashDrawer.kickBytes;
  if (bytes.length < kick.length) return false;
  final int start = bytes.length - kick.length;
  for (int j = 0; j < kick.length; j++) {
    if (bytes[start + j] != kick[j]) return false;
  }
  return true;
}

void main() {
  const List<int> raster = <int>[0x1B, 0x2A, 0x11, 0x22, 0x33];

  group('إيصال البيع (ESC/POS)', () {
    test('أول طباعة وقت البيع: النبضة آخر البافر', () {
      final List<int> bytes = EscPosReceiptBuilder.compose(
        raster: raster,
        pulseDrawer: true,
      );
      expect(_endsWithKick(bytes), isTrue);
    });

    test('إعادة طباعة فاتورة قديمة: مفيش نبضة خالص', () {
      final List<int> bytes = EscPosReceiptBuilder.compose(
        raster: raster,
        pulseDrawer: false,
      );
      expect(_hasKick(bytes), isFalse);
      // والقطع موجود زي ما هو — يعني البافر كامل، النبضة بس هي اللي اتشالت.
      expect(bytes.length, greaterThan(raster.length));
    });

    test('الافتراضي من غير نبضة — أي مسار جديد لازم يقول إنه بيع', () {
      final List<int> bytes = EscPosReceiptBuilder.compose(raster: raster);
      expect(_hasKick(bytes), isFalse);
    });
  });

  group('المرتجع والكشوف (راستر)', () {
    const List<int> payload = <int>[0x1B, 0x40, 0x00, 0x11, 0x22];

    test('المرتجع: النبضة آخر البايتات', () {
      final List<int> bytes = ThermalPdfPrinter.withPulse(payload, true);
      expect(_endsWithKick(bytes), isTrue);
      expect(bytes.sublist(0, payload.length), payload);
    });

    test('الكشف والتقرير وفاتورة المشتريات: مفيش نبضة', () {
      final List<int> bytes = ThermalPdfPrinter.withPulse(payload, false);
      expect(_hasKick(bytes), isFalse);
      expect(bytes, payload);
    });
  });
}
