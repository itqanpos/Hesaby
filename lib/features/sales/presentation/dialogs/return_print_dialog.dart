// lib/features/sales/presentation/dialogs/return_print_dialog.dart

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/logger.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../pos/data/services/pdf_receipt_builder.dart'
    show ReceiptPaperSize;
import '../../../settings/data/services/company_logo_loader.dart';
import '../../../settings/domain/entities/company_settings.dart';
import '../../../settings/domain/entities/print_style_settings.dart';
import '../../../settings/presentation/providers/company_settings_providers.dart';
import '../../data/services/pdf_return_builder.dart';
import '../../domain/entities/return_receipt.dart';
import '../widgets/thermal_return_preview.dart';
import '../../../../core/printing/pdf_handoff.dart';
import '../../../../core/printing/print_messages.dart';
import '../../../pos/data/services/thermal_pdf_printer.dart';
import '../../../pos/domain/entities/printer_device.dart';
import '../../../pos/presentation/providers/printer_providers.dart';
import '../../../../shared/printing/paper_size_resolver.dart';
import '../../../../app/theme/app_colors.dart';

/// Opens the print dialog for a return receipt.
///
/// **Updates:**
/// * Removed `Printing.layoutPdf` in favour of `Printing.sharePdf`.
/// * The system print dialog no longer appears. The user gets the OS
///   share sheet (Save as PDF, WhatsApp, printer apps, etc.).
/// * Direct print is still attempted first for thermal sizes when the
///   setting is enabled.
Future<void> showReturnPrintDialog({
  required BuildContext context,
  required ReturnReceipt receipt,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (BuildContext dialogContext) =>
        _ReturnPrintDialog(receipt: receipt),
  );
}

class _ReturnPrintDialog extends ConsumerStatefulWidget {
  const _ReturnPrintDialog({required this.receipt});

  final ReturnReceipt receipt;

  @override
  ConsumerState<_ReturnPrintDialog> createState() =>
      _ReturnPrintDialogState();
}

class _ReturnPrintDialogState extends ConsumerState<_ReturnPrintDialog> with SheetErrorHost<_ReturnPrintDialog> {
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
  // Helpers
  // ---------------------------------------------------------------------------

  PrintStyleSettings _readStyle() {
    final CompanySettings? settings =
        ref.read(companySettingsProvider).valueOrNull;
    if (settings == null) return const PrintStyleSettings.defaults();
    if (_selectedSize == ReceiptPaperSize.a4) {
      return PrintStyleSettings(
        fontScale: settings.printFontScaleA4,
        fontWeight: settings.printFontWeight,
      );
    }
    return PrintStyleSettings.fromCompanySettings(settings);
  }

  Future<Uint8List?> _loadLogoBytes() async {
    final CompanySettings? settings =
        ref.read(companySettingsProvider).valueOrNull;
    if (settings == null || settings.companyId.isEmpty) return null;
    try {
      return await const CompanyLogoLoader().load(
        companyId: settings.companyId,
        logoUrl: settings.logoUrl,
      );
    } on Object catch (e) {
      AppLogger.warning('Logo load failed (non-fatal): $e');
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------------

  Future<void> _print() async {
    setState(() => _isPrinting = true);
    try {
      final Uint8List? logo = await _loadLogoBytes();

      final Uint8List bytes = await PdfReturnBuilder.build(
        receipt: widget.receipt,
        size: _selectedSize,
        style: _readStyle(),
        logoBytes: logo,
      );

      // «اطبع» معناها اطبع على طابعة التطبيق — مش شيت مشاركة.
      final SavedPrinter? saved =
          await ref.read(savedPrinterProvider.future);
      final bool ok = saved != null &&
          _selectedSize != ReceiptPaperSize.a4 &&
          await ThermalPdfPrinter(
            savedPrinter: () => ref.read(savedPrinterProvider.future),
            printerService: ref.read(printerServiceProvider),
            // المرتجع حركة نقدية: الدرج بيفتح معاه زي البيع.
            pulseDrawer: true,
          ).printPdf(
            pdfBytes: bytes,
            paperWidthDots:
                _selectedSize == ReceiptPaperSize.mm58 ? 384 : 576,
          );

      if (!mounted) return;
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
    } on Object catch (e) {
      AppLogger.warning('Return print failed: $e');
      if (!mounted) return;
      _showFailure('تعذّرت الطباعة. يرجى المحاولة مرة أخرى.');
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  Future<void> _share() async {
    setState(() => _isSharing = true);
    try {
      final Uint8List? logo = await _loadLogoBytes();

      final Uint8List bytes = await PdfReturnBuilder.build(
        receipt: widget.receipt,
        size: _selectedSize,
        style: _readStyle(),
        logoBytes: logo,
      );

      await handOffPdf(
        bytes: bytes,
        filename: _fileName(),
        kind: PdfHandoffKind.returnReceipt,
      );

      if (!mounted) return;
      Navigator.of(context).pop();
    } on Object catch (e) {
      AppLogger.warning('Return share failed: $e');
      if (!mounted) return;
      _showFailure('تعذّرت مشاركة الإيصال.');
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  void _showFailure(String message, {VoidCallback? onShare}) {
    showSheetMessage(
      message,
      kind: AppMessageKind.error,
      actionLabel: onShare == null ? null : 'مشاركة',
      onAction: onShare,
    );
  }

  String _fileName() {
    final String suffix =
        widget.receipt.returnNumber?.trim().isNotEmpty == true
            ? widget.receipt.returnNumber!.trim()
            : widget.receipt.returnId;
    return 'return-$suffix.pdf';
  }

  void _onSizeSelected(Set<ReceiptPaperSize> selection) {
    if (selection.isEmpty || _isBusy) return;
    setState(() => _selectedSize = selection.first);
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return AlertDialog(
      title: Row(
        children: <Widget>[
          Icon(Icons.print_outlined, color: scheme.primary),
          const SizedBox(width: AppSpacing.s8),
          const Expanded(child: Text('معاينة المرتجع')),
          IconButton(
            onPressed: _isBusy ? null : () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
      contentPadding: const EdgeInsets.fromLTRB(AppSpacing.s16, AppSpacing.s4, AppSpacing.s16, AppSpacing.s8),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            buildSheetError(),
            Center(
              child: SegmentedButton<ReceiptPaperSize>(
                segments: const <ButtonSegment<ReceiptPaperSize>>[
                  ButtonSegment<ReceiptPaperSize>(
                    value: ReceiptPaperSize.mm80,
                    label: Text('80 مم'),
                  ),
                  ButtonSegment<ReceiptPaperSize>(
                    value: ReceiptPaperSize.a4,
                    label: Text('A4'),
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
            const SizedBox(height: AppSpacing.s12),
            ThermalReturnPreview(
              receipt: widget.receipt,
              paperSize: _selectedSize,
              maxHeight: 520,
            ),
            if (_selectedSize == ReceiptPaperSize.a4) ...<Widget>[
              const SizedBox(height: AppSpacing.s8),
              Text(
                'المعاينة تظهر بشكل إيصال حراري. '
                'سيتم إنشاء PDF بمقاس A4 عند الطباعة.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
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
              label: 'مشاركة',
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
}
