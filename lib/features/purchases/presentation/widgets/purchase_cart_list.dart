// lib/features/purchases/presentation/widgets/purchase_cart_list.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/purchase_cart.dart';
import '../../domain/entities/purchase_cart_line.dart';
import '../state/purchase_cart_notifier.dart';
import '../state/purchase_providers.dart';
import '../../../../app/theme/app_colors.dart';
import 'purchase_cart_line_tile.dart';

/// Renders the current purchase cart, or an empty-state hint.
class PurchaseCartList extends ConsumerWidget {
  const PurchaseCartList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final PurchaseCart cart = ref.watch(purchaseCartProvider);

    if (cart.isEmpty) {
      return const _EmptyCartHint();
    }

    final PurchaseCartNotifier notifier =
        ref.read(purchaseCartProvider.notifier);
    final ColorScheme scheme = Theme.of(context).colorScheme;

    // خط رفيع بين كل بند والتاني: الكمية والتكلفة والإجمالي يتقروا مع بعض
    // بدل ما الصفوف تتداخل بصريًا.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const _CartColumnHeader(),
        Expanded(child: _lines(cart, notifier, scheme)),
      ],
    );
  }

  Widget _lines(
    PurchaseCart cart,
    PurchaseCartNotifier notifier,
    ColorScheme scheme,
  ) {
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: AppSpacing.s8),
      itemCount: cart.lines.length,
      separatorBuilder: (BuildContext context, int index) => Divider(
        height: 1,
        thickness: 1,
        color: scheme.outlineVariant.withValues(alpha: 0.4),
      ),
      itemBuilder: (BuildContext context, int index) {
        final PurchaseCartLine line = cart.lines[index];
        return PurchaseCartLineTile(
          key: ValueKey<String>(line.key),
          line: line,
          onSetQuantity: (double qty) {
            notifier.setQuantity(line.key, qty);
            return true;
          },
          onSetCost: (double cost) {
            notifier.setUnitCost(line.key, cost);
            return true;
          },
          onRemove: () => notifier.removeLine(line.key),
        );
      },
    );
  }
}

// ============================================================================
// Column header
// ============================================================================

/// Titles the three number columns. The pencil next to الكمية and تكلفة الوحدة
/// says those two are editable in place; الإجمالي is derived and stays plain.
class _CartColumnHeader extends StatelessWidget {
  const _CartColumnHeader();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    Widget editable(String label) => Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.s2),
            Icon(Icons.edit_outlined, size: 11, color: scheme.primary),
          ],
        );

    return Container(
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
      padding: const EdgeInsets.symmetric(
        horizontal: CartRowMetrics.horizontalPadding,
        vertical: 9,
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              'الصنف',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: CartRowMetrics.gap),
          SizedBox(width: CartRowMetrics.quantity, child: editable('الكمية')),
          const SizedBox(width: CartRowMetrics.gap),
          SizedBox(width: CartRowMetrics.cost, child: editable('تكلفة الوحدة')),
          const SizedBox(width: CartRowMetrics.gap),
          SizedBox(
            width: CartRowMetrics.total,
            child: Text(
              'الإجمالي',
              textAlign: TextAlign.end,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: CartRowMetrics.remove),
        ],
      ),
    );
  }
}

// ============================================================================
// Empty hint
// ============================================================================

class _EmptyCartHint extends StatelessWidget {
  const _EmptyCartHint();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.shopping_bag_outlined,
              size: 48,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
            ),
            const SizedBox(height: AppSpacing.s12),
            Text(
              'السلة فارغة',
              style: theme.textTheme.titleMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.s4),
            Text(
              'ابحث عن منتج أو امسح الباركود لإضافته.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
