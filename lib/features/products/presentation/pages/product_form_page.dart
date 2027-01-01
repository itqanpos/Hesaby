// lib/features/products/presentation/pages/product_form_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/validators.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../pos/domain/services/barcode_scanner_service.dart';
import '../../../pos/presentation/services/mobile_scanner_service.dart';
import '../../domain/entities/category.dart';
import '../../domain/entities/product.dart';
import '../../domain/entities/product_unit.dart';
import '../../domain/entities/unit.dart';
import '../../domain/repositories/product_repository.dart';
import '../providers/category_providers.dart';
import '../providers/product_providers.dart';
import '../widgets/carton_allowed_products_dialog.dart';
import '../widgets/product_units_editor.dart';
import '../providers/unit_providers.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../../shared/widgets/app_feedback.dart';

/// Opens the product create / edit **page** (full-screen, not a dialog).
Future<bool?> showProductFormDialog({
  required BuildContext context,
  Product? existing,
  String? initialBarcode,
  ValueChanged<Product>? onSaved,
}) {
  return Navigator.of(context).push<bool>(
    MaterialPageRoute<bool>(
      builder: (BuildContext _) => ProductFormPage(
        existing: existing,
        initialBarcode: initialBarcode,
        onSaved: onSaved,
      ),
    ),
  );
}

/// Full-page create / edit form for a product.
class ProductFormPage extends ConsumerStatefulWidget {
  const ProductFormPage({
    super.key,
    this.existing,
    this.initialBarcode,
    this.onSaved,
    this.initialName,
    this.initialCostPrice,
    this.initialSellingPrice,
    this.initialUnitId,
  });

  final Product? existing;
  final String? initialBarcode;
  final ValueChanged<Product>? onSaved;

  /// تعبئة مبدئية لصنف **جديد** (مش للتعديل): بتيجي من مسودة قراءة فاتورة
  /// الشراء، عشان الكاشير مايكتبش الاسم والسعر تاني.
  final String? initialName;
  final double? initialCostPrice;
  final double? initialSellingPrice;
  final String? initialUnitId;

  @override
  ConsumerState<ProductFormPage> createState() => _ProductFormPageState();
}

class _ProductFormPageState extends ConsumerState<ProductFormPage> {
  /// Reuses the same scanner that powers POS — already tuned for speed
  /// (`scanWindow`, `autoZoom`, `unrestricted` detection).
  static const BarcodeScannerService _scanner = MobileScannerServiceImpl();

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  /// نوع الصنف: كرتونة مشكّلة بتتباع بسعر واحد ومكوّناتها بتتخصم من مخزونها.
  bool _isMixedCarton = false;

  /// كام قطعة الكرتونة بتاخد بالظبط (0 = بلا حد).
  late final TextEditingController _cartonCapacityController;

  /// الأصناف المسموحة في الكرتونة: معرّف الصنف → الوحدة المختارة له.
  Map<String, String> _allowedUnits = <String, String>{};

  late final TextEditingController _nameController;
  late final TextEditingController _skuController;
  late final TextEditingController _barcodeController;
  late final TextEditingController _sellingPriceController;
  late final TextEditingController _costPriceController;
  late final TextEditingController _minSellingPriceController;
  late final TextEditingController _minStockController;
  late final TextEditingController _taxRateController;
  late final TextEditingController _descriptionController;

  String? _categoryId;
  String? _defaultUnitId;
  bool _isActive = true;

  /// The unit rows the form is holding. For a new product they are all new;
  /// for an existing one they start from the saved rows and are diffed at
  /// save time, so the product and its units are edited in one place.
  List<ProductUnitDraft> _unitDrafts = <ProductUnitDraft>[];
  List<ProductUnit> _originalUnits = const <ProductUnit>[];
  bool _unitsSeeded = false;
  String? _unitError;

  /// Set when the product row was created but its units could not all be
  /// written. The next save must update that product instead of creating a
  /// second one.
  Product? _savedProduct;

  bool _isSubmitting = false;
  bool _showOptional = false;
  bool _anySaved = false;
  ProductFailureType? _failureType;

  Product? get _currentProduct => widget.existing ?? _savedProduct;

  bool get _isEditing => _currentProduct != null;

  @override
  void initState() {
    super.initState();
    final Product? existing = widget.existing;
    _isMixedCarton = existing?.isMixedCarton ?? false;
    if (existing != null && existing.isMixedCarton) {
      Future<void>.microtask(() async {
        try {
          final List<Map<String, dynamic>> rows = await ref
              .read(productRepositoryProvider)
              .listProductComponents(existing.id);
          if (!mounted) return;
          setState(() {
            _allowedUnits = <String, String>{
              for (final Map<String, dynamic> row in rows)
                if (row['component_product_id'] is String)
                  row['component_product_id'] as String:
                      (row['unit_id'] as String?) ?? '',
            };
          });
        } on Object {
          // القايمة مش حرجة: لو ما تحمّلتش، الصيانة بتفتح فاضية.
        }
      });
    }

    _cartonCapacityController = TextEditingController(
      text: (existing?.cartonCapacity ?? 0) > 0
          ? existing!.cartonCapacity.toString()
          : '',
    );

    _nameController = TextEditingController(
      text: existing?.name ?? widget.initialName ?? '',
    );
    _skuController = TextEditingController(text: existing?.sku ?? '');
    _barcodeController = TextEditingController(
      text: existing?.barcode ?? widget.initialBarcode ?? '',
    );
    _sellingPriceController = TextEditingController(
      text: existing == null
          ? (widget.initialSellingPrice == null
              ? ''
              : _formatNumber(widget.initialSellingPrice!))
          : _formatNumber(existing.sellingPrice),
    );
    _costPriceController = TextEditingController(
      text: existing == null
          ? (widget.initialCostPrice == null
              ? ''
              : _formatNumber(widget.initialCostPrice!))
          : _formatNumber(existing.costPrice),
    );
    // الصنف الجديد بيبدأ بحد أدنى 5 (قرار محمد): التاجر يعدّله أو يمسحه.
    // الأصناف الموجودة بتظهر بقيمتها المحفوظة، ومفيش باك-فل عليها.
    _minStockController = TextEditingController(
      text: existing == null
          ? '5'
          : (existing.minStock == null
              ? ''
              : _formatNumber(existing.minStock!)),
    );
    _minSellingPriceController = TextEditingController(
      text: existing?.minSellingPrice == null
          ? ''
          : _formatNumber(existing!.minSellingPrice!),
    );
    _taxRateController = TextEditingController(
      text: existing?.taxRate == null ? '' : _formatNumber(existing!.taxRate!),
    );
    _descriptionController = TextEditingController(
      text: existing?.description ?? '',
    );

    _categoryId = existing?.categoryId;
    _defaultUnitId = existing?.defaultUnitId ?? widget.initialUnitId;
    _isActive = existing?.isActive ?? true;
    _showOptional = (existing?.description ?? '').isNotEmpty;

    _sellingPriceController.addListener(_onPriceChanged);
    _costPriceController.addListener(_onPriceChanged);
  }

  @override
  void dispose() {
    _cartonCapacityController.dispose();
    _sellingPriceController.removeListener(_onPriceChanged);
    _costPriceController.removeListener(_onPriceChanged);
    _nameController.dispose();
    _skuController.dispose();
    _barcodeController.dispose();
    _sellingPriceController.dispose();
    _costPriceController.dispose();
    _minSellingPriceController.dispose();
    _minStockController.dispose();
    _taxRateController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _onPriceChanged() {
    if (mounted) setState(() {});
  }

  // ---------------------------------------------------------------------------
  // Formatting helpers
  // ---------------------------------------------------------------------------

  static String _formatNumber(double value) {
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return value.toString();
  }

  static String? _emptyToNull(String value) {
    final String trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  double? _parseDouble(String value) => double.tryParse(value.trim());

  // ---------------------------------------------------------------------------
  // Margin computation
  // ---------------------------------------------------------------------------

  ({double profit, double? marginPercent})? _computeMargin() {
    final double? selling = _parseDouble(_sellingPriceController.text);
    final double? cost = _parseDouble(_costPriceController.text);
    if (selling == null || cost == null) return null;
    if (selling < 0 || cost < 0) return null;

    final double profit = selling - cost;
    final double? percent = selling > 0 ? (profit / selling) * 100 : null;
    return (profit: profit, marginPercent: percent);
  }

  // ---------------------------------------------------------------------------
  // Barcode scanner
  // ---------------------------------------------------------------------------

  /// Opens the tuned barcode scanner and writes the result into the
  /// barcode field.
  ///
  /// Uses the same service as the POS so the scanning experience is
  /// identical across the app.
  Future<void> _openBarcodeScanner() async {
    FocusScope.of(context).unfocus();

    if (!_scanner.isSupported) {
      _showScannerUnsupportedMessage();
      return;
    }

    final String? scanned = await _scanner.scan(context);
    if (!mounted) return;
    if (scanned == null || scanned.trim().isEmpty) return;

    final String value = scanned.trim();
    _barcodeController.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );

    showAppMessage(context, 'تم مسح الباركود: $value');
  }

  void _showScannerUnsupportedMessage() {
    showAppMessage(context, 'المسح بالكاميرا غير مدعوم على هذا الجهاز. '
            'استخدم قارئ باركود خارجي أو اكتب الرقم يدويًا.');
  }

  // ---------------------------------------------------------------------------
  // Toggle active
  // ---------------------------------------------------------------------------

  void _toggleActive() {
    setState(() => _isActive = !_isActive);
  }

  // ---------------------------------------------------------------------------
  // Submit
  // ---------------------------------------------------------------------------

  String _productNameOf(String id) {
    final List<Product>? products = ref.read(productsProvider).valueOrNull;
    for (final Product product in products ?? const <Product>[]) {
      if (product.id == id) return product.name;
    }
    return id;
  }

  /// اسم الوحدة من قايمة الوحدات.
  String _unitNameOf(String unitId) {
    final List<Unit> units = ref.read(unitsProvider).valueOrNull ?? const <Unit>[];
    for (final Unit unit in units) {
      if (unit.id == unitId) return unit.name;
    }
    return '';
  }

  /// وحدات الصنف اللي يختار منها: وحدته الافتراضية الأول، وبعدها الباقي.
  Future<List<({String id, String name})>> _unitChoices(Product product) async {
    final List<({String id, String name})> choices = <({String id, String name})>[
      (id: product.defaultUnitId, name: _unitNameOf(product.defaultUnitId)),
    ];
    try {
      final List<ProductUnit> rows =
          await ref.read(productUnitsProvider(product.id).future);
      for (final ProductUnit row in rows) {
        if (row.unitId == product.defaultUnitId) continue;
        choices.add((id: row.unitId, name: _unitNameOf(row.unitId)));
      }
    } on Object {
      // وحدات الصنف مش حرجة: بنكمل بوحدته الافتراضية.
    }
    return choices;
  }

  /// اختيار الأصناف المسموحة ووحدة كل صنف.
  Future<void> _pickAllowedProducts() async {
    final List<Product> products = (ref.read(productsProvider).valueOrNull ??
            const <Product>[])
        .where((Product p) => !p.isMixedCarton && p.isActive)
        .toList();
    if (products.isEmpty) return;

    final Map<String, List<({String id, String name})>> choices =
        <String, List<({String id, String name})>>{};
    for (final Product product in products) {
      choices[product.id] = await _unitChoices(product);
    }
    if (!mounted) return;

    final Map<String, List<CartonUnitChoice>> unitChoices =
        <String, List<CartonUnitChoice>>{
      for (final Product product in products)
        product.id: <CartonUnitChoice>[
          for (final ({String id, String name}) choice in choices[product.id]!)
            (id: choice.id, name: choice.name),
        ],
    };
    final Map<String, String>? result = await showCartonAllowedProductsDialog(
      context: context,
      products: products,
      unitChoices: unitChoices,
      initial: _allowedUnits,
    );

    if (result == null || !mounted) return;
    setState(() => _allowedUnits = result);
  }

  /// وحدة الصنف المسموح — بنستخدم وحدته الافتراضية.
  String _unitOf(String productId) {
    final List<Product>? products = ref.read(productsProvider).valueOrNull;
    for (final Product product in products ?? const <Product>[]) {
      if (product.id == productId) return product.defaultUnitId;
    }
    return _defaultUnitId ?? '';
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();

    if (_failureType != null) {
      setState(() => _failureType = null);
    }

    final bool isValid = _formKey.currentState?.validate() ?? false;
    if (!isValid) return;

    final String? unitId = _defaultUnitId;
    if (unitId == null || unitId.isEmpty) {
      setState(() => _failureType = ProductFailureType.unitNotFound);
      return;
    }

    final double? sellingPrice = _parseDouble(_sellingPriceController.text);
    final double? costPrice = _parseDouble(_costPriceController.text);
    if (sellingPrice == null || costPrice == null) {
      setState(() => _failureType = ProductFailureType.invalidResponse);
      return;
    }

    final double? minSellingPrice =
        _emptyToNull(_minSellingPriceController.text) == null
            ? null
            : _parseDouble(_minSellingPriceController.text);
    final double? taxRate = _emptyToNull(_taxRateController.text) == null
        ? null
        : _parseDouble(_taxRateController.text);
    final double? minStock = _emptyToNull(_minStockController.text) == null
        ? null
        : _parseDouble(_minStockController.text);

    setState(() => _isSubmitting = true);

    final ProductsNotifier notifier = ref.read(productsProvider.notifier);
    final String name = _nameController.text.trim();
    final String? sku = _emptyToNull(_skuController.text);
    final String? barcode = _emptyToNull(_barcodeController.text);
    final String? description = _emptyToNull(_descriptionController.text);

    try {
      final Product? current = _currentProduct;
      final Product saved;
      if (current == null) {
        saved = await notifier.createProduct(
          productType: _isMixedCarton ? 'mixed_carton' : 'standard',
          cartonCapacity: _isMixedCarton
              ? (int.tryParse(_cartonCapacityController.text.trim()) ?? 0)
              : 0,
          name: name,
          defaultUnitId: unitId,
          costPrice: costPrice,
          sellingPrice: sellingPrice,
          categoryId: _categoryId,
          sku: sku,
          barcode: barcode,
          description: description,
          minSellingPrice: minSellingPrice,
          taxRate: taxRate,
          minStock: minStock,
        );
      } else {
        saved = await notifier.updateProduct(
          productType: _isMixedCarton ? 'mixed_carton' : 'standard',
          cartonCapacity: _isMixedCarton
              ? (int.tryParse(_cartonCapacityController.text.trim()) ?? 0)
              : 0,
          productId: current.id,
          name: name,
          defaultUnitId: unitId,
          categoryId: _categoryId,
          clearCategory: _categoryId == null,
          sku: sku,
          clearSku: sku == null,
          barcode: barcode,
          clearBarcode: barcode == null,
          description: description,
          clearDescription: description == null,
          costPrice: costPrice,
          sellingPrice: sellingPrice,
          minSellingPrice: minSellingPrice,
          clearMinSellingPrice: minSellingPrice == null,
          taxRate: taxRate,
          clearTaxRate: taxRate == null,
          minStock: minStock,
          clearMinStock: minStock == null,
          isActive: _isActive,
        );
      }

      // الأصناف المسموحة بتتحفظ بعد الصنف نفسه (الصنف لازم يكون موجود).
      if (_isMixedCarton && _allowedUnits.isNotEmpty) {
        await ref.read(productRepositoryProvider).replaceProductComponents(
              companyId: saved.companyId,
              productId: saved.id,
              rows: <Map<String, dynamic>>[
                for (final MapEntry<String, String> entry in _allowedUnits.entries)
                  <String, dynamic>{
                    'component_product_id': entry.key,
                    'unit_id': entry.value.isEmpty
                        ? _unitOf(entry.key)
                        : entry.value,
                    'quantity': 1,
                  },
              ],
            );
      }

      widget.onSaved?.call(saved);
      _anySaved = true;

      final String? unitSyncError = await _syncUnits(saved);
      if (unitSyncError != null) {
        if (!mounted) return;
        setState(() {
          _isSubmitting = false;
          _unitError = unitSyncError;
          _savedProduct = saved;
          // Keep the drafts the cashier is looking at; the saved rows are
          // already reflected by the ones that went through.
          _unitsSeeded = true;
        });
        return;
      }

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ProductException catch (error) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _failureType = error.type;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _failureType = ProductFailureType.unknown;
      });
    }
  }

  void _handleClose() {
    Navigator.of(context).pop(_anySaved);
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final AsyncValue<List<ProductCategory>> categoriesAsync =
        ref.watch(categoriesProvider);
    final AsyncValue<List<Unit>> unitsAsync = ref.watch(unitsProvider);
    final ProductFailureType? failure = _failureType;

    return AppShell(
      includeNavigation: false,
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'رجوع',
          icon: const Icon(Icons.arrow_back),
          onPressed: _isSubmitting ? null : _handleClose,
        ),
        title: Text(_isEditing ? 'تعديل منتج' : 'إضافة منتج'),
        actions: <Widget>[
          IconButton(
            tooltip: 'حفظ',
            icon: _isSubmitting
                ? const SizedBox(
                    width: AppSpacing.s18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check),
            onPressed: _isSubmitting ? null : _submit,
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final bool wide = constraints.maxWidth >= 900;
            final List<Widget> mainColumn = <Widget>[
              const _SectionHeader(
                title: 'المعلومات الأساسية',
                icon: Icons.info_outline,
              ),
              const SizedBox(height: AppSpacing.s10),
              AppTextField(
                controller: _nameController,
                label: 'اسم المنتج *',
                hint: 'مثال: بيبسي 1 لتر',
                enabled: !_isSubmitting,
                autofocus: !_isEditing,
                textInputAction: TextInputAction.next,
                validator: (String? value) =>
                    _validateRequired(value, 'اسم المنتج'),
              ),
              const SizedBox(height: AppSpacing.s12),
              _ResponsiveRow(
                left: categoriesAsync.when(
                  data: _buildCategoryField,
                  loading: () => const Padding(
                    padding: EdgeInsets.symmetric(vertical: AppSpacing.s12),
                    child: LinearProgressIndicator(),
                  ),
                  error: (Object _, StackTrace __) =>
                      _buildLookupError('الفئات'),
                ),
                right: unitsAsync.when(
                  data: _buildUnitField,
                  loading: () => const Padding(
                    padding: EdgeInsets.symmetric(vertical: AppSpacing.s12),
                    child: LinearProgressIndicator(),
                  ),
                  error: (Object _, StackTrace __) =>
                      _buildLookupError('الوحدات'),
                ),
              ),
              const SizedBox(height: AppSpacing.s12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s12,
                  vertical: AppSpacing.s4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.posFieldFill,
                  borderRadius: BorderRadius.circular(AppSpacing.s8),
                  border: Border.all(color: AppColors.posFieldBorder),
                ),
                child: Row(
                  children: <Widget>[
                    const Icon(Icons.layers_outlined,
                        size: 18, color: AppColors.tealAction),
                    const SizedBox(width: AppSpacing.s8),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text('كرتونة مشكّلة',
                              style: TextStyle(
                                  fontSize: AppFontSize.f13, fontWeight: FontWeight.bold)),
                          Text(
                            'بتتباع بسعر واحد، ومخزونها بيتخصم من الأصناف اللي الكاشير بيختارها في البيع',
                            style: TextStyle(
                                fontSize: AppFontSize.f10_5, color: AppColors.mutedSlate),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: _isMixedCarton,
                      activeThumbColor: AppColors.tealAction,
                      onChanged: _isSubmitting
                          ? null
                          : (bool value) =>
                              setState(() => _isMixedCarton = value),
                    ),
                  ],
                ),
              ),
              if (_isMixedCarton) ...<Widget>[
                const SizedBox(height: AppSpacing.s10),
                AppTextField(
                  controller: _cartonCapacityController,
                  label: 'عدد المنتجات في الكرتونة (0 = بلا حد)',
                  hint: 'مثال: 6',
                  enabled: !_isSubmitting,
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: AppSpacing.s10),
                Row(
                  children: <Widget>[
                    const Expanded(
                      child: Text('الأصناف المسموحة',
                          style: TextStyle(
                              fontSize: AppFontSize.f13,
                              fontWeight: FontWeight.bold)),
                    ),
                    Text('${_allowedUnits.length} صنف',
                        style: const TextStyle(
                            fontSize: AppFontSize.f11,
                            color: AppColors.mutedSlate)),
                  ],
                ),
                const SizedBox(height: AppSpacing.s4),
                if (_allowedUnits.isEmpty)
                  const Text(
                    'مفيش أصناف مسموحة — الكاشير هيقدر يختار من كل الأصناف.',
                    style: TextStyle(
                        fontSize: AppFontSize.f11,
                        color: AppColors.mutedSlate),
                  )
                else
                  Wrap(
                    spacing: AppSpacing.s6,
                    runSpacing: AppSpacing.s6,
                    children: <Widget>[
                      for (final MapEntry<String, String> entry
                          in _allowedUnits.entries)
                        Chip(
                          label: Text(
                            '${_productNameOf(entry.key)} · '
                            '${_unitNameOf(entry.value)}',
                            style: const TextStyle(fontSize: AppFontSize.f11),
                          ),
                          onDeleted: _isSubmitting
                              ? null
                              : () =>
                                  setState(() => _allowedUnits.remove(entry.key)),
                        ),
                    ],
                  ),
                const SizedBox(height: AppSpacing.s6),
                OutlinedButton.icon(
                  onPressed: _isSubmitting ? null : _pickAllowedProducts,
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('أضف صنف مسموح'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.tealAction,
                    side: const BorderSide(color: AppColors.tealAction),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.s20),
              AppTextField(
                controller: _minStockController,
                label: 'الحد الأدنى للمخزون',
                hint: 'اختياري',
                enabled: !_isSubmitting,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                textInputAction: TextInputAction.next,
                validator: _validateOptionalPrice,
              ),
              const SizedBox(height: AppSpacing.s6),
              Text(
                'لو الكمية وصلت للرقم ده هيظهر في «المخزون المنخفض». '
                'سيبه فاضي لو مش عايز تنبيه.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.s20),
              const _SectionHeader(
                title: 'التعريف',
                icon: Icons.qr_code_2_outlined,
              ),
              const SizedBox(height: AppSpacing.s10),
              _ResponsiveRow(
                left: AppTextField(
                  controller: _skuController,
                  label: 'رمز المنتج (SKU)',
                  hint: 'اختياري',
                  enabled: !_isSubmitting,
                  textInputAction: TextInputAction.next,
                  validator: _validateSku,
                ),
                right: AppTextField(
                  controller: _barcodeController,
                  label: 'الباركود',
                  hint: 'اختياري — أو امسح ضوئيًا',
                  enabled: !_isSubmitting,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.next,
                  validator: _validateBarcode,
                  suffixIcon: IconButton(
                    tooltip: 'مسح الباركود بالكاميرا',
                    icon: Icon(
                      Icons.qr_code_scanner,
                      color: scheme.primary,
                    ),
                    onPressed: _isSubmitting ? null : _openBarcodeScanner,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.s20),
              _CollapsibleHeader(
                title: 'تفاصيل إضافية',
                icon: Icons.notes_outlined,
                isExpanded: _showOptional,
                onToggle: () => setState(() => _showOptional = !_showOptional),
                badge: _descriptionController.text.isNotEmpty ? '•' : null,
              ),
              if (_showOptional) ...<Widget>[
                const SizedBox(height: AppSpacing.s10),
                AppTextField(
                  controller: _descriptionController,
                  label: 'الوصف',
                  hint: 'وصف تفصيلي (اختياري)',
                  enabled: !_isSubmitting,
                  maxLines: 3,
                  textInputAction: TextInputAction.newline,
                  validator: _validateDescription,
                ),
              ],
              const SizedBox(height: AppSpacing.s20),
              _StatusSection(
                isActive: _isActive,
                enabled: !_isSubmitting,
                onToggle: _toggleActive,
              ),
              if (failure != null) ...<Widget>[
                const SizedBox(height: AppSpacing.s16),
                _FailureBanner(message: _failureMessage(failure)),
              ],
            ];

            // الديسكتوب: العمود اليمين «بيانات أساسية»، والشمال «أسعار ووحدات».
            final List<Widget> priceColumn = <Widget>[
              const _SectionHeader(
                title: 'الأسعار',
                icon: Icons.attach_money_outlined,
              ),
              const SizedBox(height: AppSpacing.s10),
              _ResponsiveRow(
                left: AppTextField(
                  controller: _costPriceController,
                  label: 'سعر التكلفة *',
                  hint: '0.00',
                  enabled: !_isSubmitting,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textInputAction: TextInputAction.next,
                  validator: _validatePrice,
                ),
                right: AppTextField(
                  controller: _sellingPriceController,
                  label: 'سعر البيع *',
                  hint: '0.00',
                  enabled: !_isSubmitting,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textInputAction: TextInputAction.next,
                  validator: _validatePrice,
                ),
              ),
              const SizedBox(height: AppSpacing.s10),
              _MarginIndicator(margin: _computeMargin()),
              const SizedBox(height: AppSpacing.s12),
              _ResponsiveRow(
                left: AppTextField(
                  controller: _minSellingPriceController,
                  label: 'الحد الأدنى للبيع',
                  hint: 'اختياري — للتفاوض',
                  enabled: !_isSubmitting,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textInputAction: TextInputAction.next,
                  validator: _validateOptionalPrice,
                ),
                right: AppTextField(
                  controller: _taxRateController,
                  label: 'الضريبة %',
                  hint: '0-100',
                  enabled: !_isSubmitting,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textInputAction: TextInputAction.next,
                  validator: _validateTaxRate,
                ),
              ),
              const SizedBox(height: AppSpacing.s6),
              Text(
                'الحد الأدنى: أقل سعر يمكن للكاشير إدخاله. '
                'الضريبة: تُطبَّق على هذا المنتج تحديدًا.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.s12),
            ];
            final List<Widget> sideColumn = <Widget>[
              ...priceColumn,
              const SizedBox(height: AppSpacing.s20),
              ..._buildUnitsColumn(unitsAsync),
            ];

            return Column(
              children: <Widget>[
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(AppSpacing.s16, AppSpacing.s16, AppSpacing.s16, AppSpacing.s24),
                    child: wide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Expanded(child: Column(children: mainColumn)),
                              const SizedBox(width: AppSpacing.s16),
                              SizedBox(
                                width: 460,
                                child: Column(children: sideColumn),
                              ),
                            ],
                          )
                        : Column(
                            children: <Widget>[
                              ...mainColumn,
                              const SizedBox(height: AppSpacing.s16),
                              ...sideColumn,
                            ],
                          ),
                  ),
                ),
                _SaveBar(
                  isSubmitting: _isSubmitting,
                  unitCount:
                      _unitDrafts.length + (_defaultUnitId == null ? 0 : 1),
                  onSave: _submit,
                  onCancel: _handleClose,
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Units
  // ---------------------------------------------------------------------------

  /// The units card and the POS preview. Seeding happens here because the
  /// saved rows arrive from an async provider after the first frame.
  List<Widget> _buildUnitsColumn(AsyncValue<List<Unit>> unitsAsync) {
    final List<Unit> units = unitsAsync.value ?? const <Unit>[];
    _seedUnitsIfNeeded(units);

    if (unitsAsync.isLoading && !_unitsSeeded) {
      return const <Widget>[
        Padding(
          padding: EdgeInsets.symmetric(vertical: AppSpacing.s12),
          child: LinearProgressIndicator(),
        ),
      ];
    }

    final List<ProductUnitDraft> sorted =
        UnitRowRules.sorted(_unitDrafts, _defaultUnitId);
    final double? productPrice = _parseDouble(_sellingPriceController.text);

    return <Widget>[
      ProductUnitsEditor(
        units: units,
        baseUnitId: _defaultUnitId,
        productSellingPrice: productPrice,
        drafts: sorted,
        enabled: !_isSubmitting,
        errorText: _unitError,
        onAdd: _addUnitDraft,
        onEdit: _editUnitDraft,
        onRemove: _removeUnitDraft,
      ),
      const SizedBox(height: AppSpacing.s12),
      ProductUnitsPreview(
        units: units,
        baseUnitId: _defaultUnitId,
        productSellingPrice: productPrice,
        drafts: sorted,
      ),
    ];
  }

  /// Copies the saved rows into drafts once, the first time the units and the
  /// product are both known.
  void _seedUnitsIfNeeded(List<Unit> units) {
    if (_unitsSeeded || widget.existing == null || units.isEmpty) {
      return;
    }
    final AsyncValue<List<ProductUnit>> savedAsync =
        ref.watch(productUnitsProvider(widget.existing!.id));
    final List<ProductUnit>? saved = savedAsync.value;
    if (saved == null) {
      return;
    }
    _originalUnits = saved;
    _unitDrafts = <ProductUnitDraft>[
      for (final ProductUnit unit in saved)
        ProductUnitDraft(
          unitId: unit.unitId,
          conversionFactor: unit.conversionFactor,
          sellingPrice: unit.sellingPrice,
          persisted: unit,
        ),
    ];
    _unitsSeeded = true;
  }

  void _addUnitDraft(String unitId, double factor, double? sellingPrice) {
    setState(() {
      _unitError = null;
      _unitDrafts = <ProductUnitDraft>[
        ..._unitDrafts,
        ProductUnitDraft(
          unitId: unitId,
          conversionFactor: factor,
          sellingPrice: sellingPrice,
        ),
      ];
    });
  }

  void _removeUnitDraft(int index) {
    final List<ProductUnitDraft> sorted =
        UnitRowRules.sorted(_unitDrafts, _defaultUnitId);
    if (index < 0 || index >= sorted.length) {
      return;
    }
    final ProductUnitDraft removed = sorted[index];
    setState(() {
      _unitError = null;
      _unitDrafts = <ProductUnitDraft>[
        for (final ProductUnitDraft draft in _unitDrafts)
          if (!identical(draft, removed) && draft.unitId != removed.unitId)
            draft,
      ];
    });
  }

  Future<void> _editUnitDraft(int index) async {
    final List<ProductUnitDraft> sorted =
        UnitRowRules.sorted(_unitDrafts, _defaultUnitId);
    if (index < 0 || index >= sorted.length) {
      return;
    }
    final ProductUnitDraft draft = sorted[index];
    final ProductUnitDraft? updated = await showDialog<ProductUnitDraft>(
      context: context,
      builder: (BuildContext dialogContext) => _UnitRowEditDialog(draft: draft),
    );
    if (updated == null || !mounted) {
      return;
    }
    setState(() {
      _unitError = null;
      _unitDrafts = <ProductUnitDraft>[
        for (final ProductUnitDraft item in _unitDrafts)
          if (item.unitId == draft.unitId) updated else item,
      ];
    });
  }

  /// Writes the unit rows after the product exists, and reports the one thing
  /// the cashier needs to know if part of it fails: the product itself saved.
  Future<String?> _syncUnits(Product product) async {
    final ProductUnitsNotifier notifier =
        ref.read(productUnitsProvider(product.id).notifier);

    final Set<String> keptIds = <String>{
      for (final ProductUnitDraft draft in _unitDrafts)
        if (draft.persisted != null) draft.persisted!.id,
    };

    try {
      for (final ProductUnit unit in _originalUnits) {
        if (!keptIds.contains(unit.id)) {
          await notifier.deleteProductUnit(unit.id);
        }
      }
      for (final ProductUnitDraft draft in _unitDrafts) {
        final ProductUnit? existing = draft.persisted;
        if (existing == null) {
          await notifier.addProductUnit(
            unitId: draft.unitId,
            conversionFactor: draft.conversionFactor,
            sellingPrice: draft.sellingPrice,
          );
          continue;
        }
        final bool factorChanged =
            existing.conversionFactor != draft.conversionFactor;
        final bool priceChanged = existing.sellingPrice != draft.sellingPrice;
        if (!factorChanged && !priceChanged) {
          continue;
        }
        await notifier.updateProductUnit(
          productUnitId: existing.id,
          conversionFactor: draft.conversionFactor,
          sellingPrice: draft.sellingPrice,
          clearSellingPrice: draft.sellingPrice == null,
        );
      }
      return null;
    } on ProductException catch (error) {
      return 'الصنف اتحفظ، بس الوحدات فيها مشكلة: '
          '${_failureMessage(error.type)} جرّب تحفظ تاني.';
    } on Object {
      return 'الصنف اتحفظ، بس حصل خطأ في حفظ الوحدات. جرّب تحفظ تاني.';
    }
  }

  // ---------------------------------------------------------------------------
  // Field builders
  // ---------------------------------------------------------------------------

  Widget _buildCategoryField(List<ProductCategory> categories) {
    final Set<String> knownIds = <String>{
      for (final ProductCategory category in categories) category.id,
    };
    final String? currentId = _categoryId;
    final bool hasCurrent = currentId != null && knownIds.contains(currentId);

    return DropdownButtonFormField<String?>(
      initialValue: hasCurrent ? currentId : null,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'الفئة',
        border: OutlineInputBorder(),
        contentPadding: EdgeInsets.symmetric(horizontal: AppSpacing.s12, vertical: AppSpacing.s16),
      ),
      items: <DropdownMenuItem<String?>>[
        const DropdownMenuItem<String?>(
          value: null,
          child: Text('بدون فئة'),
        ),
        for (final ProductCategory category in categories)
          DropdownMenuItem<String?>(
            value: category.id,
            child: Text(category.name),
          ),
      ],
      onChanged: _isSubmitting
          ? null
          : (String? value) {
              setState(() => _categoryId = value);
            },
    );
  }

  Widget _buildUnitField(List<Unit> units) {
    // مفيش وحدات في الشركة: بنقولها بالاسم وبنوديه يعمل واحدة، بدل حقل
    // فاضي و«الرجاء اختيار الوحدة» بعد ما يملأ الفورم كله.
    if (units.isEmpty) {
      return _MissingUnitsCard(
        onAdd: () async {
          await context.push(AppRouter.unitsPath);
          if (mounted) ref.invalidate(unitsProvider);
        },
      );
    }

    final Set<String> knownIds = <String>{
      for (final Unit unit in units) unit.id,
    };
    final String? currentId = _defaultUnitId;
    final bool hasCurrent = currentId != null && knownIds.contains(currentId);

    return DropdownButtonFormField<String>(
      initialValue: hasCurrent ? currentId : null,
      isExpanded: true,
      hint: const Text('اختر الوحدة'),
      decoration: const InputDecoration(
        labelText: 'الوحدة الأساسية *',
        border: OutlineInputBorder(),
        contentPadding: EdgeInsets.symmetric(horizontal: AppSpacing.s12, vertical: AppSpacing.s16),
      ),
      items: <DropdownMenuItem<String>>[
        for (final Unit unit in units)
          DropdownMenuItem<String>(
            value: unit.id,
            child: Text(unit.name),
          ),
      ],
      onChanged: _isSubmitting
          ? null
          : (String? value) {
              setState(() => _defaultUnitId = value);
            },
      validator: (String? value) {
        if (value == null || value.isEmpty) {
          return 'الرجاء اختيار الوحدة';
        }
        return null;
      },
    );
  }

  Widget _buildLookupError(String label) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s8),
      child: Row(
        children: <Widget>[
          Icon(Icons.error_outline, color: scheme.error, size: 20),
          const SizedBox(width: AppSpacing.s8),
          Expanded(child: Text('تعذّر تحميل $label')),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Validators
  // ---------------------------------------------------------------------------

  String? _validateRequired(String? value, String fieldName) {
    final ValidationError? error = Validators.required(value);
    return error == null ? null : 'الرجاء إدخال $fieldName';
  }

  String? _validateSku(String? value) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    if (trimmed.length > 64) {
      return 'الرمز طويل جدًا (الحد الأقصى 64 حرفًا)';
    }
    return null;
  }

  String? _validateBarcode(String? value) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    if (trimmed.length > 64) {
      return 'الباركود طويل جدًا (الحد الأقصى 64 حرفًا)';
    }
    return null;
  }

  String? _validateDescription(String? value) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    if (trimmed.length > 2000) {
      return 'الوصف طويل جدًا (الحد الأقصى 2000 حرف)';
    }
    return null;
  }

  String? _validatePrice(String? value) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'الرجاء إدخال السعر';
    }
    final double? parsed = double.tryParse(trimmed);
    if (parsed == null) {
      return 'الرجاء إدخال رقم صحيح';
    }
    if (parsed < 0) {
      return 'لا يمكن أن يكون السعر سالبًا';
    }
    return null;
  }

  String? _validateOptionalPrice(String? value) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    final double? parsed = double.tryParse(trimmed);
    if (parsed == null) {
      return 'الرجاء إدخال رقم صحيح';
    }
    if (parsed < 0) {
      return 'لا يمكن أن يكون السعر سالبًا';
    }
    final double? selling = _parseDouble(_sellingPriceController.text);
    if (selling != null && parsed > selling) {
      return 'الحد الأدنى لا يمكن أن يتجاوز سعر البيع';
    }
    return null;
  }

  String? _validateTaxRate(String? value) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    final double? parsed = double.tryParse(trimmed);
    if (parsed == null) {
      return 'الرجاء إدخال رقم صحيح';
    }
    if (parsed < 0 || parsed > 100) {
      return 'النسبة يجب أن تكون بين 0 و 100';
    }
    return null;
  }
}

// ============================================================================
// Section header
// ============================================================================

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Row(
      children: <Widget>[
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 16, color: scheme.primary),
        ),
        const SizedBox(width: AppSpacing.s10),
        Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(width: AppSpacing.s10),
        Expanded(
          child: Container(height: 1, color: scheme.outlineVariant),
        ),
      ],
    );
  }
}

// ============================================================================
// Collapsible header
// ============================================================================

class _CollapsibleHeader extends StatelessWidget {
  const _CollapsibleHeader({
    required this.title,
    required this.icon,
    required this.isExpanded,
    required this.onToggle,
    this.badge,
  });

  final String title;
  final IconData icon;
  final bool isExpanded;
  final VoidCallback onToggle;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Material(
      color: AppColors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onToggle,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.s6, horizontal: AppSpacing.s4),
          child: Row(
            children: <Widget>[
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 16, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(width: AppSpacing.s10),
              Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              if (badge != null) ...<Widget>[
                const SizedBox(width: AppSpacing.s6),
                Text(badge!, style: TextStyle(color: scheme.primary)),
              ],
              const Spacer(),
              Icon(
                isExpanded
                    ? Icons.keyboard_arrow_up
                    : Icons.keyboard_arrow_down,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// Responsive row
// ============================================================================

class _ResponsiveRow extends StatelessWidget {
  const _ResponsiveRow({required this.left, required this.right});

  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        if (constraints.maxWidth < 640) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              left,
              const SizedBox(height: AppSpacing.s12),
              right,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(child: left),
            const SizedBox(width: AppSpacing.s12),
            Expanded(child: right),
          ],
        );
      },
    );
  }
}

// ============================================================================
// Margin indicator
// ============================================================================

class _MarginIndicator extends StatelessWidget {
  const _MarginIndicator({required this.margin});

  final ({double profit, double? marginPercent})? margin;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    if (margin == null) {
      return Container(
        height: 44,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Center(
          child: Text(
            'أدخل التكلفة وسعر البيع لحساب الربح',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    final double profit = margin!.profit;
    final double? percent = margin!.marginPercent;
    final bool isProfit = profit >= 0;

    final Color color = isProfit ? AppColors.accent : scheme.error;

    final String sign = isProfit ? '+' : '';
    final String profitLabel =
        '$sign${AppFormatters.moneyPlain(profit)}${AppFormatters.amountSuffix}';
    final String percentLabel =
        percent == null ? '—' : '$sign${percent.toStringAsFixed(1)}%';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s14, vertical: AppSpacing.s10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            isProfit ? Icons.trending_up : Icons.trending_down,
            color: color,
            size: 20,
          ),
          const SizedBox(width: AppSpacing.s10),
          Expanded(
            child: Text(
              'الربح المتوقع',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                profitLabel,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
              if (percent != null)
                Text(
                  'هامش: $percentLabel',
                  style: theme.textTheme.labelSmall?.copyWith(color: color),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// Status section — تعطيل / تفعيل
// ============================================================================

class _StatusSection extends StatelessWidget {
  const _StatusSection({
    required this.isActive,
    required this.enabled,
    required this.onToggle,
  });

  final bool isActive;
  final bool enabled;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final Color tone =
        isActive ? AppColors.accent : AppColors.warning;
    final IconData statusIcon =
        isActive ? Icons.check_circle_outline : Icons.pause_circle_outline;
    final String title = isActive ? 'المنتج نشط' : 'المنتج معطّل';
    final String description = isActive
        ? 'يظهر للكاشير في نقطة البيع والقوائم.'
        : 'لن يظهر للكاشير عند البيع حتى تفعّله مجددًا.';

    final String actionLabel = isActive ? 'تعطيل المنتج' : 'تفعيل المنتج';
    final IconData actionIcon =
        isActive ? Icons.visibility_off_outlined : Icons.visibility_outlined;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.s14),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tone.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(statusIcon, color: tone, size: 22),
              const SizedBox(width: AppSpacing.s10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: tone,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.s2),
                    Text(
                      description,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s12),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: enabled ? onToggle : null,
              icon: Icon(actionIcon, size: 18),
              label: Text(actionLabel),
              style: TextButton.styleFrom(
                foregroundColor: tone,
                backgroundColor: tone.withValues(alpha: 0.12),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s14,
                  vertical: AppSpacing.s10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// Failure banner
// ============================================================================

class _FailureBanner extends StatelessWidget {
  const _FailureBanner({required this.message});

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
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s14, vertical: AppSpacing.s12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(
              Icons.error_outline,
              color: scheme.onErrorContainer,
              size: 20,
            ),
            const SizedBox(width: AppSpacing.s10),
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

// ============================================================================
// Localization helpers
// ============================================================================

String _failureMessage(ProductFailureType type) => switch (type) {
      ProductFailureType.network =>
        'تعذّر الاتصال بالخادم. يرجى التحقق من اتصالك بالإنترنت.',
      ProductFailureType.unauthorized =>
        'انتهت صلاحية الجلسة أو لا تملك صلاحية. يرجى تسجيل الدخول مجددًا.',
      ProductFailureType.notFound => 'المنتج غير موجود.',
      ProductFailureType.skuConflict =>
        'يوجد منتج آخر بنفس الـ SKU في هذه الشركة.',
      ProductFailureType.barcodeConflict =>
        'يوجد منتج آخر بنفس الباركود في هذه الشركة.',
      ProductFailureType.categoryNotFound =>
        'التصنيف المختار غير متاح. يرجى إعادة اختياره.',
      ProductFailureType.unitNotFound => 'الرجاء اختيار الوحدة الأساسية.',
      ProductFailureType.inUse => 'لا يمكن إتمام العملية لوجود سجلات مرتبطة.',
      ProductFailureType.invalidResponse => 'الرجاء إدخال أسعار صحيحة.',
      ProductFailureType.unknown => 'تعذّر حفظ المنتج. يرجى المحاولة مرة أخرى.',
    };

/// The sticky footer: one button that saves the product and its unit rows
/// together, and one line that says exactly what will be written.
class _SaveBar extends StatelessWidget {
  const _SaveBar({
    required this.isSubmitting,
    required this.unitCount,
    required this.onSave,
    required this.onCancel,
  });

  final bool isSubmitting;
  final int unitCount;
  final VoidCallback onSave;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16, vertical: AppSpacing.s10),
          child: Row(
            children: <Widget>[
              FilledButton.icon(
                onPressed: isSubmitting ? null : onSave,
                icon: isSubmitting
                    ? const SizedBox(
                        width: AppSpacing.s16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check, size: 18),
                label: const Text('حفظ الصنف ووحداته'),
              ),
              const SizedBox(width: AppSpacing.s10),
              OutlinedButton(
                onPressed: isSubmitting ? null : onCancel,
                child: const Text('إلغاء'),
              ),
              const Spacer(),
              Flexible(
                child: Text(
                  'هيتحفظ الصنف + ${UnitRowRules.countText(unitCount)} '
                  'في حفظ واحد',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Editing one unit row: the factor and the optional price. Validation comes
/// from [UnitRowRules], the same rules the inline row uses.
class _UnitRowEditDialog extends StatefulWidget {
  const _UnitRowEditDialog({required this.draft});

  final ProductUnitDraft draft;

  @override
  State<_UnitRowEditDialog> createState() => _UnitRowEditDialogState();
}

class _UnitRowEditDialogState extends State<_UnitRowEditDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _factorController;
  late final TextEditingController _priceController;

  @override
  void initState() {
    super.initState();
    _factorController = TextEditingController(
      text: UnitRowRules.factorLabel(widget.draft.conversionFactor),
    );
    _priceController = TextEditingController(
      text: widget.draft.sellingPrice == null
          ? ''
          : widget.draft.sellingPrice!.toString(),
    );
  }

  @override
  void dispose() {
    _factorController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final double factor = double.parse(_factorController.text.trim());
    final String priceText = _priceController.text.trim();
    final double? price = priceText.isEmpty ? null : double.tryParse(priceText);
    Navigator.of(context).pop(
      widget.draft.copyWith(
        conversionFactor: factor,
        sellingPrice: price,
        clearSellingPrice: price == null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('تعديل الوحدة'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextFormField(
              controller: _factorController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'المعامل',
                border: OutlineInputBorder(),
              ),
              validator: UnitRowRules.factor,
            ),
            const SizedBox(height: AppSpacing.s12),
            TextFormField(
              controller: _priceController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'سعر الوحدة',
                hintText: 'اختياري — فاضي يعني سعر الصنف × المعامل',
                border: OutlineInputBorder(),
              ),
              validator: UnitRowRules.price,
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(onPressed: _save, child: const Text('حفظ')),
      ],
    );
  }
}

/// بطاقة «مفيش وحدات قياس» — بتظهر مكان حقل الوحدة لما الشركة تكون جديدة
/// وفاضية. الزر بينقل لشاشة الوحدات ويرجع، والفورم بيحدّث نفسه.
class _MissingUnitsCard extends StatelessWidget {
  const _MissingUnitsCard({required this.onAdd});

  final Future<void> Function() onAdd;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.s12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppRadius.r8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.straighten, size: 18, color: scheme.onSurfaceVariant),
          const SizedBox(width: AppSpacing.s8),
          Expanded(
            child: Text(
              'مفيش وحدات قياس في الشركة. أضف وحدة (قطعة مثلًا) عشان تقدر تحفظ الصنف.',
              style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
            ),
          ),
          const SizedBox(width: AppSpacing.s8),
          FilledButton(
            onPressed: () => onAdd(),
            child: const Text('أضف وحدة'),
          ),
        ],
      ),
    );
  }
}
