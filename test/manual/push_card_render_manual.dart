// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
//   flutter test --update-goldens test/manual/push_card_render_manual.dart
//
// PNGs land in test/manual/goldens/.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/notifications/presentation/providers/push_providers.dart';
import 'package:hesabi/features/notifications/presentation/widgets/push_enable_card.dart';

class _FakePush extends PushController {
  _FakePush(this._status);

  final PushStatus _status;

  @override
  PushStatus build() => _status;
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

  final File icons = File(
    '/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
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

Widget _app(PushStatus status) {
  return ProviderScope(
    overrides: <Override>[
      pushStatusProvider.overrideWith(() => _FakePush(status)),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: const Locale('ar'),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFFF7F7F7),
          appBar: AppBar(title: const Text('الإشعارات')),
          body: const Column(
            children: <Widget>[
              PushEnableCard(app: 'hesaby'),
              Spacer(),
            ],
          ),
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('push card — ready to enable', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 260));
    await tester.pumpWidget(_app(const PushStatus(PushState.idle)));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hesaby_push_card_idle.png'),
    );
  });

  testWidgets('push card — blocked by the browser',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 260));
    await tester.pumpWidget(_app(const PushStatus(PushState.denied)));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hesaby_push_card_denied.png'),
    );
  });

  testWidgets('push card — browser cannot show notifications', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 300));
    await tester.pumpWidget(
      _app(const PushStatus(PushState.unsupportedBrowser)),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hesaby_push_card_unsupported.png'),
    );
  });

  testWidgets('push card — could not register', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 260));
    await tester.pumpWidget(
      _app(
        const PushStatus(
          PushState.failed,
          message: 'الإذن اتقبل بس مقدرناش نسجّل الجهاز على السيرفر.',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hesaby_push_card_failed.png'),
    );
  });
}
