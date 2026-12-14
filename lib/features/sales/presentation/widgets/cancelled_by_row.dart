// lib/features/sales/presentation/widgets/cancelled_by_row.dart

import 'package:flutter/material.dart';

import '../../../../core/utils/formatters.dart';

/// سطر «ألغاها: <الاسم>» على فاتورة أو مرتجع ملغي.
///
/// الاسم بيوصل جاهز من `saleSellerLabel` (نفس اللي بيحل اسم البائع)، والسطر
/// بيظهر بس لما يكون فيه مستخدم مسجّل وراء الإلغاء — العمود `cancelled_by`
/// بيتختم من `auth.uid()` في قاعدة البيانات. إلغاء اتعمل من SQL Editor ماله
/// مستخدم، وساعتها السطر ما بيظهرش بدل ما نقول «غير معروف».
class CancelledByRow extends StatelessWidget {
  const CancelledByRow({
    super.key,
    required this.label,
    this.at,
    this.compact = false,
    this.textColor,
  });

  /// اسم اللي لغى، جاهز للعرض.
  final String label;

  /// وقت الإلغاء، لو السيرفر رجّعه. بيظهر جنب الاسم في الوضع الكامل بس.
  final DateTime? at;

  /// حجم أصغر: بطاقة قايمة الفواتير أو خلية الجدول.
  final bool compact;

  /// لون النص. الافتراضي لون الخطأ من الثيم.
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color color = textColor ?? theme.colorScheme.error;

    final String name = 'ألغاها: $label';
    final String text = (!compact && at != null)
        ? '$name · ${AppFormatters.dateTime(at!)}'
        : name;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(Icons.cancel_outlined, size: compact ? 12 : 16, color: color),
        SizedBox(width: compact ? 3 : 6),
        Flexible(
          child: Text(
            text,
            style: (compact
                    ? theme.textTheme.bodySmall
                    : theme.textTheme.bodyMedium)
                ?.copyWith(color: color),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
