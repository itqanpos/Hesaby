// lib/features/products/presentation/widgets/product_units_section.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../domain/entities/unit.dart';

/// وحدة إضافية **لسه في الذاكرة** — المنتج لسه ما اتحفظش.
///
/// نفس بيانات [ProductUnit] اللي في الداتابيز (`unitId` + `conversionFactor`)،
/// بس من غير `id` ولا `productId` لأنهم بيتولدوا بعد الحفظ.
@immutable
class PendingProductUnit extends Equatable {
  const PendingProductUnit({
    required this.unitId,
    required this.unitName,
    required this.conversionFactor,
  });

  final String unitId;
  final String unitName;
  final double conversionFactor;

  @override
  List<Object?> get props => <Object?>[unitId, conversionFactor];
}

/// قسم «وحدات الصنف» في شاشة إضافة/تعديل المنتج.
///
/// بيعرض السطور اللي في الذاكرة بس — مفيش أي نداء للشبكة من هنا. الحفظ
/// بيحصل بعد ما المنتج نفسه يتحفظ، وده اللي بيسمح للمستخدم يضيف الوحدات
/// قبل ما المنتج يبقى موجود أصلاً.
class ProductUnitsSection extends StatelessWidget {
  const ProductUnitsSection({
    super.key,
    required this.units,
    required this.availableUnits,
    required this.baseUnitId,
    required this.sellingPrice,
    required this.enabled,
    required this.onAdd,
    required this.onRemove,
  });

  /// السطور اللي في الذاكرة، بترتيب الإضافة.
  final List<PendingProductUnit> units;

  /// كل الوحدات المعرّفة للشركة (من `unitsProvider`).
  final List<Unit> availableUnits;

  /// الوحدة الأساسية للمنتج — مش مسموح تتحول لوحدة إضافية.
  final String? baseUnitId;

  /// سعر بيع المنتج اللي في الفورم. سعر الوحدة بيتحسب منه.
  final double? sellingPrice;

  final bool enabled;
  final ValueChanged<PendingProductUnit> onAdd;
  final ValueChanged<PendingProductUnit> onRemove;

  /// الوحدات اللي ينفع تختارها: كل الوحدات ما عدا الأساسية وما عدا اللي
  /// اتضافت خلاص.
  List<Unit> get _selectableUnits {
    final Set<String> taken =
        units.map((PendingProductUnit u) => u.unitId).toSet();
    return availableUnits
        .where((Unit unit) => unit.id != baseUnitId && !taken.contains(unit.id))
        .toList(growable: false);
  }

  String get _baseUnitName {
    for (final Unit unit in availableUnits) {
      if (unit.id == baseUnitId) return unit.name;
    }
    return '';
  }

  /// سعر الوحدة: سعرها الخاص لو موجود، وإلا سعر البيع × معامل التحويل.
  ///
  /// الوحدات في الذاكرة مالهاش سعر خاص (الفورم مالوش خانة سعر لكل وحدة)،
  /// فالحساب دايمًا من سعر البيع الحالي — يعني لو المستخدم غيّر سعر البيع
  /// فوق، السعر هنا بيتحدّث معاه في نفس اللحظة.
  String _priceLabel(PendingProductUnit unit) {
    final double? base = sellingPrice;
    if (base == null) return 'سعر البيع: —';
    return 'سعر البيع: ${AppFormatters.money(base * unit.conversionFactor)}';
  }

  Future<void> _openAddDialog(BuildContext context) async {
    final List<Unit> selectable = _selectableUnits;
    if (selectable.isEmpty) return;

    final PendingProductUnit? added = await showDialog<PendingProductUnit>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) => _PendingUnitDialog(
        units: selectable,
      ),
    );
    if (added != null) onAdd(added);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool canAdd = enabled && _selectableUnits.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Icon(Icons.straighten, size: 18, color: scheme.onSurfaceVariant),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'وحدات الصنف',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            TextButton.icon(
              key: const Key('product-units-add'),
              onPressed: canAdd ? () => _openAddDialog(context) : null,
              icon: const Icon(Icons.add, size: 16),
              label: const Text('إضافة وحدة', style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
        const SizedBox(height: 4),
        for (final PendingProductUnit unit in units)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _PendingUnitRow(
              unit: unit,
              priceLabel: _priceLabel(unit),
              baseUnitName: _baseUnitName,
              enabled: enabled,
              onRemove: () => onRemove(unit),
            ),
          ),
        Text(
          'سعر الوحدة بيتحسب من سعر البيع × عدد القطع، وتقدر تغيّره.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _PendingUnitRow extends StatelessWidget {
  const _PendingUnitRow({
    required this.unit,
    required this.priceLabel,
    required this.baseUnitName,
    required this.enabled,
    required this.onRemove,
  });

  final PendingProductUnit unit;
  final String priceLabel;
  final String baseUnitName;
  final bool enabled;
  final VoidCallback onRemove;

  static String _formatFactor(double value) {
    if (value == value.roundToDouble()) return value.toInt().toString();
    return value.toString();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final String factor = _formatFactor(unit.conversionFactor);
    final String base = baseUnitName.isEmpty ? 'وحدة أساسية' : baseUnitName;

    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  unit.unitName,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '1 ${unit.unitName} = $factor $base',
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  priceLabel,
                  style: const TextStyle(fontSize: 12.5),
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            key: Key('product-unit-menu-${unit.unitId}'),
            enabled: enabled,
            tooltip: 'خيارات الوحدة',
            icon:
                Icon(Icons.more_vert, size: 18, color: scheme.onSurfaceVariant),
            onSelected: (String value) {
              if (value == 'remove') onRemove();
            },
            itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
              const PopupMenuItem<String>(
                value: 'remove',
                child: Text('حذف الوحدة'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// ديالوج إضافة وحدة في الذاكرة: الوحدة + معامل التحويل.
class _PendingUnitDialog extends StatefulWidget {
  const _PendingUnitDialog({required this.units});

  final List<Unit> units;

  @override
  State<_PendingUnitDialog> createState() => _PendingUnitDialogState();
}

class _PendingUnitDialogState extends State<_PendingUnitDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _factorController = TextEditingController();
  String? _unitId;

  @override
  void dispose() {
    _factorController.dispose();
    super.dispose();
  }

  void _submit() {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final String? unitId = _unitId;
    final double? factor = double.tryParse(_factorController.text.trim());
    if (unitId == null || factor == null || factor <= 0) return;

    String name = '';
    for (final Unit unit in widget.units) {
      if (unit.id == unitId) {
        name = unit.name;
        break;
      }
    }

    Navigator.of(context).pop(
      PendingProductUnit(
        unitId: unitId,
        unitName: name,
        conversionFactor: factor,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('إضافة وحدة'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              DropdownButtonFormField<String>(
                initialValue: _unitId,
                isExpanded: true,
                hint: const Text('اختر الوحدة'),
                decoration: const InputDecoration(
                  labelText: 'الوحدة',
                  border: OutlineInputBorder(),
                ),
                items: <DropdownMenuItem<String>>[
                  for (final Unit unit in widget.units)
                    DropdownMenuItem<String>(
                      value: unit.id,
                      child: Text(unit.name),
                    ),
                ],
                onChanged: (String? value) => setState(() => _unitId = value),
                validator: (String? value) => (value == null || value.isEmpty)
                    ? 'الرجاء اختيار الوحدة'
                    : null,
              ),
              const SizedBox(height: 12),
              AppTextField(
                controller: _factorController,
                label: 'معامل التحويل (عدد الوحدات الأساسية)',
                hint: 'مثال: 12',
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                validator: (String? value) {
                  final String trimmed = value?.trim() ?? '';
                  if (trimmed.isEmpty) return 'الرجاء إدخال معامل التحويل';
                  final double? parsed = double.tryParse(trimmed);
                  if (parsed == null) return 'الرجاء إدخال رقم صحيح';
                  if (parsed <= 0) return 'يجب أن يكون المعامل أكبر من صفر';
                  return null;
                },
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        AppButton(
          label: 'إلغاء',
          variant: AppButtonVariant.text,
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppButton(label: 'إضافة', onPressed: _submit),
      ],
    );
  }
}
