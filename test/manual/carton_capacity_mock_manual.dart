// موك أب: سعة الكرتونة + قائمة الأصناف المسموحة.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_colors.dart';
import 'package:hesabi/app/theme/app_theme.dart';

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
      icons.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
    );
    await materialIcons.load();
  }
}

Widget _phone(Widget child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: const Locale('ar'),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(backgroundColor: const Color(0xFFF4F6F8), body: child),
      ),
    );

Widget _card({required Widget child}) => Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.s12),
      padding: const EdgeInsets.all(AppSpacing.s14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppSpacing.s12),
        border: Border.all(color: AppColors.posFieldBorder),
      ),
      child: child,
    );

Widget _title(String t, IconData icon) => Row(
      children: <Widget>[
        Icon(icon, size: 18, color: AppColors.navy),
        const SizedBox(width: AppSpacing.s6),
        Text(t,
            style: const TextStyle(
                fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.navy)),
      ],
    );

Widget _allowedRow(String name, String price) => Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s8),
      decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.posFieldBorder))),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(name, style: const TextStyle(fontSize: 12.5))),
          Text(price,
              style: const TextStyle(fontSize: 11, color: AppColors.mutedSlate)),
          const SizedBox(width: AppSpacing.s8),
          const Icon(Icons.close, size: 15, color: Color(0xFF9CA3AF)),
        ],
      ),
    );

Widget _productScreen() => SingleChildScrollView(
      child: Column(
        children: <Widget>[
          Container(
            color: AppColors.navy,
            padding: const EdgeInsets.all(AppSpacing.s14),
            child: const Row(
              children: <Widget>[
                Icon(Icons.arrow_forward, color: Colors.white, size: 20),
                SizedBox(width: AppSpacing.s10),
                Text('صنف: كرتونة رمضان',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.bold)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.s12),
            child: Column(
              children: <Widget>[
                _card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          const Icon(Icons.layers_outlined,
                              size: 18, color: AppColors.tealAction),
                          const SizedBox(width: AppSpacing.s8),
                          const Expanded(
                            child: Text('كرتونة مشكّلة',
                                style: TextStyle(
                                    fontSize: 13, fontWeight: FontWeight.bold)),
                          ),
                          Switch(
                              value: true,
                              activeThumbColor: AppColors.tealAction,
                              onChanged: (_) {}),
                        ],
                      ),
                      const Divider(height: 18),
                      Row(
                        children: <Widget>[
                          const Expanded(
                            child: Text('عدد المنتجات في الكرتونة',
                                style: TextStyle(fontSize: 12.5)),
                          ),
                          Container(
                            width: 80,
                            padding: const EdgeInsets.symmetric(
                                vertical: AppSpacing.s8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF9FAFB),
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.s8),
                              border: Border.all(color: AppColors.tealAction),
                            ),
                            child: const Text('6',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    fontSize: 15, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.s4),
                      const Text(
                        'الكرتونة بتاخد 6 قطع بالظبط، من الأصناف المسموحة تحت.',
                        style: TextStyle(
                            fontSize: 10.5, color: AppColors.mutedSlate),
                      ),
                    ],
                  ),
                ),
                _card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                              child: _title('الأصناف المسموحة',
                                  Icons.playlist_add_check)),
                          const Text('10 أصناف',
                              style: TextStyle(
                                  fontSize: 11.5, color: AppColors.mutedSlate)),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.s6),
                      _allowedRow('سكر بلدي (كيلو)', '24.00'),
                      _allowedRow('أرز مصري (كيس)', '30.00'),
                      _allowedRow('زيتون أسود (علبة)', '28.00'),
                      _allowedRow('شاي العروسة (علبة)', '12.00'),
                      _allowedRow('مكرونة (كيس)', '9.50'),
                      _allowedRow('عسل نحل (علبة)', '85.00'),
                      _allowedRow('سمن بلدي (كيلو)', '180.00'),
                      _allowedRow('جبنة رومي (كيلو)', '240.00'),
                      const SizedBox(height: AppSpacing.s10),
                      OutlinedButton.icon(
                        onPressed: () {},
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('أضف صنف مسموح'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.tealAction,
                          side: const BorderSide(color: AppColors.tealAction),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

Widget _counterPill(int selected, int capacity, {required bool ok}) =>
    Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s10, vertical: AppSpacing.s6),
      decoration: BoxDecoration(
        color: ok ? const Color(0xFFE7F5EF) : const Color(0xFFFFF4E5),
        borderRadius: BorderRadius.circular(AppSpacing.s20),
        border: Border.all(
            color: ok ? AppColors.success : AppColors.warning),
      ),
      child: Text(
        '$selected من $capacity',
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: ok ? AppColors.success : AppColors.warning,
        ),
      ),
    );

Widget _pickRow(String name, String price, int qty) => Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s8),
      decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.posFieldBorder))),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(name, style: const TextStyle(fontSize: 13)),
                Text(price,
                    style: const TextStyle(
                        fontSize: 11, color: AppColors.mutedSlate)),
              ],
            ),
          ),
          if (qty == 0)
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: const Color(0xFFE8F4F2),
                borderRadius: BorderRadius.circular(AppSpacing.s8),
              ),
              child:
                  const Icon(Icons.add, size: 18, color: AppColors.tealAction),
            )
          else
            Row(
              children: <Widget>[
                _qty(Icons.remove, false),
                SizedBox(
                  width: 30,
                  child: Text('$qty',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.bold)),
                ),
                _qty(Icons.add, true),
              ],
            ),
        ],
      ),
    );

Widget _qty(IconData icon, bool filled) => Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        color: filled ? AppColors.tealAction : Colors.white,
        border: Border.all(
            color: filled ? AppColors.tealAction : AppColors.posFieldBorder),
        borderRadius: BorderRadius.circular(AppSpacing.s6),
      ),
      child: Icon(icon,
          size: 15, color: filled ? Colors.white : AppColors.navy),
    );

Widget _sheetScreen({required int selected, required int capacity}) {
  final bool ok = selected == capacity;
  final int teaQty = selected == capacity ? 2 : 1;
  return Column(
    children: <Widget>[
      Container(
        color: AppColors.navy,
        padding: const EdgeInsets.all(AppSpacing.s14),
        child: const Row(
          children: <Widget>[
            Icon(Icons.close, color: Colors.white, size: 20),
            SizedBox(width: AppSpacing.s10),
            Text('كرتونة رمضان',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.bold)),
          ],
        ),
      ),
      Container(
        color: Colors.white,
        padding: const EdgeInsets.all(AppSpacing.s12),
        child: Row(
          children: <Widget>[
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('اختار 6 قطع من الأصناف المسموحة',
                      style: TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.bold)),
                  Text('المكرونة والشاي والسكر… كلها مسموحة، والكمية تتكرر.',
                      style: TextStyle(
                          fontSize: 10.5, color: AppColors.mutedSlate)),
                ],
              ),
            ),
            _counterPill(selected, capacity, ok: ok),
          ],
        ),
      ),
      Expanded(
        child: Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12),
          child: ListView(
            children: <Widget>[
              _pickRow('سكر بلدي', '24.00 / كيلو', 2),
              _pickRow('أرز مصري', '30.00 / كيس', 1),
              _pickRow('زيتون أسود', '28.00 / علبة', 1),
              _pickRow('شاي العروسة', '12.00 / علبة', teaQty),
              _pickRow('مكرونة', '9.50 / كيس', 0),
              _pickRow('عسل نحل', '85.00 / علبة', 0),
            ],
          ),
        ),
      ),
      Container(
        padding: const EdgeInsets.all(AppSpacing.s14),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppColors.posFieldBorder)),
        ),
        child: Column(
          children: <Widget>[
            Row(
              children: const <Widget>[
                Expanded(
                    child: Text('سعر الكرتونة',
                        style: TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.bold))),
                Text('150.00',
                    style: TextStyle(
                        fontSize: 14, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: AppSpacing.s8),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: FilledButton(
                onPressed: ok ? () {} : null,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.tealAction,
                  disabledBackgroundColor: const Color(0xFFE2E6EA),
                ),
                child: Text(
                  ok
                      ? 'إضافة للسلة — 150.00'
                      : 'ناقص ${capacity - selected} قطع',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: ok ? Colors.white : AppColors.mutedSlate,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

void main() {
  setUpAll(_loadFonts);

  Future<void> shot(WidgetTester tester, Widget child, String name,
      {Size size = const Size(390, 900)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_phone(child));
    await tester.pumpAndSettle();
    while (tester.takeException() != null) {}
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/cartoncap_$name.png'),
    );
  }

  testWidgets('capacity product screen', (WidgetTester t) async {
    await shot(t, _productScreen(), 'product_390', size: const Size(390, 1000));
  });

  testWidgets('capacity sheet incomplete', (WidgetTester t) async {
    await shot(t, _sheetScreen(selected: 5, capacity: 6), 'sheet5_390',
        size: const Size(390, 780));
  });

  testWidgets('capacity sheet complete', (WidgetTester t) async {
    await shot(t, _sheetScreen(selected: 6, capacity: 6), 'sheet6_390',
        size: const Size(390, 780));
  });
}
