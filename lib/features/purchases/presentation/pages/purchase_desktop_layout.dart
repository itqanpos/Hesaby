// lib/features/purchases/presentation/pages/purchase_desktop_layout.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/formatters.dart';
import '../../domain/entities/purchase.dart';
import '../../domain/entities/purchase_cart.dart';
import '../../domain/entities/purchase_cart_line.dart';
import '../state/purchase_cart_notifier.dart';
import '../state/purchase_search_notifier.dart';
import '../providers/purchase_providers.dart';
import '../state/purchase_providers.dart';
import '../widgets/purchase_bottom_panel.dart';
import '../widgets/purchase_cart_list.dart';
import '../widgets/purchase_header_bar.dart';
import '../widgets/purchase_results_list.dart';
import '../widgets/purchase_search_field.dart';
import '../../../../app/theme/app_colors.dart';

/// Purchase form layout for desktop / wide screens.
///
/// Split layout (5:3):
/// * **Left (5/8)**: supplier + date + invoice number, then search field,
///   then a grid of results (or a hint when not searching).
/// * **Right (3/8)**: cart lines, totals panel, save actions.
class PurchaseDesktopLayout extends ConsumerWidget {
  const PurchaseDesktopLayout({
    super.key,
    required this.onSaveDraft,
    required this.onSaveAndConfirm,
    this.paidAmountLocked = false,
    this.onRecordPayment,
    required this.isSubmitting,
  });

  final VoidCallback onSaveDraft;
  final VoidCallback onSaveAndConfirm;
  final bool isSubmitting;

  /// الفاتورة مش مسودة: «المدفوع» مقفول (بيتغيّر بتسجيل دفعة).
  final bool paidAmountLocked;

  /// بيفتح شيت «تسجيل دفعة» من جوه الفورم.
  final VoidCallback? onRecordPayment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final PurchaseSearchState search = ref.watch(purchaseSearchProvider);
    final bool isSearching = search.isNotEmpty;
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // ---- Left column ----
        Expanded(
          flex: 5,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const PurchaseHeaderBar(),
              const PurchaseSearchField(),
              Expanded(
                child: isSearching
                    ? const PurchaseResultsList()
                    : const _RecentPurchases(),
              ),
            ],
          ),
        ),
        VerticalDivider(width: 1, thickness: 1, color: scheme.outlineVariant),

        // ---- Right column ----
        Expanded(
          flex: 3,
          child: Container(
            color: scheme.surface,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const _CartPanelHeader(),
                const Expanded(child: PurchaseCartList()),
                Divider(
                  height: 2,
                  thickness: 2,
                  color: scheme.outlineVariant,
                ),
                PurchaseBottomPanel(
                  onSaveDraft: onSaveDraft,
                  onSaveAndConfirm: onSaveAndConfirm,
                  isSubmitting: isSubmitting,
                  paidAmountLocked: paidAmountLocked,
                  onRecordPayment: onRecordPayment,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// المساحة الوسطى قبل ما يبدأ البحث: آخر المشتريات، عشان الكاشير يشوف آخر
/// فواتير الشراء بدل شاشة فاضية. لو مفيش داتا بترجع للتلميح القديم.
class _RecentPurchases extends ConsumerWidget {
  const _RecentPurchases();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final List<Purchase>? all = ref.watch(purchasesProvider).valueOrNull;
    if (all == null || all.isEmpty) return const _SearchHint();

    final List<Purchase> recent = all.take(6).toList(growable: false);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.s8),
            child: Row(
              children: <Widget>[
                Icon(
                  Icons.history,
                  size: AppFontSize.f18,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpacing.s6),
                Text(
                  'آخر المشتريات',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                Text(
                  '${AppFormatters.integer(recent.length)} فاتورة',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Container(
            height: AppSpacing.s32,
            color: scheme.surfaceContainerHighest,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8),
            child: Row(
              children: <Widget>[
                Expanded(
                  flex: 4,
                  child: Text(
                    'الفاتورة',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    'التاريخ',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    'الإجمالي',
                    textAlign: TextAlign.end,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: EdgeInsets.zero,
              itemCount: recent.length,
              itemBuilder: (BuildContext context, int index) {
                final Purchase purchase = recent[index];
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.s8,
                    vertical: AppSpacing.s8,
                  ),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: scheme.outlineVariant.withValues(alpha: 0.5),
                      ),
                    ),
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        flex: 4,
                        child: Text(
                          (purchase.invoiceNumber ?? '').isEmpty
                              ? 'بدون رقم'
                              : purchase.invoiceNumber!,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 3,
                        child: Text(
                          AppFormatters.date(purchase.purchaseDate),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 3,
                        child: Text(
                          AppFormatters.money(purchase.total),
                          textAlign: TextAlign.end,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchHint extends StatelessWidget {
  const _SearchHint();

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
              Icons.touch_app_outlined,
              size: 64,
              color: scheme.outline,
            ),
            const SizedBox(height: AppSpacing.s16),
            Text(
              'ابحث عن منتج لإضافته إلى الفاتورة',
              style: theme.textTheme.titleMedium?.copyWith(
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

// ============================================================================
// Cart panel header — title, line count, and clearing the cart
// ============================================================================

class _CartPanelHeader extends ConsumerWidget {
  const _CartPanelHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final int lineCount = ref.watch(
      purchaseCartProvider.select((cart) => cart.lines.length),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.s16, AppSpacing.s14, AppSpacing.s16, AppSpacing.s8),
      child: Row(
        children: <Widget>[
          Icon(Icons.shopping_bag_outlined, color: scheme.primary),
          const SizedBox(width: AppSpacing.s8),
          Text(
            'بنود الفاتورة',
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(width: AppSpacing.s8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8, vertical: AppSpacing.s2),
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '$lineCount ${lineCount == 1 ? 'بند' : 'بنود'}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const Spacer(),
          if (lineCount > 0)
            OutlinedButton.icon(
              onPressed: () => _confirmClear(context, ref),
              icon: const Icon(Icons.remove_shopping_cart_outlined, size: 16),
              label: const Text('تفريغ'),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s10),
                textStyle: theme.textTheme.labelMedium,
              ),
            ),
        ],
      ),
    );
  }

  /// Clearing the cart throws away typed quantities and costs, so it asks
  /// first instead of emptying the panel on a single mis-tap.
  Future<void> _confirmClear(BuildContext context, WidgetRef ref) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('تفريغ السلة؟'),
        content: const Text('هيتم حذف كل بنود الفاتورة.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('تفريغ'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final PurchaseCart cart = ref.read(purchaseCartProvider);
    final PurchaseCartNotifier notifier =
        ref.read(purchaseCartProvider.notifier);
    for (final PurchaseCartLine line in cart.lines) {
      notifier.removeLine(line.key);
    }
  }
}
