// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
// Renders the customer-balance surfaces with a fixture so the signed balance
// can be eyeballed before anything is merged:
//
//   flutter test --update-goldens test/manual/balance_display_render_manual.dart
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
import 'package:hesabi/core/network/supabase_client_provider.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart.dart';
import 'package:hesabi/features/pos/presentation/state/pos_cart_notifier.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_customer_bar.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/presentation/pages/customers_page.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';

const String _companyId = 'c1e86976-6aa6-4878-bc82-5dbae0633848';

Customer _customer(String id, String name, double balance, {String? phone}) {
  return Customer(
    id: id,
    companyId: _companyId,
    name: name,
    code: 'C-$id',
    phone: phone,
    balance: balance,
    isActive: true,
    createdAt: DateTime(2026, 12, 1),
    updatedAt: DateTime(2026, 12, 9),
  );
}

final List<Customer> _customers = <Customer>[
  _customer('1', 'أحمد محمود السيد', 226.03, phone: '01000000001'),
  _customer('2', 'منى عبد الرحمن', -40.00, phone: '01000000002'),
  _customer('3', 'محمود فتحي', 1250.75, phone: '01000000003'),
  _customer('4', 'سارة إبراهيم', 0, phone: '01000000004'),
];

class _FakeCart extends PosCartNotifier {
  _FakeCart(this._initial);
  final PosCart _initial;

  @override
  PosCart build() => _initial;
}

class _FakeCustomers extends CustomersNotifier {
  @override
  Future<List<Customer>> build() async => _customers;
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
  final File icons = File(
    '${Platform.environment['HOME']}/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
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

Widget _app(Widget child) {
  return ProviderScope(
    overrides: <Override>[
      supabaseClientProvider.overrideWithValue(null),
      posCartProvider.overrideWith(
        () => _FakeCart(
          const PosCart(
            customerId: '2',
            customerName: 'منى عبد الرحمن',
            customerBalance: -40,
          ),
        ),
      ),
      customersProvider.overrideWith(_FakeCustomers.new),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: const Locale('ar'),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFFF7F7F7),
          appBar: AppBar(title: const Text('نقطة البيع')),
          body: Column(
            children: <Widget>[
              const SizedBox(height: 8),
              child,
              const Spacer(),
            ],
          ),
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('POS customer bar — credit balance', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(780, 520);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(const PosCustomerBar()));
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hesaby_pos_bar_credit.png'),
    );
  });

  testWidgets('POS customer picker — mixed balances',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(const PosCustomerBar()));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(PosCustomerBar));
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hesaby_pos_customer_picker.png'),
    );
  });

  testWidgets('Customers page cards — debit, credit, settled',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(780, 900);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _app(
        Column(
          children: <Widget>[
            for (final Customer customer in <Customer>[
              _customers[0],
              _customers[1],
              _customers[3],
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: CustomerCard(
                  customer: customer,
                  onStatement: () {},
                  onEdit: () {},
                  onToggleActive: () {},
                  onDelete: () {},
                ),
              ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hesaby_customers_cards.png'),
    );
  });
}
