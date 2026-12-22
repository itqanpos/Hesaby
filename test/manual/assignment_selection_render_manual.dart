// قبل/بعد لعلامة الصح على الصف المحدد في «توزيع العملاء».
//   flutter test --update-goldens test/manual/assignment_selection_render_manual.dart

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
import 'package:hesabi/features/employees/domain/entities/sales_rep.dart';
import 'package:hesabi/features/employees/presentation/providers/sales_rep_providers.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';
import 'package:hesabi/features/visits/data/repositories/visits_repository.dart';
import 'package:hesabi/features/visits/domain/entities/visit_entities.dart';
import 'package:hesabi/features/visits/presentation/pages/customer_assignment_page.dart';
import 'package:hesabi/features/visits/presentation/providers/visits_providers.dart';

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

class _Reps extends SalesRepsNotifier {
  @override
  Future<List<SalesRep>> build() async => <SalesRep>[
        SalesRep(
          id: 'rep-1',
          companyId: 'co-1',
          userId: 'u-1',
          fullName: 'طارق',
          repType: 'custody',
          branchId: 'b-1',
          branchName: 'المنصورة',
          isActive: true,
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 1, 1),
        ),
      ];
}

Customer _customer(String id, String name, double balance) => Customer(
      id: id,
      companyId: 'co-1',
      name: name,
      balance: balance,
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

class _Customers extends CustomersNotifier {
  @override
  Future<List<Customer>> build() async => <Customer>[
        _customer('c1', 'أحمد محمود السيد', 226.03),
        _customer('c2', 'منى عبد الرحمن', 0),
        _customer('c3', 'محمود فتحي', 1250.75),
        _customer('c4', 'سارة إبراهيم', 40),
        _customer('c5', 'حسن علي', 0),
        _customer('c6', 'هدى فتحي', 310),
      ];
}

class _Links extends VisitsRepository {
  _Links() : super(null);

  @override
  Future<Map<String, List<CustomerRepLink>>> customerRepLinks({
    required String companyId,
  }) async =>
      <String, List<CustomerRepLink>>{};
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('assignment selection', (WidgetTester tester) async {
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

    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          companyContextProvider.overrideWith(_ReadyContext.new),
          salesRepsProvider.overrideWith(_Reps.new),
          customersProvider.overrideWith(_Customers.new),
          visitsRepositoryProvider.overrideWithValue(_Links()),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          locale: const Locale('ar'),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: CustomerAssignmentPage(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // نحدد صفين عشان الفرق يبان
    await tester.tap(find.text('منى عبد الرحمن'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('سارة إبراهيم'));
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/assignment_selection.png'),
    );
  });
}
