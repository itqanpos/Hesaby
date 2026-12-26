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

/// إيه اللي حصل مع الإيصال بعد ما البيعة اتسجلت.
///
/// البيعة نفسها اتسجلت في التلات حالات — الفرق في السطر الصغير تحت العنوان
/// بس. مفيش شاشة وسيطة، ومفيش رسالة بتقول «بيطبع».
enum PosSaleOutcome {
  /// اتطبع الإيصال والدرج اتفتح.
  printed,

  /// البيعة اتسجلت والطباعة فشلت.
  printFailed,

  /// مفيش طباعة (الطابعة مقفولة في الإعدادات أو مفيش طابعة محفوظة).
  printSkipped,
}

/// ليه الإيصال ماتطبعش — الفرق بين السببين هو اللي بيتقال للمستخدم.
enum PosPrintSkipReason {
  /// الطباعة المباشرة مقفولة في إعدادات الشركة.
  directPrintOff,

  /// الطباعة مفعّلة بس مفيش طابعة مربوطة على الجهاز.
  noPrinter,
}

/// السطر اللي بيتكتب تحت العنوان لما الإيصال مايتطبعش.
///
/// سطر واحد بس: السبب وبعده البديل في نفس السطر. الطباعة اللي نجحت مالهاش
/// سطر (الحالة بتقول نفسها)، والكاشير اللي ماطلبش طباعة أصلًا مابيتقالهوش حاجة.
String? posPrintSkipNote(PosPrintSkipReason? reason) => switch (reason) {
      null => null,
      PosPrintSkipReason.directPrintOff =>
        'الطباعة المباشرة مقفولة في الإعدادات — تقدر تنزّله أو تشاركه من تحت',
      PosPrintSkipReason.noPrinter =>
        'مفيش طابعة مربوطة على الجهاز — تقدر تنزّله أو تشاركه من تحت',
    };

/// كارت ما بعد البيع: «تم البيع» + رقم الفاتورة والإجمالي + مشاركة/حفظ +
/// «بيع جديد» (أو «أعد المحاولة» لو الطباعة فشلت).
///
/// بيظهر **بعد** ما الطباعة تخلص — نجحت، فشلت، أو اتلغت — عشان اللي بيشوفه
/// يكون عارف مصير الورق خلاص.
class PosSaleSuccessCard extends ConsumerStatefulWidget {
  const PosSaleSuccessCard({
    super.key,
    required this.receipt,
    this.outcome = PosSaleOutcome.printed,
    this.skipReason,
    this.onRetry,
  });

  final Receipt receipt;
  final PosSaleOutcome outcome;

  /// ليه الطباعة ماتعملتش — بيتقال للمستخدم في سطر واحد تحت العنوان.
  final PosPrintSkipReason? skipReason;
  final Future<void> Function()? onRetry;

  static Future<void> show(
    BuildContext context,
    Receipt receipt, {
    PosSaleOutcome outcome = PosSaleOutcome.printed,
    PosPrintSkipReason? skipReason,
    Future<void> Function()? onRetry,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext _) => PosSaleSuccessCard(
        receipt: receipt,
        outcome: outcome,
        skipReason: skipReason,
        onRetry: onRetry,
      ),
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

  Future<void> _retry() async {
    final Future<void> Function()? retry = widget.onRetry;
    if (retry == null || _busy) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _busy = true);
    await retry();
    if (!mounted) return;
    setState(() => _busy = false);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String invoice =
        widget.receipt.invoiceNumber?.trim().isNotEmpty == true
            ? widget.receipt.invoiceNumber!.trim()
            : widget.receipt.saleId;
    final bool failed = widget.outcome == PosSaleOutcome.printFailed;

    final String title = switch (widget.outcome) {
      PosSaleOutcome.printed => 'تم البيع',
      PosSaleOutcome.printFailed => 'تم البيع — الطباعة فشلت',
      PosSaleOutcome.printSkipped => 'تم البيع — الإيصال ماتطبعش',
    };
    final String? note = switch (widget.outcome) {
      PosSaleOutcome.printed => 'اتطبع الإيصال والدرج اتفتح',
      PosSaleOutcome.printFailed => 'البيع متسجل، الإيصال ماتطبعش',
      PosSaleOutcome.printSkipped => posPrintSkipNote(widget.skipReason),
    };

    return Dialog(
      backgroundColor: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 430),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Center(
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: switch (widget.outcome) {
                      PosSaleOutcome.printed => AppColors.tealActionSurface,
                      PosSaleOutcome.printFailed => AppColors.dangerBg,
                      PosSaleOutcome.printSkipped => AppColors.posFieldFill,
                    },
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    switch (widget.outcome) {
                      PosSaleOutcome.printed => Icons.check_rounded,
                      PosSaleOutcome.printFailed => Icons.print_disabled_outlined,
                      PosSaleOutcome.printSkipped => Icons.print_outlined,
                    },
                    size: 32,
                    color: switch (widget.outcome) {
                      PosSaleOutcome.printed => AppColors.tealAction,
                      PosSaleOutcome.printFailed => AppColors.danger,
                      PosSaleOutcome.printSkipped => AppColors.meta,
                    },
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.s16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: AppSpacing.s8),
              Text(
                // AppFormatters.money بيحط «ج.م» بنفسه — كانت بتطلع مرتين.
                'فاتورة $invoice · ${AppFormatters.money(widget.receipt.total)}',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(color: AppColors.meta),
              ),
              if (note != null) ...<Widget>[
                const SizedBox(height: AppSpacing.s4),
                Text(
                  note,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(color: AppColors.meta),
                ),
              ],
              const SizedBox(height: AppSpacing.s20),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _share,
                      icon: const Icon(Icons.ios_share, size: 18),
                      label: const Text('مشاركة'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        side: const BorderSide(color: AppColors.border),
                        foregroundColor: AppColors.ink,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.r12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _save,
                      icon: const Icon(Icons.download_rounded, size: 18),
                      label: const Text('حفظ'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        side: const BorderSide(color: AppColors.border),
                        foregroundColor: AppColors.ink,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.r12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.s12),
              FilledButton(
                onPressed: _busy ? null : (failed ? _retry : () => Navigator.of(context).pop()),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.tealAction,
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(26),
                  ),
                ),
                child: Text(
                  failed ? 'أعد المحاولة' : 'بيع جديد',
                  style: const TextStyle(fontSize: AppFontSize.f16, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
