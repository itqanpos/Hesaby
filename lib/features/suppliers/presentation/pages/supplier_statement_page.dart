// lib/features/suppliers/presentation/pages/supplier_statement_page.dart
//
// Thin adapter: feeds the generic AccountStatementPage with the
// supplier-specific pieces (data binding, flattening, print, record
// payment).
//
// **Updates:**
// * Removed `Printing.layoutPdf` in favour of `Printing.sharePdf`.
// * Added paper size selection (A4 / Thermal 80mm).
// * Company info now comes from `companyContextProvider` (not
//   `CompanySettings`, which does not carry name/address).

import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/logger.dart';
import '../../../../shared/widgets/statements/account_statement_page.dart';
import '../../../../shared/widgets/statements/adapters/statement_adapter.dart';
import '../../../../shared/widgets/statements/models/statement_models.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../pos/data/services/pdf_receipt_builder.dart'
    show ReceiptPaperSize;
import '../../../purchases/presentation/dialogs/supplier_payment_dialog.dart';
import '../../../settings/data/services/company_logo_loader.dart';
import '../../../settings/domain/entities/company_settings.dart';
import '../../../settings/domain/entities/print_style_settings.dart';
import '../../../settings/presentation/providers/company_settings_providers.dart';
import '../../../pos/data/services/thermal_pdf_printer.dart';
import '../../../pos/presentation/providers/printer_providers.dart';
import '../../../../core/printing/print_messages.dart';
import '../../data/services/pdf_supplier_statement_builder.dart';
import '../../domain/entities/supplier.dart';
import '../../domain/entities/supplier_statement.dart';
import '../../domain/repositories/supplier_statement_repository.dart';
import '../providers/supplier_statement_providers.dart';
import '../../../../core/printing/pdf_handoff.dart';
import '../../../../core/utils/file_names.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../shared/printing/paper_size_resolver.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../shared/utils/server_error_message.dart';

class SupplierStatementPage extends ConsumerWidget {
  const SupplierStatementPage({
    super.key,
    required this.supplier,
  });

  final Supplier supplier;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AccountStatementPage<SupplierStatement>(
      config: StatementPageConfig<SupplierStatement>(
        title: 'كشف حساب مورد',
        avatarIcon: Icons.local_shipping_outlined,
        partyKind: StatementPartyKind.supplier,
        watch: (WidgetRef ref, DateTime? from, DateTime? to) {
          return ref.watch(
            supplierStatementProvider(
              SupplierStatementArgs(
                supplierId: supplier.id,
                fromDate: from,
                toDate: to,
              ),
            ),
          );
        },
        adapt: (SupplierStatement raw) =>
            const SupplierStatementAdapter().adapt(raw),
        refresh: (WidgetRef ref, DateTime? from, DateTime? to) async {
          final SupplierStatementArgs args = SupplierStatementArgs(
            supplierId: supplier.id,
            fromDate: from,
            toDate: to,
          );
          ref.invalidate(supplierStatementProvider(args));
          await ref.read(supplierStatementProvider(args).future);
        },
        errorMessage: _errorMessage,
        print: _print,
        extraActions: <StatementExtraAction>[
          StatementExtraAction(
            icon: Icons.payments_outlined,
            tooltip: 'تسجيل دفعة',
            onPressed: (BuildContext ctx, WidgetRef r, StatementView? _) async {
              final bool? saved = await showSupplierPaymentDialog(
                context: ctx,
                supplierId: supplier.id,
                supplierName: supplier.name,
              );
              return saved == true;
            },
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// Print
// ============================================================================

PrintStyleSettings _readA4Style(WidgetRef ref) {
  final CompanySettings? s =
      ref.read(companySettingsProvider).valueOrNull;
  if (s == null) return const PrintStyleSettings.defaults();
  return PrintStyleSettings(
    fontScale: s.printFontScaleA4,
    fontWeight: s.printFontWeight,
  );
}

Future<Uint8List?> _loadLogoBytes(WidgetRef ref) async {
  final CompanySettings? s =
      ref.read(companySettingsProvider).valueOrNull;
  if (s == null || s.companyId.isEmpty) return null;
  try {
    return await const CompanyLogoLoader().load(
      companyId: s.companyId,
      logoUrl: s.logoUrl,
    );
  } on Object catch (e) {
    AppLogger.warning('Logo load failed (non-fatal): $e');
    return null;
  }
}

Future<void> _print(
  BuildContext context,
  WidgetRef ref,
  SupplierStatement statement,
) async {
  if (statement.isEmpty) return;

  // 1. اختيار مقاس الطباعة — بيبدأ بالمقاس اللي في الإعدادات (وعلى الويب
  // ٨٠ مم، لأن الكشف بيتسلّم مستند للمتصفح مش لطابعة التطبيق).
  final ReceiptPaperSize preferred = resolvedReceiptSize(ref);
  final ReceiptPaperSize? selectedSize = await showDialog<ReceiptPaperSize>(
    context: context,
    builder: (BuildContext ctx) {
      return SimpleDialog(
        title: const Text('اختر مقاس الطباعة'),
        children: <Widget>[
          for (final ReceiptPaperSize size in paperSizeChoices(preferred))
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, size),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.s8),
                child: Row(
                  children: <Widget>[
                    Icon(size == ReceiptPaperSize.a4
                        ? Icons.description_outlined
                        : Icons.receipt_long_outlined),
                    const SizedBox(width: AppSpacing.s8),
                    Text(paperSizeOptionLabel(size, preferred)),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );

  if (selectedSize == null || !context.mounted) return;

  try {
    final CompanyContextState companyCtx =
        ref.read(companyContextProvider);
    final Uint8List? logo = await _loadLogoBytes(ref);

    // 2. بناء الـ PDF
    final Uint8List bytes = await PdfSupplierStatementBuilder.build(
      statement: statement,
      style: _readA4Style(ref),
      logoBytes: logo,
      size: selectedSize,
      companyName: companyCtx.currentCompany?.name,
      branchName: companyCtx.currentBranch?.name,
    );

    final String fileName =
        'supplier-statement-${_supplierFileSuffix(statement)}.pdf';

    // على الويب مفيش طابعة التطبيق: الكشف بيتسلّم للمتصفح على طول.
    if (kIsWeb) {
      await handOffPdf(
        context: context,
        bytes: bytes,
        filename: fileName,
        kind: PdfHandoffKind.statement,
        paperWidthMm: selectedSize.rollWidthMm,
      );
      return;
    }

    // 3. الطباعة على طابعة التطبيق المحفوظة (راستر الـPDF → ESC/POS).
    // «اطبع» مش بتفتح شيت مشاركة: لو مفيش طابعة بنقول السبب وبنعرض
    // «مشاركة» كاختيار صريح.
    final bool printed = selectedSize != ReceiptPaperSize.a4 &&
        await ThermalPdfPrinter(
          savedPrinter: () => ref.read(savedPrinterProvider.future),
          printerService: ref.read(printerServiceProvider),
        ).printPdf(
          pdfBytes: bytes,
          paperWidthDots: selectedSize == ReceiptPaperSize.mm58 ? 384 : 576,
        );

    if (!context.mounted) return;
    if (printed) {
      showAppMessage(context, 'تم إرسال الكشف للطابعة.');
      return;
    }

    showAppMessage(context, selectedSize == ReceiptPaperSize.a4
                ? kA4NotThermalMessage
                : kPrinterNotConnectedMessage, actionLabel: 'مشاركة', onAction: () => handOffPdf(
              context: context,
              bytes: bytes,
              filename: fileName,
              kind: PdfHandoffKind.statement,
            ));
  } on Object catch (e) {
    AppLogger.warning('Supplier statement print failed: $e');
    if (!context.mounted) return;
    showAppError(context, 'تعذّرت الطباعة. حاول مرة أخرى.');
  }
}

// ============================================================================
// Localization
// ============================================================================

String _errorMessage(Object error) {
  // رسالة السيرفر الحقيقية الأول (حد الباقة، قيود البيانات…)
  final String? server = serverMessageOf(error);
  if (server != null) return server;
  if (error is SupplierStatementException) {
    return _failureMessage(error.type);
  }
  return 'حدث خطأ غير متوقع. يرجى المحاولة مرة أخرى.';
}

String _failureMessage(SupplierStatementFailureType type) {
  switch (type) {
    case SupplierStatementFailureType.network:
      return 'تعذّر الاتصال بالخادم. يرجى التحقق من اتصالك بالإنترنت.';
    case SupplierStatementFailureType.unauthorized:
      return 'انتهت صلاحية الجلسة. يرجى تسجيل الدخول مجددًا.';
    case SupplierStatementFailureType.notFound:
      return 'المورد المطلوب غير موجود.';
    case SupplierStatementFailureType.invalidResponse:
      return 'تعذّر قراءة البيانات. يرجى المحاولة مجددًا.';
    case SupplierStatementFailureType.unknown:
      return 'تعذّر إتمام العملية. يرجى المحاولة مرة أخرى.';
  }
}

/// Latin-safe suffix: the supplier's id, never the Arabic name.
String _supplierFileSuffix(SupplierStatement statement) {
  final String id = statement.supplier.id;
  final String shortId = id.length > 8 ? id.substring(0, 8) : id;
  return '${FileNames.part(shortId, fallback: 'supplier')}-${FileNames.date(DateTime.now())}';
}
