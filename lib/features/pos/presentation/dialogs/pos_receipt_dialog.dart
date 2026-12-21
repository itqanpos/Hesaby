// lib/features/pos/presentation/dialogs/pos_receipt_dialog.dart

import 'package:flutter/material.dart';

import '../../../../shared/widgets/app_feedback.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/logger.dart';
import '../../../settings/data/services/company_logo_loader.dart';
import '../../../settings/domain/entities/print_style_settings.dart';
import '../../../settings/presentation/providers/company_settings_providers.dart';
import '../../data/services/pos_preferences.dart';
import '../../data/services/receipt_printer.dart';
import '../../domain/entities/receipt.dart';
import 'pos_print_preview_dialog.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../app/theme/app_colors.dart';

// ============================================================================
// Receipt Dialog
// ============================================================================

class PosReceiptDialog extends ConsumerStatefulWidget {
  const PosReceiptDialog({
    super.key,
    required this.receipt,
    this.isOffline = false,
  });

  final Receipt receipt;
  final bool isOffline;

  @override
  ConsumerState<PosReceiptDialog> createState() => PosReceiptDialogState();
}

class PosReceiptDialogState extends ConsumerState<PosReceiptDialog>
    with SheetErrorHost {
  static const ReceiptPrinter _pdfPrinter = ReceiptPrinterImpl();

  bool _isSharing = false;
  bool _isPrinting = false;

  Future<void> _handlePrint() async {
    if (!mounted) return;
    setState(() => _isPrinting = true);
    try {
      await showPosPrintPreviewDialog(
        context: context,
        receipt: widget.receipt,
      );
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  Future<void> _handleShare() async {
    setState(() => _isSharing = true);
    try {
      final settings = ref.read(companySettingsProvider).valueOrNull;
      final style = settings == null
          ? const PrintStyleSettings.defaults()
          : PrintStyleSettings.fromCompanySettings(settings);
      final size = ref.read(posPaperSizeProvider).valueOrNull ??
          PosPreferences.defaultPaperSize;

      final logo = await _loadLogoBytes();

      final bool ok = await _pdfPrinter.shareReceipt(
        receipt: widget.receipt,
        size: size,
        style: style,
        logoBytes: logo,
      );

      if (!mounted) return;
      setState(() => _isSharing = false);

      if (!ok) {
        showSheetMessage(
          L10n.current.couldNotShareTheReceipt,
          kind: AppMessageKind.error,
        );
      }
    } on Object catch (error, stackTrace) {
      AppLogger.error('POS payment dialog: handled failure', error, stackTrace);
      if (!mounted) return;
      setState(() => _isSharing = false);
      showSheetMessage(
        L10n.current.couldNotShareTheReceipt,
        kind: AppMessageKind.error,
      );
    }
  }

  Future<Uint8List?> _loadLogoBytes() async {
    final settings = ref.read(companySettingsProvider).valueOrNull;
    if (settings == null || settings.companyId.isEmpty) return null;
    try {
      return await const CompanyLogoLoader().load(
        companyId: settings.companyId,
        logoUrl: settings.logoUrl,
      );
    } on Object catch (error, stackTrace) {
      AppLogger.error('POS payment dialog: handled failure', error, stackTrace);
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool busy = _isSharing || _isPrinting;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.s20, vertical: AppSpacing.s24),
      backgroundColor: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.s20, AppSpacing.s28, AppSpacing.s20, AppSpacing.s20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              buildSheetError(),
              // A visible way out. The dialog is not barrier-dismissible (a
              // stray tap must not lose the receipt), so without this the
              // cashier is stuck on the card after the sale already saved.
              Align(
                alignment: AlignmentDirectional.topEnd,
                child: IconButton(
                  tooltip: L10n.current.close,
                  icon: const Icon(Icons.close),
                  onPressed: busy
                      ? null
                      : () => Navigator.of(context).pop(),
                ),
              ),
              Center(
                child: Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    color: widget.isOffline
                        ? scheme.tertiaryContainer
                        : scheme.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    widget.isOffline
                        ? Icons.cloud_done_outlined
                        : Icons.check_circle,
                    size: 52,
                    color: widget.isOffline
                        ? scheme.onTertiaryContainer
                        : scheme.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.s18),

              Text(
                widget.isOffline
                    ? L10n.current.savedOnThisDevice
                    : L10n.current.saleCompleted,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: scheme.onSurface,
                ),
                textAlign: TextAlign.center,
              ),
              if (widget.isOffline) ...<Widget>[
                const SizedBox(height: AppSpacing.s6),
                Text(
                  L10n.current.itWillBeSentAutomaticallyWhenTheConnectionIsBack,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],

              const SizedBox(height: AppSpacing.s18),

              // الكاشير لازم يشوف رقم الفاتورة والإجمالي من غير ما يفتح حاجة
              // تانية، ويعرف الباقي اللي بيرجع للعميل لو فيه.
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s14,
                  vertical: AppSpacing.s12,
                ),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: <Widget>[
                    _ReceiptSummaryRow(
                      label: L10n.current.invoiceNumber,
                      value: widget.receipt.invoiceNumber ?? L10n.current.notYetOffline,
                    ),
                    const SizedBox(height: AppSpacing.s8),
                    _ReceiptSummaryRow(
                      label: L10n.current.invoiceTotal,
                      value: AppFormatters.money(widget.receipt.total),
                      emphasized: true,
                    ),
                    if (widget.receipt.changeDue > 0.01) ...<Widget>[
                      const SizedBox(height: AppSpacing.s8),
                      _ReceiptSummaryRow(
                        label: L10n.current.changeForTheCustomer2,
                        value: AppFormatters.money(widget.receipt.changeDue),
                        highlight: true,
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: AppSpacing.s20),

              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: busy ? null : _handlePrint,
                  icon: _isPrinting
                      ? const SizedBox(
                          width: AppSpacing.s20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.onBrand,
                          ),
                        )
                      : const Icon(Icons.print_outlined),
                  label: Text(L10n.current.printReceipt),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 58),
                    textStyle: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: AppSpacing.s12),

              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: busy ? null : _handleShare,
                      icon: _isSharing
                          ? const SizedBox(
                              width: AppSpacing.s16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                              ),
                            )
                          : const Icon(Icons.ios_share, size: 18),
                      label: Text(L10n.current.share),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        textStyle: theme.textTheme.bodyMedium,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: busy
                          ? null
                          : () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.add, size: 18),
                      label: Text(L10n.current.newInvoice),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        textStyle: theme.textTheme.bodyMedium,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// Receipt summary row
// ============================================================================

class _ReceiptSummaryRow extends StatelessWidget {
  const _ReceiptSummaryRow({
    required this.label,
    required this.value,
    this.emphasized = false,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool emphasized;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color valueColor = highlight
        ? AppColors.success
        : emphasized
            ? scheme.primary
            : scheme.onSurface;

    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        Text(
          value,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: valueColor,
            fontWeight: emphasized || highlight
                ? FontWeight.w800
                : FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
