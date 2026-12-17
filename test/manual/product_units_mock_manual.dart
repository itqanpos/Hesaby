// Manual mock harness — NOT named *_test.dart.
//
// موك أب شاشة «إضافة منتج» مع قسم «وحدات الصنف»، على 390 بكسل.
//   SHOW_UNITS=1 flutter test --no-pub --update-goldens test/manual/product_units_mock_manual.dart
// بيرسم نسختين: قبل (من غير القسم) وبعد (بالقسم)، عشان المقارنة تبقى من نفس
// الهارنس. **مفيش كود منتج هنا** — الشاشة دي رسم للموك أب بس.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/shared/widgets/app_text_field.dart';

Future<void> _loadFonts() async {
  final String home = Platform.environment['HOME'] ?? '/home/sandbox';
  final File icons = File(
    '$home/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final FontLoader loader = FontLoader('MaterialIcons')
      ..addFont(Future<ByteData>.value(
        ByteData.view(icons.readAsBytesSync().buffer),
      ));
    await loader.load();
  }
  for (final String name in <String>['Cairo-Regular', 'Cairo-Bold']) {
    final File file = File('assets/fonts/$name.ttf');
    if (!file.existsSync()) continue;
    final FontLoader loader = FontLoader('Cairo')
      ..addFont(Future<ByteData>.value(
        ByteData.view(file.readAsBytesSync().buffer),
      ));
    await loader.load();
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.title, required this.icon});
  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Row(
      children: <Widget>[
        Icon(icon, size: 18, color: scheme.primary),
        const SizedBox(width: 6),
        Text(title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: scheme.onSurface,
                )),
        const SizedBox(width: 8),
        Expanded(child: Divider(color: scheme.outlineVariant, height: 1)),
      ],
    );
  }
}

class _UnitsSection extends StatelessWidget {
  const _UnitsSection();

  Widget _row(BuildContext context, String unit, String factor, String price) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: <Widget>[
          Text(unit,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          const SizedBox(width: 8),
          Text('= $factor',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
          const Spacer(),
          Text(price, style: const TextStyle(fontSize: 12.5)),
          const SizedBox(width: 6),
          Icon(Icons.more_vert, size: 16, color: scheme.onSurfaceVariant),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            const Expanded(
              child: _Header(title: 'وحدات الصنف', icon: Icons.straighten),
            ),
            TextButton.icon(
              onPressed: () {},
              icon: const Icon(Icons.add, size: 16),
              label: const Text('إضافة وحدة', style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
        const SizedBox(height: 6),
        _row(context, 'كرتونة', '12 قطعة', '142.75 ج.م'),
        _row(context, 'شوال', '25 كجم', 'سعر البيع × 25'),
        Text(
          'الوحدة الأساسية «قطعة». سعر الوحدة بيتحسب من سعر البيع × المعامل '
          'لو سيبته فاضي.',
          style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

Widget _screen({required bool withUnits}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    locale: const Locale('ar'),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('إضافة منتج'),
          actions: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: TextButton(onPressed: () {}, child: const Text('حفظ')),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
          children: <Widget>[
            const _Header(title: 'المعلومات الأساسية', icon: Icons.info_outline),
            const SizedBox(height: 10),
            const AppTextField(label: 'اسم المنتج *', hint: 'مثال: بيبسي 1 لتر'),
            const SizedBox(height: 12),
            const AppTextField(label: 'الفئة', hint: 'بدون فئة'),
            const SizedBox(height: 12),
            const AppTextField(label: 'الوحدة الأساسية *', hint: 'قطعة'),
            const SizedBox(height: 20),
            const _Header(title: 'الأسعار', icon: Icons.attach_money),
            const SizedBox(height: 10),
            const AppTextField(label: 'سعر التكلفة *', hint: '0.00'),
            const SizedBox(height: 12),
            const AppTextField(label: 'سعر البيع *', hint: '0.00'),
            const SizedBox(height: 20),
            const _Header(title: 'التعريف', icon: Icons.qr_code_2_outlined),
            const SizedBox(height: 10),
            const AppTextField(label: 'رمز المنتج (SKU)', hint: 'اختياري'),
            const SizedBox(height: 12),
            const AppTextField(label: 'الباركود', hint: 'اختياري — أو امسح ضوئيًا'),
            const SizedBox(height: 20),
            if (withUnits) ...<Widget>[
              const _UnitsSection(),
              const SizedBox(height: 20),
            ],
            const _Header(title: 'تفاصيل إضافية', icon: Icons.notes_outlined),
            const SizedBox(height: 10),
            const AppTextField(label: 'الوصف', hint: 'وصف تفصيلي (اختياري)'),
          ],
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('product form mock', (WidgetTester tester) async {
    await _loadFonts();
    tester.view.physicalSize = const Size(390 * 3, 1500 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_screen(withUnits: false));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/product_form_before.png'),
    );

    await tester.pumpWidget(_screen(withUnits: true));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/product_form_with_units.png'),
    );
  });
}
