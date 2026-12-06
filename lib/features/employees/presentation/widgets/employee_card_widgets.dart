// lib/features/employees/presentation/widgets/employee_card_widgets.dart

import 'package:flutter/material.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/entities/employee.dart';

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
                    const SizedBox(height: 3),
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
                    const SizedBox(height: 3),
                    Row(
                      children: <Widget>[
                        Icon(
                          Icons.phone_outlined,
                          size: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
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
                  const SizedBox(height: 6),
                  Text(
                    'راتب: ${AppFormatters.money(employee.baseSalary)}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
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
            PopupMenuButton<EmployeeAction>(
              tooltip: 'خيارات',
              onSelected: (EmployeeAction a) {
                switch (a) {
                  case EmployeeAction.edit:
                    onEdit();
                  case EmployeeAction.createLogin:
                    onCreateLogin();
                  case EmployeeAction.toggle:
                    onToggleActive();
                  case EmployeeAction.delete:
                    onDelete();
                }
              },
              itemBuilder: (BuildContext _) =>
                  <PopupMenuEntry<EmployeeAction>>[
                const PopupMenuItem<EmployeeAction>(
                  value: EmployeeAction.edit,
                  child: ListTile(
                    leading: Icon(Icons.edit_outlined),
                    title: Text('تعديل'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                if (!employee.hasAccount)
                  const PopupMenuItem<EmployeeAction>(
                    value: EmployeeAction.createLogin,
                    child: ListTile(
                      leading: Icon(Icons.vpn_key_outlined),
                      title: Text('إنشاء حساب دخول'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                PopupMenuItem<EmployeeAction>(
                  value: EmployeeAction.toggle,
                  child: ListTile(
                    leading: Icon(
                      employee.isActive
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                    title: Text(
                      employee.isActive ? 'تعطيل' : 'تفعيل',
                    ),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                const PopupMenuItem<EmployeeAction>(
                  value: EmployeeAction.delete,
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
              const SizedBox(width: 4),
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
