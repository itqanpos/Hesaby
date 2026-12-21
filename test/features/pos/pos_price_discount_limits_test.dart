// حدود سعر الكاشير في نقطة البيع + سقف الخصم + تصفير الخصم مع السلة.
//
// قرار محمد 19 ديسمبر: الكاشير يلتزم بحدود السعر الأقصى والأدنى للصنف،
// والصنف اللي ملوش حدود سعره مقفول في نقطة البيع، والخصم مقيد بسقف الشركة،
// والخصم بيتفضّى لما السلة تتفضّى.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/domain/entities/pos_cart.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart_line.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/settings/domain/entities/company_settings.dart';
import 'package:hesabi/features/settings/presentation/providers/company_settings_providers.dart';

const PosCartLine _bounded = PosCartLine(
  productId: 'p1',
  productName: 'زيت عافية',
  unitId: 'u1',
  unitName: 'قطعة',
  conversionFactor: 1,
  quantity: 2,
  unitPrice: 30,
  minSellingPrice: 28,
  maxSellingPrice: 36,
);

const PosCartLine _unbounded = PosCartLine(
  productId: 'p2',
  productName: 'سكر',
  unitId: 'u1',
  unitName: 'قطعة',
  conversionFactor: 1,
  quantity: 1,
  unitPrice: 15,
);

class _Settings extends CompanySettingsNotifier {
  @override
  Future<CompanySettings> build() async => CompanySettings(
        companyId: 'co1',
        requireShiftClose: false,
        restWeekday: null,
        defaultTaxRate: 0,
        maxDiscountPercent: 20,
        allowSaleWithoutStock: true,
        allowCreditSale: false,
        receiptFooter: '',
        printFontScale: 1,
        printFontWeight: PrintFontWeight.bold,
        printFontScaleA4: 1,
        printDirectEnabled: false,
        showTaxNumberOnPrint: true,
        showCommercialRegisterOnPrint: true,
        showCurrencySymbol: true,
        showQrOnPrint: true,
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );
}

ProviderContainer _container() {
  final ProviderContainer container = ProviderContainer(
    overrides: <Override>[
      companySettingsProvider.overrideWith(_Settings.new),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  group('حدود سعر السطر', () {
    test('سعر برّه الحدود بيترفض والسعر القديم بيفضل', () {
      final ProviderContainer c = _container();
      c.read(posCartProvider.notifier).restore(
        const PosCart(lines: <PosCartLine>[_bounded]),
      );

      final bool high = c.read(posCartProvider.notifier).setLinePrice(
            productId: 'p1',
            unitId: 'u1',
            unitPrice: 40,
          );
      final bool low = c.read(posCartProvider.notifier).setLinePrice(
            productId: 'p1',
            unitId: 'u1',
            unitPrice: 20,
          );
      expect(high, isFalse);
      expect(low, isFalse);
      expect(c.read(posCartProvider).lines.single.unitPrice, 30);

      final bool inside = c.read(posCartProvider.notifier).setLinePrice(
            productId: 'p1',
            unitId: 'u1',
            unitPrice: 34,
          );
      expect(inside, isTrue);
      expect(c.read(posCartProvider).lines.single.unitPrice, 34);
    });

    test('الرسالة بتقول الحد نفسه', () {
      expect(_bounded.priceRangeMessage, 'أقل سعر 28 وأعلى سعر 36');
      const PosCartLine minOnly = PosCartLine(
        productId: 'p3',
        productName: 'x',
        unitId: 'u1',
        unitName: 'قطعة',
        conversionFactor: 1,
        quantity: 1,
        unitPrice: 10,
        minSellingPrice: 9,
      );
      expect(minOnly.priceRangeMessage, 'أقل سعر 9');
      expect(_unbounded.priceRangeMessage, isEmpty);
    });

    test('الصنف اللي ملوش حدود: السعر مقفول (hasPriceRange=false)', () {
      expect(_bounded.hasPriceRange, isTrue);
      expect(_unbounded.hasPriceRange, isFalse);
    });
  });

  group('أرضية التكلفة', () {
    const PosCartLine minBelowCost = PosCartLine(
      productId: 'p4',
      productName: 'زيت',
      unitId: 'u1',
      unitName: 'قطعة',
      conversionFactor: 1,
      quantity: 1,
      unitPrice: 30,
      minSellingPrice: 20,
      unitCost: 28,
      cataloguePrice: 30,
    );
    const PosCartLine minAboveCost = PosCartLine(
      productId: 'p5',
      productName: 'زيت',
      unitId: 'u1',
      unitName: 'قطعة',
      conversionFactor: 1,
      quantity: 1,
      unitPrice: 30,
      minSellingPrice: 30,
      unitCost: 28,
      cataloguePrice: 30,
    );
    const PosCartLine noBoundsWithCost = PosCartLine(
      productId: 'p6',
      productName: 'زيت',
      unitId: 'u1',
      unitName: 'قطعة',
      conversionFactor: 1,
      quantity: 1,
      unitPrice: 30,
      unitCost: 28,
      cataloguePrice: 30,
    );

    test('min_price أقل من التكلفة: الأرضية التكلفة', () {
      expect(minBelowCost.priceFloor, 28);
      expect(minBelowCost.floorIsCost, isTrue);
      expect(minBelowCost.priceRangeMessage, 'ممنوع البيع بأقل من التكلفة 28');
    });

    test('min_price أعلى من أرضية التكلفة: الأرضية min_price', () {
      expect(minAboveCost.priceFloor, 30);
      expect(minAboveCost.floorIsCost, isFalse);
      expect(minAboveCost.priceRangeMessage, 'أقل سعر 30');
    });

    test('صنف ملوش حدود والتكلفة موجودة: الأرضية التكلفة', () {
      expect(noBoundsWithCost.priceFloor, 28);
      expect(noBoundsWithCost.hasPriceRange, isFalse);
    });

    test('السعر القياسي تحت التكلفة: يتباع بسعره القياسي (أرز مصري 30/33)', () {
      const PosCartLine belowCatalogue = PosCartLine(
        productId: 'p8',
        productName: 'أرز مصري',
        unitId: 'u1',
        unitName: 'كيس',
        conversionFactor: 1,
        quantity: 1,
        unitPrice: 30,
        unitCost: 33,
        cataloguePrice: 30,
      );
      // least(30, 33) = 30 → البيع بـ30 مسموح، وأي تنزيل يترفض.
      expect(belowCatalogue.priceFloor, 30);
      expect(belowCatalogue.floorIsCost, isTrue);

      final ProviderContainer c = _container();
      c.read(posCartProvider.notifier).restore(
        const PosCart(lines: <PosCartLine>[belowCatalogue]),
      );
      expect(
        c.read(posCartProvider.notifier).setLinePrice(
              productId: 'p8', unitId: 'u1', unitPrice: 30),
        isTrue,
      );
      expect(
        c.read(posCartProvider.notifier).setLinePrice(
              productId: 'p8', unitId: 'u1', unitPrice: 29),
        isFalse,
      );
    });

    test('قياسي 30 وتكلفة 25: 26 يعدي و24 يترفض', () {
      const PosCartLine l = PosCartLine(
        productId: 'p9',
        productName: 'زيت',
        unitId: 'u1',
        unitName: 'قطعة',
        conversionFactor: 1,
        quantity: 1,
        unitPrice: 30,
        unitCost: 25,
        cataloguePrice: 30,
      );
      expect(l.priceFloor, 25);
      final ProviderContainer c = _container();
      c.read(posCartProvider.notifier).restore(const PosCart(lines: <PosCartLine>[l]));
      expect(c.read(posCartProvider.notifier).setLinePrice(
            productId: 'p9', unitId: 'u1', unitPrice: 26), isTrue);
      expect(c.read(posCartProvider.notifier).setLinePrice(
            productId: 'p9', unitId: 'u1', unitPrice: 24), isFalse);
    });

    test('البيع تحت التكلفة بيترفض حتى لو من غير حد أدنى', () {
      final ProviderContainer c = _container();
      c.read(posCartProvider.notifier).restore(
        const PosCart(lines: <PosCartLine>[noBoundsWithCost]),
      );
      final bool below = c.read(posCartProvider.notifier).setLinePrice(
            productId: 'p6',
            unitId: 'u1',
            unitPrice: 25,
          );
      expect(below, isFalse);
      expect(c.read(posCartProvider).lines.single.unitPrice, 30);
    });

    test('تكلفة صفر = مفيش أرضية تكلفة', () {
      const PosCartLine zeroCost = PosCartLine(
        productId: 'p7',
        productName: 'زيت',
        unitId: 'u1',
        unitName: 'قطعة',
        conversionFactor: 1,
        quantity: 1,
        unitPrice: 10,
        unitCost: 0,
        minSellingPrice: 8,
        cataloguePrice: 30,
      );
      expect(zeroCost.priceFloor, 8);
      expect(zeroCost.floorIsCost, isFalse);
    });
  });

  group('سقف الخصم', () {
    test('نسبة فوق السقف بتتقص على 20% وبترفع علامة overCap', () async {
      final ProviderContainer c = _container();
      await c.read(companySettingsProvider.future);
      c.read(posCartProvider.notifier).restore(
        const PosCart(lines: <PosCartLine>[_bounded]),
      );
      final double subtotal = c.read(posTotalsProvider).subtotal;
      expect(subtotal, 60);

      c.read(posDiscountInputProvider.notifier).setPercent(50);

      expect(c.read(posCartProvider).discount, 12); // 20% من 60
      expect(c.read(posDiscountInputProvider).overCap, isTrue);

      c.read(posDiscountInputProvider.notifier).setPercent(10);
      expect(c.read(posCartProvider).discount, 6);
      expect(c.read(posDiscountInputProvider).overCap, isFalse);
    });

    test('مبلغ فوق السقف بيتقص على 20% من الإجمالي', () async {
      final ProviderContainer c = _container();
      await c.read(companySettingsProvider.future);
      c.read(posCartProvider.notifier).restore(
        const PosCart(lines: <PosCartLine>[_bounded]),
      );
      c.read(posDiscountInputProvider.notifier).setAmount(50);
      expect(c.read(posCartProvider).discount, 12);
      expect(c.read(posDiscountInputProvider).overCap, isTrue);
    });
  });

  group('تصفير الخصم مع السلة', () {
    test('clearLines بيمسح الخصم', () {
      final ProviderContainer c = _container();
      c.read(posCartProvider.notifier).restore(
        const PosCart(lines: <PosCartLine>[_bounded], discount: 12),
      );
      c.read(posCartProvider.notifier).clearLines();
      expect(c.read(posCartProvider).discount, 0);
      expect(c.read(posCartProvider).lines, isEmpty);
    });

    test('حذف آخر بند بيرجّع إدخال الخصم صفر', () async {
      final ProviderContainer c = _container();
      await c.read(companySettingsProvider.future);
      c.read(posCartProvider.notifier).restore(
        const PosCart(lines: <PosCartLine>[_bounded]),
      );
      c.read(posDiscountInputProvider.notifier).setPercent(20);
      expect(c.read(posDiscountInputProvider).percent, 20);

      c.read(posCartProvider.notifier).removeLine(
            productId: 'p1',
            unitId: 'u1',
          );
      await Future<void>.delayed(Duration.zero);

      expect(c.read(posDiscountInputProvider).percent, 0);
      expect(c.read(posCartProvider).discount, 0);
    });
  });
}
