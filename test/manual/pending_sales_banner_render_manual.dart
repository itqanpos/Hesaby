// Manual render harness — NOT named *_test.dart, so CI never picks it up.
//
// بيرسم شريط «لسه ما اتزامنتش» اللي فوق قايمة فواتير البيع على ٣٩٠، بحالتين:
// عادي وفيه فاتورة محتاجة تدخل. الـPNG بينزل في /downloads/.
//
//   flutter test test/manual/pending_sales_banner_render_manual.dart

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_colors.dart';
import 'package:hesabi/features/sales/domain/pending_sale_row.dart';
import 'package:hesabi/features/sales/presentation/widgets/pending_sales_banner.dart';

PendingSaleRow _row({
  String id = 'u1',
  double total = 115,
  bool failed = false,
  String? error,
}) =>
    PendingSaleRow(
      clientUuid: id,
      saleDate: DateTime(2027, 1, 1, 20, 15),
      total: total,
      paidAmount: total,
      paymentStatus: 'paid',
      itemCount: 2,
      failed: failed,
      lastError: error,
    );

Future<void> _render(
  WidgetTester tester,
  List<PendingSaleRow> rows,
  String file,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: AppColors.surface,
          body: Padding(
            padding: const EdgeInsets.all(AppSpacing.s16),
            child: PendingSalesBanner(rows: rows),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();

  final ui.Image image =
      await captureImage(tester.element(find.byType(Scaffold)));
  final ByteData? data =
      await image.toByteData(format: ui.ImageByteFormat.png);
  await File('/downloads/$file')
      .writeAsBytes(data!.buffer.asUint8List());
}

void main() {
  testWidgets('شريط المعلّقة — عادي', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 160);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _render(
      tester,
      <PendingSaleRow>[_row(), _row(id: 'u2', total: 240)],
      'pending-banner-normal.png',
    );
  });

  testWidgets('شريط المعلّقة — فيه فاتورة محتاجة تدخل',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 160);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _render(
      tester,
      <PendingSaleRow>[
        _row(id: 'u3', total: 90, failed: true, error: 'insufficient stock'),
      ],
      'pending-banner-failed.png',
    );
  });
}
