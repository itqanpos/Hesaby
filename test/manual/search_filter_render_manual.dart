// Manual harness — NOT named *_test.dart, so CI never runs it.
//
// بيرسم صف البحث + الفلتر في ٣ شاشات: المخزون، الفواتير، الفريق — بحالتين:
// (قبل) زي الكود القديم بالحرف، و(بعد) المكوّنات المشتركة الجديدة.
//
// **مفيش أرقام فلوس هنا.** النصوص هي نصوص الشاشات الحقيقية (نفس hints
// والشرائح: «إخفاء المسودات» · «الكل» · «نواقص (1–10)» · «نفد المخزون»).
//
//   SHOT_TAG=after flutter test --no-pub --update-goldens \
//     test/manual/search_filter_render_manual.dart

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_colors.dart';
import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/shared/widgets/app_search_field.dart';
import 'package:hesabi/shared/widgets/app_text_field.dart';

final String _tag = Platform.environment['SHOT_TAG'] ?? 'after';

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

/// نسخة بالحرف من `_FilterButton` القديم في شاشة الفواتير (قبل التعديل).
class _OldFilterButton extends StatelessWidget {
  const _OldFilterButton({required this.activeCount, required this.onPressed});

  final int activeCount;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isActive = activeCount > 0;

    return Material(
      color: isActive ? scheme.primary : scheme.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onPressed,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isActive ? scheme.primary : scheme.outlineVariant,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.tune,
                size: 20,
                color: isActive ? scheme.onPrimary : scheme.onSurface,
              ),
              if (isActive) ...<Widget>[
                const SizedBox(width: 4),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: scheme.onPrimary,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$activeCount',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.active});

  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: active ? AppColors.navy : AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.navy, width: 1.2),
      ),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: active ? Colors.white : const Color(0xFF4A5673),
          ),
        ),
      ),
    );
  }
}

Widget _frame(Widget child, double height) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: const Locale('ar'),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: AppColors.page,
          body: Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
            child: SizedBox(height: height, child: child),
          ),
        ),
      ),
    );

Widget _inventory({required bool after}) {
  final TextEditingController c = TextEditingController();
  if (after) {
    return _frame(
      AppSearchField(
        controller: c,
        hint: 'ابحث بالاسم أو SKU أو الباركود',
        filter: AppFilterButton(isActive: true, onPressed: () {}),
      ),
      46,
    );
  }
  return _frame(
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AppTextField(
          controller: c,
          hint: 'ابحث بالاسم أو SKU أو الباركود',
          prefixIcon: Icons.search,
        ),
        const SizedBox(height: 8),
        const Row(
          children: <Widget>[
            _Chip(label: 'الكل', active: false),
            SizedBox(width: 8),
            _Chip(label: 'نواقص (1–10)', active: true),
            SizedBox(width: 8),
            _Chip(label: 'نفد المخزون', active: false),
          ],
        ),
      ],
    ),
    100,
  );
}

Widget _invoices({required bool after}) {
  final TextEditingController c = TextEditingController();
  if (after) {
    return _frame(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AppSearchField(
            controller: c,
            hint: 'ابحث برقم الفاتورة أو اسم العميل',
            filter: AppFilterButton(isActive: true, onPressed: () {}),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilterChip(
              label: const Text('إخفاء المسودات'),
              selected: true,
              onSelected: (bool _) {},
            ),
          ),
        ],
      ),
      120,
    );
  }
  return _frame(
    Row(
      children: <Widget>[
        Expanded(
          child: AppTextField(
            controller: c,
            hint: 'ابحث برقم الفاتورة أو اسم العميل',
            prefixIcon: Icons.search,
          ),
        ),
        const SizedBox(width: 8),
        FilterChip(
          label: const Text('إخفاء المسودات'),
          selected: true,
          onSelected: (bool _) {},
        ),
        const SizedBox(width: 8),
        _OldFilterButton(activeCount: 2, onPressed: () {}),
      ],
    ),
    64,
  );
}

Widget _team({required bool after}) {
  final TextEditingController c = TextEditingController();
  if (after) {
    return _frame(
      AppSearchField(
        controller: c,
        hint: 'ابحث بالاسم أو المسمى أو الهاتف أو الكود',
        filter: AppFilterButton(isActive: true, onPressed: () {}),
      ),
      46,
    );
  }
  return _frame(
    AppTextField(
      controller: c,
      hint: 'ابحث بالاسم أو المسمى أو الهاتف أو الكود',
      prefixIcon: Icons.search,
    ),
    64,
  );
}

void main() {
  setUpAll(_loadFonts);

  final Map<String, Widget Function({required bool after})> screens =
      <String, Widget Function({required bool after})>{
    'inventory': _inventory,
    'invoices': _invoices,
    'team': _team,
  };

  screens.forEach((String name, Widget Function({required bool after}) build) {
    testWidgets('search row — $name', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 160);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(build(after: _tag == 'after'));
      await tester.pumpAndSettle();
      while (tester.takeException() != null) {}

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/search_${name}_${_tag}.png'),
      );
    });
  });
}
