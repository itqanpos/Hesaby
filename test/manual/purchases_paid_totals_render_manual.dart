// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
// Renders the purchases desktop screen with a fixture so «المدفوع» و«المتبقي»
// can be eyeballed before the patch goes out:
//
//   flutter test --update-goldens test/manual/purchases_paid_totals_render_manual.dart
//
// PNGs land in test/manual/goldens/.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/purchases/domain/entities/purchase.dart';
import 'package:hesabi/features/purchases/presentation/pages/purchases_desktop_layout.dart';

const String _companyId = 'c1e86976-6aa6-4878-bc82-5dbae0633848';
const String _branchId = 'b1';

Purchase _purchase({
  required String id,
  required String invoice,
  required String supplierId,
  required double total,
  required double paidAmount,
  required DateTime date,
  String status = PurchaseStatus.confirmed,
}) {
  return Purchase(
    id: id,
    companyId: _companyId,
    branchId: _branchId,
    supplierId: supplierId,
    invoiceNumber: invoice,
    purchaseDate: date,
    status: status,
    subtotal: total,
    discount: 0,
    taxAmount: 0,
    total: total,
    paidAmount: paidAmount,
    createdAt: date,
    updatedAt: date,
  );
}

// بيانات تجريبية بحتة: مورد واحد ليه فاتورتين، ومورد تاني عليه مرتجع.
final List<Purchase> _purchases = <Purchase>[
  _purchase(
    id: 'p1',
    invoice: 'P-1042',
    supplierId: 's1',
    total: 1000,
    paidAmount: 400, // + دفعة 100 بعد الإنشاء = 500
    date: DateTime(2026, 12, 14, 10, 30),
  ),
  _purchase(
    id: 'p2',
    invoice: 'P-1043',
    supplierId: 's2',
    total: 500,
    paidAmount: 500, // مدفوعة بالكامل
    date: DateTime(2026, 12, 13, 12, 5),
  ),
  _purchase(
    id: 'p3',
    invoice: 'P-1044',
    supplierId: 's1',
    total: 2000,
    paidAmount: 1000, // + دفعة 500 = 1500، وعليها مرتجع مؤكد 300
    date: DateTime(2026, 12, 12, 9, 15),
  ),
];

const Map<String, String> _supplierNames = <String, String>{
  's1': 'مورد الألبان',
  's2': 'مورد المواد الغذائية',
};

/// الخريطة المجمّعة اللي الشاشة بتستقبلها بعد التصحيح.
const Map<String, double> _paidByPurchase = <String, double>{
  'p1': 500,
  'p2': 500,
  'p3': 1500,
};
const Map<String, double> _returnsByPurchase = <String, double>{
  'p3': 300,
};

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

Widget _app(Widget child) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    locale: const Locale('ar'),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F7F7),
        body: child,
      ),
    ),
  );
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('فواتير الشراء — المدفوع والمتبقي بعد التوحيد',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1360, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _app(
        PurchasesDesktopLayout(
          branchName: 'الفرع الرئيسي',
          purchases: _purchases,
          supplierNames: _supplierNames,
          paidByPurchase: _paidByPurchase,
          returnsByPurchase: _returnsByPurchase,
          onRefresh: () async {},
          onOpen: (Purchase p) {},
          onEdit: (Purchase p) {},
          onConfirm: (Purchase p) {},
          onCancel: (Purchase p) {},
          onReturn: (Purchase p) {},
          onNew: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hesaby_purchases_paid_after.png'),
    );
  });

  testWidgets('فواتير الشراء — الحساب القديم (paid_amount بس)',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1360, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _app(
        PurchasesDesktopLayout(
          branchName: 'الفرع الرئيسي',
          purchases: _purchases,
          supplierNames: _supplierNames,
          onRefresh: () async {},
          onOpen: (Purchase p) {},
          onEdit: (Purchase p) {},
          onConfirm: (Purchase p) {},
          onCancel: (Purchase p) {},
          onReturn: (Purchase p) {},
          onNew: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hesaby_purchases_paid_before.png'),
    );
  });
}
