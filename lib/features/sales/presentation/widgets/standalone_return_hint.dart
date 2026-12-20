// lib/features/sales/presentation/widgets/standalone_return_hint.dart

import 'package:flutter/material.dart';
import '../../../../app/theme/app_colors.dart';

/// توضيح الفرق بين المرتجع المستقل والمرتجع على فاتورة.
///
/// شاشة المرتجع المستقلة بتبعت `saleId: null` دايمًا، فمفيش فاتورة يتخصم
/// منها كاش: المبلغ بيتقيّد على رصيد العميل. السطر ده بيقول للمستخدم كده قبل
/// ما يبعت، بدل ما يستغرب إن مفيش كاش رجع.
class StandaloneReturnHint extends StatelessWidget {
  const StandaloneReturnHint({super.key});

  static const String text =
      'المرتجع بدون فاتورة بيضاف رصيد للعميل بس. '
      'لو عايز استرداد كاش، اعمله من الفاتورة الأصلية.';

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s10, vertical: AppSpacing.s8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(Icons.info_outline, size: 16, color: scheme.onSurfaceVariant),
          const SizedBox(width: AppSpacing.s8),
          Expanded(
            child: Text(
              text,
              maxLines: 3,
              style: TextStyle(
                fontSize: AppFontSize.f13,
                height: 1.45,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
