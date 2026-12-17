// lib/features/reports/presentation/widgets/report_print_action.dart

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/logger.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../pos/data/services/direct_print_service.dart';
import '../../../pos/data/services/pos_preferences.dart';
import '../../../pos/data/services/pdf_receipt_builder.dart'
    show ReceiptPaperSize;
import '../../../settings/data/services/company_logo_loader.dart';
import '../../../settings/domain/entities/company_settings.dart';
import '../../../settings/domain/entities/print_style_settings.dart';
import '../../../settings/presentation/providers/company_settings_providers.dart';
import '../../data/services/pdf_report_builder.dart';
import '../../domain/entities/report_document.dart';
import '../../../../core/printing/pdf_handoff.dart';
import '../../../../shared/layouts/page_action.dart';
import '../../../pos/data/services/esc_pos_receipt_builder.dart';
import '../../../pos/data/services/thermal_pdf_printer.dart';
import '../../../pos/presentation/providers/printer_providers.dart';
import '../../../../core/utils/file_names.dart';
import '../../../../shared/widgets/app_feedback.dart';

/// A button that opens a print / share dialog for a [ReportDocument].
///
/// **Updates:**
/// * Removed `Printing.layoutPdf` in favour of `Printing.sharePdf`.
/// * Added paper size selection (A4 / Thermal 80mm) inside the dialog.
/// * Passed the selected size to `PdfReportBuilder`.
/// إجراءات الطباعة في هيدر صفحة تقرير.
///
/// الاتنين بيتعرضوا جوه قائمة ⋮ مش كأزرار ظاهرة:
/// * «طباعة على الإيصال» — بتبعت ملخص التقرير على طابعة الإيصال المحفوظة
///   مباشرة (نفس طابعة نقطة البيع، راستر ESC/POS)، من غير أي شيت في النص.
/// * «طباعة / مشاركة» — نفس المسار القديم: PDF بالمقاس اللي المستخدم يختاره
///   (A4 أو حراري) مع شيت المشاركة.
List<PageAction> reportPrintActions({
  required BuildContext context,
  required WidgetRef ref,
  required ReportDocument? Function() documentBuilder,
}) =>
    <PageAction>[
      PageAction(
        icon: Icons.receipt_long_outlined,
        label: 'طباعة على الإيصال',
        onSelected: () => printReportToReceipt(context, ref, documentBuilder()),
      ),
      PageAction(
        icon: Icons.ios_share,
        label: 'طباعة / مشاركة',
        onSelected: () => printReportDocument(context, ref, documentBuilder()),
      ),
    ];

/// ملخص التقرير اللي بيتطبع على الإيصال.
///
/// الإيصال عرضه 80 مم: جدول تقرير كامل مستحيل يتقرأ عليه. فالملخص بياخد
/// الأرقام بس — عناوين الأقسام و«الـKPIs» والبنود النصية (إجماليات، نسب،
/// أرصدة) — وبيسيب الجداول التفصيلية على طباعة A4.
@visibleForTesting
ReportDocument receiptSummaryOf(ReportDocument doc) {
  final List<ReportSection> sections = <ReportSection>[
    for (final ReportSection section in doc.sections)
      if ((section.kpis?.isNotEmpty ?? false) ||
          (section.lines?.isNotEmpty ?? false))
        ReportSection(
          title: section.title,
          kpis: section.kpis,
          lines: section.lines,
        ),
  ];
  return doc.copyWith(sections: sections);
}

/// يطبع ملخص التقرير على طابعة الإيصال المحفوظة — نفس مسار الفواتير والكشوف:
/// PDF بمقاس الورق الحراري ← راستر ← ESC/POS على `savedPrinterProvider`.
///
/// مفيش شيت مشاركة ومفيش اختيار مقاس: الضغطة بتروح للطابعة على طول. لو مفيش
/// طابعة محفوظة أو الاتصال فشل، بنقول السبب ونسيب «طباعة / مشاركة» كاختيار.
Future<void> printReportToReceipt(
  BuildContext context,
  WidgetRef ref,
  ReportDocument? raw,
) async {
  if (raw == null) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('لا توجد بيانات كافية للطباعة.')),
      );
    return;
  }

  final CompanyContextState ctx = ref.read(companyContextProvider);
  final ReportDocument doc = receiptSummaryOf(raw).copyWith(
    companyName: ctx.currentCompany?.name ?? raw.companyName,
    branchName: raw.headerStyle == ReportHeaderStyle.full
        ? (ctx.currentBranch?.name ?? raw.branchName)
        : raw.branchName,
  );

  final CompanySettings? settings =
      ref.read(companySettingsProvider).valueOrNull;
  final PrintStyleSettings style = settings == null
      ? const PrintStyleSettings.defaults()
      : PrintStyleSettings(
          fontScale: settings.printFontScale,
          fontWeight: settings.printFontWeight,
        );

  final ReceiptPaperSize size = ref.read(posPaperSizeProvider).valueOrNull ??
      PosPreferences.defaultPaperSize;
  final int widthDots = size == ReceiptPaperSize.mm58
      ? EscPosReceiptBuilder.widthMm58
      : EscPosReceiptBuilder.widthMm80;

  try {
    final Uint8List bytes = await PdfReportBuilder.build(
      document: doc,
      style: style,
      logoBytes: await _loadLogoBytes(ref),
      size: ReceiptPaperSize.mm80,
    );

    final bool printed = await ThermalPdfPrinter(
      savedPrinter: () => ref.read(savedPrinterProvider.future),
      printerService: ref.read(printerServiceProvider),
    ).printPdf(pdfBytes: bytes, paperWidthDots: widthDots);

    if (!context.mounted) return;
    // النجاح SnackBar زي ما هو؛ الفشل بانر فوق.
    if (printed) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('تم إرسال ملخص التقرير للطابعة.')),
        );
    } else {
      showAppError(
        context,
        'مفيش طابعة محفوظة أو الاتصال فشل — استخدم «طباعة / مشاركة».',
      );
    }
  } on Object catch (error, stackTrace) {
    AppLogger.error('Report receipt print failed', error, stackTrace);
    if (!context.mounted) return;
    showAppError(
      context,
      'تعذّرت الطباعة على الإيصال — استخدم «طباعة / مشاركة».',
    );
  }
}

class ReportPrintAction extends ConsumerWidget {
  const ReportPrintAction({super.key, required this.documentBuilder});

  /// Called every time the user taps the button. Returning `null` disables
  /// the action silently.
  final ReportDocument? Function() documentBuilder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return IconButton(
      tooltip: 'طباعة / مشاركة',
      icon: const Icon(Icons.ios_share),
      onPressed: () => _onPressed(context, ref),
    );
  }

  Future<void> _onPressed(BuildContext context, WidgetRef ref) async {
    await printReportDocument(context, ref, documentBuilder());
  }
}

/// Opens the print / share dialog for a report document.
///
/// The desktop bars call this directly so the same dialog serves the phone
/// icon button and the Windows "طباعة" button (and its F7 key).
Future<void> printReportDocument(
  BuildContext context,
  WidgetRef ref,
  ReportDocument? raw,
) async {
  if (raw == null) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('لا توجد بيانات كافية للطباعة.')),
      );
    return;
  }

  final CompanyContextState ctx = ref.read(companyContextProvider);
  // A quote prints the company name only, so the branch is not filled in
  // for it: nothing would read it.
  final ReportDocument doc = raw.copyWith(
    companyName: ctx.currentCompany?.name ?? raw.companyName,
    branchName: raw.headerStyle == ReportHeaderStyle.full
        ? (ctx.currentBranch?.name ?? raw.branchName)
        : raw.branchName,
  );

  // Reports are always A4 by default, but we pass the style anyway.
  final CompanySettings? settings =
      ref.read(companySettingsProvider).valueOrNull;
  final PrintStyleSettings style = settings == null
      ? const PrintStyleSettings.defaults()
      : PrintStyleSettings(
          fontScale: settings.printFontScaleA4,
          fontWeight: settings.printFontWeight,
        );

  // ---- Load logo once (non-fatal) ----
  final Uint8List? logoBytes = await _loadLogoBytes(ref);

  // ---- Direct print path (only for thermal) ----
  // Note: In this version, direct print is handled inside the dialog
  // because the user needs to choose the paper size first.
  
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (BuildContext dialogContext) => _PrintDialog(
      document: doc,
      style: style,
      logoBytes: logoBytes,
    ),
  );
}

/// Loads the company logo bytes for PDF embedding.
///
/// Returns `null` on any failure — the report is still printable
/// without a logo.
Future<Uint8List?> _loadLogoBytes(WidgetRef ref) async {
  final CompanySettings? s = ref.read(companySettingsProvider).valueOrNull;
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

// ============================================================================
// Dialog
// ============================================================================

class _PrintDialog extends ConsumerStatefulWidget {
  const _PrintDialog({
    required this.document,
    required this.style,
    required this.logoBytes,
  });

  final ReportDocument document;
  final PrintStyleSettings style;

  /// Optional company logo, embedded into every page header.
  final Uint8List? logoBytes;

  @override
  ConsumerState<_PrintDialog> createState() => _PrintDialogState();
}

class _PrintDialogState extends ConsumerState<_PrintDialog> {
  /// المقاس الافتراضي = آخر مقاس استخدمه المستخدم (وإلا 80 مم).
  ///
  /// كان بيبدأ A4 دايمًا، فالكاشير اللي بيطبع على حرارية كان بيطلع ورق A4
  /// من غير ما ياخد باله. الاختيار بقى بيتحفظ في نفس مزوّد مقاس نقاط البيع.
  late ReceiptPaperSize _selectedSize;
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    _selectedSize = ref.read(posPaperSizeProvider).valueOrNull ??
        PosPreferences.defaultPaperSize;
  }

  bool get _isBusy => _isProcessing;

  String get _fileName => 'report-${FileNames.dateTime(DateTime.now())}.pdf';

  Future<void> _export() async {
    setState(() => _isProcessing = true);
    try {
      final Uint8List bytes = await PdfReportBuilder.build(
        document: widget.document,
        style: widget.style,
        logoBytes: widget.logoBytes,
        size: _selectedSize,
      );

      // Direct print path (only if thermal and enabled)
      final bool direct = ref
              .read(companySettingsProvider)
              .valueOrNull
              ?.printDirectEnabled ??
          false;

      if (direct && _selectedSize != ReceiptPaperSize.a4) {
        final bool ok = await DirectPrintService.tryPdfBytes(
          bytes: bytes,
          name: _fileName,
        );
        if (ok) {
          if (!mounted) return;
          Navigator.of(context).pop();
          return;
        }
      }

      // ✅ شيت المشاركة (بدلاً من layoutPdf)
      // `context` مش اختياري: من غيره على الويب بينزل الملف بعد `await`،
      // والضغطة بتبقى فقدت الـuser gesture فالمتصفح بيمنع التنزيل (تاب فاضي
      // ومفيش ملف). بالـcontext بتظهر نافذة «الملف جاهز» وزرار التنزيل
      // بينفذ التنزيل **جوّه** الضغطة.
      await handOffPdf(
        bytes: bytes,
        filename: _fileName,
        context: context,
        kind: PdfHandoffKind.report,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
    } on Object catch (e) {
      AppLogger.warning('Report export failed: $e');
      if (!mounted) return;
      _showFailure('تعذّرت الطباعة. حاول مرة أخرى.');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  void _showFailure(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _onSizeSelected(Set<ReceiptPaperSize> selection) {
    if (selection.isEmpty || _isBusy) return;
    final ReceiptPaperSize chosen = selection.first;
    setState(() => _selectedSize = chosen);
    // نفتكر الاختيار للمرة الجاية — نفس مفتاح مقاس الإيصال الحراري.
    unawaited(
      ref.read(posPaperSizeProvider.notifier).setPaperSize(chosen).catchError(
            (Object _) {},
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final ReportDocument doc = widget.document;

    return AlertDialog(
      title: Row(
        children: <Widget>[
          Icon(Icons.picture_as_pdf_outlined, color: scheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(doc.title, overflow: TextOverflow.ellipsis),
          ),
          IconButton(
            onPressed: _isBusy ? null : () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _infoRow(theme, 'الشركة', doc.companyName),
            if (doc.headerStyle == ReportHeaderStyle.full) ...<Widget>[
              if (doc.branchName != null)
                _infoRow(theme, 'الفرع', doc.branchName!),
              _infoRow(theme, 'الفترة', doc.periodLabel ?? 'الكل'),
              _infoRow(theme, 'عدد الأقسام', doc.sections.length.toString()),
            ] else
              _infoRow(
                theme,
                'عدد الأصناف',
                doc.sections
                    .where((ReportSection s) => s.table != null)
                    .fold<int>(
                      0,
                      (int acc, ReportSection s) =>
                          acc + (s.table?.rows.length ?? 0),
                    )
                    .toString(),
              ),
            const SizedBox(height: 16),
            
            // اختيار مقاس الطباعة
            Center(
              child: SegmentedButton<ReceiptPaperSize>(
                segments: const <ButtonSegment<ReceiptPaperSize>>[
                  ButtonSegment<ReceiptPaperSize>(
                    value: ReceiptPaperSize.a4,
                    label: Text('A4 (تفصيلي)'),
                  ),
                  ButtonSegment<ReceiptPaperSize>(
                    value: ReceiptPaperSize.mm80,
                    label: Text('حراري 80مم'),
                  ),
                ],
                selected: <ReceiptPaperSize>{_selectedSize},
                onSelectionChanged: _isBusy ? null : _onSizeSelected,
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
            if (_selectedSize != ReceiptPaperSize.a4) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                'ملاحظة: الإيصال الحراري يعرض ملخصاً فقط (KPIs). '
                'الجدول التفصيلي متاح في نسخة A4.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: <Widget>[
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            FilledButton.icon(
              onPressed: _isBusy ? null : _export,
              icon: _isProcessing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.ios_share),
              label: const Text('تصدير / مشاركة'),
            ),
          ],
        ),
      ],
      backgroundColor: scheme.surface,
    );
  }

  Widget _infoRow(ThemeData theme, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(label, style: theme.textTheme.bodyMedium),
          ),
          Text(
            value,
            style: theme.textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
