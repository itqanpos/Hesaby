// lib/features/sales/presentation/pages/sale_detail_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/pull_to_refresh.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/domain/entities/unit.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../../products/presentation/providers/unit_providers.dart';
import '../../domain/entities/sale_entities.dart';
import '../../domain/entities/sale_payment.dart';
import '../../domain/entities/sale_return.dart';
import '../../domain/repositories/sales_repository.dart';
import '../../../cash/presentation/widgets/shift_gate.dart';
import '../dialogs/sale_return_dialog.dart';
import '../providers/sales_providers.dart';
import '../seller_names.dart';
import '../services/sale_print_actions.dart';

class SaleDetailPage extends ConsumerStatefulWidget {
  const SaleDetailPage({super.key, required this.saleId});

  final String saleId;

  @override
  ConsumerState<SaleDetailPage> createState() => _SaleDetailPageState();
}

class _SaleDetailPageState extends ConsumerState<SaleDetailPage> {
  bool _isActing = false;
  bool _isPrinting = false;
  bool _isSharing = false;

  bool get _isBusy => _isActing || _isPrinting || _isSharing;

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<Sale>> salesAsync = ref.watch(salesProvider);
    final AsyncValue<List<SaleItem>> itemsAsync =
        ref.watch(saleItemsProvider(widget.saleId));
    final AsyncValue<List<Customer>> customersAsync =
        ref.watch(customersProvider);
    final AsyncValue<List<Product>> productsAsync = ref.watch(productsProvider);
    final AsyncValue<List<Unit>> unitsAsync = ref.watch(unitsProvider);
    final AsyncValue<List<SalePayment>> paymentsAsync =
        ref.watch(salePaymentsProvider(widget.saleId));
    final Map<String, String> sellerNames = ref.watch(saleSellerNamesProvider);
    final String? currentUserId = ref.watch(
      authProvider.select((AuthState state) => state.session?.userId),
    );

    final bool anyLoading = salesAsync.isLoading ||
        itemsAsync.isLoading ||
        customersAsync.isLoading ||
        productsAsync.isLoading ||
        unitsAsync.isLoading ||
        paymentsAsync.isLoading;

    final Object? firstError = salesAsync.error ??
        itemsAsync.error ??
        customersAsync.error ??
        productsAsync.error ??
        unitsAsync.error;

    if (anyLoading) {
      return AppShell(
        appBar: AppBar(title: const Text('تفاصيل الفاتورة')),
        body: const AppLoader(),
      );
    }

    if (firstError != null) {
      return AppShell(
        appBar: AppBar(title: const Text('تفاصيل الفاتورة')),
        body: AppErrorView(
          title: 'تعذّر تحميل الفاتورة',
          message: _errorMessage(firstError),
          retryLabel: 'إعادة المحاولة',
          onRetry: () {
            ref.invalidate(salesProvider);
            ref.invalidate(saleItemsProvider(widget.saleId));
            ref.invalidate(customersProvider);
            ref.invalidate(productsProvider);
            ref.invalidate(unitsProvider);
            ref.invalidate(salePaymentsProvider(widget.saleId));
          },
        ),
      );
    }

    final List<Sale> sales = salesAsync.value ?? const <Sale>[];
    final Sale? sale = _findSale(sales, widget.saleId);

    if (sale == null) {
      return AppShell(
        appBar: AppBar(title: const Text('تفاصيل الفاتورة')),
        body: AppErrorView(
          title: 'الفاتورة غير موجودة',
          message: 'ربما تم حذفها أو لا تملك صلاحية الوصول إليها.',
          retryLabel: 'رجوع',
          onRetry: () => context.pop(),
        ),
      );
    }

    final List<SaleItem> items = itemsAsync.value ?? const <SaleItem>[];
    final List<Customer> customers = customersAsync.value ?? const <Customer>[];
    final List<Product> products = productsAsync.value ?? const <Product>[];
    final List<Unit> units = unitsAsync.value ?? const <Unit>[];
    final List<SalePayment> payments =
        paymentsAsync.value ?? const <SalePayment>[];

    final Customer? customer = _findCustomer(customers, sale.customerId);
    final String customerName = customer?.name ?? 'عميل نقدي';

    final Map<String, String> productNames = <String, String>{
      for (final Product product in products) product.id: product.name,
    };
    final Map<String, String> unitNames = <String, String>{
      for (final Unit unit in units) unit.id: unit.name,
    };

    return AppShell(
      appBar: AppBar(
        title: Text(
          (sale.invoiceNumber != null && sale.invoiceNumber!.isNotEmpty)
              ? sale.invoiceNumber!
              : 'تفاصيل الفاتورة',
        ),
        actions: <Widget>[
          if (sale.isConfirmed)
            IconButton(
              tooltip: 'إنشاء مرتجع',
              icon: const Icon(Icons.assignment_return_outlined),
              onPressed: _isBusy || items.isEmpty
                  ? null
                  : () => _openReturnDialog(
                        sale,
                        items,
                        customers,
                        products,
                        units,
                      ),
            ),
          IconButton(
            tooltip: 'طباعة',
            icon: _isPrinting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.print_outlined),
            onPressed: _isBusy || items.isEmpty
                ? null
                : () => _handlePrint(
                      sale,
                      items,
                      customerName,
                      productNames,
                      unitNames,
                    ),
          ),
          IconButton(
            tooltip: 'مشاركة',
            icon: _isSharing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.ios_share),
            onPressed: _isBusy || items.isEmpty
                ? null
                : () => _handleShare(
                      sale,
                      items,
                      customerName,
                      productNames,
                      unitNames,
                    ),
          ),
        ],
      ),
      body: PullToRefresh(
        onRefresh: () async {
          ref.invalidate(salesProvider);
          ref.invalidate(saleItemsProvider(widget.saleId));
          ref.invalidate(salePaymentsProvider(widget.saleId));
          await ref.read(saleItemsProvider(widget.saleId).future);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 24),
          children: <Widget>[
            _HeaderCard(
              sale: sale,
              customerName: customerName,
              sellerLabel: saleSellerLabel(
                createdBy: sale.createdBy,
                names: sellerNames,
                currentUserId: currentUserId,
              ),
            ),
            const SizedBox(height: 12),
            _ActionsCard(
              sale: sale,
              isActing: _isActing,
              onEdit: () => _editSale(sale),
              onConfirm: () => _confirmSale(sale),
              onCancel: () => _cancelSale(sale),
            ),
            const SizedBox(height: 12),
            _ItemsCard(
              items: items,
              productNames: productNames,
              unitNames: unitNames,
            ),
            const SizedBox(height: 12),
            InvoiceTotalsCard(
              sale: sale,
              payments: payments,
              customer: customer,
            ),
            const SizedBox(height: 12),
            _ReturnsCard(sale: sale),
          ],
        ),
      ),
    );
  }

  void _editSale(Sale sale) {
    context.pushNamed(
      AppRouter.saleEditName,
      pathParameters: <String, String>{'id': sale.id},
    );
  }

  Future<void> _confirmSale(Sale sale) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('تأكيد الفاتورة'),
        content: const Text(
          'سيتم تأكيد الفاتورة وخصم الكميات من المخزون. '
          'لا يمكن التعديل بعد التأكيد.',
        ),
        actions: <Widget>[
          AppButton(
            label: 'رجوع',
            variant: AppButtonVariant.text,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          AppButton(
            label: 'تأكيد',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isActing = true);
    try {
      await ref.read(salesProvider.notifier).confirmSale(sale.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تأكيد الفاتورة')),
      );
    } on SaleException catch (error) {
      if (!mounted) return;
      _showError(context, error);
    } on Object {
      if (!mounted) return;
      _showError(context, const SaleException(type: SalesFailureType.unknown));
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  Future<void> _cancelSale(Sale sale) async {
    final bool wasConfirmed = sale.isConfirmed;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('إلغاء الفاتورة'),
        content: Text(
          wasConfirmed
              ? 'سيتم إلغاء الفاتورة وإرجاع الكميات إلى المخزون.'
              : 'سيتم إلغاء الفاتورة. لا يمكن التراجع عن هذا الإجراء.',
        ),
        actions: <Widget>[
          AppButton(
            label: 'رجوع',
            variant: AppButtonVariant.text,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          AppButton(
            label: 'إلغاء الفاتورة',
            variant: AppButtonVariant.danger,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isActing = true);
    try {
      await ref.read(salesProvider.notifier).cancelSale(sale.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم إلغاء الفاتورة')),
      );
    } on SaleException catch (error) {
      if (!mounted) return;
      _showError(context, error);
    } on Object {
      if (!mounted) return;
      _showError(context, const SaleException(type: SalesFailureType.unknown));
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  Future<void> _openReturnDialog(
    Sale sale,
    List<SaleItem> items,
    List<Customer> customers,
    List<Product> products,
    List<Unit> units,
  ) async {
    final bool? created = await showSaleReturnDialog(
      context: context,
      sale: sale,
      saleItems: items,
      customers: customers,
      products: products,
      units: units,
    );

    if (created != true || !mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('تم تسجيل المرتجع بنجاح.')),
      );
  }

  Future<void> _handlePrint(
    Sale sale,
    List<SaleItem> items,
    String customerName,
    Map<String, String> productNames,
    Map<String, String> unitNames,
  ) async {
    if (_isPrinting) return;
    setState(() => _isPrinting = true);
    try {
      await handleSalePrintFlow(
        context: context,
        ref: ref,
        sale: sale,
        items: items,
        customerName: customerName,
        productNames: productNames,
        unitNames: unitNames,
        forceShare: false,
      );
    } on Object {
      if (!mounted) return;
      _snack('تعذّر تحضير الفاتورة للطباعة.');
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  Future<void> _handleShare(
    Sale sale,
    List<SaleItem> items,
    String customerName,
    Map<String, String> productNames,
    Map<String, String> unitNames,
  ) async {
    if (_isSharing) return;
    setState(() => _isSharing = true);
    try {
      await handleSalePrintFlow(
        context: context,
        ref: ref,
        sale: sale,
        items: items,
        customerName: customerName,
        productNames: productNames,
        unitNames: unitNames,
        forceShare: true,
      );
    } on Object {
      if (!mounted) return;
      _snack('تعذّرت مشاركة الفاتورة.');
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  static Sale? _findSale(List<Sale> sales, String id) {
    for (final Sale sale in sales) {
      if (sale.id == id) return sale;
    }
    return null;
  }

  static Customer? _findCustomer(List<Customer> customers, String? customerId) {
    if (customerId == null) return null;
    for (final Customer customer in customers) {
      if (customer.id == customerId) return customer;
    }
    return null;
  }
}

// ============================================================================
// Totals Card
// ============================================================================

/// The six figures a printed receipt carries, in the order the paper carries
/// them: total, previous balance, due, paid, new balance. A cashier holds the
/// paper next to the screen, so the order, the labels and the money column
/// match it. Every figure is read from the snapshot frozen on the invoice, so
/// a reprint months later cannot drift.
///
/// Colours come from the semantic tokens in [AppColors], picked by what the
/// figure *means* (settled, still owed) rather than by hue, so the same
/// meaning keeps the same colour on every screen.
class InvoiceTotalsCard extends StatelessWidget {
  const InvoiceTotalsCard({
    super.key,
    required this.sale,
    required this.payments,
    this.customer,
  });

  final Sale sale;
  final List<SalePayment> payments;
  final Customer? customer;

  /// Width of the shared money column. Every figure in the receipt sits in
  /// it, so the eye can run down the numbers instead of hunting for where
  /// each one starts.
  static const double _moneyColumnWidth = 148;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final Customer? accountOwner = customer;
    final bool hasSnapshot = sale.hasBalanceSnapshot;
    final double previous = sale.previousBalance ?? 0;
    final bool hasPrevious =
        accountOwner != null && hasSnapshot && previous != 0;
    final double required = sale.totalRequired ?? (sale.total + previous);
    final double newBalance = sale.newBalance ?? (required - sale.paidAmount);
    final String? invoiceNumber = sale.invoiceNumber;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                const Icon(
                  Icons.receipt_long_outlined,
                  size: 18,
                  color: AppColors.invoice,
                ),
                const SizedBox(width: 6),
                Text(
                  'الإجماليات',
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                if (invoiceNumber != null && invoiceNumber.isNotEmpty)
                  _InvoiceNumberChip(number: invoiceNumber),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                border: Border.all(color: scheme.outline),
                borderRadius: BorderRadius.circular(8),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              // The money column keeps one width so the figures line up, but
              // gives some of it back on a narrow phone so a long label such
              // as "الرصيد الجديد على العميل" still reads in full.
              child: LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  final double moneyWidth = constraints.maxWidth >= 380
                      ? _moneyColumnWidth
                      : (constraints.maxWidth >= 300 ? 112 : 92);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      _figure(
                        'إجمالي الفاتورة',
                        AppFormatters.money(sale.total),
                        moneyWidth: moneyWidth,
                        hero: !hasPrevious,
                      ),
                      if (hasPrevious) ...<Widget>[
                        const SizedBox(height: 2),
                        _figure(
                          'الرصيد السابق',
                          AppFormatters.money(previous.abs()),
                          moneyWidth: moneyWidth,
                          valueColor: previous > 0
                              ? AppColors.owedStrong
                              : AppColors.settled,
                        ),
                        const Divider(height: 18),
                        _figure(
                          'المطلوب',
                          AppFormatters.money(required),
                          moneyWidth: moneyWidth,
                          hero: true,
                          valueColor: AppColors.owedStrong,
                        ),
                      ],
                      const Divider(height: 18),
                      _figure(
                        'المدفوع',
                        AppFormatters.money(sale.paidAmount),
                        moneyWidth: moneyWidth,
                        valueColor:
                            sale.paidAmount > 0 ? AppColors.settled : null,
                        chip:
                            payments.length <= 1 ? _singlePaymentChip() : null,
                      ),
                      if (payments.length > 1) ...<Widget>[
                        const SizedBox(height: 6),
                        Wrap(
                          alignment: WrapAlignment.start,
                          spacing: 6,
                          runSpacing: 6,
                          children: <Widget>[
                            for (final SalePayment payment in payments)
                              _paymentMethodChip(
                                payment.method,
                                amount: AppFormatters.money(payment.amount),
                              ),
                          ],
                        ),
                      ],
                      if (accountOwner != null && hasSnapshot) ...<Widget>[
                        const Divider(height: 18),
                        _figure(
                          newBalance > 0
                              ? 'الرصيد الجديد على العميل'
                              : (newBalance < 0
                                  ? 'الرصيد الجديد (له عندنا)'
                                  : 'الرصيد الجديد'),
                          AppFormatters.money(newBalance.abs()),
                          moneyWidth: moneyWidth,
                          hero: true,
                          valueColor: newBalance > 0
                              ? AppColors.owedStrong
                              : (newBalance < 0 ? AppColors.settled : null),
                        ),
                      ],
                      if (accountOwner != null && !hasSnapshot) ...<Widget>[
                        const Divider(height: 18),
                        Text(
                          'أرقام الرصيد مش محفوظة للفاتورة دي',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 11,
                            height: 1.45,
                            color: AppColors.helperText,
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// One receipt line: label on the reading side, optional chip right after
  /// the label, and the figure in the shared money column.
  Widget _figure(
    String label,
    String value, {
    required double moneyWidth,
    bool hero = false,
    Color? valueColor,
    Widget? chip,
  }) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: hero ? 5 : 3),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Row(
              children: <Widget>[
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: hero ? 14 : 13,
                      fontWeight: hero ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
                if (chip != null) ...<Widget>[
                  const SizedBox(width: 6),
                  chip,
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: moneyWidth,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 1,
                textAlign: TextAlign.left,
                style: TextStyle(
                  fontSize: hero ? 20 : 14,
                  fontWeight: hero ? FontWeight.w700 : FontWeight.w500,
                  color: valueColor,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The payment method beside "المدفوع". A credit invoice with no payment
  /// gets the "آجل" chip, which is the same fact the empty row used to say.
  Widget _singlePaymentChip() {
    if (payments.isEmpty) {
      return const _MethodChip(
        label: 'آجل',
        icon: Icons.schedule_outlined,
        background: AppColors.owedSurface,
        foreground: AppColors.owedStrong,
      );
    }
    return _paymentMethodChip(payments.first.method);
  }
}

/// The invoice number as the panel's identity mark, in the same purple the
/// invoices destination uses in the navigation rail.
class _InvoiceNumberChip extends StatelessWidget {
  const _InvoiceNumberChip({required this.number});

  final String number;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.invoiceSurface,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Text(
          number,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: AppColors.invoice,
                fontWeight: FontWeight.w700,
              ),
        ),
      ),
    );
  }
}

/// A payment method (or "آجل") as a small pill, so the method reads as a
/// label on the money instead of a row of its own.
class _MethodChip extends StatelessWidget {
  const _MethodChip({
    required this.label,
    required this.icon,
    required this.background,
    required this.foreground,
  });

  final String label;
  final IconData icon;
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
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 12, color: foreground),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: foreground,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// Header & Actions
// ============================================================================

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({
    required this.sale,
    required this.customerName,
    required this.sellerLabel,
  });

  final Sale sale;
  final String customerName;

  /// Who sold the invoice, already resolved to a readable name.
  final String sellerLabel;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final (Color badgeBg, Color badgeFg) = _statusColors(sale.status);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    customerName,
                    style: theme.textTheme.titleMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    child: Text(
                      _statusLabel(sale.status),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: badgeFg,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Icon(
                  Icons.event_outlined,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Text(
                  AppFormatters.dateTime(sale.saleDate),
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: <Widget>[
                Icon(
                  Icons.person_outline,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'البائع: $sellerLabel',
                    style: theme.textTheme.bodyMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            if (sale.hasNotes) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                sale.notes!,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontStyle: FontStyle.italic,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ActionsCard extends StatelessWidget {
  const _ActionsCard({
    required this.sale,
    required this.isActing,
    required this.onEdit,
    required this.onConfirm,
    required this.onCancel,
  });

  final Sale sale;
  final bool isActing;
  final VoidCallback onEdit;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    final bool showEdit = sale.canEdit;
    final bool showConfirm = sale.isDraft;
    final bool showCancel = sale.canTransition;

    if (!showEdit && !showConfirm && !showCancel)
      return const SizedBox.shrink();

    final List<Widget> buttons = <Widget>[];

    if (showEdit) {
      buttons.add(
        Expanded(
          child: AppButton(
            label: 'تعديل',
            icon: Icons.edit_outlined,
            variant: AppButtonVariant.secondary,
            onPressed: isActing ? null : onEdit,
          ),
        ),
      );
    }
    if (showConfirm) {
      buttons.add(
        Expanded(
          child: AppButton(
            label: 'تأكيد',
            icon: Icons.check_circle_outline,
            isLoading: isActing,
            onPressed: isActing ? null : onConfirm,
          ),
        ),
      );
    }

    final List<Widget> spaced = <Widget>[];
    for (int i = 0; i < buttons.length; i++) {
      if (i > 0) spaced.add(const SizedBox(width: 8));
      spaced.add(buttons[i]);
    }

    if (showCancel) {
      if (spaced.isNotEmpty) spaced.add(const SizedBox(width: 8));
      spaced.add(
        Tooltip(
          message: 'إلغاء الفاتورة',
          child: IconButton(
            onPressed: isActing ? null : onCancel,
            icon: isActing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.cancel_outlined),
            color: scheme.error,
            style: IconButton.styleFrom(
              visualDensity: VisualDensity.compact,
              side: BorderSide(
                color: scheme.error.withValues(alpha: 0.4),
              ),
            ),
          ),
        ),
      );
    }

    return Row(children: spaced);
  }
}

class _ItemsCard extends StatelessWidget {
  const _ItemsCard({
    required this.items,
    required this.productNames,
    required this.unitNames,
  });

  final List<SaleItem> items;
  final Map<String, String> productNames;
  final Map<String, String> unitNames;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'البنود (${AppFormatters.integer(items.length)})',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 10),
            if (items.isEmpty)
              Text(
                'لا توجد بنود.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              )
            else
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Table(
                  border: TableBorder.all(color: scheme.outline, width: 1),
                  columnWidths: const <int, TableColumnWidth>{
                    0: FixedColumnWidth(30), // م
                    1: FlexColumnWidth(3), // الصنف
                    2: FlexColumnWidth(1.5), // الكمية
                    3: FlexColumnWidth(1.5), // السعر
                    4: FlexColumnWidth(1.8), // الإجمالي
                  },
                  defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                  children: <TableRow>[
                    // Header Row
                    TableRow(
                      decoration:
                          BoxDecoration(color: scheme.surfaceContainerHighest),
                      children: <Widget>[
                        _cell('م', bold: true, align: TextAlign.center),
                        _cell('الصنف', bold: true, align: TextAlign.right),
                        _cell('الكمية', bold: true, align: TextAlign.center),
                        _cell('السعر', bold: true, align: TextAlign.center),
                        _cell('الإجمالي', bold: true, align: TextAlign.center),
                      ],
                    ),
                    // Data Rows
                    for (int i = 0; i < items.length; i++)
                      TableRow(
                        children: <Widget>[
                          _cell('${i + 1}', align: TextAlign.center),
                          _cell(
                              productNames[items[i].productId] ?? 'منتج محذوف',
                              align: TextAlign.right),
                          _cell(
                            '${AppFormatters.quantity(items[i].quantity)} ${unitNames[items[i].unitId] ?? 'وحدة'}',
                            align: TextAlign.center,
                          ),
                          _cell(AppFormatters.money(items[i].unitPrice),
                              align: TextAlign.center),
                          _cell(AppFormatters.money(items[i].lineTotal),
                              bold: true, align: TextAlign.center),
                        ],
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _cell(String text,
      {bool bold = false, TextAlign align = TextAlign.right}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: bold ? FontWeight.w700 : FontWeight.normal,
        ),
        textAlign: align,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

class _ReturnsCard extends ConsumerWidget {
  const _ReturnsCard({required this.sale});

  final Sale sale;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<SaleReturn>> returnsAsync =
        ref.watch(saleReturnsProvider(sale.id));

    return returnsAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (Object error, StackTrace _) => const SizedBox.shrink(),
      data: (List<SaleReturn> returns) {
        if (returns.isEmpty) return const SizedBox.shrink();

        final ThemeData theme = Theme.of(context);
        final ColorScheme scheme = theme.colorScheme;

        return DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(
                      Icons.assignment_return_outlined,
                      size: 20,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'المرتجعات (${AppFormatters.integer(returns.length)})',
                      style: theme.textTheme.titleMedium,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                for (int i = 0; i < returns.length; i++) ...<Widget>[
                  _ReturnRow(
                    saleReturn: returns[i],
                    onCancel: () => _cancelReturn(context, ref, returns[i]),
                  ),
                  if (i < returns.length - 1) const SizedBox(height: 6),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _cancelReturn(
    BuildContext context,
    WidgetRef ref,
    SaleReturn saleReturn,
  ) async {
    final bool wasConfirmed = saleReturn.isConfirmed;

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('إلغاء المرتجع'),
        content: Text(
          wasConfirmed
              ? 'سيتم إلغاء المرتجع وإرجاع الكميات للمخزون، '
                  'وسيُعاد أي رصيد مُخصَّص للعميل.'
              : 'سيتم إلغاء المرتجع. لا يمكن التراجع عن هذا الإجراء.',
        ),
        actions: <Widget>[
          AppButton(
            label: 'رجوع',
            variant: AppButtonVariant.text,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          AppButton(
            label: 'إلغاء المرتجع',
            variant: AppButtonVariant.danger,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    try {
      await ref.read(returnsProvider.notifier).cancelReturn(
            returnId: saleReturn.id,
            saleId: saleReturn.saleId ?? sale.id,
          );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('تم إلغاء المرتجع.')),
        );
    } on ReturnException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(_returnFailureMessage(error.type))),
        );
    } on Object {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('تعذّر إلغاء المرتجع. حاول مرة أخرى.')),
        );
    }
  }
}

class _ReturnRow extends StatelessWidget {
  const _ReturnRow({required this.saleReturn, required this.onCancel});

  final SaleReturn saleReturn;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final (Color badgeBg, Color badgeFg) =
        _returnStatusColors(saleReturn.status);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          saleReturn.returnNumber ?? '—',
                          style: theme.textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: badgeBg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          child: Text(
                            _returnStatusLabel(saleReturn.status),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: badgeFg,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: <Widget>[
                      Text(
                        AppFormatters.date(saleReturn.returnDate),
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(width: 12),
                      Text(
                        AppFormatters.money(saleReturn.total),
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '· ${_refundMethodLabel(saleReturn.refundMethod)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (saleReturn.canTransition)
              IconButton(
                tooltip: 'إلغاء المرتجع',
                icon: const Icon(Icons.cancel_outlined),
                color: scheme.error,
                onPressed: onCancel,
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

String _statusLabel(String status) {
  switch (status) {
    case SaleStatus.draft:
      return 'مسودة';
    case SaleStatus.confirmed:
      return 'مؤكدة';
    case SaleStatus.cancelled:
      return 'ملغاة';
    default:
      return 'غير معروفة';
  }
}

/// Status colours come from the semantic tokens: the same meaning keeps the
/// same colour on the invoice list, the detail panel and the printed copy.
(Color background, Color foreground) _statusColors(String status) {
  switch (status) {
    case SaleStatus.draft:
      return (AppColors.neutralSurface, AppColors.neutral);
    case SaleStatus.confirmed:
      return (AppColors.settledSurface, AppColors.settled);
    case SaleStatus.cancelled:
      return (AppColors.voidedSurface, AppColors.voidedStrong);
    default:
      return (AppColors.neutralSurface, AppColors.neutral);
  }
}

String _returnStatusLabel(String status) {
  switch (status) {
    case ReturnStatus.draft:
      return 'مسودة';
    case ReturnStatus.confirmed:
      return 'مؤكد';
    case ReturnStatus.cancelled:
      return 'ملغى';
    default:
      return 'غير معروف';
  }
}

(Color background, Color foreground) _returnStatusColors(String status) {
  switch (status) {
    case ReturnStatus.draft:
      return (AppColors.neutralSurface, AppColors.neutral);
    case ReturnStatus.confirmed:
      return (AppColors.settledSurface, AppColors.settled);
    case ReturnStatus.cancelled:
      return (AppColors.voidedSurface, AppColors.voidedStrong);
    default:
      return (AppColors.neutralSurface, AppColors.neutral);
  }
}

/// Payment methods are told apart by meaning, not decoration: cash settles
/// money in hand, card and InstaPay are electronic, a bank transfer is the
/// same money arriving later, and anything unknown stays neutral.
_MethodChip _paymentMethodChip(String method, {String? amount}) {
  final ({
    String label,
    IconData icon,
    Color background,
    Color foreground
  }) style = _paymentMethodStyle(method);
  return _MethodChip(
    label: amount == null ? style.label : '${style.label} $amount',
    icon: style.icon,
    background: style.background,
    foreground: style.foreground,
  );
}

({String label, IconData icon, Color background, Color foreground})
    _paymentMethodStyle(String method) {
  switch (method) {
    case 'cash':
      return (
        label: 'نقدي',
        icon: Icons.payments_outlined,
        background: AppColors.settledSurface,
        foreground: AppColors.settled,
      );
    case 'card':
      return (
        label: 'بطاقة',
        icon: Icons.credit_card_outlined,
        background: AppColors.electronicSurface,
        foreground: AppColors.electronicStrong,
      );
    case 'instapay':
      return (
        label: 'InstaPay',
        icon: Icons.bolt_outlined,
        background: AppColors.electronicSurface,
        foreground: AppColors.electronicStrong,
      );
    case 'bank_transfer':
      return (
        label: 'تحويل بنكي',
        icon: Icons.account_balance_outlined,
        background: AppColors.electronicStrong,
        foreground: Colors.white,
      );
    default:
      return (
        label: 'أخرى',
        icon: Icons.more_horiz,
        background: AppColors.neutralSurface,
        foreground: AppColors.neutral,
      );
  }
}

String _refundMethodLabel(String method) {
  switch (method) {
    case RefundMethod.cash:
      return 'نقدي';
    case RefundMethod.card:
      return 'بطاقة';
    case RefundMethod.creditNote:
      return 'رصيد';
    case RefundMethod.none:
      return 'بدون استرداد';
    default:
      return method;
  }
}

void _showError(BuildContext context, SaleException error) {
  if (error.type == SalesFailureType.shiftRequired) {
    showShiftRequiredSnackBar(context);
    return;
  }
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(_failureMessage(error.type))),
  );
}

String _errorMessage(Object error) {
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
      SalesFailureType.notFound => 'الفاتورة المطلوبة غير موجودة أو تم حذفها.',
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
      SalesFailureType.productNotFound => 'أحد المنتجات المختارة غير متاح.',
      SalesFailureType.unitNotFound => 'إحدى الوحدات المختارة غير متاحة.',
      SalesFailureType.insufficientStock =>
        'الرصيد غير كافٍ. لا يمكن إتمام الفاتورة.',
      SalesFailureType.invalidPayment =>
        'المبلغ المدفوع أكبر من إجمالي الفاتورة.',
      SalesFailureType.shiftRequired =>
        'لا يمكن تسجيل حركة كاش بدون وردية مفتوحة. افتح وردية وكمّل.',
      SalesFailureType.shiftPreviousDayOpen =>
        'فيه وردية مفتوحة من يوم سابق. اقفلها الأول (المعدود والفرق).',
      SalesFailureType.refreshFailed =>
        'تم تسجيل البيع، لكن تعذّر تحديث البيانات. لا تعِد البيع، أعد تحديث البيانات فقط.',
      SalesFailureType.invalidResponse =>
        'تعذّر قراءة بيانات الفواتير. يرجى المحاولة لاحقًا.',
      SalesFailureType.unknown =>
        'تعذّر إتمام العملية. يرجى المحاولة مرة أخرى.',
    };

String _returnFailureMessage(ReturnFailureType type) {
  switch (type) {
    case ReturnFailureType.network:
      return 'تعذّر الاتصال بالخادم.';
    case ReturnFailureType.unauthorized:
      return 'انتهت صلاحية الجلسة أو لا تملك صلاحية.';
    case ReturnFailureType.notFound:
      return 'المرتجع غير موجود.';
    case ReturnFailureType.saleNotConfirmed:
      return 'الفاتورة الأصلية غير مؤكدة.';
    case ReturnFailureType.emptyReturn:
      return 'المرتجع بدون بنود.';
    case ReturnFailureType.excessiveQuantity:
      return 'الكمية تتجاوز المتاح.';
    case ReturnFailureType.creditNoteRequiresCustomer:
      return 'استرداد الرصيد يتطلب عميلًا.';
    case ReturnFailureType.invalidStatusTransition:
      return 'لا يمكن التعديل في الحالة الحالية.';
    case ReturnFailureType.immutableConfirmedReturn:
      return 'المرتجع المؤكد غير قابل للتعديل.';
    case ReturnFailureType.referenceNotFound:
      return 'أحد المراجع غير موجود.';
    case ReturnFailureType.shiftRequired:
      return 'لا يمكن تسجيل حركة كاش بدون وردية مفتوحة. افتح وردية وكمّل.';
    case ReturnFailureType.shiftPreviousDayOpen:
      return 'فيه وردية مفتوحة من يوم سابق. اقفلها الأول (المعدود والفرق).';
    case ReturnFailureType.invalidResponse:
      return 'تعذّر قراءة البيانات.';
    case ReturnFailureType.unknown:
      return 'تعذّر إتمام العملية.';
  }
}
