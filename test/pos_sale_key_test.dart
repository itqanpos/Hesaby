// test/pos_sale_key_test.dart
//
// مفتاح البيعة بيعيش بعد موت التطبيق.
//
// السيناريو اللي الاختبارات دي بتحميه: السيرفر كمّت البيعة والرد ضاع،
// التطبيق اتقفل، الكاشير يعيد نفس الأصناف ويدوس «دفع». لو المفتاح اتغيّر،
// السيرفر بيكتب فاتورة تانية لنفس البيعة — والقيد الفريد على
// `sales(company_id, client_uuid)` مابيمنعش ده لأنه بيحمي المفتاح، والمفتاح
// اتغيّر. البصمة هي اللي بتخلّي نفس السلة ترجع بنفس المفتاح.

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hesabi/features/pos/data/pos_sale_key_store.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart_line.dart';
import 'package:hesabi/features/pos/domain/pos_cart_fingerprint.dart';

PosCartLine _line({
  String productId = 'p-1',
  String unitId = 'u-1',
  double quantity = 2,
  double unitPrice = 100,
}) =>
    PosCartLine(
      productId: productId,
      productName: 'صنف',
      unitId: unitId,
      unitName: 'كرتونة',
      conversionFactor: 12,
      quantity: quantity,
      unitPrice: unitPrice,
    );

PosCart _cart({
  List<PosCartLine>? lines,
  String? customerId,
  double discount = 0,
  double taxAmount = 0,
}) =>
    PosCart(
      lines: lines ?? <PosCartLine>[_line()],
      customerId: customerId,
      discount: discount,
      taxAmount: taxAmount,
    );

void main() {
  group('بصمة السلة', () {
    test('نفس السلة بترتيب مختلف = نفس البصمة', () {
      final PosCart a = _cart(
        lines: <PosCartLine>[
          _line(productId: 'p-1'),
          _line(productId: 'p-2'),
        ],
      );
      final PosCart b = _cart(
        lines: <PosCartLine>[
          _line(productId: 'p-2'),
          _line(productId: 'p-1'),
        ],
      );

      expect(posCartFingerprint(a), posCartFingerprint(b));
    });

    test('الكمية أو السعر أو العميل أو الخصم بيتغيّروا البصمة', () {
      final String base = posCartFingerprint(_cart());

      expect(
        posCartFingerprint(_cart(lines: <PosCartLine>[_line(quantity: 3)])),
        isNot(base),
      );
      expect(
        posCartFingerprint(_cart(lines: <PosCartLine>[_line(unitPrice: 90)])),
        isNot(base),
      );
      expect(posCartFingerprint(_cart(customerId: 'cust-1')), isNot(base));
      expect(posCartFingerprint(_cart(discount: 10)), isNot(base));
      expect(posCartFingerprint(_cart(taxAmount: 5)), isNot(base));
    });

    test('2 و2.0 و100.50 و100.5 مايفرّقوش البصمة', () {
      expect(
        posCartFingerprint(
          _cart(lines: <PosCartLine>[_line(quantity: 2, unitPrice: 100.5)]),
        ),
        posCartFingerprint(
          _cart(lines: <PosCartLine>[_line(quantity: 2.0, unitPrice: 100.50)]),
        ),
      );
    });
  });

  group('تخزين المفتاح', () {
    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
    });

    test('بيتحفظ وبيترجع زي ما هو', () async {
      await PosSaleKeyStore.save(
        const PosSaleKey(clientUuid: 'uuid-x', fingerprint: 'fp-1'),
      );

      final PosSaleKey? loaded = await PosSaleKeyStore.load();

      expect(loaded?.clientUuid, 'uuid-x');
      expect(loaded?.fingerprint, 'fp-1');
    });

    test('بيتشال بعد نجاح البيعة', () async {
      await PosSaleKeyStore.save(
        const PosSaleKey(clientUuid: 'uuid-x', fingerprint: 'fp-1'),
      );
      await PosSaleKeyStore.clear();

      expect(await PosSaleKeyStore.load(), isNull);
    });

    test('محتوى تالف بيتمسح ويرجّع null', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'hesabi.pos.sale_key.v1': '{not json',
      });

      expect(await PosSaleKeyStore.load(), isNull);
    });

    test('مفتاح من غير بصمة مايتقريش', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'hesabi.pos.sale_key.v1': '{"client_uuid":"uuid-x"}',
      });

      expect(await PosSaleKeyStore.load(), isNull);
    });
  });

  group('قرار المفتاح', () {
    test('نفس البصمة = نفس المفتاح، وبصمة مختلفة = مفتاح جديد', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final String fp = posCartFingerprint(_cart());

      // أول محاولة: مفيش مفتاح محفوظ → جديد وبيتحفظ.
      final PosSaleKey? none = await PosSaleKeyStore.load();
      expect(none, isNull);
      await PosSaleKeyStore.save(
        PosSaleKey(clientUuid: 'uuid-x', fingerprint: fp),
      );

      // التطبيق «اتقفل وفتح»: نفس السلة → نفس المفتاح.
      final PosSaleKey? same = await PosSaleKeyStore.load();
      expect(same?.fingerprint, fp);
      expect(same?.clientUuid, 'uuid-x');

      // الكاشير عدّل الكمية: بصمة مختلفة → المفتاح المحفوظ مايتستخدمش.
      final String changed =
          posCartFingerprint(_cart(lines: <PosCartLine>[_line(quantity: 5)]));
      expect(changed, isNot(fp));
    });
  });
}
