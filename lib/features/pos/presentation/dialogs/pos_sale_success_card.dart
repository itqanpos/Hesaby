// lib/features/pos/presentation/dialogs/pos_sale_success_card.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/logger.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../domain/entities/receipt.dart';
import '../services/receipt_delivery.dart';
import '../widgets/thermal_receipt_preview.dart';

/// كارت ما بعد البيع: علامة صح، «تم البيع»، رقم الفاتورة، الإجمالي، وزرارين
/// بس (مشاركة · حفظ).
///
/// بيظهر **بعد** ما الطباعة تخلص — مش قبلها — عشان اللي بيشوفه يكون عارف إن
/// الورق خرج خلاص. لو الطباعة فشلت أو مفيش طابعة، المسار بيروح لمعاينة
/// الإيصال بدل الكارت ده.
class PosSaleSuccessCard extends ConsumerStatefulWidget {
  const PosSaleSuccessCard({super.key, required this.receipt});

  final Receipt receipt;

  static Future<void> show(BuildContext context, Receipt receipt) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext _) => PosSaleSuccessCard(receipt: receipt),
    );
  }

  @override
  ConsumerState<PosSaleSuccessCard> createState() => _PosSaleSuccessCardState();
}

class _PosSaleSuccessCardState extends ConsumerState<PosSaleSuccessCard> {
  bool _busy = false;

  Future<void> _share() async {
    if (_busy) return;
    setState(() => _busy = true);
    final bool ok = await ReceiptDelivery.share(ref, widget.receipt);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      showAppError(context, L10n.current.couldNotShareTheReceipt);
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final String? path = await ReceiptDelivery.save(ref, widget.receipt);
      if (!mounted) return;
      setState(() => _busy = false);
      showAppMessage(
        context,
        path == null ? 'مش قادر أحفظ الملف على الجهاز.' : 'تم حفظ الفاتورة على الجهاز.',
      );
    } on Object catch (error, stackTrace) {
      AppLogger.error('POS success card: save failed', error, stackTrace);
      if (!mounted) return;
      setState(() => _busy = false);
      showAppError(context, 'مش قادر أحفظ الملف على الجهاز.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String invoice =
        widget.receipt.invoiceNumber?.trim().isNotEmpty == true
            ? widget.receipt.invoiceNumber!.trim()
            : widget.receipt.saleId;

    return Dialog(
      backgroundColor: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.r12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Center(
              child: Container(
                width: AppPosBar.drawerSize,
                height: AppPosBar.drawerSize,
                decoration: const BoxDecoration(
                  color: AppColors.posNetFill,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_rounded,
                  color: AppColors.accent,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.s12),
            Text(
              'تم البيع',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.accent,
              ),
            ),
            const SizedBox(height: AppSpacing.s8),
            Text(
              'فاتورة $invoice',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.s4),
            Text(
              AppFormatters.money(widget.receipt.total),
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: AppSpacing.s12),
            // صورة الفاتورة زي ما هتطلع من الطابعة بالحرف: نفس الـbuilder
            // اللي بيطبع (رسم محلي على الجهاز، مفيش طباعة ولا شبكة هنا).
            Container(
              height: AppPosBar.receiptPreviewHeight,
              decoration: BoxDecoration(
                color: AppColors.posFieldFill,
                borderRadius: BorderRadius.circular(AppRadius.r12),
                border: Border.all(color: AppColors.posFieldBorder),
              ),
              padding: const EdgeInsets.all(AppSpacing.s4),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.r8),
                child: ThermalReceiptPreview(receipt: widget.receipt),
              ),
            ),
            const SizedBox(height: AppSpacing.s16),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy ? null : _share,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(AppPosBar.actionHeight),
                      side: const BorderSide(color: AppColors.posFieldBorder),
                      foregroundColor: theme.colorScheme.onSurface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.r12),
                      ),
                    ),
                    child: const Text('مشاركة'),
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                Expanded(
                  child: FilledButton(
                    onPressed: _busy ? null : _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      minimumSize: const Size.fromHeight(AppPosBar.actionHeight),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.r12),
                      ),
                    ),
                    child: const Text('حفظ'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s8),
            TextButton(
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
              child: const Text('تم'),
            ),
          ],
        ),
      ),
    );
  }
}
