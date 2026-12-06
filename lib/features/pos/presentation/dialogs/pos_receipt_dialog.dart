// lib/features/pos/presentation/dialogs/pos_receipt_dialog.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/utils/logger.dart';
import '../../../settings/data/services/company_logo_loader.dart';
import '../../../settings/domain/entities/print_style_settings.dart';
import '../../../settings/presentation/providers/company_settings_providers.dart';
import '../../data/services/pos_preferences.dart';
import '../../data/services/receipt_printer.dart';
import '../../domain/entities/receipt.dart';
import 'pos_print_preview_dialog.dart';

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

class PosReceiptDialogState extends ConsumerState<PosReceiptDialog> {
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
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّرت مشاركة الإيصال.')),
        );
      }
    } on Object catch (error, stackTrace) {
      AppLogger.error('POS payment dialog: handled failure', error, stackTrace);
      if (!mounted) return;
      setState(() => _isSharing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذّرت مشاركة الإيصال.')),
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
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      backgroundColor: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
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
              const SizedBox(height: 18),

              Text(
                widget.isOffline
                    ? 'تم الحفظ محلياً'
                    : 'تم البيع بنجاح',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: scheme.onSurface,
                ),
                textAlign: TextAlign.center,
              ),
              if (widget.isOffline) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  'سيُرسل تلقائياً عند عودة الاتصال',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],

              const SizedBox(height: 28),

              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: busy ? null : _handlePrint,
                  icon: _isPrinting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.print_outlined),
                  label: const Text('طباعة الإيصال'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 58),
                    textStyle: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 12),

              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: busy ? null : _handleShare,
                      icon: _isSharing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                              ),
                            )
                          : const Icon(Icons.ios_share, size: 18),
                      label: const Text('مشاركة'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        textStyle: theme.textTheme.bodyMedium,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: busy
                          ? null
                          : () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('فاتورة جديدة'),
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
