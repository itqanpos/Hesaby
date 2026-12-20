// lib/features/products/presentation/widgets/product_units_editor.dart

import 'package:flutter/material.dart';

import '../../../../core/utils/formatters.dart';
import '../../domain/entities/product_unit.dart';
import '../../domain/entities/unit.dart';
import '../../../../app/theme/app_colors.dart';

/// A unit row the product form is holding before the single save.
///
/// A draft with a [persisted] row already exists in the database; a draft
/// without one is waiting for the save to create it. The form keeps one list
/// so the table, the preview and the save all read the same state.
@immutable
class ProductUnitDraft {
  const ProductUnitDraft({
    required this.unitId,
    required this.conversionFactor,
    this.sellingPrice,
    this.persisted,
  });

  final String unitId;
  final double conversionFactor;

  /// The unit's own price. `null` means "follow the product price times the
  /// factor", which is what the POS falls back to.
  final double? sellingPrice;

  final ProductUnit? persisted;

  bool get isPersisted => persisted != null;

  ProductUnitDraft copyWith({
    double? conversionFactor,
    double? sellingPrice,
    bool clearSellingPrice = false,
    ProductUnit? persisted,
  }) {
    return ProductUnitDraft(
      unitId: unitId,
      conversionFactor: conversionFactor ?? this.conversionFactor,
      sellingPrice:
          clearSellingPrice ? null : (sellingPrice ?? this.sellingPrice),
      persisted: persisted ?? this.persisted,
    );
  }
}

/// Rules for a unit row, in one place so the inline row in the product form
/// and the quick-edit dialog validate the same way instead of growing a
/// second copy of the rule.
abstract final class UnitRowRules {
  static String? factor(String? value) {
    final String text = (value ?? '').trim();
    if (text.isEmpty) {
      return 'المعامل مطلوب';
    }
    final double? parsed = double.tryParse(text);
    if (parsed == null) {
      return 'أدخل رقمًا صحيحًا';
    }
    if (parsed <= 0) {
      return 'المعامل لازم يكون أكبر من صفر';
    }
    return null;
  }

  static String? price(String? value) {
    final String text = (value ?? '').trim();
    if (text.isEmpty) {
      return null;
    }
    final double? parsed = double.tryParse(text);
    if (parsed == null) {
      return 'أدخل رقمًا صحيحًا';
    }
    if (parsed < 0) {
      return 'السعر ما ينفعش يكون سالب';
    }
    return null;
  }

  /// What the POS shows for a unit: its own price when it has one, otherwise
  /// the product price times the factor. `null` when neither is known.
  static double? effectivePrice({
    required double? unitPrice,
    required double? productPrice,
    required double factor,
  }) {
    if (unitPrice != null) {
      return unitPrice;
    }
    if (productPrice == null) {
      return null;
    }
    return productPrice * factor;
  }

  /// Base unit first, then the smallest conversion upwards, so the ladder
  /// reads the same way on every product.
  static List<ProductUnitDraft> sorted(
    List<ProductUnitDraft> drafts,
    String? baseUnitId,
  ) {
    final List<ProductUnitDraft> copy = List<ProductUnitDraft>.of(drafts);
    copy.sort((ProductUnitDraft a, ProductUnitDraft b) {
      if (a.unitId == baseUnitId) {
        return -1;
      }
      if (b.unitId == baseUnitId) {
        return 1;
      }
      return a.conversionFactor.compareTo(b.conversionFactor);
    });
    return copy;
  }

  /// Arabic count for units: 1 وحدة، 2 وحدتين، 3–10 وحدات، 11+ وحدة.
  static String countLabel(int count) {
    final int n = count.abs();
    if (n == 2) {
      return 'وحدتين';
    }
    if (n >= 3 && n <= 10) {
      return 'وحدات';
    }
    return 'وحدة';
  }

  /// `4 وحدات` — the number with the word that agrees with it.
  static String countText(int count) => '$count ${countLabel(count)}';

  /// `1` for whole numbers, `1.5` when a factor carries decimals.
  static String factorLabel(double factor) {
    if (factor == factor.roundToDouble()) {
      return factor.toInt().toString();
    }
    return factor.toString();
  }
}

/// The "وحدات البيع" card: one table of units, one inline add row, and the
/// rule that explains the automatic price. Nothing here is saved on its own;
/// the product form saves the product and these rows together.
class ProductUnitsEditor extends StatefulWidget {
  const ProductUnitsEditor({
    super.key,
    required this.units,
    required this.baseUnitId,
    required this.productSellingPrice,
    required this.drafts,
    required this.enabled,
    required this.onAdd,
    required this.onEdit,
    required this.onRemove,
    this.errorText,
  });

  final List<Unit> units;
  final String? baseUnitId;
  final double? productSellingPrice;
  final List<ProductUnitDraft> drafts;
  final bool enabled;
  final void Function(String unitId, double factor, double? sellingPrice) onAdd;
  final void Function(int index) onEdit;
  final void Function(int index) onRemove;
  final String? errorText;

  @override
  State<ProductUnitsEditor> createState() => _ProductUnitsEditorState();
}

class _ProductUnitsEditorState extends State<ProductUnitsEditor> {
  final GlobalKey<FormState> _addFormKey = GlobalKey<FormState>();
  final TextEditingController _factorController = TextEditingController();
  final TextEditingController _priceController = TextEditingController();
  String? _unitId;

  @override
  void dispose() {
    _factorController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  String _unitName(String? unitId) {
    for (final Unit unit in widget.units) {
      if (unit.id == unitId) {
        return unit.name;
      }
    }
    return '—';
  }

  List<Unit> get _eligibleUnits {
    final Set<String> taken = <String>{
      if (widget.baseUnitId != null) widget.baseUnitId!,
      for (final ProductUnitDraft draft in widget.drafts) draft.unitId,
    };
    return <Unit>[
      for (final Unit unit in widget.units)
        if (!taken.contains(unit.id)) unit,
    ];
  }

  void _submitAdd() {
    final bool isValid = _addFormKey.currentState?.validate() ?? false;
    if (!isValid) {
      return;
    }
    final String? unitId = _unitId;
    if (unitId == null || unitId.isEmpty) {
      return;
    }
    final double factor = double.parse(_factorController.text.trim());
    final String priceText = _priceController.text.trim();
    final double? price = priceText.isEmpty ? null : double.tryParse(priceText);

    widget.onAdd(unitId, factor, price);
    _addFormKey.currentState?.reset();
    setState(() {
      _unitId = null;
      _factorController.clear();
      _priceController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final int totalRows =
        widget.drafts.length + (widget.baseUnitId == null ? 0 : 1);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.view_week_outlined, size: 18, color: scheme.primary),
                const SizedBox(width: AppSpacing.s6),
                Text(
                  'وحدات البيع',
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                Text(
                  UnitRowRules.countText(totalRows),
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s12),
            _headerRow(theme),
            const Divider(height: 12),
            if (widget.baseUnitId == null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.s10),
                child: Text(
                  'اختار الوحدة الأساسية فوق الأول عشان الجدول يبدأ منها.',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              )
            else
              _baseRow(theme),
            for (int index = 0; index < widget.drafts.length; index++)
              _draftRow(theme, index),
            const SizedBox(height: AppSpacing.s10),
            _inlineAddRow(theme),
            const SizedBox(height: AppSpacing.s10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(
                  Icons.info_outline,
                  size: 14,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpacing.s6),
                Expanded(
                  child: Text(
                    'لو سعر الوحدة فاضي، السعر بيتحسب تلقائي = سعر الصنف × '
                    'المعامل. الوحدات بتتحفظ مع الصنف في نفس الحفظ، والوحدة '
                    'الأساسية بتتحدد من فوق ومينفعش تتكرر في الجدول.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: AppFontSize.f11,
                      height: 1.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            if (widget.errorText != null) ...<Widget>[
              const SizedBox(height: AppSpacing.s10),
              Row(
                children: <Widget>[
                  Icon(Icons.error_outline, size: 16, color: scheme.error),
                  const SizedBox(width: AppSpacing.s6),
                  Expanded(
                    child: Text(
                      widget.errorText!,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: scheme.error),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _headerRow(ThemeData theme) {
    final TextStyle? style = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      fontWeight: FontWeight.w600,
    );
    // نفس نسب صف الإضافة، وعناوين في سطر واحد: «الوحدة» كانت بتتكسّر على
    // الموبايل لسطرين لأن العمود الضيق أقل من عرض الكلمة.
    return Row(
      children: <Widget>[
        Expanded(
          flex: 4,
          child: Text(
            'الوحدة',
            style: style,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        SizedBox(
          width: 64,
          child: Text(
            'المعامل',
            style: style,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
          ),
        ),
        SizedBox(
          width: 116,
          child: Text(
            'سعر البيع',
            style: style,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.left,
          ),
        ),
        const SizedBox(width: 64),
      ],
    );
  }

  Widget _baseRow(ThemeData theme) {
    final ColorScheme scheme = theme.colorScheme;
    final String? price = widget.productSellingPrice == null
        ? null
        : AppFormatters.money(widget.productSellingPrice!);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s6),
      child: Row(
        children: <Widget>[
          Expanded(
            flex: 4,
            child: Row(
              children: <Widget>[
                Flexible(
                  child: Text(
                    _unitName(widget.baseUnitId),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: AppSpacing.s6),
                _Badge(
                  label: 'أساسية',
                  background: const Color(0xFFFEF4E8),
                  foreground: const Color(0xFFB45309),
                ),
              ],
            ),
          ),
          const SizedBox(
            width: 64,
            child: Text('1', textAlign: TextAlign.center),
          ),
          SizedBox(
            width: 128,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                price ?? '—',
                maxLines: 1,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ),
          SizedBox(
            width: 64,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                Tooltip(
                  message: 'سعر الوحدة الأساسية مربوط بسعر الصنف',
                  child: Icon(
                    Icons.lock_outline,
                    size: 16,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _draftRow(ThemeData theme, int index) {
    final ColorScheme scheme = theme.colorScheme;
    final ProductUnitDraft draft = widget.drafts[index];
    final bool autoPrice = draft.sellingPrice == null;
    final double? effective = UnitRowRules.effectivePrice(
      unitPrice: draft.sellingPrice,
      productPrice: widget.productSellingPrice,
      factor: draft.conversionFactor,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s6),
      child: Row(
        children: <Widget>[
          Expanded(
            flex: 4,
            child: Text(
              _unitName(draft.unitId),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          SizedBox(
            width: 64,
            child: Text(
              UnitRowRules.factorLabel(draft.conversionFactor),
              textAlign: TextAlign.center,
            ),
          ),
          SizedBox(
            width: 128,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                effective == null ? '—' : AppFormatters.money(effective),
                maxLines: 1,
                style: TextStyle(
                  fontWeight: autoPrice ? FontWeight.w400 : FontWeight.w600,
                  color: autoPrice ? scheme.onSurfaceVariant : null,
                ),
              ),
            ),
          ),
          SizedBox(
            width: 68,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                _RowAction(
                  icon: Icons.edit_outlined,
                  tooltip: 'تعديل',
                  onTap: widget.enabled ? () => widget.onEdit(index) : null,
                ),
                const SizedBox(width: AppSpacing.s4),
                _RowAction(
                  icon: Icons.delete_outline,
                  tooltip: 'حذف',
                  onTap: widget.enabled ? () => widget.onRemove(index) : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _inlineAddRow(ThemeData theme) {
    final ColorScheme scheme = theme.colorScheme;
    final List<Unit> eligible = _eligibleUnits;
    final bool canAdd = widget.enabled && eligible.isNotEmpty;

    // على الموبايل (٣٩٠) الصف الضيق بيفيض: ٩٢ + ١١٦ + ٦٤ + المسافات
    // بيسيبوا أقل من المساحة اللي الـdropdown محتاجها. بنضغط مقاسات الحقول
    // على العرض الضيق بدل ما نلمس الشكل على الديسكتوب.
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool narrow = constraints.maxWidth < 380;
        final double factorWidth = narrow ? 76 : 92;
        final double priceWidth = narrow ? 96 : 116;
        final double buttonWidth = narrow ? 52 : 64;
        final double gap = narrow ? 6 : 8;

        return Form(
          key: _addFormKey,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
          Expanded(
            flex: 4,
            child: DropdownButtonFormField<String>(
              initialValue: _unitId,
              isExpanded: true,
              decoration: const InputDecoration(
                hintText: 'الوحدة',
                isDense: true,
                border: OutlineInputBorder(),
                contentPadding:
                    EdgeInsets.symmetric(horizontal: AppSpacing.s10, vertical: AppSpacing.s12),
              ),
              items: <DropdownMenuItem<String>>[
                for (final Unit unit in eligible)
                  DropdownMenuItem<String>(
                    value: unit.id,
                    child: Text(unit.name),
                  ),
              ],
              onChanged: canAdd
                  ? (String? value) => setState(() => _unitId = value)
                  : null,
              validator: (String? value) {
                if (value == null || value.isEmpty) {
                  return 'اختار الوحدة';
                }
                return null;
              },
            ),
          ),
          SizedBox(width: gap),
          SizedBox(
            width: factorWidth,
            child: TextFormField(
              controller: _factorController,
              enabled: canAdd,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              textAlign: TextAlign.center,
              decoration: const InputDecoration(
                hintText: 'معامل',
                isDense: true,
                border: OutlineInputBorder(),
                contentPadding:
                    EdgeInsets.symmetric(horizontal: AppSpacing.s8, vertical: AppSpacing.s12),
              ),
              validator: UnitRowRules.factor,
            ),
          ),
          SizedBox(width: gap),
          SizedBox(
            width: priceWidth,
            child: TextFormField(
              controller: _priceController,
              enabled: canAdd,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                hintText: 'اختياري',
                isDense: true,
                border: OutlineInputBorder(),
                contentPadding:
                    EdgeInsets.symmetric(horizontal: AppSpacing.s8, vertical: AppSpacing.s12),
              ),
              validator: UnitRowRules.price,
            ),
          ),
          SizedBox(width: gap),
          SizedBox(
            width: buttonWidth,
            height: 48,
            child: FilledButton(
              style: FilledButton.styleFrom(
                padding: EdgeInsets.zero,
                backgroundColor: scheme.primary,
                foregroundColor: scheme.onPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: canAdd ? _submitAdd : null,
              child: const Icon(Icons.add, size: 20),
            ),
          ),
            ],
          ),
        );
      },
    );
  }
}

/// "كده هيظهر في نقطة البيع" — the same ladder the cashier will see, built
/// from the rows above so the form cannot promise a price the POS will not
/// show.
class ProductUnitsPreview extends StatelessWidget {
  const ProductUnitsPreview({
    super.key,
    required this.units,
    required this.baseUnitId,
    required this.productSellingPrice,
    required this.drafts,
  });

  final List<Unit> units;
  final String? baseUnitId;
  final double? productSellingPrice;
  final List<ProductUnitDraft> drafts;

  String _unitName(String? unitId) {
    for (final Unit unit in units) {
      if (unit.id == unitId) {
        return unit.name;
      }
    }
    return '—';
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final List<Widget> rows = <Widget>[
      if (baseUnitId != null)
        _row(
          theme,
          label: _unitName(baseUnitId),
          caption: null,
          price: productSellingPrice == null
              ? null
              : AppFormatters.money(productSellingPrice!),
        ),
      for (final ProductUnitDraft draft in drafts)
        _row(
          theme,
          label: _unitName(draft.unitId),
          caption: '× ${UnitRowRules.factorLabel(draft.conversionFactor)} '
              '${_unitName(baseUnitId)}',
          price: () {
            final double? effective = UnitRowRules.effectivePrice(
              unitPrice: draft.sellingPrice,
              productPrice: productSellingPrice,
              factor: draft.conversionFactor,
            );
            return effective == null ? null : AppFormatters.money(effective);
          }(),
        ),
    ];

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  Icons.storefront_outlined,
                  size: 18,
                  color: scheme.primary,
                ),
                const SizedBox(width: AppSpacing.s6),
                Text(
                  'كده هيظهر في نقطة البيع',
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s10),
            if (rows.isEmpty)
              Text(
                'لسه مفيش وحدات — ضيف وحدة أو اختار الوحدة الأساسية.',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              )
            else
              for (final Widget row in rows) row,
          ],
        ),
      ),
    );
  }

  Widget _row(
    ThemeData theme, {
    required String label,
    required String? caption,
    required String? price,
  }) {
    final ColorScheme scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                if (caption != null)
                  Text(
                    caption,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: AppFontSize.f11,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.s8),
          Text(
            price ?? '—',
            textAlign: TextAlign.left,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: scheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8, vertical: AppSpacing.s2),
        child: Text(
          label,
          style: TextStyle(
            fontSize: AppFontSize.f11,
            fontWeight: FontWeight.w700,
            color: foreground,
          ),
        ),
      ),
    );
  }
}

/// A 28x28 row action. A plain IconButton carries its own 48px tap target,
/// which is wider than the actions column, so the row draws its own.
class _RowAction extends StatelessWidget {
  const _RowAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: InkResponse(
        onTap: onTap,
        radius: 16,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s4),
          child: Icon(
            icon,
            size: 16,
            color: onTap == null
                ? scheme.onSurfaceVariant.withValues(alpha: 0.4)
                : scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
