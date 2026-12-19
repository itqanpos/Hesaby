// «آجل» في نقطة البيع مربوط بعميل محفوظ وبإعداد الشركة.
//
// قرار محمد 19 ديسمبر: البيع الآجل بيظهر بس لو الإعداد مفتوح وفيه عميل
// محفوظ (مفيش رصيد يتحمّل عليه المبلغ غير كده). الزر اللي بيضغط ويترفض
// أسوأ من زر مش ظاهر مع سبب مكتوب.

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart.dart';
import 'package:hesabi/features/pos/presentation/dialogs/pos_payment_dialog.dart';
import 'package:hesabi/features/pos/presentation/state/pos_cart_notifier.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/settings/presentation/providers/company_settings_providers.dart';

const PosCart _cartWithCustomer = PosCart(
  customerId: 'c1',
  customerName: 'منى عبد الرحمن',
  customerBalance: 240,
);

const PosCart _cashCart = PosCart();

const PosTotals _totals = PosTotals(
  lineCount: 1,
  subtotal: 100,
  discount: 0,
  taxAmount: 0,
  total: 100,
);

class _FakeCart extends PosCartNotifier {
  _FakeCart(this._initial);

  final PosCart _initial;

  @override
  PosCart build() => _initial;
}

/// يشتغل كأن التطبيق على [platform]. الإطار عايز الـoverride يتشال قبل ما
/// جسم التست يرجّع، فبيتشال هنا في finally مش في tear-down.
Future<void> _asPlatform(
  TargetPlatform platform,
  Future<void> Function() body,
) async {
  debugDefaultTargetPlatformOverride = platform;
  try {
    await body();
  } finally {
    debugDefaultTargetPlatformOverride = null;
  }
}

Future<void> _openSheet(
  WidgetTester tester, {
  required PosCart cart,
  required bool allowCreditSale,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        posCartProvider.overrideWith(() => _FakeCart(cart)),
        posTotalsProvider.overrideWithValue(_totals),
        allowCreditSaleProvider.overrideWithValue(allowCreditSale),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('ar'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Builder(
              builder: (BuildContext context) => TextButton(
                onPressed: () => showPosPaymentDialog(context: context),
                child: const Text('فتح الدفع'),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  await tester.tap(find.text('فتح الدفع'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('الإعداد مقفول → مفيش «آجل» والسبب مكتوب',
      (WidgetTester tester) async {
    await _asPlatform(TargetPlatform.android, () async {
      await _openSheet(
        tester,
        cart: _cartWithCustomer,
        allowCreditSale: false,
      );
    });

    expect(find.text('آجل'), findsNothing);
    expect(find.text('البيع الآجل مقفول من إعدادات الشركة.'), findsOneWidget);
  });

  testWidgets('مفيش عميل محفوظ → مفيش «آجل» والسبب مكتوب',
      (WidgetTester tester) async {
    await _asPlatform(TargetPlatform.android, () async {
      await _openSheet(tester, cart: _cashCart, allowCreditSale: true);
    });

    expect(find.text('آجل'), findsNothing);
    expect(find.text('البيع الآجل يتطلب اختيار عميل مسجل.'), findsOneWidget);
  });

  testWidgets('الإعداد مفتوح + عميل محفوظ → «آجل» ظاهر',
      (WidgetTester tester) async {
    await _asPlatform(TargetPlatform.android, () async {
      await _openSheet(
        tester,
        cart: _cartWithCustomer,
        allowCreditSale: true,
      );
    });

    expect(find.text('آجل'), findsOneWidget);
    expect(find.text('البيع الآجل مقفول من إعدادات الشركة.'), findsNothing);
  });
}
