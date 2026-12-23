// شاشة طلبات توريد البضاعة على الموبايل — التلات حاجات اللي طارق لقاها:
//   ١. المبلغ بعملته («446.00 ج.م» مش «446.00»).
//   ٢. اسم الفرع من غير «فرع» مضافة قبله («الرئيسي» مش «فرع الرئيسي»).
//   ٣. شيب «مرفوض» ظاهر مع التلاتة التانيين، مش مخفي في سكرول.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/custody/domain/entities/stock_request.dart';
import 'package:hesabi/features/custody/presentation/pages/custody_requests_page.dart';
import 'package:hesabi/features/custody/presentation/providers/custody_providers.dart';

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

StockRequest _req({
  required String id,
  required String rep,
  required String branch,
  required double amount,
  required String status,
}) =>
    StockRequest(
      id: id,
      items: <StockRequestItem>[
        StockRequestItem(
          productId: 'p1',
          productName: 'سكر',
          quantity: 10,
          unitName: 'كيس',
        ),
      ],
      status: status,
      createdAt: DateTime(2026, 12, 23, 10),
      repName: rep,
      branchName: branch,
      amount: amount,
    );

void main() {
  testWidgets('المبلغ بعملته، اسم الفرع صح، وشيب «مرفوض» ظاهر',
      (WidgetTester tester) async {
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

    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          companyContextProvider.overrideWith(_ReadyContext.new),
          allStockRequestsProvider.overrideWith(
            (Ref ref) async => <StockRequest>[
              _req(
                id: '1',
                rep: 'طارق سيد',
                branch: 'الرئيسي',
                amount: 446,
                status: 'pending',
              ),
              _req(
                id: '2',
                rep: 'هدى فتحي',
                branch: 'طنطا',
                amount: 1200,
                status: 'rejected',
              ),
            ],
          ),
        ],
        child: MaterialApp(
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

    // ١. العملة جنب المبلغ.
    expect(find.textContaining('446.00'), findsWidgets);
    expect(find.textContaining('ج.م'), findsWidgets);

    // ٢. الفرع زي ما هو مخزّن، من غير «فرع» مضافة.
    expect(find.textContaining('الرئيسي'), findsWidgets);
    expect(find.textContaining('فرع الرئيسي'), findsNothing);

    // ٣. الشيب الرابع موجود ومش محتاج سكرول.
    expect(find.textContaining('مرفوض'), findsWidgets);
    expect(find.textContaining('الكل'), findsWidgets);
    expect(find.textContaining('مستنية'), findsWidgets);
    expect(find.textContaining('تمت الموافقة'), findsWidgets);
  });
}
