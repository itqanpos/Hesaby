// lib/features/sales/presentation/widgets/pending_sales_banner.dart

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/money/money.dart';
import '../../domain/pending_sale_row.dart';

/// شريط فوق قايمة «فواتير البيع»: فيه بيع لسه على الجهاز ما اتزامنش.
///
/// البيعة الأوفلاين بتتسجل في طابور العمليات، والقايمة بتقرا من السيرفر
/// وكاشه — فمن غير الشريط ده الكاشير يبيع والتطبيق أوفلاين ومايلاقيش
/// الفاتورة، ويفتكرها ضاعت ويعيدها.
///
/// الشريط مابيدّيش أزرار مزامنة: الطابور بيتزامن لوحده (بداية التشغيل،
/// رجوع النت، رجوع التطبيق)، والزرار اليدوي مكانه «عمليات معلّقة» — الشريط
/// بيفتحها.
class PendingSalesBanner extends StatelessWidget {
  const PendingSalesBanner({super.key, required this.rows});

  final List<PendingSaleRow> rows;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const SizedBox.shrink();

    final bool anyFailed = rows.any((PendingSaleRow row) => row.failed);
    final Color tone = anyFailed ? AppColors.danger : AppColors.warning;
    final Money total = rows.fold(
      Money.zero,
      (Money sum, PendingSaleRow row) => sum + Money.fromDouble(row.total),
    );

    final String title = rows.length == 1
        ? 'فاتورة واحدة لسه ما اتزامنتش'
        : '${rows.length} فواتير لسه ما اتزامنتش';

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.s8),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s12,
        vertical: AppSpacing.s10,
      ),
      decoration: BoxDecoration(
        color: tone.withAlpha(18),
        borderRadius: BorderRadius.circular(AppRadius.r12),
        border: Border.all(color: tone.withAlpha(120)),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            anyFailed ? Icons.error_outline : Icons.cloud_off_outlined,
            color: tone,
            size: AppSpacing.s20,
          ),
          const SizedBox(width: AppSpacing.s8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: TextStyle(
                    fontSize: AppFontSize.f13,
                    fontWeight: FontWeight.w700,
                    color: tone,
                  ),
                ),
                const SizedBox(height: AppSpacing.s2),
                Text(
                  anyFailed
                      ? 'الإجمالي ${total.toString()} ج.م — فيه واحدة محتاجة تدخل من «عمليات معلّقة».'
                      : 'الإجمالي ${total.toString()} ج.م — بتتزامن لوحدها أول ما النت يرجع.',
                  style: const TextStyle(
                    fontSize: AppFontSize.f11,
                    color: AppColors.mutedSlate,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.s8),
          TextButton(
            onPressed: () => context.pushNamed(AppRouter.pendingOperationsName),
            child: const Text('التفاصيل'),
          ),
        ],
      ),
    );
  }
}
