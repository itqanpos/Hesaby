// رسايل منيو إجراءات نقطة البيع لازم تبان **فوق الشاشة** على الموبايل بعد
// ما المنيو يقفل — مش تروح على منيو اتقفل ولا تطلع برّه الشاشة.
//
// المنيو بتفتح كـ`showMenu` (route مستقل)، ورسايل الإجراءات بتتبعت بالـ
// messenger اللي اتاخد **قبل** الـawait. التيست ده بيثبت إن البانر بيظهر في
// إطار الشاشة فعلًا على مقاس موبايل 390×844.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart_line.dart';
import 'package:hesabi/features/pos/presentation/state/pos_cart_notifier.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_actions_sheet.dart';
import 'package:hesabi/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CartWithLine extends PosCartNotifier {
  @override
  PosCart build() => const PosCart(
        lines: <PosCartLine>[
          PosCartLine(
            productId: 'p1',
            productName: 'أرز مصري',
            unitId: 'u1',
            unitName: 'كيس',
            conversionFactor: 1,
            quantity: 2,
            unitPrice: 25,
          ),
        ],
      );
}

void main() {
  testWidgets('رسالة «تعليق الفاتورة» بتظهر جوه الشاشة بعد ما المنيو يقفل',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = const FakeViewPadding(top: 44, bottom: 34);
    addTearDown(tester.view.reset);

    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[posCartProvider.overrideWith(_CartWithLine.new)],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(
            body: _Opener(),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('افتح المنيو'));
    await tester.pumpAndSettle();

    await tester.tap(find.text(L10n.current.holdInvoice));
    await tester.pumpAndSettle();

    // 1) المنيو اتقفل فعلًا.
    expect(find.text(L10n.current.holdInvoice), findsNothing,
        reason: 'المنيو لسه مفتوح — الرسالة هتبقى تحته');

    // 2) الرسالة موجودة.
    final Finder message = find.text(L10n.current.invoiceHeld);
    expect(message, findsOneWidget, reason: 'رسالة تعليق الفاتورة مش ظاهرة');

    // 3) وجوّه الشاشة، مش فوقها أو تحت حدّها.
    final Rect rect = tester.getRect(message);
    final Size screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    expect(rect.top, greaterThanOrEqualTo(0.0),
        reason: 'الرسالة فوق الشاشة: ${rect.top}');
    expect(rect.bottom, lessThanOrEqualTo(screen.height),
        reason: 'الرسالة تحت الشاشة: ${rect.bottom} > ${screen.height}');

    // البانر بيختفي لوحده بعد 3 ثواني — بنقدّم الساعة عشان المؤقت ما يفضلش
    // معلّق بعد التيست.
    await tester.pump(const Duration(seconds: 4));
  });
}

class _Opener extends ConsumerWidget {
  const _Opener();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Center(
      child: TextButton(
        onPressed: () => showPosActionsSheet(context: context, ref: ref),
        child: const Text('افتح المنيو'),
      ),
    );
  }
}
