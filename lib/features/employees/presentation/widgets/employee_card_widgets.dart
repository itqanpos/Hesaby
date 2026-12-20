// lib/features/employees/presentation/widgets/employee_card_widgets.dart

import 'package:flutter/material.dart';
import '../../../../../app/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/entities/employee.dart';
import '../../../../shared/widgets/row_actions.dart';
import '../../../../shared/layouts/page_action.dart';

// ============================================================================
// Employee card
// ============================================================================

class EmployeeListCard extends StatelessWidget {
  const EmployeeListCard({
    required this.employee,
    required this.onEdit,
    required this.onDelete,
    required this.onToggleActive,
    required this.onCreateLogin,
  });

  final Employee employee;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onToggleActive;
  final VoidCallback onCreateLogin;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isActive = employee.isActive;
    final String initial = employee.fullName.trim().isEmpty
        ? '؟'
        : employee.fullName.characters.first.toUpperCase();

    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            CircleAvatar(
              radius: 22,
              backgroundColor: isActive
                  ? scheme.primaryContainer
                  : scheme.surfaceContainerHighest,
              foregroundColor: isActive
                  ? scheme.onPrimaryContainer
                  : scheme.onSurfaceVariant,
              child: Text(
                initial,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          employee.fullName,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (!isActive)
                        EmployeeBadge(
                          label: 'معطّل',
                          background: scheme.surfaceContainerHighest,
                          foreground: scheme.onSurfaceVariant,
                        ),
                    ],
                  ),
                  if (employee.position != null) ...<Widget>[
                    const SizedBox(height: AppSpacing.s3),
                    Text(
                      employee.position!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  if (employee.phone != null) ...<Widget>[
                    const SizedBox(height: AppSpacing.s3),
                    Row(
                      children: <Widget>[
                        Icon(
                          Icons.phone_outlined,
                          size: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: AppSpacing.s4),
                        Text(
                          employee.phone!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                          textDirection: TextDirection.ltr,
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: AppSpacing.s6),
                  Text(
                    'راتب: ${AppFormatters.money(employee.baseSalary)}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s6),
                  if (employee.hasAccount)
                    EmployeeBadge(
                      label: 'حساب نشط: ${employee.loginCode ?? "—"}',
                      background: scheme.tertiaryContainer,
                      foreground: scheme.onTertiaryContainer,
                      icon: Icons.vpn_key_outlined,
                    )
                  else
                    EmployeeBadge(
                      label: 'لا يوجد حساب دخول',
                      background: scheme.surfaceContainerHighest,
                      foreground: scheme.onSurfaceVariant,
                      icon: Icons.lock_outline,
                    ),
                ],
              ),
            ),
            RowActionsButton(
              actions: <PageAction>[
                PageAction(
                  icon: Icons.edit_outlined,
                  label: 'تعديل',
                  onSelected: onEdit,
                ),
                if (!employee.hasAccount)
                  PageAction(
                    icon: Icons.vpn_key_outlined,
                    label: 'إنشاء حساب دخول',
                    onSelected: onCreateLogin,
                  ),
                PageAction(
                  icon: employee.isActive
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  label: employee.isActive ? 'تعطيل' : 'تفعيل',
                  onSelected: onToggleActive,
                ),
                PageAction(
                  icon: Icons.delete_outline,
                  label: 'حذف',
                  isDestructive: true,
                  onSelected: onDelete,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

enum EmployeeAction { edit, createLogin, toggle, delete }

class EmployeeBadge extends StatelessWidget {
  const EmployeeBadge({
    required this.label,
    required this.background,
    required this.foreground,
    this.icon,
  });

  final String label;
  final Color background;
  final Color foreground;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Icon(icon, size: 12, color: foreground),
              const SizedBox(width: AppSpacing.s4),
            ],
            Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: foreground,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
