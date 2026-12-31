// lib/features/sales/presentation/pages/customer_statement_page.dart
//
// Thin adapter: feeds the generic AccountStatementPage with the
// customer-specific pieces (data binding, flattening, print, adjust).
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
import '../../../settings/data/services/company_logo_loader.dart';
import '../../../settings/domain/entities/company_settings.dart';
import '../../../settings/domain/entities/print_style_settings.dart';
import '../../../settings/presentation/providers/company_settings_providers.dart';
import '../../../pos/data/services/thermal_pdf_printer.dart';
import '../../../pos/presentation/providers/printer_providers.dart';
import '../../../../core/printing/print_messages.dart';
import '../../data/services/pdf_statement_builder.dart';
import '../../domain/entities/customer_statement.dart';
import '../../domain/entities/sale_entities.dart';
import '../../domain/repositories/sales_repository.dart';
import '../dialogs/customer_adjustment_dialog.dart';
import '../dialogs/customer_payment_dialog.dart';
import '../providers/sales_providers.dart';
import '../../../../core/printing/pdf_handoff.dart';
import '../../../../core/utils/file_names.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../shared/printing/paper_size_resolver.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../shared/utils/server_error_message.dart';

class CustomerStatementPage extends ConsumerWidget {
  const CustomerStatementPage({
    super.key,
    required this.customer,
  });

  final Customer customer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AccountStatementPage<CustomerStatement>(
      config: StatementPageConfig<CustomerStatement>(
        title: 'كشف حساب',
        avatarIcon: Icons.person_outline,
        partyKind: StatementPartyKind.customer,
        // حد الائتمان بيظهر في كارت العميل فوق. الموردين مالهمش حد.
        creditLimit: customer.creditLimit,
        watch: (WidgetRef ref, DateTime? from, DateTime? to) {
          return ref.watch(
            customerStatementProvider(
              CustomerStatementArgs(
                customerId: customer.id,
                fromDate: from,
                toDate: to,
              ),
            ),
          );
        },
        adapt: (CustomerStatement raw) =>
            const CustomerStatementAdapter().adapt(raw),
        refresh: (WidgetRef ref, DateTime? from, DateTime? to) async {
          final CustomerStatementArgs args = CustomerStatementArgs(
            customerId: customer.id,
            fromDate: from,
            toDate: to,
          );
          ref.invalidate(customerStatementProvider(args));
          await ref.read(customerStatementProvider(args).future);
        },
        errorMessage: _errorMessage,
        print: _print,
        extraActions: <StatementExtraAction>[
          // «تحصيل» الأول: هو الإجراء اليومي. بيفتح نفس شيت تسجيل الدفعة
          // المستخدم في نقطة البيع (طريقة دفع + مرجع + بوابة الوردية).
          StatementExtraAction(
            icon: Icons.payments_outlined,
            tooltip: 'تحصيل',
            onPressed: (BuildContext ctx, WidgetRef r, StatementView? view) {
              return _openCollection(
                context: ctx,
                customer: customer,
                view: view,
              );
            },
          ),
          StatementExtraAction(
            icon: Icons.tune,
            tooltip: 'تعديل الرصيد',
            onPressed: (BuildContext ctx, WidgetRef r, StatementView? view) {
              return _openAdjustment(
                context: ctx,
                ref: r,
                customer: customer,
                view: view,
              );
            },
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// Extra action — collect a payment
// ============================================================================

/// تحصيل دفعة على العميل من كشف الحساب.
///
/// نفس الشيت اللي نقطة البيع بتستخدمه ([showCustomerPaymentDialog]): بيسجّل
/// دفعة حقيقية (`recordPayment`) وبيمرّ على بوابة الوردية لو الدفع كاش، مش
/// تعديل رصيد يدوي.
Future<bool> _openCollection({
  required BuildContext context,
  required Customer customer,
  required StatementView? view,
}) async {
  final Customer? updated = await showCustomerPaymentDialog(
    context: context,
    customerId: customer.id,
    customerName: customer.name,
    currentBalance: view?.storedBalance ?? customer.balance,
  );

  if (updated == null || !context.mounted) return false;

  showAppMessage(context, 'تم تسجيل الدفعة بنجاح.');
  return true;
}

// ============================================================================
// Extra action — adjust balance
// ============================================================================

Future<bool> _openAdjustment({
  required BuildContext context,
  required WidgetRef ref,
  required Customer customer,
  required StatementView? view,
}) async {
  final double currentBalance = view?.storedBalance ?? customer.balance;

  final Customer? updated = await showCustomerAdjustmentDialog(
    context: context,
    customerId: customer.id,
    customerName: customer.name,
    currentBalance: currentBalance,
  );

  if (updated == null || !context.mounted) return false;

  showAppMessage(context, 'تم تسجيل التعديل بنجاح.');
  return true;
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
  CustomerStatement statement,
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
    final Uint8List bytes = await PdfStatementBuilder.build(
      statement: statement,
      style: _readA4Style(ref),
      logoBytes: logo,
      size: selectedSize,
      // The header of the printed statement is the company's own identity, the
      // same lines the invoice carries: address, phone, tax number and
      // commercial register, each left out when it is empty.
      companyName: companyCtx.currentCompany?.name,
      branchName: companyCtx.currentBranch?.name,
      companyAddress: companyCtx.currentCompany?.address,
      companyPhone: companyCtx.currentCompany?.phone,
      taxNumber: companyCtx.currentCompany?.taxNumber,
      commercialRegister: companyCtx.currentCompany?.commercialRegister,
    );

    final String fileName =
        'statement-${_statementFileSuffix(statement)}.pdf';

    // على الويب مفيش طابعة التطبيق: الكشف بيتسلّم للمتصفح على طول (٨٠ مم
    // أو A4 حسب اختيار المستخدم) بدل ما نقول «الطابعة مش متصلة» ثم نعرض
    // المشاركة كأنها بديل.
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

    showAppMessage(
      context,
      selectedSize == ReceiptPaperSize.a4
          ? kA4NotThermalMessage
          : kPrinterNotConnectedMessage,
      kind: AppMessageKind.error,
      actionLabel: 'مشاركة',
      onAction: () => handOffPdf(
        context: context,
        bytes: bytes,
        filename: fileName,
        kind: PdfHandoffKind.statement,
      ),
    );
  } on Object catch (e) {
    AppLogger.warning('Statement print failed: $e');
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
  if (error is CustomerException) {
    return _failureMessage(error.type);
  }
  return 'حدث خطأ غير متوقع. يرجى المحاولة مرة أخرى.';
}

String _failureMessage(CustomerFailureType type) {
  switch (type) {
    case CustomerFailureType.network:
      return 'تعذّر الاتصال بالخادم. يرجى التحقق من اتصالك بالإنترنت.';
    case CustomerFailureType.unauthorized:
      return 'انتهت صلاحية الجلسة. يرجى تسجيل الدخول مجددًا.';
    case CustomerFailureType.notFound:
      return 'العميل المطلوب غير موجود أو تم حذفه.';
    case CustomerFailureType.nameConflict:
      return 'يوجد عميل آخر بنفس الاسم.';
    case CustomerFailureType.codeConflict:
      return 'يوجد عميل آخر بنفس الكود.';
    case CustomerFailureType.phoneConflict:
      return 'يوجد عميل آخر بنفس رقم الهاتف.';
    case CustomerFailureType.inUse:
      return 'العميل مرتبط بفواتير.';
    case CustomerFailureType.invalidAmount:
      return 'المبلغ غير صالح.';
    case CustomerFailureType.insufficientBalance:
      return 'الرصيد غير كافٍ لإتمام العملية.';
    case CustomerFailureType.invalidResponse:
      return 'تعذّر قراءة البيانات. يرجى المحاولة مجددًا.';
    case CustomerFailureType.serverBusy:
      return 'الخادم مشغول الآن. انتظر لحظة ثم أعد المحاولة.';
    case CustomerFailureType.shiftRequired:
      return 'لا يمكن تسجيل الحركة بدون وردية مفتوحة. افتح وردية ثم أعد المحاولة.';
    case CustomerFailureType.unknown:
      return 'تعذّر إتمام العملية. يرجى المحاولة مرة أخرى.';
  }
}

/// A file-name-safe suffix for a statement: the customer's latin code first
/// (that is what the shop knows the customer by), then the customer id. Never
/// the Arabic name and never an invoice number — a statement covers many
/// invoices, so naming it after one of them is misleading.
String _statementFileSuffix(CustomerStatement statement) {
  final String code = FileNames.part(statement.customer.code, fallback: '');
  if (code.isNotEmpty) {
    return '$code-${FileNames.date(DateTime.now())}';
  }
  final String id = statement.customer.id;
  final String shortId = id.length > 8 ? id.substring(0, 8) : id;
  return '${FileNames.part(shortId, fallback: 'customer')}-${FileNames.date(DateTime.now())}';
}
