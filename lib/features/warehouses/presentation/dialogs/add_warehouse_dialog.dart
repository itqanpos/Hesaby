// lib/features/warehouses/presentation/dialogs/add_warehouse_dialog.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../companies/domain/entities/branch.dart';
import '../../../warehouse_transfer/domain/entities/warehouse_option.dart';
import '../../data/warehouse_admin_repository.dart';
import '../providers/warehouse_providers.dart';
import '../../../../app/theme/app_colors.dart';

/// إضافة مخزن رئيسي في فرع.
///
/// الكتابة بتمر على `create_warehouse`، والفرع ثابت جاي من الشاشة اللي فتحت
/// الديالوج — مفيش اختيار فرع هنا عشان مايحصلش اختيار غلط.
class AddWarehouseDialog extends ConsumerStatefulWidget {
  const AddWarehouseDialog({
    super.key,
    required this.companyId,
    required this.branch,
    required this.existing,
    this.repository,
  });

  final String companyId;
  final Branch branch;

  /// المخازن الرئيسية الموجودة في نفس الفرع.
  final List<WarehouseOption> existing;

  final WarehouseCreator? repository;

  static const int maxNameLength = 60;

  /// المخازن الرئيسية اللي في فرع معيّن.
  static List<WarehouseOption> inBranch(
    List<WarehouseOption> all,
    String branchId,
  ) {
    return all
        .where((WarehouseOption w) => w.isMain && w.branchId == branchId)
        .toList(growable: false);
  }

  /// رسالة الخطأ على الاسم: null معناها الاسم سليم.
  static String? nameError(String raw, List<WarehouseOption> existing) {
    final String name = normalize(raw);
    if (name.isEmpty) return 'اسم المخزن مطلوب';
    if (name.length > maxNameLength) {
      return 'الاسم أطول من $maxNameLength حرف';
    }
    final bool duplicate = existing.any(
      (WarehouseOption w) => normalize(w.name).toLowerCase() == name.toLowerCase(),
    );
    if (duplicate) return 'فيه مخزن في الفرع ده بنفس الاسم';
    return null;
  }

  static String normalize(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), ' ');

  static Future<WarehouseOption?> show(
    BuildContext context, {
    required String companyId,
    required Branch branch,
    required List<WarehouseOption> existing,
  }) {
    return showDialog<WarehouseOption>(
      context: context,
      builder: (_) => AddWarehouseDialog(
        companyId: companyId,
        branch: branch,
        existing: existing,
      ),
    );
  }

  @override
  ConsumerState<AddWarehouseDialog> createState() => _AddWarehouseDialogState();
}

class _AddWarehouseDialogState extends ConsumerState<AddWarehouseDialog> {
  late final WarehouseCreator _repo =
      widget.repository ?? ref.read(warehouseAdminRepositoryProvider);

  final TextEditingController _name = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String? get _inlineError =>
      AddWarehouseDialog.nameError(_name.text, widget.existing);

  bool get _canSave => !_busy && _inlineError == null;

  Future<void> _save() async {
    if (!_canSave) return;
    final String name = AddWarehouseDialog.normalize(_name.text);
    setState(() {
      _busy = true;
      _error = null;
    });
    final WarehouseOption created;
    try {
      created = await _repo.createWarehouse(
        companyId: widget.companyId,
        branchId: widget.branch.id,
        name: name,
      );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = translateWarehouseError(error);
        _busy = false;
      });
      return;
    }
    // المخزن اتكتب في القاعدة: القفل بره الـtry. الفشل الكاذب هنا كان بيخلي
    // المستخدم يعيد الإنشاء فيطلع مخزن مكرر يخلط المخزون.
    if (!mounted) return;
    Navigator.of(context).pop(created);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return AlertDialog(
      title: Row(
        children: <Widget>[
          const Icon(Icons.add_business_outlined),
          const SizedBox(width: AppSpacing.s8),
          const Expanded(child: Text('إضافة مخزن')),
          IconButton(
            tooltip: 'إغلاق',
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (_error != null) ...<Widget>[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.s12,
                    vertical: AppSpacing.s10,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        Icons.error_outline,
                        size: 18,
                        color: theme.colorScheme.onErrorContainer,
                      ),
                      const SizedBox(width: AppSpacing.s8),
                      Expanded(
                        child: Text(
                          _error!,
                          style: TextStyle(
                            color: theme.colorScheme.onErrorContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.s10),
              ],
              Text(
                'الفرع: ${widget.branch.name}',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.s10),
              Text(
                'المخازن الرئيسية في الفرع',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.s4),
              if (widget.existing.isEmpty)
                Text(
                  'مفيش مخزن رئيسي في الفرع ده لسه.',
                  style: theme.textTheme.bodyMedium,
                )
              else
                for (final WarehouseOption warehouse in widget.existing)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.s2),
                    child: Row(
                      children: <Widget>[
                        Icon(
                          Icons.inventory_2_outlined,
                          size: 16,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: AppSpacing.s6),
                        Expanded(
                          child: Text(
                            warehouse.name,
                            style: theme.textTheme.bodyMedium,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
              const SizedBox(height: AppSpacing.s12),
              TextField(
                controller: _name,
                autofocus: true,
                textInputAction: TextInputAction.done,
                maxLength: AddWarehouseDialog.maxNameLength,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _save(),
                decoration: InputDecoration(
                  labelText: 'اسم المخزن',
                  hintText: 'مثال: مخزن طلخا',
                  isDense: true,
                  counterText: '',
                  border: const OutlineInputBorder(),
                  errorText: _name.text.trim().isEmpty ? null : _inlineError,
                ),
              ),
              const SizedBox(height: AppSpacing.s8),
              Text(
                'المخزن بيتضاف رئيسي في الفرع ده، وينفع للبيع والتحويل.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: _canSave ? _save : null,
          child: _busy
              ? const SizedBox(
                  width: AppSpacing.s16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('إضافة'),
        ),
      ],
    );
  }
}
