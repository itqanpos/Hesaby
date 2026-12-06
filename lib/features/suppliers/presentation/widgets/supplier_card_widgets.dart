// lib/features/suppliers/presentation/widgets/supplier_card_widgets.dart

import 'package:flutter/material.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/entities/supplier.dart';
import '../providers/supplier_stats_providers.dart';
import 'supplier_support.dart';

// ============================================================================
// Supplier card
// ============================================================================

class SupplierListCard extends StatelessWidget {
  const SupplierListCard({
    required this.supplier,
    required this.balance,
    required this.onViewStatement,
    required this.onRecordPayment,
    required this.onEdit,
    required this.onToggleActive,
    required this.onDelete,
  });

  final Supplier supplier;
  final SupplierBalance balance;
  final VoidCallback onViewStatement;
  final VoidCallback onRecordPayment;
  final VoidCallback onEdit;
  final VoidCallback onToggleActive;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isActive = supplier.isActive;

    final List<String> meta = <String>[];
    if (supplier.hasCode) {
      meta.add('كود: ${supplier.code}');
    }
    if (supplier.hasPhone) {
      meta.add(supplier.phone!);
    } else if (supplier.hasEmail) {
      meta.add(supplier.email!);
    }

    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        // Tapping the card opens the account statement — the natural
        // "details" view. Editing is reachable only from the overflow
        // menu, so an accidental tap never opens the edit form.
        onTap: onViewStatement,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              CircleAvatar(
                radius: 20,
                backgroundColor: isActive
                    ? scheme.primaryContainer
                    : scheme.surfaceContainerHighest,
                foregroundColor: isActive
                    ? scheme.onPrimaryContainer
                    : scheme.onSurfaceVariant,
                child: const Icon(Icons.local_shipping_outlined, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            supplier.name,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (!isActive)
                          SupplierBadge(
                            label: 'معطّل',
                            background: scheme.surfaceContainerHighest,
                            foreground: scheme.onSurfaceVariant,
                          ),
                      ],
                    ),
                    if (meta.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 3),
                      Text(
                        meta.join('  ·  '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    const SizedBox(height: 8),
                    SupplierBalanceLine(balance: balance),
                  ],
                ),
              ),
              PopupMenuButton<SupplierAction>(
                tooltip: 'خيارات',
                onSelected: (SupplierAction action) {
                  switch (action) {
                    case SupplierAction.statement:
                      onViewStatement();
                    case SupplierAction.recordPayment:
                      onRecordPayment();
                    case SupplierAction.edit:
                      onEdit();
                    case SupplierAction.toggleActive:
                      onToggleActive();
                    case SupplierAction.delete:
                      onDelete();
                  }
                },
                itemBuilder: (BuildContext context) =>
                    <PopupMenuEntry<SupplierAction>>[
                  const PopupMenuItem<SupplierAction>(
                    value: SupplierAction.statement,
                    child: ListTile(
                      leading: Icon(Icons.receipt_long_outlined),
                      title: Text('كشف حساب'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  const PopupMenuDivider(),
                  const PopupMenuItem<SupplierAction>(
                    value: SupplierAction.recordPayment,
                    child: ListTile(
                      leading: Icon(Icons.payments_outlined),
                      title: Text('تسجيل دفعة'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  const PopupMenuItem<SupplierAction>(
                    value: SupplierAction.edit,
                    child: ListTile(
                      leading: Icon(Icons.edit_outlined),
                      title: Text('تعديل'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  PopupMenuItem<SupplierAction>(
                    value: SupplierAction.toggleActive,
                    child: ListTile(
                      leading: Icon(
                        isActive
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                      title: Text(isActive ? 'تعطيل' : 'تفعيل'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  const PopupMenuItem<SupplierAction>(
                    value: SupplierAction.delete,
                    child: ListTile(
                      leading: Icon(Icons.delete_outline),
                      title: Text('حذف'),
                      contentPadding: EdgeInsets.zero,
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

// ============================================================================
// Balance line
// ============================================================================

class SupplierBalanceLine extends StatelessWidget {
  const SupplierBalanceLine({required this.balance});

  final SupplierBalance balance;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    if (!balance.hasActivity) {
      return Row(
        children: <Widget>[
          Icon(
            Icons.remove_circle_outline,
            size: 14,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Text(
            'لا حركات',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      );
    }

    final double b = balance.balance;
    final Color accent;
    final IconData icon;
    final String label;
    if (b > 0) {
      accent = scheme.error;
      icon = Icons.arrow_upward;
      label = 'مستحق للمورد';
    } else if (b < 0) {
      accent = const Color(0xFF0F7B6C);
      icon = Icons.arrow_downward;
      label = 'دفعة مقدمة';
    } else {
      accent = const Color(0xFF0F7B6C);
      icon = Icons.check_circle_outline;
      label = 'مسدَّد بالكامل';
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        child: Row(
          children: <Widget>[
            Icon(icon, size: 14, color: accent),
            const SizedBox(width: 6),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: accent,
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            Text(
              AppFormatters.money(b.abs()),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: accent,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SupplierBadge extends StatelessWidget {
  const SupplierBadge({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: foreground,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// Inline error banner
// ============================================================================

class SupplierFailureBanner extends StatelessWidget {
  const SupplierFailureBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.error.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(
              Icons.error_outline,
              color: scheme.onErrorContainer,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: scheme.onErrorContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
