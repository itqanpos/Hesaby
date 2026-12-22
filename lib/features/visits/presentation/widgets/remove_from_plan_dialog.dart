import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../shared/widgets/app_button.dart';

/// تأكيد «شيل من الخطة».
///
/// الشيل مش بيتمسح — الصف بيتعلّم `removed_by_user` عشان
/// `ensure_rep_visit_plan` ما ترجّعهوش في أول تحميل. عشان كده النص
/// بيقول الحقيقة: العميل بيخرج من خطة اليوم، وتوزيعه ما بيتغيّرش.
Future<bool> confirmRemoveFromPlan(
  BuildContext context, {
  required String customerName,
  required String repName,
  required String dateLabel,
}) async {
  final bool? answer = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) {
      final ThemeData theme = Theme.of(dialogContext);
      return AlertDialog(
        title: const Text('شيل العميل من الخطة؟'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              customerName,
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: AppSpacing.s6),
            Text(
              '$dateLabel · $repName',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: AppColors.label),
            ),
            const SizedBox(height: AppSpacing.s12),
            Text(
              'هيختفي من خطة اليوم ده بس. توزيعه على المندوب ما بيتغيّرش، '
              'ومش هيرجع لوحده — لو عايزه تاني أضفه بنفسك.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
        actions: <Widget>[
          AppButton(
            label: 'إلغاء',
            variant: AppButtonVariant.text,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          AppButton(
            label: 'شيل',
            variant: AppButtonVariant.danger,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      );
    },
  );
  return answer ?? false;
}
