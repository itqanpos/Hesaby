// lib/features/sales/presentation/pages/sale_return_form_page.dart

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/invalidation/data_invalidation.dart';
import '../../../../core/money/money.dart';
import '../../../../core/utils/arabic_search.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../widgets/standalone_return_hint.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/domain/entities/unit.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../../products/presentation/providers/unit_providers.dart';
import '../../domain/entities/sale_entities.dart';
import '../../domain/entities/sale_return.dart';
import '../../domain/repositories/sales_repository.dart';
import '../../../cash/presentation/widgets/shift_gate.dart';
import '../providers/sales_providers.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/post_commit.dart';
import '../../../../core/money/latin_digits_formatter.dart';

/// صفحة إنشاء مرتجع مستقل (Standalone Return).
class SaleReturnFormPage extends ConsumerStatefulWidget {
  const SaleReturnFormPage({super.key});

  @override
  ConsumerState<SaleReturnFormPage> createState() =>
      _SaleReturnFormPageState();
}

// ✅ تم إزالة القيمة الافتراضية لـ quantity (كانت تسبب تحذيرًا)
class _ReturnCartLine {
  _ReturnCartLine({
    required this.product,
    required this.unit,
    required this.quantity,
    required this.unitPrice,
  });

  final Product product;
  final Unit unit;
  double quantity;
  double unitPrice;

  String get key => '${product.id}::${unit.id}';
  double get lineTotal =>
      Money.fromDouble(unitPrice).times(quantity).toDouble();
}

class _SaleReturnFormPageState extends ConsumerState<SaleReturnFormPage> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  final List<_ReturnCartLine> _cart = <_ReturnCartLine>[];
  String _searchQuery = '';
  String? _selectedCustomerId;
  String _refundMethod = RefundMethod.creditNote;
  bool _isSubmitting = false;

  /// How much of each product can still come back: sold on confirmed invoices
  /// minus what already came back on confirmed returns. A product missing from
  /// this map has no known ceiling and is not blocked.
  final Map<String, double> _returnable = <String, double>{};
  final Set<String> _returnableLoaded = <String>{};

  @override
  void dispose() {
    _searchController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  /// «الرصيد» محتاج عميل: من غير عميل مفيش حد يتقيّد على رصيده.
  /// لما الشرط ده يتحقق بنقفل أزرار الحفظ وبنقول السبب على الشاشة — الرسالة
  /// السريعة (snack) كانت بتطلع تحت الكيبورد فالمستخدم بيشوف «مفيش أي حاجة
  /// بتحصل».
  bool get _needsCustomer =>
      _refundMethod == RefundMethod.creditNote && _selectedCustomerId == null;

  double get _totalAmount => Money.sum(
        _cart.map((_ReturnCartLine line) => line.lineTotal),
      ).toDouble();

  Future<void> _addProduct(Product product) async {
    final List<Unit> units =
        ref.read(unitsProvider).valueOrNull ?? const <Unit>[];
    Unit? defaultUnit;
    for (final Unit u in units) {
      if (u.id == product.defaultUnitId) {
        defaultUnit = u;
        break;
      }
    }
    if (defaultUnit == null) {
      _snack('وحدة المنتج غير متاحة.');
      return;
    }

    await _loadReturnable(<String>[product.id]);
    if (!mounted) return;

    // The ceiling is what was sold and not yet returned. Returning more of a
    // product than the shop ever sold is how a slipped digit turned a 3-unit
    // return into a multi-million refund.
    final double? ceiling = _returnable[product.id];
    if (ceiling != null && ceiling <= 0) {
      _searchController.clear();
      setState(() => _searchQuery = '');
      _snack(
        'لا يمكن إرجاع «${product.name}»: تم إرجاع كل الكمية المبيعة منه '
        'ولا يوجد رصيد متبقٍ للإرجاع.',
      );
      return;
    }

    final String key = '${product.id}::${defaultUnit.id}';
    final int existing = _cart.indexWhere((_ReturnCartLine l) => l.key == key);
    if (existing >= 0) {
      _increaseLine(existing, ceiling);
    } else {
      setState(() {
        _cart.add(_ReturnCartLine(
          product: product,
          unit: defaultUnit!,
          quantity: ceiling != null && ceiling < 1 ? ceiling : 1,
          unitPrice: product.sellingPrice,
        ));
      });
    }
    _searchController.clear();
    setState(() => _searchQuery = '');
  }

  /// Reads the returnable quantity for the products we do not know yet.
  Future<void> _loadReturnable(List<String> productIds) async {
    final List<String> missing = <String>[
      for (final String id in productIds)
        if (!_returnableLoaded.contains(id)) id,
    ];
    if (missing.isEmpty) return;

    final String? companyId =
        ref.read(companyContextProvider).currentCompany?.id;
    if (companyId == null) return;

    final Map<String, double> quantities =
        await ref.read(returnsRepositoryProvider).returnableQuantities(
              companyId: companyId,
              productIds: missing,
            );

    if (!mounted) return;
    setState(() {
      _returnableLoaded.addAll(missing);
      for (final MapEntry<String, double> entry in quantities.entries) {
        _returnable[entry.key] = entry.value;
      }
    });
  }

  void _increaseLine(int index, double? ceiling) {
    final double next = _cart[index].quantity + 1;
    if (ceiling != null && next > ceiling) {
      _snack(
        'الكمية المتاحة للإرجاع من «${_cart[index].product.name}»: '
        '${AppFormatters.quantity(ceiling)} فقط.',
      );
      return;
    }
    setState(() => _cart[index].quantity = next);
  }

  void _removeLine(int index) => setState(() => _cart.removeAt(index));

  void _updateQuantity(int index, double qty) {
    if (qty <= 0) return;
    final double? ceiling = _returnable[_cart[index].product.id];
    if (ceiling != null && qty > ceiling) {
      setState(() => _cart[index].quantity = ceiling);
      _snack(
        'الكمية المتاحة للإرجاع من «${_cart[index].product.name}»: '
        '${AppFormatters.quantity(ceiling)} فقط.',
      );
      return;
    }
    setState(() => _cart[index].quantity = qty);
  }

  void _updatePrice(int index, double price) {
    if (price < 0) return;
    setState(() => _cart[index].unitPrice = price);
  }

  Future<void> _submit({required bool andConfirm}) async {
    if (_isSubmitting) return;
    FocusScope.of(context).unfocus();

    if (_cart.isEmpty) {
      _snack('أضف صنفاً واحداً على الأقل.');
      return;
    }
    // A return without an invoice has nothing to pay money out of, and no
    // invoice to measure it against: it always lands on a customer's balance.
    if (_selectedCustomerId == null) {
      _snack('اختر عميلًا للمرتجع المستقل.');
      return;
    }
    if (_refundMethod != RefundMethod.creditNote) {
      _snack('المرتجع بدون فاتورة يُضاف رصيدًا فقط.');
      return;
    }

    // Last look at the ceiling before anything is written: the quantity may
    // have been typed before the count was known, or the count may have moved
    // while this screen was open.
    await _loadReturnable(
      <String>[for (final _ReturnCartLine line in _cart) line.product.id],
    );
    if (!mounted) return;
    for (final _ReturnCartLine line in _cart) {
      final double? ceiling = _returnable[line.product.id];
      if (ceiling != null && line.quantity > ceiling) {
        _snack(
          'الكمية في «${line.product.name}» أكبر من المتاح للإرجاع '
          '(${AppFormatters.quantity(ceiling)}).',
        );
        return;
      }
    }

    final CompanyContextState ctx = ref.read(companyContextProvider);
    final String? companyId = ctx.currentCompany?.id;
    final String? branchId = ctx.currentBranch?.id;

    if (companyId == null || branchId == null) {
      _snack('الشركة أو الفرع غير محدد.');
      return;
    }

    // A confirmed cash refund takes money out of the drawer.
    if (andConfirm && _refundMethod == RefundMethod.cash) {
      final bool ready = await ensureShiftReadyForCash(context, ref);
      if (!ready || !mounted) {
        return;
      }
    }

    setState(() => _isSubmitting = true);

    try {
      final List<SaleReturnItemDraft> drafts = <SaleReturnItemDraft>[
        for (final _ReturnCartLine line in _cart)
          SaleReturnItemDraft(
            saleItemId: null, // ← مرتجع مستقل (يحتاج sale_return.dart محدَّث)
            productId: line.product.id,
            unitId: line.unit.id,
            quantity: line.quantity,
            unitPrice: line.unitPrice,
          ),
      ];

      final ReturnsRepository repo = ref.read(returnsRepositoryProvider);

      final SaleReturn created = await repo.createReturn(
        companyId: companyId,
        branchId: branchId,
        saleId: null, // ← مرتجع مستقل (يحتاج repository محدَّث)
        customerId: _selectedCustomerId,
        returnDate: DateTime.now(),
        items: drafts,
        refundMethod: _refundMethod,
        notes: _notesController.text.trim().isEmpty
            ? null
            : _notesController.text.trim(),
      );

      if (andConfirm) {
        await repo.confirmReturn(created.id);
      }

      // مرتجع مؤكد بيغيّر فلوس العميل: رصيده، تقرير المدينون، كارت «فواتير
      // عليها رصيد»، وجدول الفواتير. تنضيف `returnsProvider` لوحده بيسيب
      // الباقي بأرقام قديمة — وده اللي خلّى تقرير المدينون يفضل بيطالب عميل
      // بـ50 وهو مطلوب منه صفر.
      //
      // `DataInvalidation.afterSale` هو **المسار الوحيد** بعد أي عملية على
      // فاتورة أو مرتجع. لو محتاج provider جديد يتنضّف، ضيفه جوه
      // `data_invalidation.dart` — مش هنا.
    } on ReturnException catch (error) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      if (error.type == ReturnFailureType.shiftRequired) {
        showShiftRequiredSnackBar(context);
      } else {
        _snack(_failureMessage(error.type));
      }
      return;
    } on Object {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      _snack('تعذّر إتمام العملية. حاول مرة أخرى.');
      return;
    }

    // المرتجع اتسجل (واتأكد لو andConfirm): تنضيف المزوّدات والرسالة والقفل
    // بعد الـtry، عشان مفيش «فشل» على عملية نجحت.
    PostCommit.runSync(
      'تحديث الشاشات بعد المرتجع',
      () => DataInvalidation.afterSale(ref),
    );

    if (!mounted) return;
    // الترتيب مهم: بنمسك الـmessenger **قبل** القفل، بنقفل الصفحة، وبعدها
    // بنعرض الرسالة عليه. من غير القفل ده الزرار بيفضل في اللودنج والفورم
    // مفتوح، والمستخدم يفتكر إن الحفظ ما تمّش ويدوس تاني.
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    setState(() => _isSubmitting = false);
    Navigator.of(context).pop(true);
    showAppMessageWith(
      messenger,
      scheme,
      andConfirm ? 'تم حفظ وتأكيد المرتجع.' : 'تم حفظ المرتجع كمسودة.',
    );
  }

  void _snack(String msg) {
    if (!mounted) return;
    showAppMessage(context, msg);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final List<Product> products =
        ref.watch(productsProvider).valueOrNull ?? const <Product>[];
    final List<Unit> units =
        ref.watch(unitsProvider).valueOrNull ?? const <Unit>[];
    final List<Customer> customers =
        ref.watch(customersProvider).valueOrNull ?? const <Customer>[];

    final Map<String, String> unitNames = <String, String>{
      for (final Unit u in units) u.id: u.name,
    };

    // التطبيع العربي قبل المقارنة: «ارز» لازم تلاقي «أرز»، والباركود والأرقام
    // ما بتتأثرش بالتطبيع. من غيره المستخدم بيكتب بالرسم اللي بيتكلم بيه
    // والشاشة بتقول «لا نتائج» وهو الصنف موجود.
    final String trimmed =
        normalizeArabicForSearch(_searchQuery.trim()).trim();
    final List<Product> suggestions = trimmed.isEmpty
        ? const <Product>[]
        : products.where((Product p) {
            final String name = normalizeArabicForSearch(p.name);
            final String sku = (p.sku ?? '').toLowerCase();
            final String barcode = (p.barcode ?? '').toLowerCase();
            return name.contains(trimmed) ||
                sku.contains(trimmed) ||
                barcode.contains(trimmed);
          }).take(8).toList(growable: false);

    return AppShell(
      resizeToAvoidBottomInset: false,
      appBar: isDeskLayout(context)
          ? null
          : AppBar(
              leading: IconButton(
                tooltip: 'رجوع',
                icon: const Icon(Icons.arrow_back),
                onPressed:
                    _isSubmitting ? null : () => Navigator.of(context).pop(),
              ),
              title: const Text('مرتجع جديد'),
            ),
      hideAppBar: isDeskLayout(context),
      constrainContentWidth: !isDeskLayout(context),
      applyHorizontalPadding: !isDeskLayout(context),
      body: isDeskLayout(context)
          ? _buildDesktopBody(
              customers: customers,
              unitNames: unitNames,
              suggestions: suggestions,
            )
          : Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.s16, AppSpacing.s12, AppSpacing.s16, AppSpacing.s8),
            child: AppTextField(
              controller: _searchController,
              hint: 'ابحث عن صنف بالاسم أو الباركود',
              prefixIcon: Icons.search,
              suffixIcon: _searchQuery.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'مسح',
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                    ),
              onChanged: (String v) => setState(() => _searchQuery = v),
            ),
          ),

          if (trimmed.isNotEmpty && suggestions.isNotEmpty)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
              constraints: const BoxConstraints(maxHeight: 240),
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Material(type: MaterialType.transparency, child: ListView.builder(
                shrinkWrap: true,
                itemCount: suggestions.length,
                itemBuilder: (BuildContext context, int index) {
                  final Product p = suggestions[index];
                  return ListTile(
                    dense: true,
                    leading: const Icon(Icons.inventory_2_outlined),
                    title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                      '${AppFormatters.money(p.sellingPrice)} · ${unitNames[p.defaultUnitId] ?? 'وحدة'}',
                    ),
                    onTap: () => unawaited(_addProduct(p)),
                  );
                },
              ),
            )),

          const SizedBox(height: AppSpacing.s8),

          Expanded(
            child: _cart.isEmpty
                ? const AppEmptyView(
                    icon: Icons.assignment_return_outlined,
                    title: 'سلة المرتجع فارغة',
                    message: 'ابحث عن صنف في الأعلى لإضافته إلى المرتجع.',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(AppSpacing.s16, AppSpacing.s0, AppSpacing.s16, AppSpacing.s16),
                    itemCount: _cart.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (BuildContext context, int index) {
                      final _ReturnCartLine line = _cart[index];
                      return _ReturnLineTile(
                        line: line,
                        unitName: unitNames[line.unit.id] ?? line.unit.name,
                        available: _returnable[line.product.id],
                        onQuantityChanged: (double q) => _updateQuantity(index, q),
                        onPriceChanged: (double p) => _updatePrice(index, p),
                        onRemove: () => _removeLine(index),
                      );
                    },
                  ),
          ),

          Container(
            padding: const EdgeInsets.fromLTRB(AppSpacing.s16, AppSpacing.s12, AppSpacing.s16, AppSpacing.s12),
            decoration: BoxDecoration(
              color: scheme.surface,
              border: Border(top: BorderSide(color: scheme.outlineVariant)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  DropdownButtonFormField<String?>(
                    initialValue: _selectedCustomerId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'العميل (اختياري)',
                      prefixIcon: Icon(Icons.person_outline, size: 18),
                      border: OutlineInputBorder(),
                    ),
                    items: <DropdownMenuItem<String?>>[
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('بدون عميل'),
                      ),
                      for (final Customer c in customers)
                        DropdownMenuItem<String?>(
                          value: c.id,
                          child: Text(c.name),
                        ),
                    ],
                    onChanged: _isSubmitting
                        ? null
                        : (String? v) =>
                            setState(() => _selectedCustomerId = v),
                  ),
                  const SizedBox(height: AppSpacing.s8),
                  const StandaloneReturnHint(),
                  const SizedBox(height: AppSpacing.s8),

                  DropdownButtonFormField<String>(
                    initialValue: _refundMethod,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'طريقة الاسترداد',
                      prefixIcon: Icon(Icons.payments_outlined, size: 18),
                      border: OutlineInputBorder(),
                    ),
                    items: const <DropdownMenuItem<String>>[
                      DropdownMenuItem<String>(
                        value: RefundMethod.creditNote,
                        child: Text('رصيد (خصم من حساب العميل)'),
                      ),
                    ],
                    onChanged: _isSubmitting
                        ? null
                        : (String? v) {
                            if (v != null) {
                              setState(() => _refundMethod = v);
                            }
                          },
                  ),
                  const SizedBox(height: AppSpacing.s4),
                  const Text(
                    'المرتجع بدون فاتورة يُضاف رصيدًا فقط: مفيش كاش ومفيش بطاقة.',
                    style: TextStyle(fontSize: AppFontSize.f12, color: AppColors.meta),
                  ),
                  if (_needsCustomer) ...<Widget>[
                    const SizedBox(height: AppSpacing.s6),
                    Text(
                      'اختار عميل الأول — الاسترداد بالرصيد بيتقيّد على حساب '
                      'العميل، ومن غيره مفيش حاجة تتحفظ.',
                      style: TextStyle(
                        fontSize: AppFontSize.f12,
                        fontWeight: FontWeight.w700,
                        color: scheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.s8),

                  TextField(
                    controller: _notesController,
                    enabled: !_isSubmitting,
                    maxLines: 1,
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'ملاحظات (اختياري)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s12),

                  // «إجمالي المرتجع» + المبلغ: اللابل في Expanded عشان الصف
                  // ما يطفحش على عرض 390 (كان بيعمل overflow 46 بكسل).
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          'إجمالي المرتجع',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.s8),
                      Text(
                        AppFormatters.money(_totalAmount),
                        maxLines: 1,
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.s12),

                  Row(
                    children: <Widget>[
                      Expanded(
                        child: AppButton(
                          label: 'حفظ كمسودة',
                          icon: Icons.save_outlined,
                          variant: AppButtonVariant.secondary,
                          // الزرار مش بيتقفل غير وقت الحفظ: لو السلة فاضية
                          // `_submit` بيقول السبب بدل ما الزرار يبقى ميت
                          // من غير رسالة.
                          onPressed: _isSubmitting || _needsCustomer
                              ? null
                              : () => _submit(andConfirm: false),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.s12),
                      Expanded(
                        child: AppButton(
                          label: 'حفظ وتأكيد',
                          icon: Icons.check_circle_outline,
                          isLoading: _isSubmitting,
                          onPressed:
                              _isSubmitting || _cart.isEmpty || _needsCustomer
                                  ? null
                                  : () => _submit(andConfirm: true),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// الويندوز: السلة على الشمال، والعميل وطريقة الاسترداد والإجمالي والزرار
  /// على اليمين. نفس الحالة ونفس `_submit` ونفس `_addProduct` — واجهة بس.
  Widget _buildDesktopBody({
    required List<Customer> customers,
    required Map<String, String> unitNames,
    required List<Product> suggestions,
  }) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.s14, AppSpacing.s12, AppSpacing.s14, AppSpacing.s12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                'مرتجع جديد',
                style: theme.textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(width: AppSpacing.s16),
              SizedBox(
                width: 420,
                child: AppTextField(
                  controller: _searchController,
                  hint: 'ابحث عن صنف بالاسم أو الباركود',
                  prefixIcon: Icons.search,
                  suffixIcon: _searchQuery.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'مسح',
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        ),
                  onChanged: (String v) => setState(() => _searchQuery = v),
                ),
              ),
              const Spacer(),
              Text(
                'إجمالي المرتجع',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(width: AppSpacing.s8),
              Text(
                AppFormatters.money(_totalAmount),
                style: theme.textTheme.titleMedium?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w900,
                  fontFeatures:
                      const <FontFeature>[FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s10),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      border: Border.all(color: scheme.outlineVariant),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        if (suggestions.isNotEmpty)
                          Container(
                            constraints: const BoxConstraints(maxHeight: 180),
                            decoration: BoxDecoration(
                              border: Border(
                                bottom:
                                    BorderSide(color: scheme.outlineVariant),
                              ),
                            ),
                            child: ListView.builder(
                              shrinkWrap: true,
                              itemCount: suggestions.length,
                              itemBuilder: (BuildContext context, int index) {
                                final Product p = suggestions[index];
                                return ListTile(
                                  dense: true,
                                  leading: const Icon(
                                    Icons.inventory_2_outlined,
                                    size: 18,
                                  ),
                                  title: Text(
                                    p.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle: Text(
                                    '${AppFormatters.money(p.sellingPrice)} · '
                                    '${unitNames[p.defaultUnitId] ?? 'وحدة'}',
                                  ),
                                  onTap: () => unawaited(_addProduct(p)),
                                );
                              },
                            ),
                          ),
                        Expanded(
                          child: _cart.isEmpty
                              ? const AppEmptyView(
                                  icon: Icons.assignment_return_outlined,
                                  title: 'سلة المرتجع فارغة',
                                  message:
                                      'ابحث عن صنف في الأعلى لإضافته إلى المرتجع.',
                                )
                              : ListView.separated(
                                  padding:
                                      const EdgeInsets.fromLTRB(AppSpacing.s12, AppSpacing.s8, AppSpacing.s12, AppSpacing.s12),
                                  itemCount: _cart.length,
                                  separatorBuilder: (_, __) =>
                                      const Divider(height: 1),
                                  itemBuilder:
                                      (BuildContext context, int index) {
                                    final _ReturnCartLine line = _cart[index];
                                    return _ReturnLineTile(
                                      line: line,
                                      unitName: unitNames[line.unit.id] ??
                                          line.unit.name,
                                      available:
                                          _returnable[line.product.id],
                                      onQuantityChanged: (double q) =>
                                          _updateQuantity(index, q),
                                      onPriceChanged: (double p) =>
                                          _updatePrice(index, p),
                                      onRemove: () => _removeLine(index),
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.s12),
                SizedBox(
                  width: 360,
                  child: Container(
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      border: Border.all(color: scheme.outlineVariant),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(AppSpacing.s14, AppSpacing.s12, AppSpacing.s14, AppSpacing.s12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          DropdownButtonFormField<String?>(
                            initialValue: _selectedCustomerId,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              isDense: true,
                              labelText: 'العميل (اختياري)',
                              prefixIcon:
                                  Icon(Icons.person_outline, size: 18),
                              border: OutlineInputBorder(),
                            ),
                            items: <DropdownMenuItem<String?>>[
                              const DropdownMenuItem<String?>(
                                value: null,
                                child: Text('بدون عميل'),
                              ),
                              for (final Customer c in customers)
                                DropdownMenuItem<String?>(
                                  value: c.id,
                                  child: Text(c.name),
                                ),
                            ],
                            onChanged: _isSubmitting
                                ? null
                                : (String? v) =>
                                    setState(() => _selectedCustomerId = v),
                          ),
                          const SizedBox(height: AppSpacing.s8),
                          const StandaloneReturnHint(),
                          const SizedBox(height: AppSpacing.s8),
                          DropdownButtonFormField<String>(
                            initialValue: _refundMethod,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              isDense: true,
                              labelText: 'طريقة الاسترداد',
                              prefixIcon:
                                  Icon(Icons.payments_outlined, size: 18),
                              border: OutlineInputBorder(),
                            ),
                            items: const <DropdownMenuItem<String>>[
                              DropdownMenuItem<String>(
                                value: RefundMethod.creditNote,
                                child: Text('رصيد (خصم من حساب العميل)'),
                              ),
                            ],
                            onChanged: _isSubmitting
                                ? null
                                : (String? v) {
                                    if (v != null) {
                                      setState(() => _refundMethod = v);
                                    }
                                  },
                          ),
                          const SizedBox(height: AppSpacing.s4),
                          const Text(
                            'المرتجع بدون فاتورة يُضاف رصيدًا فقط: مفيش كاش ومفيش بطاقة.',
                            style: TextStyle(
                              fontSize: AppFontSize.f12,
                              color: AppColors.meta,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.s8),
                          TextField(
                            controller: _notesController,
                            enabled: !_isSubmitting,
                            maxLines: 1,
                            decoration: const InputDecoration(
                              isDense: true,
                              labelText: 'ملاحظات (اختياري)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.s12),
                          // نفس صف الموبايل: لابل في Expanded بدل Spacer.
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  'إجمالي المرتجع',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.s8),
                              Text(
                                AppFormatters.money(_totalAmount),
                                maxLines: 1,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  color: scheme.primary,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.s12),
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: AppButton(
                                  label: 'حفظ كمسودة',
                                  icon: Icons.save_outlined,
                                  variant: AppButtonVariant.secondary,
                                  onPressed: _isSubmitting
                                      ? null
                                      : () => _submit(andConfirm: false),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.s12),
                              Expanded(
                                child: AppButton(
                                  label: 'حفظ وتأكيد',
                                  icon: Icons.check_circle_outline,
                                  isLoading: _isSubmitting,
                                  onPressed: _isSubmitting || _cart.isEmpty
                                      ? null
                                      : () => _submit(andConfirm: true),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _failureMessage(ReturnFailureType type) => switch (type) {
        ReturnFailureType.network => 'تعذّر الاتصال بالخادم.',
        ReturnFailureType.unauthorized => 'انتهت صلاحية الجلسة.',
        ReturnFailureType.notFound => 'المرتجع غير موجود.',
        ReturnFailureType.saleNotConfirmed => 'الفاتورة الأصلية غير مؤكدة.',
        ReturnFailureType.emptyReturn => 'المرتجع بدون بنود.',
        ReturnFailureType.excessiveQuantity => 'الكمية تتجاوز المتاح.',
        ReturnFailureType.standaloneReturnRequiresCustomer => 'اختر عميلًا للمرتجع المستقل.',
        ReturnFailureType.refundExceedsCollected =>
          'قيمة المرتجع أكبر من المدفوع على الفاتورة، ومفيش عميل يتقيّد على رصيده.',
        ReturnFailureType.creditNoteRequiresCustomer =>
          'استرداد الرصيد يتطلب عميلاً.',
        ReturnFailureType.invalidStatusTransition =>
          'لا يمكن التعديل في الحالة الحالية.',
        ReturnFailureType.immutableConfirmedReturn =>
          'المرتجع المؤكد غير قابل للتعديل.',
        ReturnFailureType.referenceNotFound => 'أحد المراجع غير موجود.',
        ReturnFailureType.shiftRequired =>
            'لا يمكن تسجيل حركة كاش بدون وردية مفتوحة. افتح وردية وكمّل.',
        ReturnFailureType.shiftPreviousDayOpen =>
            'فيه وردية مفتوحة من يوم سابق. اقفلها الأول (المعدود والفرق).',
        ReturnFailureType.invalidResponse => 'تعذّر قراءة البيانات.',
        ReturnFailureType.unknown => 'تعذّر إتمام العملية.',
      };
}

class _ReturnLineTile extends StatefulWidget {
  const _ReturnLineTile({
    required this.line,
    required this.unitName,
    required this.onQuantityChanged,
    required this.onPriceChanged,
    required this.onRemove,
    this.available,
  });

  final _ReturnCartLine line;
  final String unitName;

  /// What can still come back of this product, when the count is known.
  final double? available;
  final ValueChanged<double> onQuantityChanged;
  final ValueChanged<double> onPriceChanged;
  final VoidCallback onRemove;

  @override
  State<_ReturnLineTile> createState() => _ReturnLineTileState();
}

class _ReturnLineTileState extends State<_ReturnLineTile> {
  late final TextEditingController _qtyCtrl;
  late final TextEditingController _priceCtrl;

  @override
  void initState() {
    super.initState();
    _qtyCtrl = TextEditingController(text: _fmt(widget.line.quantity));
    _priceCtrl = TextEditingController(text: _fmt(widget.line.unitPrice));
  }

  @override
  void didUpdateWidget(covariant _ReturnLineTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.line.quantity != widget.line.quantity &&
        _qtyCtrl.text != _fmt(widget.line.quantity)) {
      _qtyCtrl.text = _fmt(widget.line.quantity);
    }
    if (oldWidget.line.unitPrice != widget.line.unitPrice &&
        _priceCtrl.text != _fmt(widget.line.unitPrice)) {
      _priceCtrl.text = _fmt(widget.line.unitPrice);
    }
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _priceCtrl.dispose();
    super.dispose();
  }

  static String _fmt(double v) {
    if (v == v.roundToDouble()) return v.toInt().toString();
    return v.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final _ReturnCartLine line = widget.line;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  line.product.name,
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                tooltip: 'حذف',
                icon: Icon(Icons.close, size: 18, color: scheme.error),
                onPressed: widget.onRemove,
              ),
            ],
          ),
          if (widget.available != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.s2, right: AppSpacing.s2),
              child: Text(
                'المتاح للإرجاع: ${AppFormatters.quantity(widget.available!)}',
                style: TextStyle(
                  fontSize: AppFontSize.f11,
                  color: line.quantity > widget.available!
                      ? scheme.error
                      : scheme.onSurfaceVariant,
                ),
              ),
            ),
          const SizedBox(height: AppSpacing.s4),
          Row(
            children: <Widget>[
              SizedBox(
                width: 72,
                child: TextField(
                  controller: _qtyCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: <TextInputFormatter>[
                    const LatinDigitsFormatter(),
                  ],
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: AppFontSize.f13),
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'الكمية',
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: AppSpacing.s6, vertical: AppSpacing.s10),
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (String v) {
                    final double d = double.tryParse(v) ?? 0;
                    if (d > 0) widget.onQuantityChanged(d);
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.s6),
              Text(
                widget.unitName,
                style: TextStyle(fontSize: AppFontSize.f12, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(width: AppSpacing.s8),
              SizedBox(
                width: 92,
                child: TextField(
                  controller: _priceCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: <TextInputFormatter>[
                    const LatinDigitsFormatter(),
                  ],
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: AppFontSize.f13),
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'السعر',
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: AppSpacing.s6, vertical: AppSpacing.s10),
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (String v) {
                    final double d = double.tryParse(v) ?? 0;
                    if (d >= 0) widget.onPriceChanged(d);
                  },
                ),
              ),
              const Spacer(),
              Text(
                AppFormatters.money(line.lineTotal),
                style: TextStyle(
                  color: scheme.primary,
                  fontWeight: FontWeight.w800,
                  fontSize: AppFontSize.f13,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
