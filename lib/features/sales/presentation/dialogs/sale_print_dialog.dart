// lib/features/sales/presentation/dialogs/sale_print_dialog.dart

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/logger.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../pos/data/services/pdf_receipt_builder.dart';
import '../../../pos/data/services/receipt_printer.dart';
import '../../../pos/domain/entities/receipt.dart';
import '../../../settings/data/services/company_logo_loader.dart';
import '../../../settings/domain/entities/print_style_settings.dart';
import '../../../settings/presentation/providers/company_settings_providers.dart';
import '../../../pos/presentation/providers/printer_providers.dart';
import '../../../../core/printing/print_messages.dart';
import '../../../../shared/printing/paper_size_resolver.dart';
import '../../../../app/theme/app_colors.dart';

/// Opens the sale-print dialog for [receipt].
///
/// The dialog offers two paper sizes only:
/// * **80 mm** — the common thermal receipt roll (default).
/// * **A4**    — a full-page invoice for archiving or e-mailing.
///
/// The dialog is deliberately separate from `PosPrintPreviewDialog`
/// because the POS flow also exposes 58 mm and a persisted preference.
/// Here we keep the choice local to each print action, which matches the
/// way invoices are printed: occasionally and per customer request.
///
/// Reuses the existing `ReceiptPrinterImpl` and `PdfReceiptBuilder` from
/// the POS feature — printing a receipt is not POS-specific, and
/// duplicating the renderer would drift over time.
Future<void> showSalePrintDialog({
  required BuildContext context,
  required Receipt receipt,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (BuildContext dialogContext) =>
        _SalePrintDialog(receipt: receipt),
  );
}

// ============================================================================
// Dialog
// ============================================================================

class _SalePrintDialog extends ConsumerStatefulWidget {
  const _SalePrintDialog({required this.receipt});

  final Receipt receipt;

  @override
  ConsumerState<_SalePrintDialog> createState() => _SalePrintDialogState();
}

class _SalePrintDialogState extends ConsumerState<_SalePrintDialog> {
  /// الطباعة المباشرة محتاجة الطابعة المحفوظة في التطبيق — بنبنيها بالـref
  /// عشان `printReceipt` تقدر توصلها.
  ReceiptPrinter get _printer => ReceiptPrinterImpl(
        savedPrinter: () => ref.read(savedPrinterProvider.future),
        printerService: ref.read(printerServiceProvider),
      );

  late ReceiptPaperSize _selectedSize;
  bool _isPrinting = false;
  bool _isSharing = false;

  @override
  void initState() {
    super.initState();
    // المقاس اللي المستخدم ضابطه في الإعدادات، مش 80 مم مكتوبة هنا.
    _selectedSize = ref.read(resolvedPaperSizeProvider);
  }

  bool get _isBusy => _isPrinting || _isSharing;

  // ---------------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------------

  Future<void> _print() async {
    setState(() => _isPrinting = true);

    // The company's own print style and logo, exactly as the POS passes them.
    // Without them this dialog printed the receipt with the library defaults:
    // no logo, and none of the company's typography, column widths or
    // tax-number/currency choices. The same invoice looked different depending
    // on where it was printed from.
    final PrintStyleSettings style = _readStyle();
    final Uint8List? logo = await _loadLogoBytes();

    final bool ok = await _printer.printReceipt(
      context: context,
      receipt: widget.receipt,
      size: _selectedSize,
      style: style,
      logoBytes: logo,
    );

    if (!mounted) {
      return;
    }
    setState(() => _isPrinting = false);

    if (ok) {
      Navigator.of(context).pop();
      return;
    }
    _showFailure(
      _selectedSize == ReceiptPaperSize.a4
          ? kA4NotThermalMessage
          : kPrinterNotConnectedMessage,
      onShare: _share,
    );
  }

  Future<void> _share() async {
    setState(() => _isSharing = true);

    final PrintStyleSettings style = _readStyle();
    final Uint8List? logo = await _loadLogoBytes();

    final bool ok = await _printer.shareReceipt(
      receipt: widget.receipt,
      size: _selectedSize,
      style: style,
      logoBytes: logo,
    );

    if (!mounted) {
      return;
    }
    setState(() => _isSharing = false);

    if (ok) {
      Navigator.of(context).pop();
      return;
    }
    _showFailure('تعذّرت مشاركة الإيصال.');
  }

  PrintStyleSettings _readStyle() {
    final settings = ref.read(companySettingsProvider).valueOrNull;
    if (settings == null) return const PrintStyleSettings.defaults();
    return PrintStyleSettings.fromCompanySettings(settings);
  }

  Future<Uint8List?> _loadLogoBytes() async {
    final settings = ref.read(companySettingsProvider).valueOrNull;
    if (settings == null || settings.companyId.isEmpty) return null;
    try {
      return await const CompanyLogoLoader()
          .load(companyId: settings.companyId, logoUrl: settings.logoUrl);
    } on Object catch (error) {
      AppLogger.warning('Logo load failed (non-fatal): $error');
      return null;
    }
  }

  void _showFailure(String message, {VoidCallback? onShare}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: onShare == null
              ? null
              : SnackBarAction(label: 'مشاركة', onPressed: onShare),
        ),
      );
  }

  void _onSizeSelected(Set<ReceiptPaperSize> selection) {
    if (selection.isEmpty || _isBusy) {
      return;
    }
    setState(() => _selectedSize = selection.first);
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Receipt receipt = widget.receipt;

    return AlertDialog(
      title: Row(
        children: <Widget>[
          Icon(Icons.print_outlined, color: scheme.primary),
          const SizedBox(width: AppSpacing.s8),
          const Expanded(child: Text('طباعة الفاتورة')),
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
            // ---- Receipt summary ----
            DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.s12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    _summaryRow(
                      theme,
                      label: 'رقم الفاتورة',
                      value: receipt.invoiceNumber ?? '—',
                    ),
                    _summaryRow(
                      theme,
                      label: 'عدد البنود',
                      value: receipt.lineCount.toString(),
                    ),
                    _summaryRow(
                      theme,
                      label: 'الإجمالي',
                      value: _formatMoney(receipt.total),
                      emphasized: true,
                    ),
                    if (receipt.hasBalanceChange) ...<Widget>[
                      const SizedBox(height: AppSpacing.s6),
                      const Divider(height: 1),
                      const SizedBox(height: AppSpacing.s6),
                      _summaryRow(
                        theme,
                        label: 'المتبقي على العميل (سابق)',
                        value: _formatMoney(receipt.previousBalance!),
                        color: scheme.error,
                      ),
                      _summaryRow(
                        theme,
                        label: 'المتبقي على العميل (بعد الفاتورة)',
                        value: _formatMoney(receipt.newBalance!),
                        color: scheme.error,
                        emphasized: true,
                      ),
                    ],
                  ],
                ),
              ),
            ),

            const SizedBox(height: AppSpacing.s16),

            // ---- Paper size ----
            Text(
              'مقاس الورق',
              style: theme.textTheme.labelLarge,
            ),
            const SizedBox(height: AppSpacing.s8),
            SegmentedButton<ReceiptPaperSize>(
              segments: const <ButtonSegment<ReceiptPaperSize>>[
                ButtonSegment<ReceiptPaperSize>(
                  value: ReceiptPaperSize.mm80,
                  label: Text('80 مم'),
                  icon: Icon(Icons.receipt_outlined),
                ),
                ButtonSegment<ReceiptPaperSize>(
                  value: ReceiptPaperSize.a4,
                  label: Text('A4'),
                  icon: Icon(Icons.description_outlined),
                ),
              ],
              selected: <ReceiptPaperSize>{_selectedSize},
              onSelectionChanged: _isBusy ? null : _onSizeSelected,
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
            ),
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(AppSpacing.s16, AppSpacing.s0, AppSpacing.s16, AppSpacing.s16),
      actions: <Widget>[
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            AppButton(
              label: 'طباعة',
              icon: Icons.print_outlined,
              expanded: true,
              size: AppButtonSize.large,
              isLoading: _isPrinting,
              onPressed: _isBusy ? null : _print,
            ),
            const SizedBox(height: AppSpacing.s8),
            AppButton(
              label: 'مشاركة PDF',
              icon: Icons.ios_share,
              variant: AppButtonVariant.outline,
              expanded: true,
              isLoading: _isSharing,
              onPressed: _isBusy ? null : _share,
            ),
          ],
        ),
      ],
      backgroundColor: scheme.surface,
      scrollable: false,
    );
  }

  // ---------------------------------------------------------------------------
  // Summary helper
  // ---------------------------------------------------------------------------

  Widget _summaryRow(
    ThemeData theme, {
    required String label,
    required String value,
    bool emphasized = false,
    Color? color,
  }) {
    final ColorScheme scheme = theme.colorScheme;
    final Color effective = color ??
        (emphasized ? scheme.primary : scheme.onSurface);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s3),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyMedium,
            ),
          ),
          Text(
            value,
            style: (emphasized
                    ? theme.textTheme.titleMedium
                    : theme.textTheme.bodyLarge)
                ?.copyWith(
              color: effective,
              fontWeight: emphasized ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  static String _formatMoney(double value) {
    final String fixed = value.toStringAsFixed(2);
    return '$fixed${AppFormatters.amountSuffix}';
  }
}
