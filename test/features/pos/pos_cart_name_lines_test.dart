import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart_line.dart';
import 'package:hesabi/features/pos/presentation/state/pos_cart_notifier.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_cart_list.dart';

import '../../support/test_fonts.dart';

class _FakeCart extends PosCartNotifier {
  _FakeCart(this.cart);
  final PosCart cart;
  @override
  PosCart build() => cart;
}

void main() {
  setUpAll(loadAppFonts);

  // مطابقة لتطبيق المندوب: الاسم سطر واحد + «...»، واسم الوحدة بقى سطر
  // صغير تحته — التلات سطور كانت بتاكل ارتفاع السطر من غير فايدة.
  testWidgets('اسم الصنف في صف السلة سطر واحد + «...»', (WidgetTester tester) async {
    const String name = 'جبنة رومي (كيلو) مقاس كبير للتجربة';
    const PosCart cart = PosCart(
      lines: <PosCartLine>[
        PosCartLine(
          productId: 'p1',
          productName: name,
          unitId: 'u1',
          unitName: 'كيلو',
          conversionFactor: 1,
          quantity: 1,
          unitPrice: 330,
        ),
      ],
    );

    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          posCartProvider.overrideWith(() => _FakeCart(cart)),
        ],
        child: const MaterialApp(home: Scaffold(body: PosCartList())),
      ),
    );
    await tester.pump();

    final Text label = tester.widget<Text>(find.text(name));
    expect(label.maxLines, 1);
    expect(label.overflow, TextOverflow.ellipsis);
    expect(tester.takeException(), isNull);
  });

  testWidgets('إجمالي السطر بيتصغّر بدل ما يتقطع بـ«...»', (WidgetTester tester) async {
    const PosCart cart = PosCart(
      lines: <PosCartLine>[
        PosCartLine(
          productId: 'p1',
          productName: 'جبنة رومي (كيلو)',
          unitId: 'u1',
          unitName: 'كيلو',
          conversionFactor: 1,
          quantity: 3,
          unitPrice: 1234.5,
        ),
      ],
    );

    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          posCartProvider.overrideWith(() => _FakeCart(cart)),
        ],
        child: const MaterialApp(home: Scaffold(body: PosCartList())),
      ),
    );
    await tester.pump();

    final Finder total = find.textContaining('3,703.50');
    expect(total, findsOneWidget);
    final RenderParagraph paragraph =
        tester.renderObject<RenderParagraph>(total);
    expect(paragraph.didExceedMaxLines, isFalse);
    expect(tester.takeException(), isNull);
  });
}
