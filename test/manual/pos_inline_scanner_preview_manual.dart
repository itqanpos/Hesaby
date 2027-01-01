// Manual preview harness — NOT named *_test.dart, so CI never runs it.
//
// بيرسم شاشة نقطة البيع على الموبايل (٣٩٠×٨٤٤) والكاميرا بانر فوق والسلة
// تحته — بالودجت الحقيقية:
//   • PosInlineBarcodeScanner (البانر نفسه، بكاميرا بديلة ساكنة)
//   • PosCartList (السلة)
//   • PosBottomPanel (الإجماليات والدفع)
//
//   flutter test --no-pub --update-goldens \
//     test/manual/pos_inline_scanner_preview_manual.dart
//
// الصور: test/manual/goldens/pos_inline_scanner_open_390.png
//        test/manual/goldens/pos_inline_scanner_closed_390.png
//
// اللي الصورة **مش** بتثبته: مفيش كاميرا حقيقية في الرندر — المعاينة
// مستطيل غامق ساكن، فسلوك القراءة الحية والاهتزاز والصوت مش ظاهرين.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_colors.dart';
import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart_line.dart';
import 'package:hesabi/features/pos/presentation/state/pos_cart_notifier.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_bottom_panel.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_cart_list.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_inline_barcode_scanner.dart';

Future<void> _loadFonts() async {
  GoogleFonts.config.allowRuntimeFetching = false;
  final FontLoader cairo = FontLoader('Cairo');
  for (final String path in <String>[
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-Bold.ttf',
  ]) {
    final File file = File(path);
    if (!file.existsSync()) continue;
    cairo.addFont(
      file.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
    );
  }
  await cairo.load();

  final String root =
      Platform.environment['FLUTTER_ROOT'] ?? '/tmp/sdk/flutter';
  final File icons = File(
      '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final FontLoader materialIcons = FontLoader('MaterialIcons');
    materialIcons.addFont(
      icons.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
    );
    await materialIcons.load();
  }
}

class _FakeCart extends PosCartNotifier {
  _FakeCart(this.cart);
  final PosCart cart;
  @override
  PosCart build() => cart;
}

const PosCart _cart = PosCart(
  lines: <PosCartLine>[
    PosCartLine(
      productId: 'p1',
      productName: 'أرز مصري',
      unitId: 'u1',
      unitName: 'كيس',
      conversionFactor: 1,
      quantity: 2,
      unitPrice: 65,
    ),
    PosCartLine(
      productId: 'p2',
      productName: 'زيت عافية',
      unitId: 'u2',
      unitName: 'زجاجة',
      conversionFactor: 1,
      quantity: 2,
      unitPrice: 60,
    ),
    PosCartLine(
      productId: 'p3',
      productName: 'شاي العروسة',
      unitId: 'u3',
      unitName: 'علبة',
      conversionFactor: 1,
      quantity: 1,
      unitPrice: 40,
    ),
  ],
  discount: 10,
);

/// الشريط العلوي الحقيقي في التطبيق هيدر فاتح (مش كحلي): سطح أبيض وخط فاصل.
class _TopBar extends StatelessWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(
          bottom: BorderSide(color: AppColors.posFieldBorder),
        ),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.menu, color: AppColors.ink, size: AppFontSize.f20),
          const SizedBox(width: AppSpacing.s8),
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Text(
                'نقطة البيع',
                style: TextStyle(
                  color: AppColors.ink,
                  fontSize: AppFontSize.f16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                'الفرع الرئيسي',
                style:
                    TextStyle(color: AppColors.meta, fontSize: AppFontSize.f10),
              ),
            ],
          ),
          const Spacer(),
          const Icon(Icons.notifications_none,
              color: AppColors.ink, size: AppFontSize.f18),
          const SizedBox(width: AppSpacing.s12),
          Container(
            width: AppSpacing.s24,
            height: AppSpacing.s24,
            decoration: const BoxDecoration(
              color: AppColors.posFieldFill,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.person_outline,
                color: AppColors.meta, size: AppFontSize.f14),
          ),
        ],
      ),
    );
  }
}

/// بديل ساكن لمعاينة الكاميرا في الرندر.
class _CameraPlaceholder extends StatelessWidget {
  const _CameraPlaceholder();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: Color(0xFF101413),
      child: Align(
        alignment: Alignment.bottomLeft,
        child: Padding(
          padding: EdgeInsets.all(AppSpacing.s4),
          child: Text(
            'معاينة الكاميرا (بدل في الرندر)',
            style: TextStyle(
              color: AppColors.onBrandMuted,
              fontSize: AppFontSize.f9,
            ),
          ),
        ),
      ),
    );
  }
}

class _CustomerRow extends StatelessWidget {
  const _CustomerRow();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s12,
        AppSpacing.s8,
        AppSpacing.s12,
        AppSpacing.s0,
      ),
      child: Row(
        children: <Widget>[
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.s8,
              vertical: AppSpacing.s4,
            ),
            decoration: BoxDecoration(
              color: AppColors.posFieldFill,
              borderRadius: BorderRadius.circular(AppRadius.r8),
              border: Border.all(color: AppColors.posFieldBorder),
            ),
            child: const Row(
              children: <Widget>[
                Icon(Icons.person_outline,
                    color: AppColors.meta, size: AppFontSize.f14),
                SizedBox(width: AppSpacing.s4),
                Text(
                  'عميل نقدي',
                  style: TextStyle(
                      color: AppColors.ink, fontSize: AppFontSize.f12),
                ),
                SizedBox(width: AppSpacing.s4),
                Icon(Icons.expand_more,
                    color: AppColors.meta, size: AppFontSize.f14),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchRow extends StatelessWidget {
  const _SearchRow();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s12,
        AppSpacing.s8,
        AppSpacing.s12,
        AppSpacing.s8,
      ),
      child: Container(
        height: AppPosBar.rowHeight,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12),
        decoration: BoxDecoration(
          color: AppColors.posFieldFill,
          borderRadius: BorderRadius.circular(AppRadius.r8),
          border: Border.all(color: AppColors.posFieldBorder),
        ),
        child: Row(
          children: <Widget>[
            const Icon(Icons.search,
                color: AppColors.meta, size: AppFontSize.f18),
            const SizedBox(width: AppSpacing.s8),
            const Expanded(
              child: Text(
                'ابحث بالاسم أو الكود أو امسح الباركود',
                style: TextStyle(
                    color: AppColors.faint, fontSize: AppFontSize.f13),
              ),
            ),
            const Icon(Icons.qr_code_scanner,
                color: AppColors.tealAction, size: AppFontSize.f18),
          ],
        ),
      ),
    );
  }
}

class _CartLabel extends StatelessWidget {
  const _CartLabel();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.s12,
        AppSpacing.s4,
        AppSpacing.s12,
        AppSpacing.s2,
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.shopping_cart_outlined,
              color: AppColors.meta, size: AppFontSize.f14),
          SizedBox(width: AppSpacing.s6),
          Text(
            'السلة',
            style: TextStyle(
              color: AppColors.meta,
              fontSize: AppFontSize.f11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _Screen extends StatelessWidget {
  const _Screen({required this.scannerOpen});

  final bool scannerOpen;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.page,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const _TopBar(),
              if (scannerOpen)
                const PosInlineBarcodeScanner(
                  height: 278,
                  onDetected: _ignoreBarcode,
                  onClose: _ignoreTap,
                  cameraPreview: _CameraPlaceholder(),
                ),
              const _CustomerRow(),
              const _SearchRow(),
              const _CartLabel(),
              const Expanded(child: PosCartList()),
              const PosBottomPanel(),
            ],
          ),
        ),
      ),
    );
  }
}

void _ignoreBarcode(String _) {}
void _ignoreTap() {}

void main() {
  setUpAll(_loadFonts);

  for (final bool open in <bool>[true, false]) {
    testWidgets('شكل نقطة البيع والكاميرا ${open ? "مفتوحة" : "مقفولة"}',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            posCartProvider.overrideWith(() => _FakeCart(_cart)),
          ],
          child: MaterialApp(
            // نفس اللي بيعمله التطبيق: كل النصوص بخط Cairo.
            theme: AppTheme.light().copyWith(
              textTheme: AppTheme.light().textTheme.apply(fontFamily: 'Cairo'),
            ),
            debugShowCheckedModeBanner: false,
            home: _Screen(scannerOpen: open),
          ),
        ),
      );

      for (int i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      while (tester.takeException() != null) {}

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/pos_inline_scanner_${open ? "open" : "closed"}_390.png',
        ),
      );
    });
  }
}
