// lib/features/purchases/presentation/pages/purchase_return_form_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/money/money.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../cash/domain/entities/cash_entities.dart';
import '../../../cash/presentation/providers/cash_providers.dart';
import '../../../cash/presentation/widgets/shift_gate.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../settings/presentation/providers/company_settings_providers.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/domain/entities/unit.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../../products/presentation/providers/unit_providers.dart';
import '../../../suppliers/domain/entities/supplier.dart';
import '../../../suppliers/presentation/providers/supplier_providers.dart';
import '../../domain/entities/purchase.dart';
import '../../domain/entities/purchase_item.dart';
import '../../domain/entities/purchase_return.dart';
import '../../domain/entities/purchase_return_receipt.dart';
import '../../domain/repositories/purchase_repository.dart';
import '../dialogs/purchase_return_print_dialog.dart';
import '../providers/purchase_providers.dart';
import '../widgets/purchase_support.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../../shared/widgets/app_feedback.dart';
import '../../../../core/utils/post_commit.dart';

/// شاشة تسجيل مرتجع شراء على فاتورة مؤكدة.
///
/// الشاشة بتقرأ بنود الفاتورة وبتورّي لكل بند: المشترى، اللي اترجّع قبل كده،
/// والمتاح. المستخدم بيكتب الكمية الراجعة وطريقة الاسترداد، والحفظ بيروح
/// لـ`create_purchase_return` اللي بتعمل كل حاجة في معاملة واحدة.
class PurchaseReturnFormPage extends ConsumerStatefulWidget {
  const PurchaseReturnFormPage({super.key, required this.purchaseId});

  final String purchaseId;

  @override
  ConsumerState<PurchaseReturnFormPage> createState() =>
      _PurchaseReturnFormPageState();
}

class _PurchaseReturnFormPageState
    extends ConsumerState<PurchaseReturnFormPage> {
  final TextEditingController _notesController = TextEditingController();
  final Map<String, TextEditingController> _quantityControllers =
      <String, TextEditingController>{};

  String _refundMethod = PurchaseRefundMethod.credit;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _notesController.dispose();
    for (final TextEditingController controller
        in _quantityControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  TextEditingController _controllerFor(String purchaseItemId) {
    return _quantityControllers.putIfAbsent(
      purchaseItemId,
      () => TextEditingController(),
    );
  }

  double _quantityOf(String purchaseItemId) {
    final String raw = _controllerFor(purchaseItemId).text.trim();
    return double.tryParse(raw) ?? 0;
  }

  void _snack(String message) {
    showAppMessage(context, message);
  }

  // ---------------------------------------------------------------------------
  // Submitting
  // ---------------------------------------------------------------------------

  /// الاسترداد النقدي/البطاقة بيكتب حركة كاش، وحركة الكاش محتاجة وردية
  /// مفتوحة من نفس اليوم. بدل ما نبعت الطلب ونترفض كله، بنقول للمستخدم
  /// قبلها ونعرض عليه البديل: خصم من مستحق المورد.
  Future<bool> _refundMethodAllowed() async {
    if (!PurchaseRefundMethod.movesCash(_refundMethod)) {
      return true;
    }

    final Shift? shift = await ref.read(activeShiftProvider.future);
    final bool ready =
        shift != null && !shift.isFromPreviousDay(DateTime.now());
    if (ready) {
      return true;
    }

    if (!mounted) {
      return false;
    }

    final String? choice = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('الاسترداد محتاج وردية مفتوحة'),
        content: Text(
          shift == null ? kShiftRequiredMessage : kShiftPreviousDayMessage,
        ),
        actions: <Widget>[
          AppButton(
            label: 'رجوع',
            variant: AppButtonVariant.text,
            onPressed: () => Navigator.of(dialogContext).pop(),
          ),
          AppButton(
            label: 'خصم من مستحق المورد',
            variant: AppButtonVariant.secondary,
            onPressed: () => Navigator.of(dialogContext).pop('credit'),
          ),
          AppButton(
            label: 'افتح وردية',
            onPressed: () => Navigator.of(dialogContext).pop('open'),
          ),
        ],
      ),
    );

    if (!mounted) {
      return false;
    }

    if (choice == 'credit') {
      setState(() => _refundMethod = PurchaseRefundMethod.credit);
      return true;
    }
    if (choice == 'open') {
      return ensureShiftReadyForCash(context, ref);
    }
    return false;
  }

  Future<void> _submit(
    Purchase purchase,
    List<PurchaseItem> items,
    Map<String, double> returned,
  ) async {
    if (_isSubmitting) {
      return;
    }
    FocusScope.of(context).unfocus();

    final List<PurchaseReturnDraft> drafts = <PurchaseReturnDraft>[];
    for (final PurchaseItem item in items) {
      final double quantity = _quantityOf(item.id);
      if (quantity <= 0) {
        continue;
      }
      final double remaining = item.quantity - (returned[item.id] ?? 0);
      if (quantity > remaining) {
        _snack(
          'الكمية المتاحة للإرجاع من هذا البند: '
          '${AppFormatters.quantity(remaining)} فقط.',
        );
        return;
      }
      drafts.add(
        PurchaseReturnDraft(
          purchaseItemId: item.id,
          productId: item.productId,
          unitId: item.unitId,
          quantity: quantity,
        ),
      );
    }

    if (drafts.isEmpty) {
      _snack('حدّد كمية في بند واحد على الأقل.');
      return;
    }

    // مرتجع إجماليه صفر مش مستند مالي: بيحرّك مخزون من غير أي أثر على رصيد
    // المورد، وبيطلع في التقارير بقيمة 0.00 (زي RET-2026-0001/0002). تعديل
    // المخزون له أداة تانية: تسوية المخزون.
    double returnTotal = 0;
    for (final PurchaseReturnDraft draft in drafts) {
      for (final PurchaseItem item in items) {
        if (item.id == draft.purchaseItemId) {
          returnTotal += item.unitCost * draft.quantity;
          break;
        }
      }
    }
    if (returnTotal <= 0.005) {
      _snack(
        'المرتجع إجماليه صفر — لو عايز تعدّل المخزون استخدم تسوية المخزون.',
      );
      return;
    }

    final bool allowed = await _refundMethodAllowed();
    if (!allowed || !mounted) {
      return;
    }

    setState(() => _isSubmitting = true);
    final PurchaseReturn created;
    try {
      created = await ref.read(purchasesProvider.notifier).createPurchaseReturn(
            purchaseId: purchase.id,
            branchId: purchase.branchId,
            supplierId: purchase.supplierId,
            returnDate: DateTime.now(),
            items: drafts,
            refundMethod: _refundMethod,
            notes: _notesController.text,
          );
    } on PurchaseException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _isSubmitting = false);
      showPurchaseError(context, error);
      return;
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() => _isSubmitting = false);
      _snack('تعذّر تسجيل المرتجع. حاول مرة أخرى.');
      return;
    }

    // المرتجع اتسجل في القاعدة (ومعاه حركة مخزون ورصيد المورد). من هنا
    // الرسالة والطباعة والقفل — كلهم بعد الكتابة، وفشلهم مش فشل للمرتجع.
    if (!mounted) return;
    showAppMessage(context, 'تم تسجيل مرتجع شراء ${created.returnNumber}');

    // مسار الطباعة: المستند بيتبني من صفوف القاعدة اللي لسه اتكتبت
    // (`purchase_return_items`)، مش من الكميات اللي على الشاشة.
    await PostCommit.run(
      'طباعة مرتجع الشراء',
      () => _printReturn(created, purchase),
    );

    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  // ---------------------------------------------------------------------------
  // Print
  // ---------------------------------------------------------------------------

  /// يقرأ بنود المرتجع من القاعدة ويعرض الطباعة.
  ///
  /// لو القراءة فشلت بنكمل ونقفل الشاشة عادي: المرتجع اتسجل خلاص، وفشل
  /// الطباعة مش سبب يخلي المستخدم يشك إن العملية راحت.
  Future<void> _printReturn(
    PurchaseReturn created,
    Purchase purchase,
  ) async {
    PurchaseReturnReceipt receipt;
    try {
      final List<PurchaseReturnItemRow> rows =
          await ref.read(purchaseRepositoryProvider).listPurchaseReturnItems(
                created.id,
              );
      final List<Unit> units =
          ref.read(unitsProvider).value ?? const <Unit>[];
      final Map<String, String> unitNames = <String, String>{
        for (final Unit u in units) u.id: u.name,
      };
      final List<Supplier> suppliers =
          ref.read(suppliersProvider).value ?? const <Supplier>[];
      String supplierName = 'مورد محذوف';
      for (final Supplier s in suppliers) {
        if (s.id == created.supplierId) {
          supplierName = s.name;
          break;
        }
      }
      final CompanyContextState contextState =
          ref.read(companyContextProvider);

      receipt = PurchaseReturnReceipt(
        returnId: created.id,
        returnNumber: created.returnNumber,
        returnDate: created.returnDate,
        companyName: contextState.currentCompany?.name ?? '—',
        branchName: contextState.currentBranch?.name ?? '—',
        supplierName: supplierName,
        refundMethod: created.refundMethod,
        purchaseInvoiceNumber: purchase.invoiceNumber,
        lines: <PurchaseReturnReceiptLine>[
          for (final PurchaseReturnItemRow row in rows)
            PurchaseReturnReceiptLine(
              productName: row.productName,
              unitName: unitNames[row.unitId] ?? '—',
              quantity: row.quantity,
              unitCost: row.unitCost,
              lineTotal: row.lineTotal,
            ),
        ],
        total: created.total,
        status: created.status,
        notes: created.notes,
        footer: ref.read(receiptFooterProvider),
      );
    } on Object {
      return;
    }

    if (!mounted) {
      return;
    }
    await showPurchaseReturnPrintDialog(context: context, receipt: receipt);
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<Purchase>> purchasesAsync =
        ref.watch(purchasesProvider);
    final AsyncValue<List<PurchaseItem>> itemsAsync =
        ref.watch(purchaseItemsProvider(widget.purchaseId));
    final AsyncValue<Map<String, double>> returnedAsync =
        ref.watch(purchaseReturnedQuantitiesProvider(widget.purchaseId));
    final AsyncValue<List<Product>> productsAsync = ref.watch(productsProvider);
    final AsyncValue<List<Unit>> unitsAsync = ref.watch(unitsProvider);
    final AsyncValue<List<Supplier>> suppliersAsync =
        ref.watch(suppliersProvider);

    final bool anyLoading = purchasesAsync.isLoading ||
        itemsAsync.isLoading ||
        returnedAsync.isLoading ||
        productsAsync.isLoading ||
        unitsAsync.isLoading ||
        suppliersAsync.isLoading;

    final Object? firstError = purchasesAsync.error ??
        itemsAsync.error ??
        returnedAsync.error ??
        productsAsync.error ??
        unitsAsync.error ??
        suppliersAsync.error;

    final bool desk = isDeskLayout(context);

    return AppShell(
      hideAppBar: desk,
      constrainContentWidth: !desk,
      applyHorizontalPadding: !desk,
      backgroundColor: desk ? Theme.of(context).scaffoldBackgroundColor : null,
      appBar: desk ? null : AppBar(title: const Text('مرتجع شراء')),
      body: Builder(
        builder: (BuildContext context) {
          if (anyLoading) {
            return const AppLoader();
          }

          if (firstError != null) {
            return AppEmptyView(
              icon: Icons.error_outline,
              title: 'تعذّر تحميل الفاتورة',
              message: purchaseErrorMessage(firstError),
            );
          }

          final Purchase? purchase = _findPurchase(
            purchasesAsync.valueOrNull ?? const <Purchase>[],
            widget.purchaseId,
          );

          if (purchase == null) {
            return const AppEmptyView(
              icon: Icons.receipt_long_outlined,
              title: 'فاتورة غير موجودة',
              message: 'مش لاقيين الفاتورة المطلوبة. ارجع لقائمة المشتريات '
                  'وأعد المحاولة.',
            );
          }

          if (!purchase.isConfirmed) {
            return const AppEmptyView(
              icon: Icons.info_outline,
              title: 'الفاتورة مش مؤكدة',
              message: 'المرتجع بيتسجّل على فاتورة شراء مؤكدة فقط.',
            );
          }

          final List<PurchaseItem> items =
              itemsAsync.valueOrNull ?? const <PurchaseItem>[];
          final Map<String, double> returned =
              returnedAsync.valueOrNull ?? const <String, double>{};
          final List<Product> products =
              productsAsync.valueOrNull ?? const <Product>[];
          final List<Unit> units = unitsAsync.valueOrNull ?? const <Unit>[];
          final List<Supplier> suppliers =
              suppliersAsync.valueOrNull ?? const <Supplier>[];

          if (desk) {
            return _buildDesktopBody(
              purchase: purchase,
              items: items,
              returned: returned,
              products: products,
              units: units,
              suppliers: suppliers,
            );
          }

          return _buildBody(
            purchase: purchase,
            items: items,
            returned: returned,
            products: products,
            units: units,
            suppliers: suppliers,
          );
        },
      ),
    );
  }

  Widget _buildBody({
    required Purchase purchase,
    required List<PurchaseItem> items,
    required Map<String, double> returned,
    required List<Product> products,
    required List<Unit> units,
    required List<Supplier> suppliers,
  }) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    double total = 0;
    for (final PurchaseItem item in items) {
      final double quantity = _quantityOf(item.id);
      if (quantity <= 0) {
        continue;
      }
      total += Money.fromDouble(item.unitCost).times(quantity).toDouble();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // الجسم بيتمرر، وشريط الحفظ ثابت تحت: الزر ما يقعدش بره الشاشة على
        // 1600×813 ولا يحتاج المستخدم يلاقي مكان يتمرر فيه عشان يسجّل.
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.s16),
            physics: const AlwaysScrollableScrollPhysics(),
            children: <Widget>[
              _headerCard(purchase, suppliers, scheme),
              const SizedBox(height: AppSpacing.s16),
              Text(
                'البنود',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: AppSpacing.s8),
              if (items.isEmpty)
                const AppEmptyView(
                  icon: Icons.inventory_2_outlined,
                  title: 'الفاتورة بدون بنود',
                  message: 'مفيش بنود في الفاتورة، فمفيش حاجة تترجع.',
                )
              else
                for (final PurchaseItem item in items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.s8),
                    child: _itemCard(
                      item: item,
                      alreadyReturned: returned[item.id] ?? 0,
                      productName: _productName(products, item.productId),
                      unitName: _unitName(units, item.unitId),
                    ),
                  ),
              const SizedBox(height: AppSpacing.s16),
              Text(
                'طريقة الاسترداد',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: AppSpacing.s8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final String method in PurchaseRefundMethod.values)
                    ChoiceChip(
                      label: Text(PurchaseRefundMethod.label(method)),
                      selected: _refundMethod == method,
                      onSelected: _isSubmitting
                          ? null
                          : (bool selected) {
                              if (!selected) {
                                return;
                              }
                              setState(() => _refundMethod = method);
                            },
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.s16),
              AppTextField(
                controller: _notesController,
                label: 'ملاحظات (اختياري)',
                maxLines: 2,
                enabled: !_isSubmitting,
              ),
              const SizedBox(height: AppSpacing.s24),
            ],
          ),
        ),
        _submitBar(
          total: total,
          scheme: scheme,
          theme: theme,
          onSubmit: () => _submit(purchase, items, returned),
        ),
      ],
    );
  }


  /// الويندوز: البنود في العمود الواسع، وفاتورة الشراء وطريقة الاسترداد
  /// وقيمة المرتجع وزر التسجيل في عمود جانبي ثابت — نفس الحالة ونفس
  /// `_submit` بالظبط، الشكل بس.
  Widget _buildDesktopBody({
    required Purchase purchase,
    required List<PurchaseItem> items,
    required Map<String, double> returned,
    required List<Product> products,
    required List<Unit> units,
    required List<Supplier> suppliers,
  }) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    double total = 0;
    for (final PurchaseItem item in items) {
      final double quantity = _quantityOf(item.id);
      if (quantity <= 0) {
        continue;
      }
      total += Money.fromDouble(item.unitCost).times(quantity).toDouble();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.s14, AppSpacing.s12, AppSpacing.s14, AppSpacing.s0),
          child: Row(
            children: <Widget>[
              IconButton(
                onPressed: _isSubmitting
                    ? null
                    : () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_forward),
                tooltip: 'رجوع',
              ),
              const SizedBox(width: AppSpacing.s4),
              Text(
                'مرتجع شراء',
                style: theme.textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(width: AppSpacing.s10),
              Expanded(
                child: Text(
                  'حدّد الكميات المرتجعة وطريقة الاسترداد، وبعدها سجّل المرتجع.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(AppSpacing.s14, AppSpacing.s12, AppSpacing.s14, AppSpacing.s20),
                  children: <Widget>[
                    Text(
                      'البنود',
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: AppSpacing.s8),
                            if (items.isEmpty)
          const AppEmptyView(
            icon: Icons.inventory_2_outlined,
            title: 'الفاتورة بدون بنود',
            message: 'مفيش بنود في الفاتورة، فمفيش حاجة تترجع.',
          )
        else
          for (final PurchaseItem item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.s8),
              child: _itemCard(
                item: item,
                alreadyReturned: returned[item.id] ?? 0,
                productName: _productName(products, item.productId),
                unitName: _unitName(units, item.unitId),
              ),
            ),
        const SizedBox(height: AppSpacing.s16),
                    const SizedBox(height: AppSpacing.s16),
                    AppTextField(
                      controller: _notesController,
                      label: 'ملاحظات (اختياري)',
                      maxLines: 2,
                      enabled: !_isSubmitting,
                    ),
                    const SizedBox(height: AppSpacing.s24),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.s12),
              SizedBox(
                width: 380,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.only(top: AppSpacing.s12),
                        children: <Widget>[
                          _headerCard(purchase, suppliers, scheme),
                          const SizedBox(height: AppSpacing.s16),
                          Text(
                            'طريقة الاسترداد',
                            style: theme.textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: AppSpacing.s8),
                                  Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (final String method in PurchaseRefundMethod.values)
              ChoiceChip(
                label: Text(PurchaseRefundMethod.label(method)),
                selected: _refundMethod == method,
                onSelected: _isSubmitting
                    ? null
                    : (bool selected) {
                        if (!selected) {
                          return;
                        }
                        setState(() => _refundMethod = method);
                      },
              ),
          ],
        ),
                          const SizedBox(height: AppSpacing.s16),
                        ],
                      ),
                    ),
                    _submitBar(
                      total: total,
                      scheme: scheme,
                      theme: theme,
                      onSubmit: () => _submit(purchase, items, returned),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// شريط ثابت أسفل الشاشة: قيمة المرتجع وزر التسجيل، مش جزء من المحتوى
  /// اللي بيتمرر.
  Widget _submitBar({
    required double total,
    required ColorScheme scheme,
    required ThemeData theme,
    required VoidCallback onSubmit,
  }) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.s16, AppSpacing.s10, AppSpacing.s16, AppSpacing.s10),
          child: Row(
            children: <Widget>[
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'قيمة المرتجع',
                    style: theme.textTheme.bodySmall,
                  ),
                  Text(
                    AppFormatters.money(total),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: scheme.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: AppSpacing.s16),
              Expanded(
                child: AppButton(
                  label: 'تسجيل المرتجع',
                  icon: Icons.keyboard_return_outlined,
                  expanded: true,
                  isLoading: _isSubmitting,
                  onPressed: _isSubmitting ? null : onSubmit,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _headerCard(
    Purchase purchase,
    List<Supplier> suppliers,
    ColorScheme scheme,
  ) {
    final ThemeData theme = Theme.of(context);
    final String invoiceLabel =
        purchase.hasInvoiceNumber ? '${purchase.invoiceNumber}' : '—';

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'فاتورة رقم $invoiceLabel',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: AppSpacing.s4),
            Text(
              'المورد: ${_supplierName(suppliers, purchase.supplierId)}',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.s4),
            Text(
              'إجمالي الفاتورة: ${AppFormatters.money(purchase.total)}',
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }

  Widget _itemCard({
    required PurchaseItem item,
    required double alreadyReturned,
    required String productName,
    required String unitName,
  }) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final double remaining = item.quantity - alreadyReturned;
    final bool fullyReturned = remaining <= 0;

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    productName,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: AppSpacing.s4),
                  Text(
                    'المشتريات: ${AppFormatters.quantity(item.quantity)} '
                    '$unitName · اترجّع: '
                    '${AppFormatters.quantity(alreadyReturned)} · المتاح: '
                    '${AppFormatters.quantity(remaining < 0 ? 0 : remaining)}',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.s2),
                  Text(
                    'تكلفة الوحدة: ${AppFormatters.money(item.unitCost)}',
                    style: theme.textTheme.bodySmall,
                  ),
                  if (fullyReturned) ...<Widget>[
                    const SizedBox(height: AppSpacing.s4),
                    Text(
                      'اترجّع بالكامل',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: scheme.error),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.s12),
            SizedBox(
              width: 110,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.s4, right: AppSpacing.s4),
                    child: Text('المرتجع', style: theme.textTheme.bodySmall),
                  ),
                  AppTextField(
                    controller: _controllerFor(item.id),
                    // «0» ظاهر في الخانة الفاضية بدل مربع مبيّنش فيه حاجة.
                    hint: '0',
                    enabled: !_isSubmitting && !fullyReturned,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (String _) => setState(() {}),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Lookup helpers
  // ---------------------------------------------------------------------------

  static Purchase? _findPurchase(List<Purchase> purchases, String id) {
    for (final Purchase purchase in purchases) {
      if (purchase.id == id) {
        return purchase;
      }
    }
    return null;
  }

  static String _productName(List<Product> products, String productId) {
    for (final Product product in products) {
      if (product.id == productId) {
        return product.name;
      }
    }
    return 'صنف محذوف';
  }

  static String _unitName(List<Unit> units, String unitId) {
    for (final Unit unit in units) {
      if (unit.id == unitId) {
        return unit.name;
      }
    }
    return '';
  }

  static String _supplierName(List<Supplier> suppliers, String supplierId) {
    for (final Supplier supplier in suppliers) {
      if (supplier.id == supplierId) {
        return supplier.name;
      }
    }
    return 'مورد محذوف';
  }
}
