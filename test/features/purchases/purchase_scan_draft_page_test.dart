// test/features/purchases/purchase_scan_draft_page_test.dart
//
// الشاشة دي بتستقبل قراءة آلية. التستات بتثبّت إن:
//   • الحقول بتتعبى من القراءة، والصنف اللي مالوش مطابق بيتعلّم «راجعني».
//   • تعديل خلية الكمية بحدّث إجمالي السطر فورًا.
//   • مجموع السطور مش مطابق للمطبوع بيتعلّم (فحصنا، مش ثقة الموديل).
//   • «حفظ كمسودة» بيرجّع السطور المطابقة بس.
//   • القراءة الفاشلة بتعرض الرسالة الهادية.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/purchases/domain/entities/invoice_scan.dart';
import 'package:hesabi/features/purchases/presentation/pages/purchase_scan_draft_page.dart';

Product _product(String id, String name, {double cost = 0}) => Product(
      id: id,
      companyId: 'co-1',
      defaultUnitId: 'u-1',
      name: name,
      costPrice: cost,
      sellingPrice: cost * 1.2,
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

final List<Product> _catalog = <Product>[
  _product('p1', 'كشكول ٤٠ ورقة', cost: 12),
  _product('p2', 'أقلام جاف أزرق', cost: 4.5),
];

ScannedInvoice _scanned({
  double? printedTotal,
  double? printedDiscount,
  double? printedTax,
}) =>
    ScannedInvoice(
      supplierName: const ScannedField<String>.empty(),
      invoiceNumber:
          const ScannedField<String>(value: 'INV-2026-0101', confidence: 0.97),
      date: ScannedField<DateTime>(value: DateTime(2026, 12, 3), confidence: 0.9),
      printedTotal: printedTotal == null
          ? const ScannedField<double>.empty()
          : ScannedField<double>(value: printedTotal, confidence: 0.9),
      printedTax: printedTax == null
          ? const ScannedField<double>.empty()
          : ScannedField<double>(value: printedTax, confidence: 0.9),
      printedDiscount: printedDiscount == null
          ? const ScannedField<double>.empty()
          : ScannedField<double>(value: printedDiscount, confidence: 0.9),
      lines: const <ScannedLine>[
        ScannedLine(name: 'كشكول 40 ورقه', quantity: 10, unitCost: 12, confidence: 0.9),
        ScannedLine(name: 'بنزين ٩٢', quantity: 2, unitCost: 50, confidence: 0.4),
      ],
    );

Future<ValueNotifier<Map<String, Object?>?>> _pump(
  WidgetTester tester, {
  ScannedInvoice? scanned,
  bool readFailure = false,
}) async {
  final ValueNotifier<Map<String, Object?>?> result =
      ValueNotifier<Map<String, Object?>?>(null);

  tester.view.physicalSize = const Size(390, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Builder(
        builder: (BuildContext context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                result.value =
                    await Navigator.of(context).push<Map<String, Object?>>(
                  MaterialPageRoute<Map<String, Object?>>(
                    builder: (BuildContext _) => PurchaseScanDraftPage(
                      scanned: scanned ?? _scanned(),
                      imageBytes: const <int>[],
                      catalog: _catalog,
                      readFailure: readFailure,
                    ),
                  ),
                );
              },
              child: const Text('فتح'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('فتح'));
  await tester.pumpAndSettle();
  return result;
}

void main() {
  testWidgets('الجدول بيعرض القراءة والصنف غير المطابق بيتعلّم', (
    WidgetTester tester,
  ) async {
    await _pump(tester);

    expect(find.text('INV-2026-0101'), findsOneWidget);
    // السطر المطابق بيعرض اسم الصنف من المخزن.
    expect(find.text('كشكول ٤٠ ورقة'), findsOneWidget);
    // السطر غير المطابق بيعرض الاسم المقروء + «راجعني».
    expect(find.text('بنزين ٩٢'), findsOneWidget);
    expect(find.text('راجعني'), findsWidgets);
  });

  testWidgets('تعديل خلية الكمية بيحدّث إجمالي السطر', (WidgetTester tester) async {
    await _pump(tester);

    expect(find.textContaining('120.00'), findsWidgets);

    await tester.tap(find.text('10'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '12');
    await tester.tap(find.text('تم'));
    await tester.pumpAndSettle();

    expect(find.textContaining('144.00'), findsWidgets);
    expect(find.textContaining('120.00'), findsNothing);
  });

  testWidgets(
      'مطبوع مختلف + خصم/ضريبة مقروءين: البانر بيظهر', (WidgetTester tester) async {
    // الخصم والضريبة اتقروا (صفر مقروء)، والسطور 220 مقابل مطبوع 999 —
    // الفرق مش مفسّر بحاجة، فالبانر بيظهر.
    await _pump(
      tester,
      scanned: _scanned(printedTotal: 999, printedDiscount: 0, printedTax: 0),
    );

    expect(
      find.text('مجموع السطور مش مطابق للمطبوع — راجعني'),
      findsOneWidget,
    );
  });

  testWidgets(
      'مطبوع مختلف + خصم/ضريبة مش مقروءين: مفيش بانر وعلم على الخانتين',
      (WidgetTester tester) async {
    // الموديل ما قراش الخصم ولا الضريبة، فمش من حقنا نقول «مش مطابق»: الفرق
    // ممكن يكون هو هو. بدل الادعاء، الخانتين بيتعلّموا «راجعني».
    await _pump(tester, scanned: _scanned(printedTotal: 999));

    expect(
      find.text('مجموع السطور مش مطابق للمطبوع — راجعني'),
      findsNothing,
    );
    // الخانتين ظاهرين ومعلمين.
    expect(find.text('الضريبة'), findsOneWidget);
    expect(find.text('الخصم'), findsOneWidget);
    expect(find.text('مش مقروءة'), findsOneWidget);
    expect(find.text('مش مقروء'), findsOneWidget);
  });

  testWidgets('الخصم مقروء والضريبة مش مقروءة: مفيش بانر', (WidgetTester tester) async {
    await _pump(
      tester,
      scanned: _scanned(printedTotal: 999, printedDiscount: 20),
    );

    expect(
      find.text('مجموع السطور مش مطابق للمطبوع — راجعني'),
      findsNothing,
    );
    // الضريبة بس هي اللي مش مقروءة، فالعلم عليها لوحدها.
    expect(find.text('مش مقروءة'), findsOneWidget);
    expect(find.text('مش مقروء'), findsNothing);
  });

  testWidgets('فاتورة فيها خصم: الصافي بيطابق المطبوع وما بيتعلّمش',
      (WidgetTester tester) async {
    // السطور 220، خصم 20، فالصافي 200 = المطبوع. قبل ما الخصم يدخل العقد
    // كانت بتطلع «مش مطابق» وهي سليمة.
    await _pump(tester, scanned: _scanned(printedTotal: 200, printedDiscount: 20));

    expect(find.text('الخصم'), findsOneWidget);
    expect(find.textContaining('20.00'), findsWidgets);
    expect(
      find.text('مجموع السطور مش مطابق للمطبوع — راجعني'),
      findsNothing,
    );
  });

  testWidgets('سطر مش مربوط بيقفل الحفظ — وبعد مسحه الحفظ بيفتح',
      (WidgetTester tester) async {
    final ValueNotifier<Map<String, Object?>?> result = await _pump(tester);

    // السطر «بنزين ٩٢» مش في الكتالوج: الحفظ مقفول والسبب مكتوب.
    expect(find.text('فيه سطور مش مربوطة — اربطها أو امسحها'), findsOneWidget);
    final FilledButton save =
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'حفظ كمسودة'));
    expect(save.onPressed, isNull, reason: 'الحفظ مفتوح وسطر مش مربوط موجود');

    // المخرج: امسح السطر، وبعدها الحفظ يشتغل.
    await tester.tap(find.text('امسح السطر'));
    await tester.pumpAndSettle();

    expect(find.text('فيه سطور مش مربوطة — اربطها أو امسحها'), findsNothing);

    await tester.tap(find.text('حفظ كمسودة'));
    await tester.pumpAndSettle();

    final ScannedPurchaseDraft draft =
        result.value!['draft']! as ScannedPurchaseDraft;
    expect(draft.lines.length, 1);
    expect(draft.lines.single.productId, 'p1');
    expect(draft.lines.single.quantity, 10);
    expect(draft.lines.single.lineTotal, 120);
    expect(draft.invoiceNumber, 'INV-2026-0101');
    expect(draft.date, DateTime(2026, 12, 3));
    expect(result.value!['confirmed'], isFalse);
  });


  testWidgets('البحث في قايمة اختيار الصنف بيلاقي صنف مش في المرشحين',
      (WidgetTester tester) async {
    await _pump(tester);

    // السطر «بنزين ٩٢» مش في الكتالوج، فالمرشحين فاضيين.
    await tester.tap(find.text('بنزين ٩٢').first);
    await tester.pumpAndSettle();
    expect(find.text('مفيش مرشح مطابق'), findsOneWidget);

    // خانة البحث بتدوّر في الكتالوج كله.
    await tester.enterText(find.byType(TextField).last, 'أقلام');
    await tester.pumpAndSettle();
    expect(find.text('أقلام جاف أزرق'), findsOneWidget);

    // واختيار نتيجة بيربط السطر ويقفل القايمة.
    await tester.tap(find.text('أقلام جاف أزرق'));
    await tester.pumpAndSettle();
    expect(find.text('مفيش مرشح مطابق'), findsNothing);
  });

  testWidgets('القراءة الفاشلة بتعرض الرسالة الهادية', (WidgetTester tester) async {
    await _pump(tester, readFailure: true);

    expect(find.text('مقدرتش أقرا الفاتورة — كمّلها بإيدك'), findsOneWidget);
    expect(find.text('إدخال يدوي'), findsOneWidget);
  });
}
