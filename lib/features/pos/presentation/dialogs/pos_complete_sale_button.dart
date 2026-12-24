// lib/features/pos/presentation/dialogs/pos_complete_sale_button.dart

import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';

/// زرار «إتمام» الواحد في شيت الدفع (التصميم المعتمد ٢٤ ديسمبر ٢٠٢٦).
///
/// ارتفاع ٥٢ · نصف قطر ٢٦ · تيل `tealAction` · من غير ظل. وقت الحفظ بيقفل
/// ويظهر سبينر **جوّه** الزرار، والأيقونات الجانبية تختفي والنص بيفضل زي ما
/// هو — مفيش أي شاشة أو حالة وسيطة بين الضغط و«تم البيع».
class PosCompleteSaleButton extends StatelessWidget {
  const PosCompleteSaleButton({
    super.key,
    required this.onPressed,
    required this.loading,
    this.label = 'إتمام',
  });

  final VoidCallback? onPressed;
  final bool loading;
  final String label;

  static const double height = 52;
  static const double _radius = 26;

  @override
  Widget build(BuildContext context) {
    final bool enabled = onPressed != null && !loading;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: Material(
        color: AppColors.tealAction.withValues(alpha: enabled || loading ? 1 : 0.5),
        borderRadius: BorderRadius.circular(_radius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onPressed : null,
          child: SizedBox(
            height: height,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                if (!loading) ...<Widget>[
                  const Icon(
                    Icons.check_circle_outline,
                    size: 20,
                    color: AppColors.onAction,
                  ),
                  const SizedBox(width: AppSpacing.s8),
                ],
                // الليبل جاي من الـSemantics فوق — من غير ExcludeSemantics
                // العقدة بتدمج الاتنين وقارئ الشاشة بيقول «إتمام إتمام».
                ExcludeSemantics(
                  child: Text(
                    label,
                    style: const TextStyle(
                    color: AppColors.onAction,
                    fontSize: AppFontSize.f16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (loading) ...<Widget>[
                  const SizedBox(width: AppSpacing.s14),
                  const SizedBox(
                    width: AppSpacing.s18,
                    height: AppSpacing.s18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      valueColor: AlwaysStoppedAnimation<Color>(AppColors.onAction),
                      backgroundColor: AppColors.actionSpinnerTrack,
                    ),
                  ),
                ] else ...<Widget>[
                  const SizedBox(width: AppSpacing.s14),
                  const Icon(Icons.print_outlined, size: 17, color: AppColors.onAction),
                  const SizedBox(width: AppSpacing.s8),
                  const Icon(
                    Icons.point_of_sale_outlined,
                    size: 17,
                    color: AppColors.onAction,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
