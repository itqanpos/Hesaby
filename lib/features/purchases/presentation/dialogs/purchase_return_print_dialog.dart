// lib/features/purchases/presentation/dialogs/purchase_return_print_dialog.dart

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/printing/pdf_handoff.dart';
import '../../../../core/printing/print_messages.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/logger.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../pos/data/services/pdf_receipt_builder.dart'
    show ReceiptPaperSize;
import '../../../pos/data/services/thermal_pdf_printer.dart';
import '../../../pos/domain/entities/printer_device.dart';
import '../../../pos/presentation/providers/printer_providers.dart';
import '../../../settings/data/services/company_logo_loader.dart';
import '../../../settings/domain/entities/company_settings.dart';
import '../../../settings/domain/entities/print_style_settings.dart';
import '../../../settings/presentation/providers/company_settings_providers.dart';
import '../../data/services/pdf_purchase_return_builder.dart';
import '../../domain/entities/purchase_return_receipt.dart';
import '../../../../shared/printing/paper_size_resolver.dart';
import '../../../../app/theme/app_colors.dart';

/// معاينة وطباعة مستند مرتجع الشراء.
///
/// «اطبع» بتطبع على طابعة التطبيق (حراري)، ومفيش شيت مشاركة إلا لو المستخدم
/// طلب «مشاركة» بنفسه. ده نفس سلوك باقي مستندات الطباعة بعد ما اتصلح.
Future<void> showPurchaseReturnPrintDialog({
  required BuildContext context,
  required PurchaseReturnReceipt receipt,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (BuildContext dialogContext) =>
        _PurchaseReturnPrintDialog(receipt: receipt),
  );
}

class _PurchaseReturnPrintDialog extends ConsumerStatefulWidget {
  const _PurchaseReturnPrintDialog({required this.receipt});

  final PurchaseReturnReceipt receipt;

  @override
  ConsumerState<_PurchaseReturnPrintDialog> createState() =>
      _PurchaseReturnPrintDialogState();
}

class _PurchaseReturnPrintDialogState
    extends ConsumerState<_PurchaseReturnPrintDialog> {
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

  Future<void> _print() async {
    setState(() => _isPrinting = true);
    try {
      final Uint8List? logo = await _loadLogoBytes();
      final Uint8List bytes = await PdfPurchaseReturnBuilder.build(
        receipt: widget.receipt,
        size: _selectedSize,
        style: _readStyle(),
        logoBytes: logo,
      );

      final SavedPrinter? saved = await ref.read(savedPrinterProvider.future);
      final bool ok = saved != null &&
          _selectedSize != ReceiptPaperSize.a4 &&
          await ThermalPdfPrinter(
            savedPrinter: () => ref.read(savedPrinterProvider.future),
            printerService: ref.read(printerServiceProvider),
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
      AppLogger.warning('Purchase return print failed: $e');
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
      final Uint8List bytes = await PdfPurchaseReturnBuilder.build(
        receipt: widget.receipt,
        size: _selectedSize,
        style: _readStyle(),
        logoBytes: logo,
      );

      await handOffPdf(
        bytes: bytes,
        filename: 'purchase-return-${widget.receipt.returnNumber}.pdf',
        kind: PdfHandoffKind.purchaseInvoice,
      );

      if (!mounted) return;
      Navigator.of(context).pop();
    } on Object catch (e) {
      AppLogger.warning('Purchase return share failed: $e');
      if (!mounted) return;
      _showFailure('تعذّرت مشاركة المستند.');
    } finally {
      if (mounted) setState(() => _isSharing = false);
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
    if (selection.isEmpty || _isBusy) return;
    setState(() => _selectedSize = selection.first);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final PurchaseReturnReceipt receipt = widget.receipt;

    return AlertDialog(
      title: Row(
        children: <Widget>[
          Icon(Icons.print_outlined, color: scheme.primary),
          const SizedBox(width: AppSpacing.s8),
          const Expanded(child: Text('طباعة مرتجع الشراء')),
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
            _summary(theme, receipt),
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

  Widget _summary(ThemeData theme, PurchaseReturnReceipt receipt) {
    final ColorScheme scheme = theme.colorScheme;
    Widget row(String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.s3),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Text(label, style: theme.textTheme.bodyMedium),
              Text(
                value,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
            ],
          ),
        );

    return Container(
      padding: const EdgeInsets.all(AppSpacing.s12),
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          row('رقم المرتجع', receipt.returnNumber),
          row('المورد', receipt.supplierName),
          row('عدد الأصناف', '${receipt.lineCount}'),
          row('طريقة الاسترداد', receipt.refundLabel),
          const Divider(height: 16),
          row(
            'إجمالي المرتجع',
            AppFormatters.money(receipt.total),
          ),
        ],
      ),
    );
  }
}
