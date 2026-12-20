// lib/features/warehouses/presentation/widgets/pos_warehouse_picker.dart

import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../warehouse_transfer/domain/entities/warehouse_option.dart';
import '../../../../app/theme/app_colors.dart';

/// ورقة اختيار المخزن. بترجع المخزن المختار، أو null لو المستخدم قفلها.
///
/// نفس الورقة بتستخدمها نقطة البيع والجرد، عشان الكاشير يشوف نفس الشكل في
/// المكانين.
Future<WarehouseOption?> showPosWarehousePicker(
  BuildContext context, {
  required List<WarehouseOption> warehouses,
  WarehouseOption? selected,
  String? title,
}) {
  return showModalBottomSheet<WarehouseOption>(
    context: context,
    showDragHandle: true,
    builder: (BuildContext context) {
      final ThemeData theme = Theme.of(context);
      return SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.s16, AppSpacing.s0, AppSpacing.s16, AppSpacing.s8),
                child: Text(
                  title ?? L10n.current.posChooseWarehouse,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              for (final WarehouseOption warehouse in warehouses)
                ListTile(
                  leading: Icon(
                    warehouse.id == selected?.id
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    color: warehouse.id == selected?.id
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                  title: Text(
                    warehouse.name,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: warehouse.id == selected?.id
                          ? FontWeight.w800
                          : FontWeight.w500,
                    ),
                  ),
                  subtitle: warehouse.isDefault
                      ? Text(
                          L10n.current.posWarehouseDefault,
                          style: theme.textTheme.labelSmall,
                        )
                      : null,
                  onTap: () => Navigator.of(context).pop(warehouse),
                ),
              const SizedBox(height: AppSpacing.s8),
            ],
          ),
        ),
      );
    },
  );
}
