// lib/features/purchases/presentation/dialogs/purchase_print_dialog.dart

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/logger.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../pos/data/services/pdf_receipt_builder.dart'
    show ReceiptPaperSize;
import '../../../settings/data/services/company_logo_loader.dart';
import '../../../settings/domain/entities/company_settings.dart';
import '../../../settings/domain/entities/print_style_settings.dart';
import '../../../settings/presentation/providers/company_settings_providers.dart';
import '../../data/services/purchase_receipt_printer.dart';
import '../../domain/entities/purchase_receipt.dart';
import '../widgets/thermal_purchase_preview.dart';
import '../../../pos/presentation/providers/printer_providers.dart';
import '../../../../core/printing/print_messages.dart';
import '../../../../shared/printing/paper_size_resolver.dart';
import '../../../../app/theme/app_colors.dart';

/// Opens the print dialog for a purchase receipt.
///
/// The dialog shows:
/// * A compact paper-size selector (58 مم / 80 مم / A4).
/// * A live **thermal preview** — the exact bitmap that will be sent to a
///   thermal printer (WYSIWYG). For A4 the preview still uses the 80 mm
///   shape; the printed PDF respects the selected size.
/// * Two actions: **طباعة** (system dialog or direct print) and
///   **مشاركة** (share the PDF).
Future<void> showPurchasePrintDialog({
  required BuildContext context,
  required PurchaseReceipt receipt,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (BuildContext dialogContext) =>
        _PurchasePrintDialog(receipt: receipt),
  );
}

class _PurchasePrintDialog extends ConsumerStatefulWidget {
  const _PurchasePrintDialog({required this.receipt});

  final PurchaseReceipt receipt;

  @override
  ConsumerState<_PurchasePrintDialog> createState() =>
      _PurchasePrintDialogState();
}

class _PurchasePrintDialogState
    extends ConsumerState<_PurchasePrintDialog> {
  /// الطباعة المباشرة محتاجة الطابعة المحفوظة في التطبيق — بنبنيها بالـref
  /// عشان `printReceipt` تقدر توصلها.
  PurchaseReceiptPrinter get _printer => PurchaseReceiptPrinterImpl(
        savedPrinter: () => ref.read(savedPrinterProvider.future),
        printerService: ref.read(printerServiceProvider),
      );

  late ReceiptPaperSize _size;
  bool _isPrinting = false;
  bool _isSharing = false;

  @override
  void initState() {
    super.initState();
    // المقاس اللي المستخدم ضابطه في الإعدادات، مش 80 مم مكتوبة هنا.
    _size = ref.read(resolvedPaperSizeProvider);
  }

  bool get _isBusy => _isPrinting || _isSharing;

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  PrintStyleSettings _readStyle() {
    final CompanySettings? s =
        ref.read(companySettingsProvider).valueOrNull;
    if (s == null) return const PrintStyleSettings.defaults();
    if (_size == ReceiptPaperSize.a4) {
      return PrintStyleSettings(
        fontScale: s.printFontScaleA4,
        fontWeight: s.printFontWeight,
      );
    }
    return PrintStyleSettings.fromCompanySettings(s);
  }

  Future<Uint8List?> _loadLogoBytes() async {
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

  // ---------------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------------

  Future<void> _print() async {
    setState(() => _isPrinting = true);
    try {
      final Uint8List? logo = await _loadLogoBytes();

      // الطباعة على طابعة التطبيق المحفوظة (ESC/POS عبر راستر الـPDF).
      // مفيش مسار share هنا: لو مفيش طابعة، الدالة بترجع false والشاشة
      // بتقول للمستخدم السبب وتعرض له «مشاركة» كاختيار صريح.
      final bool ok = await _printer.printReceipt(
        context: context,
        receipt: widget.receipt,
        size: _size,
        style: _readStyle(),
        logoBytes: logo,
      );
      if (!mounted) return;
      if (ok) {
        Navigator.of(context).pop();
        return;
      }
      _showFailure(
        _size == ReceiptPaperSize.a4
            ? kA4NotThermalMessage
            : kPrinterNotConnectedMessage,
        onShare: _share,
      );
    } on Object {
      if (!mounted) return;
      _showFailure(
        _size == ReceiptPaperSize.a4
            ? kA4NotThermalMessage
            : kPrinterNotConnectedMessage,
        onShare: _share,
      );
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  Future<void> _share() async {
    setState(() => _isSharing = true);
    try {
      final Uint8List? logo = await _loadLogoBytes();
      final bool ok = await _printer.shareReceipt(
        receipt: widget.receipt,
        size: _size,
        style: _readStyle(),
        logoBytes: logo,
      );
      if (!mounted) return;
      setState(() => _isSharing = false);
      if (ok) {
        Navigator.of(context).pop();
        return;
      }
      _showFailure('تعذّرت مشاركة الفاتورة.');
    } on Object {
      if (!mounted) return;
      setState(() => _isSharing = false);
      _showFailure('تعذّرت مشاركة الفاتورة.');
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
    setState(() => _size = selection.first);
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
          const Expanded(child: Text('معاينة الفاتورة')),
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
                // مقاس واحد في التطبيق كله: 80 مم أو A4. مقاس 58 اتقفل في
                // تفضيلات نقطة البيع (بيتحوّل لـ80)، وكان لسه ظاهر هنا بس —
                // ففاتورة الشراء كانت المقاس الوحيد المختلف عن المرتجع والكاش.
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
                selected: <ReceiptPaperSize>{_size},
                onSelectionChanged: _isBusy ? null : _onSizeSelected,
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.s12),
            ThermalPurchasePreview(
              receipt: widget.receipt,
              paperSize: _size,
              maxHeight: 520,
            ),
            if (_size == ReceiptPaperSize.a4) ...<Widget>[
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
