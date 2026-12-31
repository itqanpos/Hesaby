// lib/features/sales/presentation/services/sale_print_actions.dart

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart' show Printing;
import 'package:share_plus/share_plus.dart';

import '../../../../core/printing/app_print_engine.dart';
import '../../../../core/utils/logger.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../pos/data/services/esc_pos_receipt_builder.dart';
import '../../../pos/data/services/pdf_receipt_builder.dart';
import '../../../pos/data/services/pos_preferences.dart';
import '../../../pos/data/services/printer_service.dart';
import '../../../pos/domain/entities/printer_device.dart';
import '../../../pos/domain/entities/receipt.dart';
import '../../../pos/presentation/providers/printer_providers.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/domain/entities/unit.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../../products/presentation/providers/unit_providers.dart';
import '../seller_names.dart';
import '../../../settings/data/services/company_logo_loader.dart';
import '../../../settings/domain/entities/company_settings.dart';
import '../../../settings/domain/entities/print_style_settings.dart';
import '../../../settings/presentation/providers/company_settings_providers.dart';
import '../../domain/entities/sale_entities.dart';
import '../../domain/sale_paid_totals.dart';
import '../../domain/entities/sale_payment.dart';
import '../providers/sales_providers.dart';
import '../../../../core/printing/pdf_handoff.dart';
import '../../../../shared/printing/paper_size_resolver.dart';
import '../../../../shared/widgets/app_feedback.dart';

enum DirectSalePrintResult { success, noPrinter, connectFailed, sendFailed }

Future<void> handleSalePrintFlow({
  required BuildContext context,
  required WidgetRef ref,
  required Sale sale,
  required List<SaleItem> items,
  required String customerName,
  required Map<String, String> productNames,
  required Map<String, String> unitNames,
  required bool forceShare,
}) async {
  final Receipt receipt = await buildReprintReceipt(
    ref: ref,
    sale: sale,
    items: items,
    customerName: customerName,
    productNames: productNames,
    unitNames: unitNames,
  );

  if (!forceShare) {
    final bool directEnabled = ref.read(companySettingsProvider).valueOrNull?.printDirectEnabled ?? false;
    if (directEnabled) {
      final DirectSalePrintResult result = await _tryDirectThermalPrint(ref, receipt);
      if (result == DirectSalePrintResult.success) {
        if (!context.mounted) return;
        showAppMessage(context, 'تم إرسال الفاتورة للطابعة.');
        return;
      }
      if (!context.mounted) return;
      showAppMessage(context, 'تعذّرت الطباعة المباشرة. جاري فتح المشاركة...');
    }
  }

  // ✅ المشاركة كصورة (لأن الواتساب لا يعرض PDF)
  final bool ok = await _shareReceiptAsImage(context, ref, receipt, sale.invoiceNumber ?? sale.id);
  if (!context.mounted) return;
  
  if (!ok) {
    showAppError(context, 'تعذّرت مشاركة الفاتورة.');
  }
}

Future<DirectSalePrintResult> _tryDirectThermalPrint(WidgetRef ref, Receipt receipt) async {  final SavedPrinter? saved = ref.read(savedPrinterProvider).valueOrNull;
  if (saved == null) return DirectSalePrintResult.noPrinter;

  final PrinterService service = ref.read(printerServiceProvider);
  try {
    if (!service.isConnected) {
      final bool connected = await service.connect(saved.toDevice());
      if (!connected) return DirectSalePrintResult.connectFailed;
    }
    final Uint8List? logoBytes = await _loadLogoBytes(ref);
    final PrintStyleSettings style = _readStyle(ref);
    final int widthDots = _resolveWidthDots(ref);
    final List<int> bytes = await EscPosReceiptBuilder.build(
      receipt: receipt,
      paperWidthDots: widthDots,
      logoBytes: logoBytes,
      fontScale: style.fontScale,
      fontWeight: style.fontWeight,
    );
    await service.sendBytes(bytes);
    return DirectSalePrintResult.success;
  } on Object catch (error, stackTrace) {
    AppLogger.error('Direct sale print failed', error, stackTrace);
    return DirectSalePrintResult.sendFailed;
  }
}

/// ✅ تحويل الـ PDF إلى صورة PNG ومشاركتها (لكي تظهر في واتساب)
Future<bool> _shareReceiptAsImage(BuildContext context, WidgetRef ref, Receipt receipt, String filenameSuffix) async {
  try {
    final Uint8List? logoBytes = await _loadLogoBytes(ref);
    final PrintStyleSettings style = _readStyle(ref);
    final ReceiptPaperSize size = resolvedReceiptSize(ref);

    final Uint8List pdfBytes = await PdfReceiptBuilder.build(
      receipt: receipt,
      size: size,
      style: style,
      logoBytes: logoBytes,
    );

    // On the web there is no share sheet and no temp directory, so the image
    // path below cannot work there. The PDF is the document the browser
    // prints or downloads — an 80 mm page, not the app page on A4.
    if (kIsWeb) {
      await handOffPdf(
        bytes: pdfBytes,
        filename: 'invoice-$filenameSuffix.pdf',
        context: context,
        kind: PdfHandoffKind.invoice,
        paperWidthMm: size.rollWidthMm,
      );
      return true;
    }

    // 1. تحويل الـ PDF إلى صورة (Rasterize)
    final stream = Printing.raster(pdfBytes, dpi: 200);
    final images = await stream.toList();
    final Uint8List pngBytes = await images.first.toPng();

    // 2. حفظ الصورة في مجلد مؤقت
    final tempDir = await getTemporaryDirectory();
    final file = File('${tempDir.path}/invoice-$filenameSuffix.png');
    await file.writeAsBytes(pngBytes);

    // 3. مشاركة الصورة عبر شيت المشاركة (تظهر في واتساب كصورة)
    await Share.shareXFiles(
      [XFile(file.path, mimeType: 'image/png')],
      text: 'فاتورة رقم $filenameSuffix',
    );

    return true;
  } on Object catch (error, stackTrace) {
    AppLogger.error('Sale image share failed', error, stackTrace);
    return false;
  }
}

/// كمية المكوّن كنص قصير: 2 بدل 2.0، و0.5 زي ما هي.
String _qtyLabel(double value) => value == value.roundToDouble()
    ? value.toInt().toString()
    : value.toStringAsFixed(2);

/// سطر مكوّن واحد في «داخل الكرتونة»: الكمية بوحدتها واسم الصنف.
///
/// الوحدة بتتحفظ مع المكوّن وقت البيع، فلو الكاشير اختار «كيس» الرقم على
/// الورق بيقول «2 كيس» — من غير كده العميل ما يعرفش 2 إيه.
///
/// مستخدمة من إعادة الطباعة ومن إيصال ما بعد البيع في نقطة البيع، عشان
/// الاتنين يطبعوا نفس النص بالحرف.
String receiptContentsEntry(
  SaleItemComponent component,
  Map<String, String> productNames,
  Map<String, String> unitNames,
) {
  final String unit = (unitNames[component.unitId] ?? '').trim();
  final String name = receiptProductLabel(
      null, productNames[component.productId], component.productId);
  return <String>[
    _qtyLabel(component.quantity),
    if (unit.isNotEmpty) unit,
    name,
  ].join(' ');
}

/// The receipt a reprint builds for [sale].
///
/// One place, so the invoice screen, the checkout receipt and a reprint all
/// read the same two facts: the payment rows the server holds, and the balance
/// snapshot frozen on the invoice when it was confirmed. Null figures when the
/// invoice carries no snapshot; the receipt then prints the invoice's own
/// totals only.
Future<Receipt> buildReprintReceipt({
  required WidgetRef ref,
  required Sale sale,
  required List<SaleItem> items,
  required String customerName,
  required Map<String, String> productNames,
  required Map<String, String> unitNames,
}) async {
  // The receipt prints the payment method per payment row. Without these the
  // builders fall back to "آجل" on every sale.
  final List<SalePayment> paymentRows =
      await ref.read(salePaymentsProvider(sale.id).future);
  final List<ReceiptPayment> payments = <ReceiptPayment>[
    for (final SalePayment row in paymentRows)
      if (row.amount > 0)
        ReceiptPayment(
          method: row.method,
          amount: row.amount,
        ),
  ];

  return buildReceiptFromSale(
    ref: ref,
    sale: sale,
    items: items,
    payments: payments,
    customerName: customerName,
    productNames: productNames,
    unitNames: unitNames,
    previousBalance: sale.hasBalanceSnapshot ? sale.previousBalance : null,
    newBalance: sale.hasBalanceSnapshot ? sale.newBalance : null,
  );
}

Receipt buildReceiptFromSale({
  required WidgetRef ref,
  required Sale sale,
  required List<SaleItem> items,
  required List<ReceiptPayment> payments,
  required String customerName,
  String? customerAddress,
  String? customerPhone,
  String? cashierName,
  required Map<String, String> productNames,
  required Map<String, String> unitNames,
  double? previousBalance,
  double? newBalance,
}) {
  final CompanyContextState contextState = ref.read(companyContextProvider);
  final CompanySettings? settings = ref.read(companySettingsProvider).valueOrNull;

  // Both figures come from the invoice's own snapshot; the receipt never
  // derives one. A derived figure prints a number the customer cannot check
  // anywhere else: the invoice screen, the statement and a reprint all read
  // the snapshot the database froze. When there is no snapshot the receipt
  // prints the invoice's own totals and no balance at all.
  final double? resolvedNewBalance = newBalance;

  return Receipt(
    saleId: sale.id,
    invoiceNumber: sale.invoiceNumber,
    dateTime: sale.saleDate,
    companyName: contextState.currentCompany?.name ?? '—',
    branchName: contextState.currentBranch?.name ?? '—',
    companyAddress: contextState.currentCompany?.address,
    companyPhone: contextState.currentCompany?.phone,
    companyTaxNumber: contextState.currentCompany?.taxNumber,
    companyCommercialRegister: contextState.currentCompany?.commercialRegister,
    showTaxNumberOnPrint: settings?.showTaxNumberOnPrint ?? false,
    showCommercialRegisterOnPrint: settings?.showCommercialRegisterOnPrint ?? false,
    showCurrencySymbol: settings?.showCurrencySymbol ?? true,
    showQrOnPrint: settings?.showQrOnPrint ?? false,
    lines: <ReceiptLine>[
      for (final SaleItem item in items)
        ReceiptLine(
          // الاسم المخزّن وقت البيع الأول، وبعده قائمة المنتجات الحالية،
          // وأخيرًا كود الصنف — «منتج محذوف» نص داخلي ومينفعش يطبع للعميل.
          productName: receiptProductLabel(
              item.productName, productNames[item.productId], item.productId),
          unitName: unitNames[item.unitId] ?? 'وحدة',
          quantity: item.quantity,
          unitPrice: item.unitPrice,
          lineTotal: item.lineTotal,
          contentsLabel: item.components.isEmpty
              ? null
              : item.components
                  .map((SaleItemComponent c) =>
                      receiptContentsEntry(c, productNames, unitNames))
                  .join(' · '),
        ),
    ],
    subtotal: sale.subtotal,
    discount: sale.discount,
    taxAmount: sale.taxAmount,
    total: sale.total,
    // «المدفوع» في الشاشة والمطبوع رقم واحد: `paid_at_sale` (أرجل الفاتورة
    // + سداد الرصيد القديم اللي اتحصّل في نفس البيعة). كان المطبوع بياخد
    // `paid_amount`، والاتنين بيفرقوا في أي فاتورة سدّدت رصيدًا قديمًا.
    // فاتورة قديمة بلا `paid_at_sale` بترجع للتعريف الموحّد زي الشاشة.
    paidAmount: sale.paidAtSale ??
        paidTotalForSale(
          paidAmount: sale.paidAmount,
          payments: payments.fold<double>(
            0,
            (double sum, ReceiptPayment p) => sum + p.amount,
          ),
        ),
    payments: payments,
    customerName: sale.customerId != null ? customerName : null,
    customerAddress: sale.customerId != null ? customerAddress : null,
    customerPhone: sale.customerId != null ? customerPhone : null,
    cashierName: cashierName ?? _resolveCashierName(ref, sale.createdBy),
    previousBalance: previousBalance,
    newBalance: resolvedNewBalance,
    footer: ref.read(receiptFooterProvider),
  );
}

Future<Uint8List?> _loadLogoBytes(WidgetRef ref) async {
  final CompanySettings? s = ref.read(companySettingsProvider).valueOrNull;
  if (s == null || s.companyId.isEmpty) return null;
  try {
    return await const CompanyLogoLoader().load(companyId: s.companyId, logoUrl: s.logoUrl);
  } on Object catch (e) {
    AppLogger.warning('Logo load failed (non-fatal): $e');
    return null;
  }
}

PrintStyleSettings _readStyle(WidgetRef ref) {
  final CompanySettings? s = ref.read(companySettingsProvider).valueOrNull;
  if (s == null) return const PrintStyleSettings.defaults();
  return PrintStyleSettings.fromCompanySettings(s);
}

int _resolveWidthDots(WidgetRef ref) {
  final ReceiptPaperSize size = ref.read(posPaperSizeProvider).valueOrNull ?? PosPreferences.defaultPaperSize;
  switch (size) {
    case ReceiptPaperSize.mm58: return EscPosReceiptBuilder.widthMm58;
    case ReceiptPaperSize.mm80:
    case ReceiptPaperSize.a4: return EscPosReceiptBuilder.widthMm80;
  }
}

/// اسم الصنف اللي بيتطبع على المستند: الـsnapshot وقت البيع، وبعده الاسم
/// الحالي، وأخيرًا كود الصنف. مفيش نص داخلي زي «منتج محذوف» في إيد العميل.
String receiptProductLabel(String? stored, String? current, String productId) {
  final String snapshot = (stored ?? '').trim();
  if (snapshot.isNotEmpty) return snapshot;
  final String live = (current ?? '').trim();
  if (live.isNotEmpty) return live;
  final String short = productId.length > 8 ? productId.substring(0, 8) : productId;
  return 'صنف $short';
}

/// اسم الكاشير اللي طبع الفاتورة.
///
/// `sales.created_by` هو المصدر، والاسم بيتجاب من نفس خريطة أسماء
/// البائعين اللي شاشة الفواتير بتستخدمها (`saleSellerNamesProvider`).
/// قبل كده محدش كان بيبعت `cashierName`، فسطر «الكاشير» ماكانش بيظهر
/// في الإيصال خالص.
///
/// لو الاسم مش مقروء (RLS بتمنع بروفايل زميل) بيرجع `null` والسطر
/// بيتشال — ما ينفعش نطبع «مستخدم abc123» على إيصال عميل.
/// اسم البائع على الورق = نفس دالة الشاشة (`saleSellerLabel`) بنفس
/// الاحتياطيات، من غير لاحقة «(أنت)» لأنها بتتكلم عن اللي بيبص، مش عن
/// الورقة اللي رايحة للعميل.
String? _resolveCashierName(WidgetRef ref, String? createdBy) {
  final String id = (createdBy ?? '').trim();
  if (id.isEmpty) return null;
  final Map<String, String> names = ref.read(saleSellerNamesProvider);
  final String label = saleSellerLabel(
    createdBy: id,
    names: names,
    currentUserId: null,
  );
  return label == unknownSellerLabel ? null : label;
}

// ============================================================================
// إعادة طباعة فاتورة اتسجلت خلاص — من شيت إجراءات نقطة البيع
// ============================================================================

/// نتيجة إعادة طباعة آخر فاتورة.
enum PosReprintResult {
  /// الإيصال اتبعت للطابعة.
  printed,

  /// مفيش طابعة محفوظة على الجهاز — الطباعة مستحيلة لحد ما تتربط واحدة.
  noPrinter,

  /// فيه طابعة، والطباعة فشلت (المحرك رجّع false أو رمى).
  printFailed,

  /// الفاتورة ملهاش بنود — مفيش ورق يتطبع.
  noItems,
}

/// هل فيه فاتورة تتطبع تاني؟ الشيت بيقفل الزرار ويكتب السبب لو لأ.
bool posHasReprintableSale(List<Sale>? sales) =>
    sales != null && sales.isNotEmpty;

/// إعادة طباعة فاتورة اتسجلت خلاص.
///
/// نفس مسار ما بعد البيع بالظبط: نفس المحرك، ونفس الإيصال المبني من صف
/// الفاتورة (snapshot) — مش من السلة. الفرق الوحيد إن **الدرج مايتفتحش**:
/// الدرج بيفتح على أول طباعة وقت البيع، وإعادة الطباعة مش بيع.
Future<PosReprintResult> reprintSaleReceipt({
  required WidgetRef ref,
  required Sale sale,
}) async {
  final List<SaleItem> items =
      await ref.read(saleItemsProvider(sale.id).future);
  if (items.isEmpty) return PosReprintResult.noItems;

  final List<Product> products = await ref.read(productsProvider.future);
  final List<Unit> units = await ref.read(unitsProvider.future);

  String customerName = '';
  if (sale.customerId != null) {
    final List<Customer>? customers = ref.read(customersProvider).valueOrNull;
    customerName = customers
            ?.cast<Customer?>()
            .firstWhere((Customer? c) => c?.id == sale.customerId,
                orElse: () => null)
            ?.name ??
        '';
  }

  final Receipt receipt = await buildReprintReceipt(
    ref: ref,
    sale: sale,
    items: items,
    customerName: customerName,
    productNames: <String, String>{
      for (final Product p in products) p.id: p.name,
    },
    unitNames: <String, String>{
      for (final Unit u in units) u.id: u.name,
    },
  );

  return printSaleReceiptThermally(ref: ref, receipt: receipt);
}

/// الخطوة اللي بتطبع إيصال إعادة الطباعة على الطابعة المحفوظة.
Future<PosReprintResult> printSaleReceiptThermally({
  required WidgetRef ref,
  required Receipt receipt,
}) async {
  final SavedPrinter? saved = await ref.read(savedPrinterProvider.future);
  final AppPrintEngine engine = ref.read(appPrintEngineProvider);
  return reprintOutcome(
    hasPrinter: saved != null,
    send: () async => engine.printThermal(
      receipt: receipt,
      paperWidthDots: _resolveWidthDots(ref),
      logoBytes: await _loadLogoBytes(ref),
      style: _readStyle(ref),
      pulseDrawer: false,
    ),
  );
}

/// قرار النتيجة من غير أي I/O — عشان الحالات التلاتة (مفيش طابعة / اتبعت /
/// فشلت) تتاخد في تست من غير طابعة حقيقية.
@visibleForTesting
Future<PosReprintResult> reprintOutcome({
  required bool hasPrinter,
  required Future<bool> Function() send,
}) async {
  if (!hasPrinter) return PosReprintResult.noPrinter;
  try {
    final bool printed = await send();
    return printed ? PosReprintResult.printed : PosReprintResult.printFailed;
  } on Object catch (error, stackTrace) {
    AppLogger.error('POS reprint: thermal print failed', error, stackTrace);
    return PosReprintResult.printFailed;
  }
}
