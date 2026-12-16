// Manual harness — NOT named *_test.dart, so CI never runs it.
//
// **البيانات هنا مصنوعة** — مفيش أرقام من القاعدة. الغرض بس مقارنة الخلفية
// والحدود: (قبل) خلفية لافندر وكروت بيضا من غير حد، (بعد) خلفية بيضا وكل سطح
// عليه حد 1 بكسل. أسماء زي «تجريبي-١» و«منتج تجريبي» عشان ما تتلخبطش بفاتورة
// حقيقية.
//
//   SHOT_TAG=after flutter test --no-pub --update-goldens \
//     test/manual/theme_surface_render_manual.dart

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_colors.dart';
import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/shared/desktop/desktop_kit.dart';
import 'package:hesabi/shared/layouts/app_top_bar.dart';
import 'package:hesabi/shared/layouts/page_action.dart';
import 'package:hesabi/shared/widgets/app_search_field.dart';
import 'package:hesabi/shared/widgets/row_actions.dart';

final String _tag = Platform.environment['SHOT_TAG'] ?? 'after';
final bool _after = _tag == 'after';

const Color _pageBefore = Color(0xFFE9EDF9);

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
  final File icons = File(
    '/home/sandbox/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final FontLoader materialIcons = FontLoader('MaterialIcons');
    materialIcons.addFont(
      icons.readAsBytes().then((b) => ByteData.sublistView(b)),
    );
    await materialIcons.load();
  }
}

Color get _pageColor => _after ? Colors.white : _pageBefore;

BoxBorder? get _hairline =>
    _after ? Border.all(color: AppColors.cardBorder) : null;

Widget _surface({required Widget child, double radius = 16}) => Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(radius),
        border: _hairline,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: child,
    );

// ---------------- invoices ----------------

Widget _invoicesDesktop() => Scaffold(
      backgroundColor: _pageColor,
      body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const DesktopTableHeader(
          columns: <DesktopColumn>[
            DesktopColumn('رقم الفاتورة', width: 100),
            DesktopColumn('العميل', flex: 3),
            DesktopColumn('البائع', width: 72),
            DesktopColumn('التاريخ', width: 92),
            DesktopColumn('الدفع', width: 84),
            DesktopColumn('الإجمالي', width: 80, align: TextAlign.end),
            DesktopColumn('صافي المستحق', width: 108, align: TextAlign.end),
            DesktopColumn('الحالة', width: 104),
          ],
        ),
        for (final (String no, String customer) in <(String, String)>[
          ('تجريبي-١', 'عميل تجريبي أ'),
          ('تجريبي-٢', 'عميل تجريبي ب'),
          ('تجريبي-٣', 'عميل تجريبي ج'),
        ])
          Container(
            height: 34,
            decoration: BoxDecoration(
              color: AppColors.surface,
              border: Border(
                bottom: BorderSide(
                  color: _after ? AppColors.cardBorder : AppColors.line,
                ),
              ),
            ),
            child: Row(
              children: <Widget>[
                DeskCell(Text(no, style: deskText(size: 11.5)), width: 100),
                DeskCell(Text(customer, style: deskText()), flex: 3),
                DeskCell(Text('—', style: deskText(size: 11.5)), width: 72),
                DeskCell(Text('01/01 10:00', style: deskText(size: 11.5)),
                    width: 92),
                DeskCell(Text('نقدي', style: deskText(size: 11.5)), width: 84),
                DeskCell(
                  Text('100.00',
                      style: deskText(weight: FontWeight.w700),
                      textAlign: TextAlign.end),
                  width: 80,
                  align: TextAlign.end,
                ),
                DeskCell(
                  Text('100.00',
                      style: deskText(weight: FontWeight.w600),
                      textAlign: TextAlign.end),
                  width: 108,
                  align: TextAlign.end,
                ),
                DeskCell(Text('مؤكدة', style: deskText(size: 11.5)),
                    width: 104),
              ],
            ),
          ),
      ],
    ),
    );

Widget _quickAction(String label, IconData icon) => Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: AppColors.softBtn,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 14, color: AppColors.navy),
          const SizedBox(width: 4),
          Text(label,
              style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navy)),
        ],
      ),
    );

Widget _saleCard(String title) => _surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const CircleAvatar(
                radius: 16,
                backgroundColor: AppColors.softBtn,
                child: Icon(Icons.point_of_sale_outlined,
                    size: 16, color: AppColors.navy),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(title,
                        style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink)),
                    const SizedBox(height: 2),
                    const Text('عميل تجريبي · نقدي',
                        style: TextStyle(fontSize: 11, color: AppColors.meta)),
                  ],
                ),
              ),
              const Text('100.00',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink)),
            ],
          ),
          const SizedBox(height: 8),
          Divider(height: 1, color: AppColors.cardBorder),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              const Spacer(),
              if (_after)
                RowActionsButton(
                  actions: <PageAction>[
                    PageAction(
                      icon: Icons.print_outlined,
                      label: 'طباعة',
                      onSelected: () {},
                    ),
                    PageAction(
                      icon: Icons.ios_share,
                      label: 'مشاركة',
                      onSelected: () {},
                    ),
                  ],
                )
              else ...<Widget>[
                _quickAction('طباعة', Icons.print_outlined),
                const SizedBox(width: 6),
                _quickAction('مشاركة', Icons.ios_share),
              ],
            ],
          ),
        ],
      ),
    );

Widget _invoicesMobile() => Scaffold(
      backgroundColor: _pageColor,
      body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
          child: AppSearchField(
            controller: TextEditingController(),
            hint: 'ابحث برقم الفاتورة أو اسم العميل',
            filter: AppFilterButton(count: 2, onPressed: () {}),
          ),
        ),
        const SizedBox(height: 12),
        _saleCard('تجريبي-١'),
        const SizedBox(height: 10),
        _saleCard('تجريبي-٢'),
      ],
      ),
    );

// ---------------- products ----------------

Widget _productTile(String name) => _surface(
      radius: 12,
      child: Row(
        children: <Widget>[
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AppColors.softBtn,
              borderRadius: BorderRadius.circular(9),
            ),
            child: const Icon(Icons.inventory_2_outlined,
                size: 17, color: AppColors.navy),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(name,
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink)),
          ),
          const Text('100.00',
              style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink)),
        ],
      ),
    );

Widget _productsMobile() => Scaffold(
      backgroundColor: _pageColor,
      body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
          child: AppSearchField(
            controller: TextEditingController(),
            hint: 'ابحث بالاسم أو SKU',
            filter: AppFilterButton(count: 0, onPressed: () {}),
          ),
        ),
        const SizedBox(height: 12),
        _productTile('منتج تجريبي أ'),
        const SizedBox(height: 10),
        _productTile('منتج تجريبي ب'),
        const SizedBox(height: 10),
        _productTile('منتج تجريبي ج'),
      ],
      ),
    );

Widget _productsDesktop() => Scaffold(
      backgroundColor: _pageColor,
      body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            const Expanded(
              child: Text('المنتجات',
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink)),
            ),
            SizedBox(
              width: 320,
              child: AppSearchField(
                controller: TextEditingController(),
                hint: 'ابحث بالاسم أو SKU',
                filter: AppFilterButton(count: 0, onPressed: () {}),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _productTile('منتج تجريبي أ'),
        const SizedBox(height: 10),
        _productTile('منتج تجريبي ب'),
        const SizedBox(height: 10),
        _productTile('منتج تجريبي ج'),
      ],
    ),
    );

void main() {
  setUpAll(_loadFonts);

  final Map<String, Widget Function()> views = <String, Widget Function()>{
    'invoices_desktop': _invoicesDesktop,
    'invoices_mobile': _invoicesMobile,
    'products_desktop': _productsDesktop,
    'products_mobile': _productsMobile,
  };

  testWidgets('theme surfaces — invoices_mobile_menu', (WidgetTester tester) async {
    if (!_after) return;
    tester.view.physicalSize = const Size(390, 560);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: _invoicesMobile(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    while (tester.takeException() != null) {}

    await tester.tap(find.byType(RowActionsButton).first);
    await tester.pumpAndSettle();
    while (tester.takeException() != null) {}

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/theme_invoices_mobile_menu_${_tag}.png'),
    );
  });

  views.forEach((String name, Widget Function() build) {
    final bool desktop = name.endsWith('desktop');
    testWidgets('theme surfaces — $name', (WidgetTester tester) async {
      tester.view.physicalSize = Size(desktop ? 1024 : 390, desktop ? 260 : 560);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: build(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      while (tester.takeException() != null) {}

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/theme_${name}_${_tag}.png'),
      );
    });
  });
}
