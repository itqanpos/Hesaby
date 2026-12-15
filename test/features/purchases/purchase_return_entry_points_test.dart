// test/features/purchases/purchase_return_entry_points_test.dart

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/purchases/domain/entities/purchase.dart';
import 'package:hesabi/features/purchases/domain/entities/purchase_item.dart';
import 'package:hesabi/features/purchases/domain/entities/supplier_payment.dart';
import 'package:hesabi/features/purchases/presentation/pages/purchase_detail_desktop_layout.dart';
import 'package:hesabi/features/purchases/presentation/pages/purchases_desktop_layout.dart';

/// شاشة مرتجع الشراء كانت موجودة على `/purchases/<id>/return` ومفيش زرار
/// بيوصلها: شريط إجراءات الفاتورة المؤكدة على الديسكتوب مكانش فيه، ولوحة
/// تفاصيل الفاتورة في قائمة المشتريات كمان. الاختبار ده بيثبت إن الزرار ظاهر
/// على المؤكدة، ومش ظاهر على المسودة، وإنه بينادي الإجراء الصح.
const String _companyId = 'c1e86976-6aa6-4878-bc82-5dbae0633848';

Purchase _purchase({
  required String status,
  String id = 'p1',
  String invoice = 'P-1001',
}) {
  final DateTime day = DateTime(2026, 12, 14);
  return Purchase(
    id: id,
    companyId: _companyId,
    branchId: 'b1',
    supplierId: 's1',
    invoiceNumber: invoice,
    purchaseDate: day,
    status: status,
    subtotal: 1000,
    discount: 0,
    taxAmount: 0,
    total: 1000,
    paidAmount: 400,
    createdAt: day,
    updatedAt: day,
  );
}

/// نفس خطوط التطبيق: بدونها مقاييس النص العربي مختلفة، والشارات الضيقة
/// بتفيض في التيست بينما بتقعد صح في التطبيق.
Future<void> _loadFonts() async {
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

  for (final String root in <String>[
    '${Platform.environment['HOME']}/flutter-sdk/flutter',
    '${Platform.environment['HOME']}/flutter-sdk',
    '${Platform.environment['HOME']}/flutter',
  ]) {
    final File icons = File(
      '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    if (icons.existsSync()) {
      final FontLoader materialIcons = FontLoader('MaterialIcons');
      materialIcons.addFont(
        icons.readAsBytes().then(
              (Uint8List bytes) => ByteData.sublistView(bytes),
            ),
      );
      await materialIcons.load();
      break;
    }
  }
}

Widget _app(Widget child) => MaterialApp(
      theme: AppTheme.light(),
      locale: const Locale('ar'),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: child),
      ),
    );

void main() {
  setUpAll(_loadFonts);

  testWidgets('شريط إجراءات الفاتورة المؤكدة فيه «تسجيل مرتجع شراء»', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    int returns = 0;
    await tester.pumpWidget(
      _app(
        PurchaseDetailDesktopLayout(
          purchase: _purchase(status: PurchaseStatus.confirmed),
          supplierName: 'شركة النيل للتجارة',
          items: const <PurchaseItem>[],
          productNames: const <String, String>{},
          unitNames: const <String, String>{},
          manualPayments: const <SupplierPayment>[],
          totalPaid: 400,
          remaining: 600,
          isBusy: false,
          onBack: () {},
          onPrint: () {},
          onEdit: () {},
          onConfirm: () {},
          onCancel: () {},
          onAddPayment: () {},
          onReturn: () => returns++,
        ),
      ),
    );
    await tester.pump();

    // في شريط الصفحة الإجراء بيظهر بنص مش tooltip.
    final Finder action = find.text('مرتجع شراء');
    expect(action, findsOneWidget);
    await tester.tap(action);
    await tester.pump();
    expect(returns, 1);
  });

  testWidgets('الفاتورة الملغاة مفيهاش «تسجيل مرتجع شراء»', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _app(
        PurchaseDetailDesktopLayout(
          purchase: _purchase(status: PurchaseStatus.cancelled),
          supplierName: 'شركة النيل للتجارة',
          items: const <PurchaseItem>[],
          productNames: const <String, String>{},
          unitNames: const <String, String>{},
          manualPayments: const <SupplierPayment>[],
          totalPaid: 400,
          remaining: 600,
          isBusy: false,
          onBack: () {},
          onPrint: () {},
          onEdit: () {},
          onConfirm: () {},
          onCancel: () {},
          onAddPayment: () {},
          onReturn: () {},
        ),
      ),
    );
    await tester.pump();

    expect(find.text('مرتجع شراء'), findsNothing);
  });

  testWidgets('لوحة تفاصيل قائمة المشتريات فيها إجراء المرتجع للمؤكدة', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final Purchase confirmed =
        _purchase(status: PurchaseStatus.confirmed, id: 'p1', invoice: 'P-1');
    Purchase? returned;

    await tester.pumpWidget(
      _app(
        PurchasesDesktopLayout(
          branchName: 'الفرع الرئيسي',
          purchases: <Purchase>[confirmed],
          supplierNames: const <String, String>{'s1': 'شركة النيل للتجارة'},
          onRefresh: () async {},
          onOpen: (Purchase p) {},
          onEdit: (Purchase p) {},
          onConfirm: (Purchase p) {},
          onCancel: (Purchase p) {},
          onReturn: (Purchase p) => returned = p,
          onNew: () {},
        ),
      ),
    );
    await tester.pump();

    final Finder action = find.byTooltip('تسجيل مرتجع شراء');
    expect(action, findsOneWidget);
    await tester.tap(action);
    await tester.pump();
    expect(returned?.id, 'p1');
  });
}
