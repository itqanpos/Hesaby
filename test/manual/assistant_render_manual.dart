// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
// Renders the real settings page with the new «المساعد» section so Mohamed
// can see where it sits and how it looks before anything is merged:
//
//   flutter test --update-goldens test/manual/assistant_render_manual.dart
//
// PNGs land in test/manual/goldens/.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/core/network/network_status_provider.dart';
import 'package:hesabi/core/network/supabase_client_provider.dart';
import 'package:hesabi/core/preferences/app_preferences_providers.dart';
import 'package:hesabi/features/admin/presentation/providers/platform_admin_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/subscription_providers.dart';
import 'package:hesabi/features/settings/presentation/pages/settings_page.dart';
import 'package:hesabi/l10n/app_localizations.dart';

class _PreviewThemeMode extends ThemeModeNotifier {
  _PreviewThemeMode(this._mode);

  final ThemeMode _mode;

  @override
  Future<ThemeMode> build() async => _mode;
}

class _PreviewLocale extends LocaleNotifier {
  @override
  Future<Locale?> build() async => const Locale('ar');
}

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
      file.readAsBytes().then(
            (Uint8List bytes) => ByteData.sublistView(bytes),
          ),
    );
  }
  await cairo.load();

  // Material icons live in the Flutter SDK, not in the app bundle.
  final String flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '';
  final File icons = File(
    '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final FontLoader materialIcons = FontLoader('MaterialIcons');
    materialIcons.addFont(
      icons.readAsBytes().then(
            (Uint8List bytes) => ByteData.sublistView(bytes),
          ),
    );
    await materialIcons.load();
  }
}

Widget _app({ThemeMode mode = ThemeMode.light}) {
  return ProviderScope(
    overrides: <Override>[
      supabaseClientProvider.overrideWithValue(null),
      networkStatusStreamProvider.overrideWith(
        (Ref ref) => Stream<NetworkStatus>.value(NetworkStatus.online),
      ),
      themeModeProvider.overrideWith(() => _PreviewThemeMode(mode)),
      localeProvider.overrideWith(_PreviewLocale.new),
      isPlatformAdminProvider.overrideWithValue(false),
      subscriptionProvider.overrideWithValue(null),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: mode,
      locale: const Locale('ar'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const <LocalizationsDelegate<Object>>[
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const SettingsPage(),
    ),
  );
}

/// [size] بالمقاس المنطقي (زي مقاس شاشة التليفون)، والصورة بتطلع بدقة 2x.
void _sizeTo(WidgetTester tester, Size size) {
  const double dpr = 2.0;
  tester.view.physicalSize = Size(size.width * dpr, size.height * dpr);
  tester.view.devicePixelRatio = dpr;
  addTearDown(tester.view.reset);
}

/// بينزل لآخر صفحة الإعدادات، لأن قسم المساعد بقى فوق سطر الإصدار والمطور.
Future<void> _scrollToBottom(WidgetTester tester) async {
  // قسم المساعد بقى فوق سطر الإصدار والمطور، فبننزل لآخر الصفحة قبل اللقطة.
  final Finder list = find.byType(ListView).first;
  for (int i = 0; i < 10; i++) {
    await tester.drag(list, const Offset(0, -400));
    await tester.pump(const Duration(milliseconds: 60));
  }
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _openAssistant(WidgetTester tester) async {
  await tester.tap(find.text('المساعد'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('settings — the assistant section closed',
      (WidgetTester tester) async {
    _sizeTo(tester, const Size(430, 900));

    await tester.pumpWidget(_app());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await _scrollToBottom(tester);

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hesaby_assistant_settings_closed.png'),
    );
  });

  testWidgets('settings — the assistant section open',
      (WidgetTester tester) async {
    _sizeTo(tester, const Size(430, 1100));

    await tester.pumpWidget(_app());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await _scrollToBottom(tester);
    await _openAssistant(tester);

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hesaby_assistant_open.png'),
    );
  });

  testWidgets('settings — search inside the assistant',
      (WidgetTester tester) async {
    _sizeTo(tester, const Size(430, 1000));

    await tester.pumpWidget(_app());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await _scrollToBottom(tester);
    await _openAssistant(tester);
    await tester.enterText(find.byType(TextField), 'رصيد');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hesaby_assistant_search.png'),
    );
  });

  testWidgets('settings — one answer open', (WidgetTester tester) async {
    _sizeTo(tester, const Size(430, 1000));

    await tester.pumpWidget(_app());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await _scrollToBottom(tester);
    await _openAssistant(tester);
    await tester.enterText(find.byType(TextField), 'نسخة احتياطية');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.text('إزاي أعمل نسخة احتياطية؟'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hesaby_assistant_answer.png'),
    );
  });

  testWidgets('settings — dark mode', (WidgetTester tester) async {
    _sizeTo(tester, const Size(430, 1000));

    await tester.pumpWidget(_app(mode: ThemeMode.dark));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await _scrollToBottom(tester);
    await _openAssistant(tester);

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hesaby_assistant_dark.png'),
    );
  });
}
