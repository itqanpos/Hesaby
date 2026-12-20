// lib/features/sales/presentation/dialogs/sale_return_dialog.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/money/money.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/domain/entities/unit.dart';
import '../../domain/entities/sale_entities.dart';
import '../../domain/entities/sale_return.dart';
import '../../domain/repositories/sales_repository.dart';
import '../../../cash/presentation/widgets/shift_gate.dart';
import '../providers/sales_providers.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../app/theme/app_colors.dart';

/// Opens the "create sale return" dialog for [sale].
///
/// Returns `true` when a return was successfully created, `null` when the
/// operator cancelled. The caller is expected to refresh its own view.
Future<bool?> showSaleReturnDialog({
  required BuildContext context,
  required Sale sale,
  required List<SaleItem> saleItems,
  required List<Customer> customers,
  required List<Product> products,
  required List<Unit> units,
}) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (BuildContext dialogContext) => _SaleReturnDialog(
      sale: sale,
      saleItems: saleItems,
      customers: customers,
      products: products,
      units: units,
    ),
  );
}

// ============================================================================
// Dialog
// ============================================================================

class _SaleReturnDialog extends ConsumerStatefulWidget {
  const _SaleReturnDialog({
    required this.sale,
    required this.saleItems,
    required this.customers,
    required this.products,
    required this.units,
  });

  final Sale sale;
  final List<SaleItem> saleItems;
  final List<Customer> customers;
  final List<Product> products;
  final List<Unit> units;

  @override
  ConsumerState<_SaleReturnDialog> createState() => _SaleReturnDialogState();
}

class _SaleReturnDialogState extends ConsumerState<_SaleReturnDialog> {
  final Map<String, TextEditingController> _qtyControllers =
      <String, TextEditingController>{};
  final Map<String, double> _alreadyReturned = <String, double>{};

  /// Cash and card already refunded on this invoice. The dialog shows the same
  /// ceiling the database applies on confirm: the collected amount minus this.
  double _cashRefunded = 0;

  /// Draft returns sitting on this invoice. They no longer block the quantity
  /// (a draft is not a return yet), but the cashier has to see them: two
  /// confirmed returns of the same pieces would be an over-return.
  final List<SaleReturn> _draftReturns = <SaleReturn>[];
  late final TextEditingController _notesController;

  String _refundMethod = RefundMethod.creditNote;
  bool _isLoadingReturns = true;
  bool _isSubmitting = false;
  String? _createdReturnId;
  Object? _loadError;
  ReturnFailureType? _serverFailure;

  static NumberFormat get _money => NumberFormat.currency(
    locale: 'ar_EG',
    symbol: AppFormatters.amountPrefix,
    decimalDigits: 2,
  );
  static final DateFormat _dateFormat = DateFormat.yMd('ar_EG');

  @override
  void initState() {
    super.initState();

    // A sale with a registered customer defaults to a credit note: the money
    // stays on their account. Without one, the return is refunded in cash.
    // The dialog never opens on «بدون استرداد»: that choice is gone from the
    // screen, and a default that the user cannot see would be a trap.
    _refundMethod = widget.sale.hasCustomer
        ? RefundMethod.creditNote
        : RefundMethod.cash;

    _notesController = TextEditingController();

    for (final SaleItem item in widget.saleItems) {
      _qtyControllers[item.id] = TextEditingController(text: '0');
    }

    _loadExistingReturns();
  }

  @override
  void dispose() {
    for (final TextEditingController c in _qtyControllers.values) {
      c.dispose();
    }
    _notesController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Load already-returned quantities
  // ---------------------------------------------------------------------------

  Future<void> _loadExistingReturns() async {
    try {
      final ReturnsRepository repo =
          ref.read(returnsRepositoryProvider);

      final List<SaleReturn> returns =
          await repo.listReturnsForSale(widget.sale.id);

      final Map<String, double> map = <String, double>{};
      final List<SaleReturn> drafts = <SaleReturn>[];
      double cashRefunded = 0;
      for (final SaleReturn r in returns) {
        if (r.isCancelled) {
          continue;
        }
        // Only a confirmed return has actually taken the pieces back. A draft
        // used to be counted here too, so an abandoned draft made the whole
        // invoice unreturnable: the quantity field showed 0 and stayed
        // disabled for good.
        if (!r.isConfirmed) {
          drafts.add(r);
          continue;
        }
        final List<SaleReturnItem> items =
            await repo.listReturnItems(r.id);

        if (r.isCashRefund || r.isCardRefund) {
          // A return recorded before the split existed has no cash/credit
          // columns filled: for it, the whole total was paid out.
          final bool hasSplit =
              r.cashRefundAmount > 0 || r.creditAmount > 0;
          cashRefunded += hasSplit ? r.cashRefundAmount : r.total;
        }

        for (final SaleReturnItem it in items) {
          // ✅ الإصلاح: تخطي المرتجعات المستقلة (بدون saleItemId)
          final String? saleItemId = it.saleItemId;
          if (saleItemId == null) continue;
          map[saleItemId] =
              (map[saleItemId] ?? 0) + it.quantity;
        }
      }

      if (!mounted) {
        return;
      }
      setState(() {
        _alreadyReturned
          ..clear()
          ..addAll(map);
        _draftReturns
          ..clear()
          ..addAll(drafts);
        _cashRefunded = cashRefunded;
        _isLoadingReturns = false;
      });
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loadError = error;
        _isLoadingReturns = false;
      });
    }
  }

  // ---------------------------------------------------------------------------
  // Computed
  // ---------------------------------------------------------------------------

  double _remainingFor(SaleItem saleItem) {
    final double already = _alreadyReturned[saleItem.id] ?? 0;
    final double remaining = saleItem.quantity - already;
    return remaining < 0 ? 0 : remaining;
  }

  double _qtyFor(SaleItem saleItem) {
    final TextEditingController? c = _qtyControllers[saleItem.id];
    if (c == null) {
      return 0;
    }
    final double parsed = double.tryParse(c.text.trim()) ?? 0;
    return parsed < 0 ? 0 : parsed;
  }

  /// The returned lines at their invoice price, before the invoice's own
  /// discount and before VAT.
  double get _returnGross {
    Money total = Money.zero;
    for (final SaleItem item in widget.saleItems) {
      total = total + Money.fromDouble(item.unitPrice).times(_qtyFor(item));
    }
    return total.toDouble();
  }

  /// The returned goods' share of the invoice net of its discount.
  ///
  /// A line's share of the invoice is line_total / subtotal, and its net value
  /// is that share times (subtotal - discount).
  double get _returnNet {
    final double subtotal = widget.sale.subtotal;
    if (subtotal <= 0) {
      return _returnGross;
    }
    final Money net = Money.fromDouble(subtotal) -
        Money.fromDouble(widget.sale.discount);
    return Money.fromDouble(_returnGross)
        .times(net.toDouble() / subtotal)
        .toDouble();
  }

  /// The returned goods' share of the invoice VAT, charged on the net.
  double get _returnTax {
    final double subtotal = widget.sale.subtotal;
    if (subtotal <= 0) {
      return 0;
    }
    final Money net = Money.fromDouble(subtotal) -
        Money.fromDouble(widget.sale.discount);
    if (net <= Money.zero) {
      return 0;
    }
    final double rate = widget.sale.taxAmount / net.toDouble();
    return Money.fromDouble(_returnNet).times(rate).toDouble();
  }

  /// What the customer is owed for the returned goods.
  double get _returnTotal => _returnNet + _returnTax;

  /// What can still come back as money: the invoice's paid amount minus the
  /// cash and card refunds already confirmed on it.
  double get _cashAvailable {
    final Money available = Money.fromDouble(widget.sale.paidAmount) -
        Money.fromDouble(_cashRefunded);
    return available.nonNegative.toDouble();
  }

  /// How much of the refund leaves the drawer now, under the current method.
  double get _cashNow {
    if (_refundMethod != RefundMethod.cash &&
        _refundMethod != RefundMethod.card) {
      return 0;
    }
    return _returnTotal < _cashAvailable ? _returnTotal : _cashAvailable;
  }

  /// The rest: credited to the customer's balance, which lowers what they owe.
  double get _toCredit => _returnTotal - _cashNow;

  bool get _hasAnyQuantity =>
      widget.saleItems.any((SaleItem i) => _qtyFor(i) > 0);

  // ---------------------------------------------------------------------------
  // Validation
  // ---------------------------------------------------------------------------

  String? _validationError() {
    if (!widget.sale.isConfirmed) {
      return 'لا يمكن إنشاء مرتجع لفاتورة غير مؤكدة.';
    }
    if (!_hasAnyQuantity) {
      return 'اختر كمية لإرجاعها من بند واحد على الأقل.';
    }
    for (final SaleItem item in widget.saleItems) {
      final double qty = _qtyFor(item);
      final double remaining = _remainingFor(item);
      if (qty > remaining) {
        return 'الكمية المُرجَعة أكبر من المتاح للإرجاع.';
      }
    }
    if (_refundMethod == RefundMethod.creditNote &&
        !widget.sale.hasCustomer) {
      return 'استرداد بالرصيد يتطلب عميلًا مسجلًا.';
    }
    // Money can only give back what was collected. The rest is a credit, and a
    // credit needs somebody to hold it.
    if (_toCredit > 0.0001 && !widget.sale.hasCustomer) {
      return 'المدفوع على الفاتورة ${_money.format(_cashAvailable)} فقط، '
          'والباقي ${_money.format(_toCredit)} مالوش عميل يتقيّد على رصيده. '
          'سجّل عميلًا على الفاتورة أو قلّل الكمية.';
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Submit
  // ---------------------------------------------------------------------------

  Future<void> _submit({required bool andConfirm}) async {
    if (_isSubmitting) {
      return;
    }
    FocusScope.of(context).unfocus();

    if (_validationError() != null) {
      return;
    }

    final CompanyContextState contextState =
        ref.read(companyContextProvider);
    final String? branchId = contextState.currentBranch?.id;
    if (branchId == null) {
      setState(() => _serverFailure = ReturnFailureType.unauthorized);
      return;
    }

    // القفل بيتقفل قبل أي انتظار: دوسة تانية خلال انتظار الوردية كانت بتعمل
    // مرتجعين على نفس الفاتورة.
    setState(() {
      _isSubmitting = true;
      _serverFailure = null;
    });

    // A confirmed cash refund takes money out of the drawer.
    if (andConfirm && _refundMethod == RefundMethod.cash) {
      final bool ready = await ensureShiftReadyForCash(context, ref);
      if (!ready || !mounted) {
        if (mounted) {
          setState(() => _isSubmitting = false);
        }
        return;
      }
    }

    final List<SaleReturnItemDraft> drafts = <SaleReturnItemDraft>[];
    for (final SaleItem item in widget.saleItems) {
      final double qty = _qtyFor(item);
      if (qty <= 0) {
        continue;
      }
      drafts.add(
        SaleReturnItemDraft(
          saleItemId: item.id,
          productId: item.productId,
          unitId: item.unitId,
          quantity: qty,
          unitPrice: item.unitPrice,
        ),
      );
    }

    final String notes = _notesController.text.trim();

    try {
      final ReturnsNotifier notifier =
          ref.read(returnsProvider.notifier);

      // المرتجع بيتعمل مرة واحدة. لو التأكيد فشل الديالوج بيفضل مفتوح،
      // وإعادة المحاولة بتأكد نفس المسودة بدل ما تعمل مرتجع تاني عليها.
      String returnId = _createdReturnId ?? '';
      if (returnId.isEmpty) {
        final SaleReturn created = await notifier.createReturn(
          branchId: branchId,
          saleId: widget.sale.id,
          customerId: widget.sale.customerId,
          returnDate: DateTime.now(),
          items: drafts,
          refundMethod: _refundMethod,
          notes: notes.isEmpty ? null : notes,
        );
        returnId = created.id;
        _createdReturnId = returnId;
      }

      if (andConfirm) {
        await notifier.confirmReturn(
          returnId: returnId,
          saleId: widget.sale.id,
        );
      }

      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(true);
    } on ReturnException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isSubmitting = false;
        _serverFailure = error.type;
      });
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _isSubmitting = false;
        _serverFailure = ReturnFailureType.unknown;
      });
    }
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    if (_isLoadingReturns) {
      return AlertDialog(
        content: const SizedBox(
          width: 480,
          height: 240,
          child: Center(child: CircularProgressIndicator()),
        ),
        actions: <Widget>[
          AppButton(
            label: 'إغلاق',
            variant: AppButtonVariant.text,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      );
    }

    if (_loadError != null) {
      return AlertDialog(
        title: const Text('تعذّر تحميل بيانات المرتجع'),
        content: Text(_errorMessage(_loadError!)),
        actions: <Widget>[
          AppButton(
            label: 'إغلاق',
            variant: AppButtonVariant.text,
            onPressed: () => Navigator.of(context).pop(),
          ),
          AppButton(
            label: 'إعادة المحاولة',
            onPressed: () {
              setState(() {
                _isLoadingReturns = true;
                _loadError = null;
              });
              _loadExistingReturns();
            },
          ),
        ],
      );
    }

    final String? validationError = _validationError();
    final String? failureMessage = _serverFailure != null
        ? _failureMessageFor(_serverFailure!)
        : null;
    final String? displayError = failureMessage ?? validationError;
    final bool canSubmit = !_isSubmitting && validationError == null;

    final Map<String, String> productNames = <String, String>{
      for (final Product p in widget.products) p.id: p.name,
    };
    final Map<String, String> unitNames = <String, String>{
      for (final Unit u in widget.units) u.id: u.name,
    };

    return AlertDialog(
      title: Row(
        children: <Widget>[
          Icon(Icons.assignment_return_outlined, color: scheme.primary),
          const SizedBox(width: AppSpacing.s8),
          const Expanded(child: Text('إنشاء مرتجع')),
          IconButton(
            onPressed: _isSubmitting
                ? null
                : () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _SaleSummaryCard(
                sale: widget.sale,
                dateFormat: _dateFormat,
              ),
              const SizedBox(height: AppSpacing.s12),
              Text(
                'اختر الكميات المُرجَعة',
                style: theme.textTheme.titleMedium,
              ),
              if (_draftReturns.isNotEmpty) ...<Widget>[
                const SizedBox(height: AppSpacing.s6),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.tertiaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.s10,
                      vertical: AppSpacing.s8,
                    ),
                    child: Text(
                      'في ${_draftReturns.length} مرتجع مسودة على الفاتورة دي '
                      '(${_draftReturns.map((SaleReturn r) => r.returnNumber ?? '—').join('، ')}). '
                      'المسودة مش بتحجز الكمية، بس لو أكدتها بعد كده الكمية '
                      'هتزيد عن المطلوب.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onTertiaryContainer,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.s8),
              for (final SaleItem item in widget.saleItems)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.s6),
                  child: _ReturnItemRow(
                    saleItem: item,
                    productName:
                        productNames[item.productId] ?? 'منتج محذوف',
                    unitName: unitNames[item.unitId] ?? 'وحدة',
                    remaining: _remainingFor(item),
                    controller: _qtyControllers[item.id]!,
                    enabled: !_isSubmitting,
                    money: _money,
                    onChanged: () => setState(() {}),
                  ),
                ),
              const SizedBox(height: AppSpacing.s16),
              Text('طريقة الاسترداد', style: theme.textTheme.labelLarge),
              const SizedBox(height: AppSpacing.s8),
              _RefundMethodSelector(
                value: _refundMethod,
                enabled: !_isSubmitting,
                hasCustomer: widget.sale.hasCustomer,
                onChanged: (String v) {
                  setState(() => _refundMethod = v);
                },
              ),
              // Say why an option is out of reach instead of leaving a chip
              // that looks broken.
              if (!widget.sale.hasCustomer) ...<Widget>[
                const SizedBox(height: AppSpacing.s4),
                Text(
                  '«خصم من الرصيد» متاح للفواتير اللي عليها عميل مسجل.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.s12),
              AppTextField(
                controller: _notesController,
                label: 'ملاحظات — اختياري',
                enabled: !_isSubmitting,
                maxLines: 2,
              ),
              if (displayError != null) ...<Widget>[
                const SizedBox(height: AppSpacing.s12),
                if (_serverFailure == ReturnFailureType.shiftRequired)
                  const CashShiftRequiredBanner()
                else
                  _ErrorBanner(message: displayError),
              ],
              const SizedBox(height: AppSpacing.s12),
              _TotalPreview(
                net: _returnNet,
                tax: _returnTax,
                total: _returnTotal,
                cashNow: _cashNow,
                toCredit: _toCredit,
                cashAvailable: _cashAvailable,
                money: _money,
                theme: theme,
                scheme: scheme,
              ),
            ],
          ),
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(AppSpacing.s16, AppSpacing.s0, AppSpacing.s16, AppSpacing.s16),
      actions: <Widget>[
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: AppButton(
                    label: 'إلغاء',
                    variant: AppButtonVariant.text,
                    onPressed: _isSubmitting
                        ? null
                        : () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                Expanded(
                  child: AppButton(
                    label: 'حفظ كمسودة',
                    variant: AppButtonVariant.secondary,
                    isLoading: _isSubmitting,
                    onPressed: canSubmit
                        ? () => _submit(andConfirm: false)
                        : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s8),
            AppButton(
              label: 'حفظ وتأكيد',
              icon: Icons.check_circle_outline,
              expanded: true,
              size: AppButtonSize.large,
              isLoading: _isSubmitting,
              onPressed: canSubmit
                  ? () => _submit(andConfirm: true)
                  : null,
            ),
          ],
        ),
      ],
      backgroundColor: scheme.surface,
      scrollable: false,
    );
  }
}

// ============================================================================
// Sub-widgets
// ============================================================================

class _SaleSummaryCard extends StatelessWidget {
  const _SaleSummaryCard({
    required this.sale,
    required this.dateFormat,
  });

  final Sale sale;
  final DateFormat dateFormat;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12, vertical: AppSpacing.s10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.receipt_long_outlined,
                    size: 18, color: scheme.primary),
                const SizedBox(width: AppSpacing.s8),
                Expanded(
                  child: Text(
                    sale.invoiceNumber ?? 'بدون رقم',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  dateFormat.format(sale.saleDate.toLocal()),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ReturnItemRow extends StatelessWidget {
  const _ReturnItemRow({
    required this.saleItem,
    required this.productName,
    required this.unitName,
    required this.remaining,
    required this.controller,
    required this.enabled,
    required this.money,
    required this.onChanged,
  });

  final SaleItem saleItem;
  final String productName;
  final String unitName;
  final double remaining;
  final TextEditingController controller;
  final bool enabled;
  final NumberFormat money;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool soldOut = remaining <= 0;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
        border: soldOut
            ? Border.all(color: scheme.outlineVariant)
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s10, vertical: AppSpacing.s8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    productName,
                    style: theme.textTheme.titleSmall,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  '${_fmt(saleItem.quantity)} $unitName',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s6),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'السعر: ${money.format(saleItem.unitPrice)} · '
                    'المتاح للإرجاع: ${_fmt(remaining)}',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                SizedBox(
                  width: 90,
                  height: 40,
                  child: TextField(
                    controller: controller,
                    enabled: enabled && !soldOut,
                    textAlign: TextAlign.center,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: <TextInputFormatter>[
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      // «02» و«.» و«1.2.3» كلهم كانوا بيعدّوا ويترفضوا بعدين.
                      TextInputFormatter.withFunction(
                        (TextEditingValue oldValue, TextEditingValue newValue) {
                          if (newValue.text.isEmpty ||
                              RegExp(r'^\d*\.?\d*$')
                                  .hasMatch(newValue.text)) {
                            return newValue;
                          }
                          return oldValue;
                        },
                      ),
                    ],
                    onChanged: (_) => onChanged(),
                    decoration: InputDecoration(
                      hintText: '0',
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: AppSpacing.s8),
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _fmt(double value) {
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return value.toStringAsFixed(2);
  }
}

class _RefundMethodSelector extends StatelessWidget {
  const _RefundMethodSelector({
    required this.value,
    required this.enabled,
    required this.hasCustomer,
    required this.onChanged,
  });

  final String value;
  final bool enabled;
  final bool hasCustomer;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final bool creditNoteEnabled = hasCustomer;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: <Widget>[
          _chip(
            context,
            label: 'استرداد نقدي',
            value: RefundMethod.cash,
            enabled: enabled,
          ),
          const SizedBox(width: AppSpacing.s6),
          _chip(
            context,
            label: 'استرداد بالبطاقة',
            value: RefundMethod.card,
            enabled: enabled,
          ),
          const SizedBox(width: AppSpacing.s6),
          _chip(
            context,
            label: 'خصم من الرصيد',
            value: RefundMethod.creditNote,
            enabled: enabled && creditNoteEnabled,
            tooltip: creditNoteEnabled
                ? null
                : 'يتطلب عميلًا مسجلًا على الفاتورة',
          ),
          // «بدون استرداد» is gone from the UI: a return always gives the
          // money back somehow. The value stays in RefundMethod so the returns
          // already saved with it still open and print.
        ],
      ),
    );
  }

  Widget _chip(
    BuildContext context, {
    required String label,
    required String value,
    required bool enabled,
    String? tooltip,
  }) {
    final Widget chip = ChoiceChip(
      label: Text(label),
      selected: this.value == value,
      onSelected: enabled ? (_) => onChanged(value) : null,
    );
    if (tooltip == null) {
      return chip;
    }
    return Tooltip(message: tooltip, child: chip);
  }
}

class _TotalPreview extends StatelessWidget {
  const _TotalPreview({
    required this.net,
    required this.tax,
    required this.total,
    required this.cashNow,
    required this.toCredit,
    required this.cashAvailable,
    required this.money,
    required this.theme,
    required this.scheme,
  });

  final double net;
  final double tax;
  final double total;
  final double cashNow;
  final double toCredit;
  final double cashAvailable;
  final NumberFormat money;
  final ThemeData theme;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final TextStyle? labelStyle = theme.textTheme.bodyMedium?.copyWith(
      color: scheme.onPrimaryContainer,
    );
    final TextStyle? valueStyle = theme.textTheme.bodyMedium?.copyWith(
      color: scheme.onPrimaryContainer,
      fontWeight: FontWeight.w600,
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s14, vertical: AppSpacing.s10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Text(
                  'إجمالي المرتجع',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: scheme.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Text(
                  money.format(total),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: scheme.onPrimaryContainer,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s4),
            _line('صافي البضاعة (بعد الخصم)', money.format(net),
                labelStyle, valueStyle),
            if (tax > 0)
              _line('الضريبة', money.format(tax), labelStyle, valueStyle),
            if (cashNow > 0 || toCredit > 0) ...<Widget>[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.s6),
                child: Divider(
                  height: 1,
                  color: scheme.onPrimaryContainer.withValues(alpha: 0.2),
                ),
              ),
              _line('نقدي الآن', money.format(cashNow), labelStyle,
                  valueStyle),
              _line(
                'يُضاف لرصيد العميل',
                money.format(toCredit),
                labelStyle,
                valueStyle,
              ),
              if (toCredit > 0)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.s4),
                  child: Text(
                    'الحد النقدي هو المدفوع على الفاتورة '
                    '(${money.format(cashAvailable)}). الزيادة تُخصم من رصيد '
                    'العميل.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _line(
    String label,
    String value,
    TextStyle? labelStyle,
    TextStyle? valueStyle,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s2),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(label, style: labelStyle)),
          Text(value, style: valueStyle),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12, vertical: AppSpacing.s10),
        child: Row(
          children: <Widget>[
            Icon(
              Icons.error_outline,
              color: scheme.onErrorContainer,
              size: 20,
            ),
            const SizedBox(width: AppSpacing.s8),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: scheme.onErrorContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// Localization
// ============================================================================

String _errorMessage(Object error) {
  if (error is ReturnException) {
    return _failureMessageFor(error.type);
  }
  return 'حدث خطأ غير متوقع. يرجى المحاولة مرة أخرى.';
}

String _failureMessageFor(ReturnFailureType type) {
  switch (type) {
    case ReturnFailureType.network:
      return 'تعذّر الاتصال بالخادم. يرجى التحقق من اتصالك بالإنترنت.';
    case ReturnFailureType.unauthorized:
      return 'انتهت صلاحية الجلسة أو لا تملك صلاحية.';
    case ReturnFailureType.notFound:
      return 'المرتجع أو الفاتورة الأصلية غير موجودة.';
    case ReturnFailureType.saleNotConfirmed:
      return 'لا يمكن إنشاء مرتجع لفاتورة غير مؤكدة.';
    case ReturnFailureType.emptyReturn:
      return 'لا يمكن حفظ مرتجع بدون بنود.';
    case ReturnFailureType.excessiveQuantity:
      return 'الكمية المُرجَعة أكبر من المتاح للإرجاع.';
    case ReturnFailureType.standaloneReturnRequiresCustomer:
      return 'اختر عميلًا للمرتجع المستقل.';
    case ReturnFailureType.refundExceedsCollected:
      return 'قيمة المرتجع أكبر من المدفوع على الفاتورة، ومفيش عميل يتقيّد على رصيده.';
    case ReturnFailureType.creditNoteRequiresCustomer:
      return 'خصم من الرصيد يتطلب عميلًا مسجلًا على الفاتورة.';
    case ReturnFailureType.invalidStatusTransition:
      return 'لا يمكن تعديل المرتجع في حالته الحالية.';
    case ReturnFailureType.immutableConfirmedReturn:
      return 'لا يمكن تعديل مرتجع مؤكد (باستثناء الملاحظات).';
    case ReturnFailureType.referenceNotFound:
      return 'أحد البنود المرجعية غير موجود.';
    case ReturnFailureType.shiftRequired: return 'لا يمكن تسجيل حركة كاش بدون وردية مفتوحة. افتح وردية وكمّل.';
    case ReturnFailureType.shiftPreviousDayOpen: return 'فيه وردية مفتوحة من يوم سابق. اقفلها الأول (المعدود والفرق).';
    case ReturnFailureType.invalidResponse:
      return 'تعذّر قراءة البيانات. يرجى المحاولة مجددًا.';
    case ReturnFailureType.unknown:
      return 'تعذّر إتمام العملية. يرجى المحاولة مرة أخرى.';
  }
}
