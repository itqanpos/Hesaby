// lib/features/sales/presentation/pages/sale_form_page.dart

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../app/router.dart';
import '../../../../core/money/money.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/domain/entities/unit.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../../products/presentation/providers/unit_providers.dart';
import '../../domain/entities/sale_entities.dart';
import '../../domain/entities/sale_payment.dart';
import '../../domain/repositories/sales_repository.dart';
import '../../domain/sale_totals.dart';
import '../../../cash/presentation/providers/cash_providers.dart';
import '../../../cash/presentation/widgets/shift_gate.dart';
import '../providers/sales_providers.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../shared/utils/server_error_message.dart';

/// Sale form page — creates or edits a draft sale.
///
/// Pass [saleId] to edit an existing draft, or leave it `null` to create a
/// new sale. Confirming from this page is a two-step action: save the
/// draft, then trigger the confirm.
///
/// Rebuild strategy:
/// The page listens directly to every item's `TextEditingController` (via
/// [addListener]) instead of relying on the widgets' `onChanged` callbacks.
/// This guarantees that the totals section is recomputed on every keystroke,
/// regardless of focus, input method, or paste, and avoids stale line
/// totals.
class SaleFormPage extends ConsumerStatefulWidget {
  const SaleFormPage({super.key, this.saleId});

  /// When non-null, the page loads and edits the given draft sale.
  final String? saleId;

  @override
  ConsumerState<SaleFormPage> createState() => _SaleFormPageState();
}

class _SaleFormPageState extends ConsumerState<SaleFormPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _invoiceNumberController =
      TextEditingController();
  final TextEditingController _discountController =
      TextEditingController(text: '0');
  final TextEditingController _taxController = TextEditingController(text: '0');
  final TextEditingController _paidController = TextEditingController(text: '0');
  final TextEditingController _notesController = TextEditingController();

  DateTime _saleDate = DateTime.now();
  String? _customerId;

  /// Payment method recorded for the paid amount of a new sale.
  /// Values match the `sale_payments.payment_method` check constraint.
  String _paymentMethod = 'cash';
  final List<_DraftItem> _items = <_DraftItem>[];

  bool _isLoadingExisting = false;
  bool _isSubmitting = false;
  SalesFailureType? _failureType;

  bool get _isEditMode => widget.saleId != null;

  @override
  void initState() {
    super.initState();
    // The header controllers drive the totals too.
    _discountController.addListener(_onAnyInputChanged);
    _taxController.addListener(_onAnyInputChanged);
    _paidController.addListener(_onAnyInputChanged);

    if (_isEditMode) {
      _isLoadingExisting = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _loadExisting();
      });
    } else {
      _addEmptyItem();
    }
  }

  @override
  void dispose() {
    _discountController.removeListener(_onAnyInputChanged);
    _taxController.removeListener(_onAnyInputChanged);
    _paidController.removeListener(_onAnyInputChanged);

    _invoiceNumberController.dispose();
    _discountController.dispose();
    _taxController.dispose();
    _paidController.dispose();
    _notesController.dispose();

    for (final _DraftItem item in _items) {
      _detachItemListeners(item);
      item.dispose();
    }
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Controller listeners
  // ---------------------------------------------------------------------------

  void _onAnyInputChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _attachItemListeners(_DraftItem item) {
    item.quantityController.addListener(_onAnyInputChanged);
    item.unitPriceController.addListener(_onAnyInputChanged);
  }

  void _detachItemListeners(_DraftItem item) {
    item.quantityController.removeListener(_onAnyInputChanged);
    item.unitPriceController.removeListener(_onAnyInputChanged);
  }

  // ---------------------------------------------------------------------------
  // Initial load (edit mode)
  // ---------------------------------------------------------------------------

  Future<void> _loadExisting() async {
    final String? saleId = widget.saleId;
    if (saleId == null) {
      return;
    }
    try {
      final Sale sale =
          await ref.read(salesRepositoryProvider).getSale(saleId);
      final List<SaleItem> items = await ref
          .read(salesRepositoryProvider)
          .listSaleItems(saleId);
      if (!mounted) {
        return;
      }
      setState(() {
        _saleDate = sale.saleDate.toLocal();
        _customerId = sale.customerId;
        _invoiceNumberController.text = sale.invoiceNumber ?? '';
        _discountController.text = Money.fromDouble(sale.discount).toString();
        _taxController.text = Money.fromDouble(sale.taxAmount).toString();
        _paidController.text = Money.fromDouble(sale.paidAmount).toString();
        _notesController.text = sale.notes ?? '';

        for (final _DraftItem item in _items) {
          _detachItemListeners(item);
          item.dispose();
        }
        _items.clear();

        for (final SaleItem entity in items) {
          final _DraftItem item = _DraftItem.fromEntity(entity);
          _attachItemListeners(item);
          _items.add(item);
        }

        if (_items.isEmpty) {
          _addEmptyItemInternal();
        }

        _isLoadingExisting = false;
      });
    } on SaleException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isLoadingExisting = false;
        _failureType = error.type;
      });
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _isLoadingExisting = false;
        _failureType = SalesFailureType.unknown;
      });
    }
  }

  // ---------------------------------------------------------------------------
  // Items management
  // ---------------------------------------------------------------------------

  void _addEmptyItem() {
    setState(_addEmptyItemInternal);
  }

  /// Adds an empty item to [\_items] and attaches its listeners.
  ///
  /// Callers must ensure a `setState` wraps this call (or call it from inside
  /// one) so that the page rebuilds.
  void _addEmptyItemInternal() {
    final _DraftItem item = _DraftItem.empty();
    _attachItemListeners(item);
    _items.add(item);
  }

  void _removeItem(int index) {
    setState(() {
      final _DraftItem removed = _items.removeAt(index);
      _detachItemListeners(removed);
      removed.dispose();
      if (_items.isEmpty) {
        _addEmptyItemInternal();
      }
    });
  }

  // ---------------------------------------------------------------------------
  // Totals
  // ---------------------------------------------------------------------------

  /// Exact totals for the current items and header fields.
  ///
  /// Every amount is computed in [Money] and converted to a double only
  /// for display or for the database payload, so a cart of `3 x 0.10`
  /// totals `0.30` and a `0.30` payment is accepted.
  SaleTotals get _totals => SaleTotals.compute(
        lines: _items.map(
          (_DraftItem item) =>
              (quantity: item.quantity, unitPrice: item.unitPrice),
        ),
        discount: _discountController.text,
        tax: _taxController.text,
      );

  double get _subtotal => _totals.subtotal.toDouble();
  double get _discount => _totals.discount.toDouble();
  double get _taxAmount => _totals.taxAmount.toDouble();
  double get _total => _totals.total.toDouble();

  /// Amount typed into the paid field, as an exact amount. Drives the
  /// payment-method selector: a fully unpaid invoice stays credit and asks
  /// for no method.
  Money get _paidMoney => Money.parseOrZero(_paidController.text);

  /// Amount typed into the paid field.
  double get _paidAmount => _paidMoney.toDouble();

  // ---------------------------------------------------------------------------
  // Submission
  // ---------------------------------------------------------------------------

  List<SaleItemDraft>? _collectItems() {
    final List<SaleItemDraft> result = <SaleItemDraft>[];
    for (final _DraftItem item in _items) {
      if (item.productId == null) {
        continue;
      }
      if (item.unitId == null) {
        showAppMessage(context, 'اختر وحدة الصنف الأول.');
        return null;
      }
      if (item.quantity <= 0 || item.unitPrice < 0) {
        setState(() => _failureType = SalesFailureType.invalidResponse);
        return null;
      }
      result.add(
        SaleItemDraft(
          productId: item.productId!,
          unitId: item.unitId!,
          quantity: item.quantity,
          unitPrice: item.unitPrice,
          notes: item.notes,
        ),
      );
    }
    return result;
  }

  Future<void> _submit({required bool andConfirm}) async {
    FocusScope.of(context).unfocus();

    if (_failureType != null) {
      setState(() => _failureType = null);
    }

    final bool isValid = _formKey.currentState?.validate() ?? false;
    if (!isValid) {
      return;
    }

    final String? customerId = _customerId;
    if (customerId == null || customerId.isEmpty) {
      setState(() => _failureType = SalesFailureType.customerNotFound);
      return;
    }

    final CompanyContextState contextState =
        ref.read(companyContextProvider);
    final String? branchId = contextState.currentBranch?.id;
    if (branchId == null) {
      setState(() => _failureType = SalesFailureType.branchNotFound);
      return;
    }

    final List<SaleItemDraft>? items = _collectItems();
    if (items == null) {
      return;
    }

    if (andConfirm && items.isEmpty) {
      setState(() => _failureType = SalesFailureType.emptySale);
      return;
    }

    final Money paidMoney = _paidMoney;
    if (paidMoney.isNegative || !_totals.canPay(paidMoney)) {
      setState(() => _failureType = SalesFailureType.invalidPayment);
      return;
    }
    final double paidAmount = paidMoney.toDouble();

    // A cash sale is money in the drawer, and the drawer belongs to a person
    // and to a day. Ask for the shift here, before anything is written, and
    // carry its id on the leg so the database stamps the movement with it.
    String? cashShiftId;
    if (paidAmount > 0 && _paymentMethod == 'cash') {
      final bool ready = await ensureShiftReadyForCash(context, ref);
      if (!ready || !mounted) {
        return;
      }
      cashShiftId = await resolveCashShiftId(ref, at: DateTime.now());
    }

    // The payment legs travel with the invoice, so the sale and its
    // payment are written in one transaction. The cash movement is
    // recorded when the invoice is confirmed.
    final List<SalePayment> salePayments = paidAmount > 0
        ? <SalePayment>[
            SalePayment(
              amount: paidAmount,
              method: _paymentMethod,
              shiftId: cashShiftId,
            ),
          ]
        : const <SalePayment>[];

    setState(() => _isSubmitting = true);

    final SalesNotifier notifier = ref.read(salesProvider.notifier);
    final String invoiceNumber = _invoiceNumberController.text.trim();
    final String notes = _notesController.text.trim();

    // منع التكرار: مسودتين بنفس رقم الفاتورة = نفس الفاتورة مرتين. بنرفض
    // الحفظ وبنوري المستخدم المسودة الموجودة يفتحها ويعدّلها.
    if (!_isEditMode && invoiceNumber.isNotEmpty) {
      Sale? existing;
      try {
        existing = await notifier.findDraftByInvoiceNumber(invoiceNumber);
      } on Object {
        existing = null;
      }
      if (!mounted) return;
      if (existing != null) {
        final bool? open = await showDialog<bool>(
          context: context,
          builder: (BuildContext dialogContext) => AlertDialog(
            title: const Text('فيه مسودة بالرقم ده'),
            content: Text(
              'الفاتورة رقم $invoiceNumber محفوظة كمسودة. افتحها وعدّل '
              'بدل ما تعمل مسودة تانية بنفس الرقم.',
            ),
            actions: <Widget>[
              AppButton(
                label: 'رجوع',
                variant: AppButtonVariant.text,
                onPressed: () => Navigator.of(dialogContext).pop(false),
              ),
              AppButton(
                label: 'افتح المسودة',
                onPressed: () => Navigator.of(dialogContext).pop(true),
              ),
            ],
          ),
        );
        if (!mounted) return;
        setState(() => _isSubmitting = false);
        if (open == true && mounted) {
          await context.pushNamed(
            AppRouter.saleDetailName,
            pathParameters: <String, String>{'id': existing.id},
          );
        }
        return;
      }
    }

    try {
      Sale saved;
      if (_isEditMode) {
        saved = await notifier.updateDraft(
          saleId: widget.saleId!,
          branchId: branchId,
          customerId: customerId,
          saleDate: _saleDate,
          items: items,
          invoiceNumber: invoiceNumber.isEmpty ? null : invoiceNumber,
          discount: _discount,
          taxAmount: _taxAmount,
          paidAmount: paidAmount,
          notes: notes.isEmpty ? null : notes,
          payments: salePayments,
        );
      } else {
        saved = await notifier.createSale(
          branchId: branchId,
          customerId: customerId,
          saleDate: _saleDate,
          items: items,
          invoiceNumber: invoiceNumber.isEmpty ? null : invoiceNumber,
          discount: _discount,
          taxAmount: _taxAmount,
          paidAmount: paidAmount,
          notes: notes.isEmpty ? null : notes,
          payments: salePayments,
        );
      }

      if (andConfirm) {
        await notifier.confirmSale(saved.id);
      }

    } on SaleException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isSubmitting = false;
        _failureType = error.type;
      });
      return;
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _isSubmitting = false;
        _failureType = SalesFailureType.unknown;
      });
      return;
    }

    // الفاتورة اتحفظت (واتأكدت لو andConfirm). رسالة النجاح والرجوع بره
    // الـtry: أي استثناء فيهم كان بيظهر كفشل على فاتورة اتحفظت فعلًا.
    if (!mounted) {
      return;
    }
    // رسالة نجاح قبل الرجوع: الحفظ كان بينجح ويسيب المستخدم على القايمة من
    // غير أي تأكيد، فيفتكر إن الضغطة ماعملتش حاجة.
    showAppMessage(context, andConfirm ? 'تم حفظ الفاتورة وتأكيدها' : 'تم حفظ المسودة');
    Navigator.of(context).pop(true);
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    if (_isLoadingExisting) {
      return AppShell(
        appBar: AppBar(title: const Text('تعديل فاتورة')),
        body: const AppLoader(),
      );
    }

    final AsyncValue<List<Customer>> customersAsync =
        ref.watch(customersProvider);
    final AsyncValue<List<Product>> productsAsync =
        ref.watch(productsProvider);
    final AsyncValue<List<Unit>> unitsAsync = ref.watch(unitsProvider);

    final bool anyLoading = customersAsync.isLoading ||
        productsAsync.isLoading ||
        unitsAsync.isLoading;
    final Object? firstError =
        customersAsync.error ?? productsAsync.error ?? unitsAsync.error;

    return AppShell(
      appBar: isDeskLayout(context)
          ? null
          : AppBar(
              title: Text(_isEditMode ? 'تعديل فاتورة' : 'فاتورة بيع جديدة'),
            ),
      hideAppBar: isDeskLayout(context),
      constrainContentWidth: !isDeskLayout(context),
      applyHorizontalPadding: !isDeskLayout(context),
      body: Builder(
        builder: (BuildContext context) {
          if (anyLoading) {
            return const AppLoader();
          }
          if (firstError != null) {
            return AppErrorView(
              title: 'تعذّر تحميل البيانات',
              message: _errorMessage(firstError),
              retryLabel: 'إعادة المحاولة',
              onRetry: () {
                ref.invalidate(customersProvider);
                ref.invalidate(productsProvider);
                ref.invalidate(unitsProvider);
              },
            );
          }

          final List<Customer> customers =
              customersAsync.value ?? const <Customer>[];
          final List<Product> products =
              productsAsync.value ?? const <Product>[];
          final List<Unit> units = unitsAsync.value ?? const <Unit>[];

          // الويندوز: البنود على الشمال، والإجماليات والزرار على اليمين.
          if (isDeskLayout(context)) {
            return Form(
              key: _formKey,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(AppSpacing.s14, AppSpacing.s12, AppSpacing.s14, AppSpacing.s16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      _isEditMode ? 'تعديل فاتورة' : 'فاتورة بيع جديدة',
                      style: Theme.of(context)
                          .textTheme
                          .headlineSmall
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: AppSpacing.s10),
                    _buildHeaderSection(customers: customers),
                    const SizedBox(height: AppSpacing.s12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              _buildItemsSection(
                                products: products,
                                units: units,
                              ),
                              const SizedBox(height: AppSpacing.s12),
                              _buildNotesSection(),
                              if (_failureType != null) ...<Widget>[
                                const SizedBox(height: AppSpacing.s12),
                                if (_failureType ==
                                    SalesFailureType.shiftRequired)
                                  const CashShiftRequiredBanner()
                                else
                                  _FailureBanner(
                                    message: _failureMessage(_failureType!),
                                  ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.s12),
                        SizedBox(
                          width: 360,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              _buildTotalsSection(),
                              const SizedBox(height: AppSpacing.s12),
                              _buildActions(),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }

          return Form(
            key: _formKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: AppSpacing.s24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _buildHeaderSection(customers: customers),
                  const SizedBox(height: AppSpacing.s16),
                  _buildItemsSection(products: products, units: units),
                  const SizedBox(height: AppSpacing.s16),
                  _buildTotalsSection(),
                  const SizedBox(height: AppSpacing.s16),
                  _buildNotesSection(),
                  if (_failureType != null) ...<Widget>[
                    const SizedBox(height: AppSpacing.s12),
                    if (_failureType == SalesFailureType.shiftRequired)
                      const CashShiftRequiredBanner()
                    else
                      _FailureBanner(message: _failureMessage(_failureType!)),
                  ],
                  const SizedBox(height: AppSpacing.s24),
                  _buildActions(),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildHeaderSection({required List<Customer> customers}) {
    final ThemeData theme = Theme.of(context);
    final DateFormat dateTimeFormat = DateFormat.yMd('ar_EG').add_Hm();

    final Set<String> knownIds = <String>{
      for (final Customer customer in customers) customer.id,
    };
    final String? currentCustomer =
        (_customerId != null && knownIds.contains(_customerId))
            ? _customerId
            : null;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('بيانات الفاتورة', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.s12),
            DropdownButtonFormField<String>(
              initialValue: currentCustomer,
              isExpanded: true,
              hint: const Text('اختر العميل'),
              decoration: const InputDecoration(
                labelText: 'العميل',
                border: OutlineInputBorder(),
              ),
              items: <DropdownMenuItem<String>>[
                for (final Customer customer in customers)
                  DropdownMenuItem<String>(
                    value: customer.id,
                    child: Text(customer.name),
                  ),
              ],
              onChanged: _isSubmitting
                  ? null
                  : (String? value) {
                      setState(() => _customerId = value);
                    },
              validator: (String? value) {
                if (value == null || value.isEmpty) {
                  return 'الرجاء اختيار العميل';
                }
                return null;
              },
            ),
            const SizedBox(height: AppSpacing.s12),
            InkWell(
              onTap: _isSubmitting
                  ? null
                  : () async {
                      final DateTime? picked = await showDatePicker(
                        context: context,
                        initialDate: _saleDate,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) {
                        setState(() => _saleDate = picked);
                      }
                    },
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'تاريخ الفاتورة',
                  border: OutlineInputBorder(),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text(dateTimeFormat.format(_saleDate)),
                    const Icon(Icons.calendar_today_outlined, size: 18),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.s12),
            AppTextField(
              controller: _invoiceNumberController,
              label: 'رقم الفاتورة — اختياري',
              hint: 'مثال: SL-2026-001',
              enabled: !_isSubmitting,
              validator: (String? value) {
                final String trimmed = value?.trim() ?? '';
                if (trimmed.isEmpty) {
                  return null;
                }
                if (trimmed.length > 64) {
                  return 'رقم الفاتورة طويل جدًا';
                }
                return null;
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildItemsSection({
    required List<Product> products,
    required List<Unit> units,
  }) {
    final ThemeData theme = Theme.of(context);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'بنود الفاتورة',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                AppButton(
                  label: 'إضافة بند',
                  icon: Icons.add,
                  variant: AppButtonVariant.secondary,
                  size: AppButtonSize.small,
                  onPressed: _isSubmitting ? null : _addEmptyItem,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s12),
            for (int i = 0; i < _items.length; i++)
              Padding(
                padding: EdgeInsets.only(
                  bottom: i == _items.length - 1 ? AppSpacing.s0 : AppSpacing.s12,
                ),
                child: _ItemRow(
                  item: _items[i],
                  products: products,
                  units: units,
                  enabled: !_isSubmitting,
                  onChanged: _onAnyInputChanged,
                  onRemove:
                      _items.length > 1 ? () => _removeItem(i) : null,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTotalsSection() {
    final ThemeData theme = Theme.of(context);
    final NumberFormat moneyFormat = NumberFormat.currency(
      locale: 'ar_EG',
      symbol: AppFormatters.amountPrefix,
      decimalDigits: 2,
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('الإجماليات', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.s12),
            Row(
              children: <Widget>[
                Expanded(
                  child: AppTextField(
                    controller: _discountController,
                    label: 'الخصم',
                    enabled: !_isSubmitting,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: _validateNonNegative,
                  ),
                ),
                const SizedBox(width: AppSpacing.s12),
                Expanded(
                  child: AppTextField(
                    controller: _taxController,
                    label: 'الضريبة',
                    enabled: !_isSubmitting,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: _validateNonNegative,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s12),
            _totalLine('المجموع الفرعي', moneyFormat.format(_subtotal)),
            const SizedBox(height: AppSpacing.s4),
            _totalLine('الخصم', moneyFormat.format(_discount)),
            const SizedBox(height: AppSpacing.s4),
            _totalLine('الضريبة', moneyFormat.format(_taxAmount)),
            const Divider(height: 20),
            _totalLine(
              'الإجمالي',
              moneyFormat.format(_total),
              emphasized: true,
            ),
            const SizedBox(height: AppSpacing.s12),
            AppTextField(
              controller: _paidController,
              label: 'المبلغ المدفوع',
              enabled: !_isSubmitting,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: (String? value) {
                final String trimmed = value?.trim() ?? '';
                if (trimmed.isEmpty) {
                  return null;
                }
                final Money? parsed = Money.tryParse(trimmed);
                if (parsed == null) {
                  return 'الرجاء إدخال رقم صحيح';
                }
                if (parsed.isNegative) {
                  return 'لا يمكن أن يكون المبلغ سالبًا';
                }
                if (parsed > _totals.total) {
                  return 'لا يمكن أن يزيد المدفوع عن الإجمالي';
                }
                return null;
              },
            ),
            // New sales only: an edited draft may already have payment
            // rows, so the method is not recorded from this page.
            if (!_isEditMode && _paidAmount > 0) ...[
              const SizedBox(height: AppSpacing.s12),
              DropdownButtonFormField<String>(
                initialValue: _paymentMethod,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'طريقة الدفع',
                  border: OutlineInputBorder(),
                ),
                items: const <DropdownMenuItem<String>>[
                  DropdownMenuItem<String>(
                    value: 'cash',
                    child: Text('نقدي'),
                  ),
                  DropdownMenuItem<String>(
                    value: 'card',
                    child: Text('بطاقة'),
                  ),
                  DropdownMenuItem<String>(
                    value: 'instapay',
                    child: Text('InstaPay'),
                  ),
                  DropdownMenuItem<String>(
                    value: 'bank_transfer',
                    child: Text('تحويل بنكي'),
                  ),
                ],
                onChanged: _isSubmitting
                    ? null
                    : (String? value) {
                        if (value != null) {
                          setState(() => _paymentMethod = value);
                        }
                      },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _totalLine(String label, String value, {bool emphasized = false}) {
    final ThemeData theme = Theme.of(context);
    return Row(
      children: <Widget>[
        Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
        Text(
          value,
          style: emphasized
              ? theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.primary,
                )
              : theme.textTheme.bodyMedium,
        ),
      ],
    );
  }

  Widget _buildNotesSection() {
    return AppTextField(
      controller: _notesController,
      label: 'ملاحظات — اختياري',
      enabled: !_isSubmitting,
      maxLines: 3,
      validator: (String? value) {
        final String trimmed = value?.trim() ?? '';
        if (trimmed.length > 2000) {
          return 'الملاحظات طويلة جدًا (الحد الأقصى 2000 حرف)';
        }
        return null;
      },
    );
  }

  Widget _buildActions() {
    return Row(
      children: <Widget>[
        Expanded(
          child: AppButton(
            label: 'حفظ كمسودة',
            variant: AppButtonVariant.secondary,
            isLoading: _isSubmitting,
            onPressed: _isSubmitting
                ? null
                : () => _submit(andConfirm: false),
          ),
        ),
        const SizedBox(width: AppSpacing.s12),
        Expanded(
          child: AppButton(
            label: 'حفظ وتأكيد',
            isLoading: _isSubmitting,
            onPressed: _isSubmitting
                ? null
                : () => _submit(andConfirm: true),
          ),
        ),
      ],
    );
  }

  String? _validateNonNegative(String? value) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return null;
    }
    final double? parsed = double.tryParse(trimmed);
    if (parsed == null) {
      return 'الرجاء إدخال رقم صحيح';
    }
    if (parsed < 0) {
      return 'لا يمكن أن تكون القيمة سالبة';
    }
    return null;
  }
}

// -----------------------------------------------------------------------------
// Draft item
// -----------------------------------------------------------------------------

/// Mutable editing state for one sale line.
///
/// The numeric values are read **directly from the controllers** every time
/// they are requested. This removes any possibility of stale values: if the
/// widget displays "500", the getter returns 500.
class _DraftItem {
  _DraftItem({
    this.productId,
    this.unitId,
    required this.quantityController,
    required this.unitPriceController,
    this.notes,
  });

  factory _DraftItem.empty() => _DraftItem(
        quantityController: TextEditingController(text: '1'),
        unitPriceController: TextEditingController(text: '0'),
      );

  factory _DraftItem.fromEntity(SaleItem entity) => _DraftItem(
        productId: entity.productId,
        unitId: entity.unitId,
        quantityController: TextEditingController(
          text: _formatNumber(entity.quantity),
        ),
        unitPriceController: TextEditingController(
          text: _formatNumber(entity.unitPrice),
        ),
        notes: entity.notes,
      );

  String? productId;
  String? unitId;
  final TextEditingController quantityController;
  final TextEditingController unitPriceController;
  String? notes;

  double get quantity => double.tryParse(quantityController.text.trim()) ?? 0;

  double get unitPrice => double.tryParse(unitPriceController.text.trim()) ?? 0;

  double get lineTotal => SaleTotals.lineTotal(
        quantity: quantity,
        unitPrice: unitPrice,
      ).toDouble();

  void dispose() {
    quantityController.dispose();
    unitPriceController.dispose();
  }

  static String _formatNumber(double value) {
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return value.toString();
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.item,
    required this.products,
    required this.units,
    required this.enabled,
    required this.onChanged,
    required this.onRemove,
  });

  final _DraftItem item;
  final List<Product> products;
  final List<Unit> units;
  final bool enabled;
  final VoidCallback onChanged;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final NumberFormat moneyFormat = NumberFormat.currency(
      locale: 'ar_EG',
      symbol: AppFormatters.amountPrefix,
      decimalDigits: 2,
    );

    final Set<String> productIds = <String>{
      for (final Product product in products) product.id,
    };
    final String? currentProduct =
        (item.productId != null && productIds.contains(item.productId))
            ? item.productId
            : null;

    final List<Unit> availableUnits = _unitsForProduct(item.productId);

    final Set<String> availableUnitIds = <String>{
      for (final Unit unit in availableUnits) unit.id,
    };
    final String? currentUnit =
        (item.unitId != null && availableUnitIds.contains(item.unitId))
            ? item.unitId
            : null;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: currentProduct,
                    isExpanded: true,
                    hint: const Text('اختر منتجًا'),
                    decoration: const InputDecoration(
                      labelText: 'المنتج',
                      border: OutlineInputBorder(),
                    ),
                    items: <DropdownMenuItem<String>>[
                      for (final Product product in products)
                        DropdownMenuItem<String>(
                          value: product.id,
                          child: Text(product.name),
                        ),
                    ],
                    onChanged: enabled
                        ? (String? value) {
                            item.productId = value;
                            item.unitId = null;
                            onChanged();
                          }
                        : null,
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                if (onRemove != null)
                  IconButton(
                    tooltip: 'حذف البند',
                    onPressed: enabled ? onRemove : null,
                    icon: const Icon(Icons.delete_outline),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.s8),
            Row(
              children: <Widget>[
                Expanded(
                  flex: 3,
                  child: DropdownButtonFormField<String>(
                    initialValue: currentUnit,
                    isExpanded: true,
                    hint: const Text('الوحدة'),
                    decoration: const InputDecoration(
                      labelText: 'الوحدة',
                      border: OutlineInputBorder(),
                    ),
                    items: <DropdownMenuItem<String>>[
                      for (final Unit unit in availableUnits)
                        DropdownMenuItem<String>(
                          value: unit.id,
                          child: Text(unit.name),
                        ),
                    ],
                    onChanged: enabled
                        ? (String? value) {
                            item.unitId = value;
                            onChanged();
                          }
                        : null,
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                Expanded(
                  flex: 2,
                  child: AppTextField(
                    controller: item.quantityController,
                    label: 'الكمية',
                    enabled: enabled,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                Expanded(
                  flex: 2,
                  child: AppTextField(
                    controller: item.unitPriceController,
                    label: 'سعر الوحدة',
                    enabled: enabled,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s6),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Text(
                'الإجمالي: ${moneyFormat.format(item.lineTotal)}',
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Unit> _unitsForProduct(String? productId) {
    if (productId == null) {
      return units;
    }
    Product? product;
    for (final Product p in products) {
      if (p.id == productId) {
        product = p;
        break;
      }
    }
    if (product == null) {
      return units;
    }
    Unit? defaultUnit;
    for (final Unit u in units) {
      if (u.id == product.defaultUnitId) {
        defaultUnit = u;
        break;
      }
    }

    final List<Unit> ordered = <Unit>[];
    final Set<String> seen = <String>{};
    if (defaultUnit != null) {
      ordered.add(defaultUnit);
      seen.add(defaultUnit.id);
    }
    for (final Unit unit in units) {
      if (seen.add(unit.id)) {
        ordered.add(unit);
      }
    }
    return ordered;
  }
}

// -----------------------------------------------------------------------------
// Failure banner
// -----------------------------------------------------------------------------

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

// -----------------------------------------------------------------------------
// Localization helpers
// -----------------------------------------------------------------------------

String _errorMessage(Object error) {
  // رسالة السيرفر الحقيقية الأول (حد الباقة، قيود البيانات…)
  final String? server = serverMessageOf(error);
  if (server != null) return server;
  if (error is SaleException) {
    return _failureMessage(error.type);
  }
  return 'حدث خطأ غير متوقع. يرجى المحاولة مرة أخرى.';
}

String _failureMessage(SalesFailureType type) => switch (type) {
      SalesFailureType.network =>
        'تعذّر الاتصال بالخادم. يرجى التحقق من اتصالك بالإنترنت.',
      SalesFailureType.unauthorized =>
        'انتهت صلاحية الجلسة أو لا تملك صلاحية. يرجى تسجيل الدخول مجددًا.',
      SalesFailureType.notFound => 'الفاتورة المطلوبة غير موجودة.',
      SalesFailureType.invalidStatusTransition =>
        'لا يمكن إجراء هذه العملية على الفاتورة في حالتها الحالية.',
      SalesFailureType.emptySale =>
        'لا يمكن تأكيد فاتورة بدون بنود. أضف منتجًا واحدًا على الأقل.',
      SalesFailureType.invoiceNumberConflict =>
        'يوجد فاتورة أخرى بنفس الرقم في هذه الشركة.',
      SalesFailureType.customerNotFound =>
        'العميل المختار غير متاح. يرجى إعادة اختياره.',
      SalesFailureType.branchNotFound =>
        'الفرع المختار غير متاح. يرجى إعادة اختياره.',
      SalesFailureType.productNotFound =>
        'أحد المنتجات المختارة غير متاح. يرجى إعادة اختياره.',
      SalesFailureType.unitNotFound =>
        'إحدى الوحدات المختارة غير متاحة. يرجى إعادة اختيارها.',
      SalesFailureType.insufficientStock =>
        'الرصيد غير كافٍ. لا يمكن إتمام الفاتورة.',
      SalesFailureType.invalidPayment =>
        'المبلغ المدفوع أكبر من إجمالي الفاتورة.',
      SalesFailureType.shiftRequired =>
          'لا يمكن تسجيل حركة كاش بدون وردية مفتوحة. افتح وردية وكمّل.',
      SalesFailureType.paymentLegsMissing =>
          'الفاتورة دي مفيهاش دفعات مسجلة — أدخل الدفعات الأول.',
      SalesFailureType.shiftPreviousDayOpen =>
          'فيه وردية مفتوحة من يوم سابق. اقفلها الأول (المعدود والفرق).',
      SalesFailureType.refreshFailed =>
          'تم تسجيل البيع، لكن تعذّر تحديث البيانات. لا تعِد البيع، أعد تحديث البيانات فقط.',
      SalesFailureType.invalidResponse =>
        'القيم المُدخلة غير صحيحة. يرجى التحقق من الكميات والأسعار.',
      SalesFailureType.serverOutOfDate =>
        'تعذّر حفظ الفاتورة، جرّب تاني. لو اتكرر كلّم المسؤول.',
      SalesFailureType.offlineNotReady =>
        'التطبيق لسه ما جهّزش بيانات الشركة على الجهاز. افتح التطبيق مرة '
            'والنت شغال، وبعدها البيع هيشتغل أوفلاين.',
      SalesFailureType.storageFull =>
        'مساحة التخزين على الجهاز اتملّت، والفاتورة ما اتسجلتش. فضّي مساحة '
            'وسجّلها تاني.',
      SalesFailureType.unknown =>
        'تعذّر حفظ الفاتورة. يرجى المحاولة مرة أخرى.',
    };
