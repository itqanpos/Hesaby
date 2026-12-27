// lib/features/pos/presentation/widgets/pos_mixed_carton_sheet.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/domain/entities/product_unit.dart';
import '../../../products/domain/entities/unit.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../../products/presentation/providers/unit_providers.dart';
import '../../domain/entities/pos_cart_line.dart';
import '../state/pos_providers.dart';

/// يفتح شاشة مكوّنات «الكرتونة المشكّلة» بدل شاشة الوحدات.
///
/// الكاشير بيختار الأصناف والكميات للعميل ده، والكرتونة بتقع في السلة كسطر
/// واحد بسعر واحد. بيرجع `true` لو اتضاف سطر.
Future<bool?> showPosMixedCartonSheet({
  required BuildContext context,
  required Product product,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.transparent,
    builder: (BuildContext sheetContext) => _PosMixedCartonSheet(
      product: product,
    ),
  );
}

class _PosMixedCartonSheet extends ConsumerStatefulWidget {
  const _PosMixedCartonSheet({required this.product});

  final Product product;

  @override
  ConsumerState<_PosMixedCartonSheet> createState() =>
      _PosMixedCartonSheetState();
}

class _PosMixedCartonSheetState extends ConsumerState<_PosMixedCartonSheet> {
  final Map<String, double> _quantities = <String, double>{};
  late final TextEditingController _priceController;

  @override
  void initState() {
    super.initState();
    _priceController = TextEditingController(
      text: widget.product.sellingPrice.toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _priceController.dispose();
    super.dispose();
  }

  double get _price => double.tryParse(_priceController.text.trim()) ?? 0;

  /// مجموع القطع المختارة.
  int get _pieces =>
      _quantities.values.fold<double>(0, (double s, double q) => s + q).round();

  /// السعة المحددة على الصنف (0 = بلا حد).
  int get _capacity => widget.product.cartonCapacity;

  void _bump(Product product, double delta) {
    // مفيش زيادة عن السعة: الكرتونة 6 قطع معناها 6 بالظبط، مش 7.
    if (delta > 0 && _capacity > 0 && _pieces >= _capacity) {
      return;
    }
    final double next = (_quantities[product.id] ?? 0) + delta;
    setState(() {
      if (next <= 0) {
        _quantities.remove(product.id);
      } else {
        _quantities[product.id] = next;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<Product>> productsAsync =
        ref.watch(productsProvider);
    final Map<String, String> allowedUnits =
        ref.watch(productAllowedComponentsProvider(widget.product.id))
                .valueOrNull ??
            const <String, String>{};
    final List<Product> products = (productsAsync.valueOrNull ??
            const <Product>[])
        .where((Product p) => !p.isMixedCarton && p.isActive)
        // قائمة الأصناف المسموحة بتحكم الشيت: أي صنف برّاها مش بيتعرض أصلًا.
        .where((Product p) =>
            allowedUnits.isEmpty || allowedUnits.containsKey(p.id))
        .toList();

    final double componentsCost = _quantities.entries.fold<double>(
      0,
      (double sum, MapEntry<String, double> e) {
        final Product? p = products
            .where((Product x) => x.id == e.key)
            .firstOrNull;
        return sum + ((p?.costPrice ?? 0) * e.value);
      },
    );
    final double componentsPrice = _quantities.entries.fold<double>(
      0,
      (double sum, MapEntry<String, double> e) {
        final Product? p = products
            .where((Product x) => x.id == e.key)
            .firstOrNull;
        return sum + ((p?.sellingPrice ?? 0) * e.value);
      },
    );
    final int pieces = _pieces;
    final bool capacityOk = _capacity == 0 || pieces == _capacity;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.92,
      maxChildSize: 0.96,
      minChildSize: 0.6,
      builder: (BuildContext context, ScrollController controller) {
        return Container(
          decoration: const BoxDecoration(
            color: AppColors.lightSurface,
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(AppSpacing.s16),
            ),
          ),
          child: Column(
            children: <Widget>[
              const SizedBox(height: AppSpacing.s10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.posFieldBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppSpacing.s14, AppSpacing.s12, AppSpacing.s14, 0),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        widget.product.name,
                        style: const TextStyle(
                          fontSize: AppFontSize.f15,
                          fontWeight: FontWeight.bold,
                          color: AppColors.navy,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      icon: const Icon(Icons.close, size: 20),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.s14),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    widget.product.cartonCapacity > 0
                        ? 'اختار ${widget.product.cartonCapacity} قطع من الأصناف المسموحة — المخزون بيتخصم منها.'
                        : 'اختار مكوّنات الكرتونة للعميل ده — المخزون بيتخصم من الأصناف دي.',
                    style: const TextStyle(
                        fontSize: AppFontSize.f11, color: AppColors.mutedSlate),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.s6),
              Expanded(
                child: productsAsync.isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : ListView.builder(
                        controller: controller,
                        itemCount: products.length,
                        itemBuilder: (BuildContext context, int index) {
                          final Product product = products[index];
                          final double qty = _quantities[product.id] ?? 0;
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.s14,
                              vertical: AppSpacing.s8,
                            ),
                            decoration: const BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                    color: AppColors.posFieldBorder),
                              ),
                            ),
                            child: Row(
                              children: <Widget>[
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(product.name,
                                          style: const TextStyle(fontSize: AppFontSize.f13)),
                                      Text(
                                        <String>[
                                          AppFormatters.money(
                                              product.sellingPrice),
                                          if (_unitName(_unitOf(product))
                                              .isNotEmpty)
                                            _unitName(_unitOf(product)),
                                        ].join(' · '),
                                        style: const TextStyle(
                                          fontSize: AppFontSize.f11,
                                          color: AppColors.mutedSlate,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (qty == 0)
                                  _QtyButton(
                                    icon: Icons.add,
                                    filled: true,
                                    onTap: () => _bump(product, 1),
                                  )
                                else
                                  Row(
                                    children: <Widget>[
                                      _QtyButton(
                                        icon: Icons.remove,
                                        onTap: () => _bump(product, -1),
                                      ),
                                      SizedBox(
                                        width: 30,
                                        child: Text(
                                          AppFormatters.quantity(qty),
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            fontSize: AppFontSize.f13,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      _QtyButton(
                                        icon: Icons.add,
                                        filled: true,
                                        onTap: () => _bump(product, 1),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              Container(
                decoration: const BoxDecoration(
                  color: AppColors.lightSurface,
                  border: Border(
                    top: BorderSide(color: AppColors.posFieldBorder),
                  ),
                ),
                padding: const EdgeInsets.all(AppSpacing.s14),
                child: Column(
                  children: <Widget>[
                    _TotalRow(
                      label: 'عدد الأصناف',
                      value: '${_quantities.length}',
                    ),
                    _TotalRow(
                      label: 'إجمالي القطع',
                      value: _capacity > 0 ? '$pieces من $_capacity' : '$pieces',
                    ),
                    _TotalRow(
                      label: 'تكلفة المكوّنات',
                      value: AppFormatters.money(componentsCost),
                    ),
                    _TotalRow(
                      label: 'مجموع أسعارها',
                      value: AppFormatters.money(componentsPrice),
                    ),
                    const SizedBox(height: AppSpacing.s6),
                    Row(
                      children: <Widget>[
                        const Expanded(
                          child: Text(
                            'سعر الكرتونة',
                            style: TextStyle(
                                fontSize: AppFontSize.f13, fontWeight: FontWeight.bold),
                          ),
                        ),
                        SizedBox(
                          width: 120,
                          child: TextField(
                            controller: _priceController,
                            textAlign: TextAlign.center,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                            style: const TextStyle(
                                fontSize: AppFontSize.f14, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.s8),
                    SizedBox(
                      width: double.infinity,
                      child: AppButton(
                        label: capacityOk
                            ? '${L10n.current.addToCart} — ${AppFormatters.money(_price)}'
                            : 'ناقص ${_capacity - pieces} ${_capacity - pieces == 1 ? 'قطعة' : 'قطع'}',
                        onPressed: _quantities.isEmpty || !capacityOk
                            ? null
                            : () => _addToCart(products),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// الوحدة المختارة للصنف وقت بناء الكرتونة (وإلا وحدته الافتراضية).
  String _unitOf(Product product) {
    final Map<String, String> allowedUnits =
        ref.read(productAllowedComponentsProvider(widget.product.id)).valueOrNull ??
            const <String, String>{};
    final String chosen = allowedUnits[product.id] ?? '';
    return chosen.isEmpty ? product.defaultUnitId : chosen;
  }

  String _unitName(String unitId) {
    final List<Unit> units = ref.read(unitsProvider).valueOrNull ?? const <Unit>[];
    for (final Unit unit in units) {
      if (unit.id == unitId) return unit.name;
    }
    return '';
  }

  /// معامل التحويل للوحدة المختارة — نفس اللي القاعدة بتحسبه وقت الحفظ.
  ///
  /// القاعدة بتحسبه من (الصنف، الوحدة) وقت الحفظ، والرقم هنا للعرض وحساب
  /// المخزون في السلة، فلازم يتقري فعليًا مش يقع على 1.
  Future<double> _factorOf(Product product, String unitId) async {
    if (unitId == product.defaultUnitId) return 1;
    try {
      final List<ProductUnit> rows =
          await ref.read(productUnitsProvider(product.id).future);
      for (final ProductUnit row in rows) {
        if (row.unitId == unitId) return row.conversionFactor;
      }
    } on Object {
      // مش حرج: القاعدة بتحسب المعامل بنفسها وقت الحفظ.
    }
    return 1;
  }

  Future<void> _addToCart(List<Product> products) async {
    final List<PosCartComponent> components = <PosCartComponent>[];
    for (final MapEntry<String, double> entry in _quantities.entries) {
      final Product? product =
          products.where((Product p) => p.id == entry.key).firstOrNull;
      if (product == null) continue;
      final String unitId = _unitOf(product);
      components.add(
        PosCartComponent(
          productId: product.id,
          productName: product.name,
          unitId: unitId,
          unitName: _unitName(unitId),
          conversionFactor: await _factorOf(product, unitId),
          quantity: entry.value,
          unitPrice: product.sellingPrice,
          unitCost: product.costPrice,
        ),
      );
    }

    final bool added = ref.read(posCartProvider.notifier).addLine(
          productId: widget.product.id,
          productName: widget.product.name,
          unitId: widget.product.defaultUnitId,
          unitName: '',
          conversionFactor: 1,
          quantity: 1,
          unitPrice: _price,
          components: components,
        );

    if (!mounted) return;
    Navigator.of(context).pop(added);
  }
}

class _QtyButton extends StatelessWidget {
  const _QtyButton({
    required this.icon,
    required this.onTap,
    this.filled = false,
  });

  final IconData icon;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: filled ? AppColors.tealAction : AppColors.lightSurface,
          border: Border.all(
            color: filled ? AppColors.tealAction : AppColors.posFieldBorder,
          ),
          borderRadius: BorderRadius.circular(AppSpacing.s6),
        ),
        child: Icon(
          icon,
          size: 16,
          color: filled ? AppColors.lightSurface : AppColors.navy,
        ),
      ),
    );
  }
}

class _TotalRow extends StatelessWidget {
  const _TotalRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s2),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(label,
                style:
                    const TextStyle(fontSize: AppFontSize.f12, color: AppColors.mutedSlate)),
          ),
          Text(value,
              style: const TextStyle(
                  fontSize: AppFontSize.f12_5, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
