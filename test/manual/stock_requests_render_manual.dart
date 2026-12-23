// Manual render harness — NOT named *_test.dart, so CI never picks it up.
//   flutter test --update-goldens test/manual/stock_requests_render_manual.dart

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/custody/domain/entities/stock_request.dart';
import 'package:hesabi/features/custody/presentation/pages/custody_requests_page.dart';
import 'package:hesabi/features/custody/presentation/providers/custody_providers.dart';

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
    final FontLoader mi = FontLoader('MaterialIcons');
    mi.addFont(
      icons.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
    );
    await mi.load();
  }
}

final Company _company = Company(
  id: 'co-1',
  name: 'شركة النور',
  currency: 'EGP',
  timezone: 'Africa/Cairo',
  isActive: true,
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
);

class _ReadyContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        companies: <Company>[_company],
        currentCompany: _company,
      );
}

StockRequestItem _item(String name, String unit, double qty) =>
    StockRequestItem(
      productId: 'p-$name',
      productName: name,
      quantity: qty,
      unitName: unit,
    );

StockRequest _req({
  required String id,
  required String rep,
  required String? branch,
  required double? amount,
  required String status,
  required DateTime at,
  required List<StockRequestItem> items,
}) =>
    StockRequest(
      id: id,
      items: items,
      status: status,
      createdAt: at,
      repName: rep,
      branchName: branch,
      amount: amount,
    );

final DateTime _now = DateTime(2026, 12, 22, 13, 30);

final List<StockRequest> _reqs = <StockRequest>[
  _req(
    id: '1',
    rep: 'أحمد سمير',
    branch: 'المنصورة',
    amount: 12400,
    status: 'pending',
    at: _now.subtract(const Duration(hours: 2)),
    items: <StockRequestItem>[
      _item('أرز', 'كيس', 40),
      _item('سكر', '1ك', 24),
      _item('زيت', '1ل', 36),
    ],
  ),
  _req(
    id: '2',
    rep: 'محمد علي',
    branch: 'المنصورة',
    amount: 21300,
    status: 'pending',
    at: _now.subtract(const Duration(hours: 3)),
    items: <StockRequestItem>[
      _item('مكرونة', 'كيس', 60),
      _item('شاي', 'علبة', 18),
      _item('لبن', 'علبة', 24),
      _item('دقيق', 'كيس', 12),
    ],
  ),
  _req(
    id: '3',
    rep: 'سارة منصور',
    branch: 'طنطا',
    amount: 5850,
    status: 'pending',
    at: _now.subtract(const Duration(hours: 7)),
    items: <StockRequestItem>[
      _item('جبنة', 'كيلو', 30),
      _item('زبدة', 'كيلو', 12),
    ],
  ),
  _req(
    id: '4',
    rep: 'هدى فتحي',
    branch: 'طنطا',
    amount: 1200,
    status: 'approved',
    at: DateTime(2026, 12, 19, 11),
    items: <StockRequestItem>[_item('مياه', 'كرتونة', 40)],
  ),
  // اسم الفرع زي ما هو مخزّن («الرئيسي») — الكارت زمان كان بيكتب
  // «فرع الرئيسي» ناقصة «ال».
  _req(
    id: '5',
    rep: 'طارق سيد',
    branch: 'الرئيسي',
    amount: 446,
    status: 'rejected',
    at: _now.subtract(const Duration(hours: 26)),
    items: <StockRequestItem>[_item('سكر', 'كيس', 10)],
  ),
];

void main() {
  setUpAll(_loadFonts);

  testWidgets('stock requests — mobile', (WidgetTester tester) async {
    const MethodChannel connectivity =
        MethodChannel('dev.fluttercommunity.plus/connectivity');
    const EventChannel connectivityStatus =
        EventChannel('dev.fluttercommunity.plus/connectivity_status');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(connectivity, (MethodCall call) async {
      if (call.method == 'check') return <String>['wifi'];
      return null;
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(
      connectivityStatus,
      MockStreamHandler.inline(
        onListen: (Object? args, MockStreamHandlerEventSink sink) =>
            sink.success(<String>['wifi']),
      ),
    );

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          companyContextProvider.overrideWith(_ReadyContext.new),
          allStockRequestsProvider.overrideWith((Ref ref) async => _reqs),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          locale: const Locale('ar'),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: CustodyRequestsPage(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/stock_requests_mobile_fixed.png'),
    );
  });
}
