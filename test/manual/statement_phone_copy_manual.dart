// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
//   flutter test --update-goldens test/manual/statement_phone_copy_manual.dart

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/shared/widgets/statements/models/statement_models.dart';
import 'package:hesabi/shared/widgets/statements/widgets/statement_info_card.dart';

const String _cairoDir = 'assets/fonts';

Future<void> _loadFonts() async {
  final FontLoader cairo = FontLoader('Cairo');
  for (final String name in <String>['Cairo-Regular.ttf', 'Cairo-Bold.ttf']) {
    final File file = File('$_cairoDir/$name');
    if (!file.existsSync()) continue;
    cairo.addFont(
      file.readAsBytes().then(
            (Uint8List bytes) => ByteData.sublistView(bytes),
          ),
    );
  }
  await cairo.load();

  final File icons = File(
    '${Platform.environment['HOME']}/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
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

ThemeData _cairoTheme() {
  final ThemeData base = AppTheme.light();
  return base.copyWith(
    textTheme: base.textTheme.apply(fontFamily: 'Cairo'),
    primaryTextTheme: base.primaryTextTheme.apply(fontFamily: 'Cairo'),
  );
}

StatementView _view({
  required StatementPartyKind kind,
  required String name,
  String? phone,
  String? code,
  double balance = 226.03,
}) {
  return StatementView(
    partyId: 'demo',
    partyName: name,
    partyKind: kind,
    entries: const <StatementEntryView>[],
    openingBalance: balance,
    closingBalance: balance,
    partyCode: code,
    partyPhone: phone,
  );
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('Statement info card — copy the customer phone',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(840, 1200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _cairoTheme(),
        locale: const Locale('ar'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            backgroundColor: const Color(0xFFF6F7F9),
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: <Widget>[
                  StatementInfoCard(
                    view: _view(
                      kind: StatementPartyKind.customer,
                      name: 'أحمد محمود السيد',
                      code: 'C-0042',
                      phone: '0100 000 0000',
                    ),
                    avatarIcon: Icons.person_outline,
                    computedClosingBalance: 226.03,
                  ),
                  const SizedBox(height: 12),
                  StatementInfoCard(
                    view: _view(
                      kind: StatementPartyKind.customer,
                      name: 'منى عبد الرحمن (من غير رقم)',
                      code: 'C-0043',
                      phone: null,
                      balance: 0,
                    ),
                    avatarIcon: Icons.person_outline,
                    computedClosingBalance: 0,
                  ),
                  const SizedBox(height: 12),
                  StatementInfoCard(
                    view: _view(
                      kind: StatementPartyKind.supplier,
                      name: 'مورد الجملة',
                      code: 'S-0007',
                      phone: '0227 555 111',
                      balance: -1500,
                    ),
                    avatarIcon: Icons.local_shipping_outlined,
                    computedClosingBalance: -1500,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/statement_phone_copy.png'),
    );
  });
}
