// Manual harness — NOT named *_test.dart, so CI never runs it.
//
// بيرسم شريط الصفحة بحالتين: (قبل) أربع أزرار أيقونات في `actions` زي شاشة
// المخزون، و(بعد) زرار «إجراءات» واحد + القايمة مفتوحة.
//
// **مفيش أرقام فلوس هنا** — ده هيدر. الإجراءات نفسها هي إجراءات شاشة المخزون
// الحقيقية (عرض أسعار · جلسات الجرد · سجل الحركات · تحويل بين المخازن).
//
//   SHOT_TAG=after flutter test --no-pub --update-goldens \
//     test/manual/page_actions_render_manual.dart

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_colors.dart';
import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/shared/layouts/app_top_bar.dart';
import 'package:hesabi/shared/layouts/page_action.dart';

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

List<PageAction> _actions() => <PageAction>[
      PageAction(
        icon: Icons.request_quote_outlined,
        label: 'عرض أسعار',
        onSelected: () {},
      ),
      PageAction(
        icon: Icons.fact_check_outlined,
        label: 'جلسات الجرد',
        onSelected: () {},
      ),
      PageAction(
        icon: Icons.history,
        label: 'سجل الحركات',
        onSelected: () {},
      ),
      PageAction(
        icon: Icons.delete_outline,
        label: 'حذف الحركة',
        isDestructive: true,
        onSelected: () {},
      ),
    ];

Widget _app({required bool after}) {
  return ProviderScope(
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: const Locale('ar'),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFFF4F4FA),
          appBar: after
              ? AppTopBar(
                  title: const Text('المخزون'),
                  showMenuButton: true,
                  pageActions: _actions(),
                )
              : AppBar(
                  title: const Text('المخزون'),
                  actions: <Widget>[
                    for (final PageAction a in _actions())
                      IconButton(
                        tooltip: a.label,
                        onPressed: a.onSelected,
                        icon: Icon(a.icon),
                      ),
                  ],
                ),
          body: const SizedBox.shrink(),
        ),
      ),
    ),
  );
}

Widget _primaryApp() => ProviderScope(
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        locale: const Locale('ar'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            backgroundColor: AppColors.page,
            appBar: AppTopBar(
              title: const Text('العملاء'),
              showMenuButton: true,
              pageActions: <PageAction>[
                PageAction(
                  icon: Icons.person_add_alt,
                  label: 'عميل جديد',
                  isPrimary: true,
                  onSelected: () {},
                ),
                PageAction(
                  icon: Icons.file_download_outlined,
                  label: 'تصدير',
                  onSelected: () {},
                ),
                PageAction(
                  icon: Icons.delete_outline,
                  label: 'حذف عميل',
                  isDestructive: true,
                  onSelected: () {},
                ),
              ],
            ),
            body: const SizedBox.shrink(),
          ),
        ),
      ),
    );

Widget _singleAction({required String title, required String label, required bool after}) {
  return ProviderScope(
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: const Locale('ar'),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: AppColors.page,
          appBar: after
              ? AppTopBar(
                  title: Text(title),
                  showMenuButton: true,
                  pageActions: <PageAction>[
                    PageAction(
                      icon: Icons.add,
                      label: label,
                      isPrimary: true,
                      onSelected: () {},
                    ),
                  ],
                )
              : AppBar(
                  title: Text(title),
                  actions: <Widget>[
                    IconButton(
                      tooltip: label,
                      onPressed: () {},
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
          body: const SizedBox.shrink(),
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(_loadFonts);

  for (final (String name, String title, String label) in <(String, String, String)>[
    ('products', 'المنتجات', 'إضافة منتج'),
    ('customers', 'العملاء', 'إضافة عميل'),
  ]) {
    testWidgets('header — $name', (WidgetTester tester) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockStreamHandler(
        const EventChannel('dev.fluttercommunity.plus/connectivity_status'),
        MockStreamHandler.inline(
            onListen: (Object? args, MockStreamHandlerEventSink sink) {}),
      );
      tester.view.physicalSize = const Size(390, 120);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _singleAction(title: title, label: label, after: _tag == 'after'),
      );
      await tester.pumpAndSettle();
      while (tester.takeException() != null) {}

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/header_${name}_${_tag}.png'),
      );
    });
  }

  testWidgets('header — primary action stays visible', (WidgetTester tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(
      const EventChannel('dev.fluttercommunity.plus/connectivity_status'),
      MockStreamHandler.inline(
          onListen: (Object? args, MockStreamHandlerEventSink sink) {}),
    );
    tester.view.physicalSize = const Size(390, 200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_primaryApp());
    await tester.pumpAndSettle();
    while (tester.takeException() != null) {}

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/header_primary_${_tag}.png'),
    );
  });

  testWidgets('header — actions closed', (WidgetTester tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(
      const EventChannel('dev.fluttercommunity.plus/connectivity_status'),
      MockStreamHandler.inline(
          onListen: (Object? args, MockStreamHandlerEventSink sink) {}),
    );
    tester.view.physicalSize = const Size(390, 300);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(after: _tag == 'after'));
    await tester.pumpAndSettle();
    while (tester.takeException() != null) {}

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/header_actions_${_tag}_closed.png'),
    );
  });

  testWidgets('header — actions open', (WidgetTester tester) async {
    if (_tag != 'after') return;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(
      const EventChannel('dev.fluttercommunity.plus/connectivity_status'),
      MockStreamHandler.inline(
          onListen: (Object? args, MockStreamHandlerEventSink sink) {}),
    );
    tester.view.physicalSize = const Size(390, 420);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(after: true));
    await tester.pumpAndSettle();
    while (tester.takeException() != null) {}
    await tester.tap(find.byIcon(Icons.more_horiz));
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/header_actions_after_open.png'),
    );
  });
}
