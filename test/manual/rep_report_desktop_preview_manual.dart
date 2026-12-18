// رندر شاشة «تقرير أداء المندوب» على الويندوز — للفحص البصري فقط.
//
// الشاشة بتقرا من custodyRepository.getRepReports مباشرة، فمحتاجة repository
// وهمي + سياق شركة. الاتنين هنا.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/core/network/network_status_provider.dart';
import 'package:hesabi/features/auth/presentation/providers/auth_provider.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/custody/data/custody_repository.dart';
import 'package:hesabi/features/custody/presentation/pages/admin_rep_reports_page.dart';
import 'package:hesabi/features/custody/presentation/providers/custody_providers.dart';

class _PreviewAuth extends AuthNotifier {
  @override
  AuthState build() => const AuthState.unauthenticated();
}

/// Fake repository: نفس توقيع الدالة الحقيقية، بيانات ثابتة.
class _FakeCustodyRepository extends CustodyRepository {
  _FakeCustodyRepository() : super(null);

  @override
  Future<Map<String, dynamic>> getRepReports({
    required String companyId,
    required String repId,
    required DateTime from,
    required DateTime to,
  }) async =>
      <String, dynamic>{
        // أرقام متسقة مع نفسها: sales_total = مجموع daily_sales،
        // net_total = sales_total − returns_total،
        // debts_total = مجموع أرصدة العملاء المدينين.
        'sales_total': 1362.0,
        'sales_count': 3,
        'collections_total': 0.0,
        'collections_count': 0,
        'returns_total': 0.0,
        'returns_count': 0,
        'net_total': 1362.0,
        'debts_total': 355123.5,
        'daily_sales': <Map<String, dynamic>>[
          <String, dynamic>{'day': '2026-12-13', 'total': 1362.0, 'invoices': 3},
        ],
        'top_products': <Map<String, dynamic>>[
          <String, dynamic>{
            'product_name': 'أرز مصري 1 كجم',
            'qty': 14,
            'total': 1330.0,
          },
          <String, dynamic>{'product_name': 'سكر 1 كجم', 'qty': 1, 'total': 32.0},
        ],
        'top_customers': <Map<String, dynamic>>[
          <String, dynamic>{
            'customer_name': 'أحمد المصري',
            'invoices': 2,
            'total': 1200.0,
          },
        ],
        'debts': <Map<String, dynamic>>[
          <String, dynamic>{
            'customer_name': 'أحمد المصري',
            'phone': '01000000001',
            'balance': 354520.5,
          },
          <String, dynamic>{
            'customer_name': 'QA تجربة',
            'phone': '01000000006',
            'balance': 603.0,
          },
        ],
      };
}

class _FakeCompanyContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        currentCompany: Company(
          id: 'co1',
          name: 'شركة اختبار — Instinct',
          currency: 'EGP',
          timezone: 'Africa/Cairo',
          isActive: true,
          // اشتراك ساري: من غير كده بانر «الحساب للقراءة فقط» بيغطي الصورة.
          subscriptionStatus: 'active',
          subscribedUntil: DateTime(2027, 6, 1),
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 1, 1),
        ),
      );
}

const _teal = Color(0xff0f7b6c);

void main() {
  testWidgets('preview rep report desktop', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1366, 768);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() async {
      await (FontLoader('Cairo')
            ..addFont(File('assets/fonts/Cairo-Regular.ttf')
                .readAsBytes()
                .then(ByteData.sublistView))
            ..addFont(File('assets/fonts/Cairo-Bold.ttf')
                .readAsBytes()
                .then(ByteData.sublistView)))
          .load();
      await (FontLoader('MaterialIcons')
            ..addFont(File('build/unit_test_assets/fonts/MaterialIcons-Regular.otf')
                .readAsBytes()
                .then(ByteData.sublistView)))
          .load();
    });
    final GlobalKey key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: ProviderScope(
        overrides: <Override>[
          authProvider.overrideWith(_PreviewAuth.new),
          networkStatusStreamProvider
              .overrideWith((Ref ref) => const Stream<NetworkStatus>.empty()),
          companyContextProvider.overrideWith(_FakeCompanyContext.new),
          custodyRepositoryProvider.overrideWithValue(_FakeCustodyRepository()),
        ],
        child: MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const <Locale>[Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            fontFamily: 'Cairo',
            colorScheme: ColorScheme.fromSeed(seedColor: _teal)
                .copyWith(surface: Colors.white),
            scaffoldBackgroundColor: const Color(0xfff5f7f7),
          ),
          home: const AdminRepReportsPage(repId: 'r1', repName: 'محمد عبد الله'),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.runAsync(() async {
      final RenderRepaintBoundary boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final ui.Image image = await boundary.toImage();
      final ByteData? bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('/downloads/rep-report-desktop-real.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
    debugDefaultTargetPlatformOverride = null;
  });
}
