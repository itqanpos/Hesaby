// lib/features/sales/presentation/services/sale_print_actions.dart

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart' show Printing;
import 'package:share_plus/share_plus.dart';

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
import '../seller_names.dart';
import '../../../settings/data/services/company_logo_loader.dart';
import '../../../settings/domain/entities/company_settings.dart';
import '../../../settings/domain/entities/print_style_settings.dart';
import '../../../settings/presentation/providers/company_settings_providers.dart';
import '../../domain/entities/sale_entities.dart';
import '../../domain/entities/sale_payment.dart';
import '../providers/sales_providers.dart';
import '../../../../core/printing/pdf_handoff.dart';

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
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم إرسال الفاتورة للطابعة.')));
        return;
      }
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّرت الطباعة المباشرة. جاري فتح المشاركة...')));
    }
  }

  // ✅ المشاركة كصورة (لأن الواتساب لا يعرض PDF)
  final bool ok = await _shareReceiptAsImage(context, ref, receipt, sale.invoiceNumber ?? sale.id);
  if (!context.mounted) return;
  
  if (!ok) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّرت مشاركة الفاتورة.')));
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
    final ReceiptPaperSize size = ref.read(posPaperSizeProvider).valueOrNull ?? PosPreferences.defaultPaperSize;

    final Uint8List pdfBytes = await PdfReceiptBuilder.build(
      receipt: receipt,
      size: size,
      style: style,
      logoBytes: logoBytes,
    );

    // On the web there is no share sheet and no temp directory, so the image
    // path below cannot work there. Printing.sharePdf hands the PDF to the
    // browser (download / print), which is the file the thermal printer gets.
    if (kIsWeb) {
      await handOffPdf(
        bytes: pdfBytes,
        filename: 'invoice-$filenameSuffix.pdf',
        context: context,
        kind: PdfHandoffKind.invoice,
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

  // Both figures are handed in by the caller from the invoice's own snapshot,
  // so the printed receipt and the invoice screen cannot disagree and a reprint
  // never drifts. The arithmetic below is only a fallback for a receipt built
  // without a snapshot.
  final double? resolvedNewBalance = newBalance ??
      (previousBalance == null
          ? null
          : previousBalance + sale.total - sale.paidAmount);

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
    showQrOnPrint: settings?.showQrOnPrint ?? true,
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
        ),
    ],
    subtotal: sale.subtotal,
    discount: sale.discount,
    taxAmount: sale.taxAmount,
    total: sale.total,
    paidAmount: sale.paidAmount,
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
String? _resolveCashierName(WidgetRef ref, String? createdBy) {
  final String id = (createdBy ?? '').trim();
  if (id.isEmpty) return null;
  final Map<String, String> names = ref.read(saleSellerNamesProvider);
  final String name = (names[id] ?? '').trim();
  return name.isEmpty ? null : name;
}
