// lib/features/sales/presentation/pages/sale_detail_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/layouts/page_action.dart';
import '../../../../shared/widgets/row_actions.dart';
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
import '../../domain/sale_paid_totals.dart';
import '../../domain/entities/sale_payment.dart';
import '../../domain/entities/sale_return.dart';
import '../../domain/repositories/sales_repository.dart';
import '../../../cash/presentation/widgets/shift_gate.dart';
import '../dialogs/sale_return_dialog.dart';
import '../providers/sales_providers.dart';
import '../seller_names.dart';
import '../services/sale_print_actions.dart';
import '../../../../l10n/app_localizations.dart';
import '../widgets/cancelled_by_row.dart';

/// Which row the details screen shows.
///
/// The freshly read invoice wins; the list is only the fallback. The list can
/// be served from the device cache, and a cached row may predate the
/// confirmation — it then carries no balance snapshot even though the server
/// has one. Kept as a plain function so the rule is testable without a backend.
Sale? resolveDisplayedSale({
  required Sale? fresh,
  required List<Sale> list,
  required String saleId,
}) {
  if (fresh != null) return fresh;
  for (final Sale sale in list) {
    if (sale.id == saleId) return sale;
  }
  return null;
}

class SaleDetailPage extends StatelessWidget {
  const SaleDetailPage({super.key, required this.saleId});

  final String saleId;

  @override
  Widget build(BuildContext context) => SaleDetailContent(saleId: saleId);
}

/// The invoice body on its own, so the desktop sales screen can show it in the
/// side panel next to the list while the phone keeps the full page.
class SaleDetailContent extends ConsumerStatefulWidget {
  const SaleDetailContent({
    super.key,
    required this.saleId,
    this.embedded = false,
  });

  final String saleId;

  /// When true the content is drawn inside the desktop panel: no shell, no
  /// app bar — a compact header with the same actions instead.
  final bool embedded;

  @override
  ConsumerState<SaleDetailContent> createState() => _SaleDetailContentState();
}

/// غلاف قسم: بترسم الإطار لوحدها، أو بتبقى شفافة جوه كارت الفاتورة الموحّد.
class _SectionShell extends StatelessWidget {
  const _SectionShell({required this.embedded, required this.child});

  final bool embedded;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (embedded) return child;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: child,
    );
  }
}

/// كارت الفاتورة الموحّد: بيانات الفاتورة + البنود + الإجماليات في كارت واحد،
/// والفصل بينهم بخط رفيع بدل جابات كروت.
class _InvoiceCard extends StatelessWidget {
  const _InvoiceCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (int i = 0; i < children.length; i++) ...<Widget>[
              if (i > 0) Divider(height: 1, color: scheme.outlineVariant),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

class _SaleDetailContentState extends ConsumerState<SaleDetailContent> {
  bool _isActing = false;
  bool _isPrinting = false;
  bool _isSharing = false;

  bool get _isBusy => _isActing || _isPrinting || _isSharing;

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<Sale>> salesAsync = ref.watch(salesProvider);
    // Re-read this invoice from the server: the row in the list may be a cached
    // copy that predates the confirmation.
    final AsyncValue<Sale> freshSaleAsync =
        ref.watch(saleByIdProvider(widget.saleId));
    final AsyncValue<List<SaleItem>> itemsAsync =
        ref.watch(saleItemsProvider(widget.saleId));
    final AsyncValue<List<Customer>> customersAsync =
        ref.watch(customersProvider);
    final AsyncValue<List<Product>> productsAsync = ref.watch(productsProvider);
    final AsyncValue<List<Unit>> unitsAsync = ref.watch(unitsProvider);
    final AsyncValue<List<SalePayment>> paymentsAsync =
        ref.watch(salePaymentsProvider(widget.saleId));
    final bool servedFromCache = ref.watch(salesServedFromCacheProvider);
    final Map<String, String> sellerNames = ref.watch(saleSellerNamesProvider);
    final String? currentUserId = ref.watch(
      authProvider.select((AuthState state) => state.session?.userId),
    );

    final bool anyLoading = freshSaleAsync.isLoading ||
        salesAsync.isLoading ||
        itemsAsync.isLoading ||
        customersAsync.isLoading ||
        productsAsync.isLoading ||
        unitsAsync.isLoading ||
        paymentsAsync.isLoading;

    final Object? firstError = freshSaleAsync.error ??
        salesAsync.error ??
        itemsAsync.error ??
        customersAsync.error ??
        productsAsync.error ??
        unitsAsync.error;

    if (anyLoading) {
      return _frame(body: const AppLoader());
    }

    if (firstError != null) {
      return _frame(
        body: AppErrorView(
          title: L10n.current.couldNotLoadTheInvoice,
          message: _errorMessage(firstError),
          retryLabel: L10n.current.tryAgain,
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
    // The freshly read row wins; the list is only the fallback while the read
    // is in flight or when it fails.
    final Sale? sale = resolveDisplayedSale(
      fresh: freshSaleAsync.valueOrNull,
      list: sales,
      saleId: widget.saleId,
    );

    if (sale == null) {
      return _frame(
        body: AppErrorView(
          title: L10n.current.theInvoiceDoesNotExist2,
          message: L10n.current.itMayHaveBeenDeletedOrYouDoNotHaveAccessToIt,
          retryLabel: L10n.current.back2,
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

    // القايمة صفحة مش كل العملاء؛ لو العميل مش فيها بنجيبه بالـid، عشان سطر
    // رصيده ما يرجعش للطرح من `paid_amount`.
    final Customer? customer = _findCustomer(customers, sale.customerId) ??
        (sale.customerId == null || sale.customerId!.isEmpty
            ? null
            : ref.watch(customerByIdProvider(sale.customerId!)).valueOrNull);
    final String customerName = customer?.name ?? L10n.current.cashCustomer;

    final Map<String, String> productNames = <String, String>{
      for (final Product product in products) product.id: product.name,
    };
    final Map<String, String> unitNames = <String, String>{
      for (final Unit unit in units) unit.id: unit.name,
    };

    return _frame(
      title: (sale.invoiceNumber != null && sale.invoiceNumber!.isNotEmpty)
          ? sale.invoiceNumber!
          : L10n.current.invoiceDetails,
      actions: <Widget>[
        // إجراءات الفاتورة كلها في زرار واحد (⋮) بدل ٣ أيقونات جنب بعض.
        // «إلغاء» تفضل بره: خطر ومحتاجة تأكيد ومسارها مختلف.
        if (_isPrinting || _isSharing)
          const Padding(
            padding: EdgeInsetsDirectional.only(end: 6),
            child: SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        RowActionsButton(
          actions: <PageAction>[
            if (sale.isConfirmed)
              PageAction(
                icon: Icons.assignment_return_outlined,
                label: L10n.current.createAReturn,
                isEnabled: !_isBusy && items.isNotEmpty,
                onSelected: () => _openReturnDialog(
                  sale,
                  items,
                  customers,
                  products,
                  units,
                ),
              ),
            PageAction(
              icon: Icons.print_outlined,
              label: L10n.current.print,
              isEnabled: !_isBusy && items.isNotEmpty,
              onSelected: () => _handlePrint(
                sale,
                items,
                customerName,
                productNames,
                unitNames,
              ),
            ),
            PageAction(
              icon: Icons.ios_share,
              label: L10n.current.share,
              isEnabled: !_isBusy && items.isNotEmpty,
              onSelected: () => _handleShare(
                sale,
                items,
                customerName,
                productNames,
                unitNames,
              ),
            ),
          ],
        ),
        // «إلغاء» ظاهر في شريط الأدوات زي فاتورة الشراء: أيقونة صغيرة في
        // كارت الإجراءات لوحدها مش كفاية، وممكن تتقصّ في بانل الديسكتوب.
        if (sale.canTransition)
          if (widget.embedded)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 6),
              child: _CancelInvoiceAction(
                key: const Key('sale-detail-cancel-action'),
                enabled: !_isBusy,
                onPressed: () => _cancelSale(sale),
              ),
            )
          else
            IconButton(
              key: const Key('sale-detail-cancel-action'),
              visualDensity: VisualDensity.compact,
              tooltip: L10n.current.cancelInvoice,
              color: Theme.of(context).colorScheme.error,
              icon: const Icon(Icons.cancel_outlined),
              onPressed: _isBusy ? null : () => _cancelSale(sale),
            ),
      ],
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
            // بيانات الفاتورة + البنود + الإجماليات في كارت واحد متصل.
            _InvoiceCard(
              children: <Widget>[
                _HeaderCard(
                  embedded: true,
                  sale: sale,
                  customerName: customerName,
                  sellerLabel: saleSellerLabel(
                    createdBy: sale.createdBy,
                    names: sellerNames,
                    currentUserId: currentUserId,
                  ),
                  // على فاتورة ملغاة بس، ولما يكون فيه مستخدم متسجّل وراء الإلغاء.
                  cancellerLabel: sale.isCancelled && sale.cancelledBy != null
                      ? saleSellerLabel(
                          createdBy: sale.cancelledBy,
                          names: sellerNames,
                          currentUserId: currentUserId,
                        )
                      : null,
                ),
                _ItemsCard(
                  embedded: true,
                  items: items,
                  productNames: productNames,
                  unitNames: unitNames,
                ),
                InvoiceTotalsCard(
                  embedded: true,
                  sale: sale,
                  payments: payments,
                  paymentsAsync: paymentsAsync,
                  servedFromCache: servedFromCache,
                  customer: customer,
                ),
              ],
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
            _ReturnsCard(sale: sale),
          ],
        ),
      ),
    );
  }

  /// Full page on phones, a panel header + body when embedded on desktop.
  Widget _frame({
    required Widget body,
    String? title,
    List<Widget> actions = const <Widget>[],
  }) {
    if (widget.embedded) {
      final ThemeData theme = Theme.of(context);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFF7FAF9),
              border: Border(
                bottom: BorderSide(
                  color:
                      theme.colorScheme.outlineVariant.withValues(alpha: 0.7),
                ),
              ),
            ),
            child: Row(
              children: <Widget>[
                // العنوان بياخد المساحة الفاضية وبينتهي بـ«…»: لو خد المساحة
                // كلها، أزرار الشريط بتطلع بره حدود البانل (382px) وبتتقصّ
                // فمش بتتضغط خالص.
                Expanded(
                  child: Text(
                    title ?? L10n.current.invoiceDetails,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                ...actions,
              ],
            ),
          ),
          Expanded(child: body),
        ],
      );
    }
    return AppShell(
      appBar: AppBar(
        title: Text(title ?? L10n.current.invoiceDetails),
        actions: actions,
      ),
      body: body,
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
        title: Text(L10n.current.confirmInvoice),
        content: Text(
          L10n.current.theInvoiceWillBeConfirmedAndTheQuantitiesTakenOu2,
        ),
        actions: <Widget>[
          AppButton(
            label: L10n.current.back2,
            variant: AppButtonVariant.text,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          AppButton(
            label: L10n.current.confirm,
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
        SnackBar(content: Text(L10n.current.invoiceConfirmed)),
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
        title: Text(L10n.current.cancelInvoice),
        content: Text(
          wasConfirmed
              ? L10n.current.theInvoiceWillBeCancelledAndTheQuantitiesReturne
              : L10n.current.theInvoiceWillBeCancelledThisCannotBeUndone,
        ),
        actions: <Widget>[
          AppButton(
            label: L10n.current.back2,
            variant: AppButtonVariant.text,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          AppButton(
            label: L10n.current.cancelInvoice,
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
        SnackBar(content: Text(L10n.current.invoiceCancelled)),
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
        SnackBar(content: Text(L10n.current.returnRecorded)),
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
      _snack(L10n.current.couldNotPrepareTheInvoiceForPrinting);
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
      _snack(L10n.current.couldNotShareTheInvoice);
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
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

class InvoiceTotalsCard extends ConsumerWidget {
  const InvoiceTotalsCard({
    super.key,
    this.embedded = false,
    required this.sale,
    required this.payments,
    required this.paymentsAsync,
    required this.servedFromCache,
    this.customer,
  });

  final Sale sale;
  final bool embedded;
  final List<SalePayment> payments;
  final AsyncValue<List<SalePayment>> paymentsAsync;

  /// True when the invoice row on screen came from the device cache.
  final bool servedFromCache;
  final Customer? customer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    // This card shows the same six figures the printed receipt shows, in the
    // same order and under the same labels, because a cashier holds the paper
    // next to the screen. Every figure is read from the snapshot frozen on the
    // invoice, so a reprint months later cannot drift.
    final Customer? accountOwner = customer;
    final bool hasSnapshot = sale.hasBalanceSnapshot;
    final double previous = sale.previousBalance ?? 0;
    final bool hasPrevious =
        accountOwner != null && hasSnapshot && previous != 0;
    final double required = sale.totalRequired ?? (sale.total + previous);
    // الفرق اللي مش خصم فاتورة ولا ضريبة: خصم اتحسب على البنود.
    final double lineItemsDiscount =
        sale.subtotal - sale.discount + sale.taxAmount - sale.total;
    final double paidTotal = paidTotalForSale(
      paidAmount: sale.paidAmount,
      payments: payments.fold<double>(
        0,
        (double sum, SalePayment p) => sum + p.amount,
      ),
    );
    final List<SaleReturn> confirmedReturns =
        ref.watch(saleReturnsProvider(sale.id)).valueOrNull ??
            const <SaleReturn>[];
    final double remaining = remainingForSale(
      total: sale.total,
      paidAmount: sale.paidAmount,
      payments: payments.fold<double>(
        0,
        (double sum, SalePayment p) => sum + p.amount,
      ),
      returns: confirmedReturns
          .where((SaleReturn r) => r.isConfirmed)
          .fold<double>(0, (double sum, SaleReturn r) => sum + r.total),
    );
    return _SectionShell(
      embedded: embedded,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(L10n.current.totals,
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                border: Border.all(color: scheme.outline),
                borderRadius: BorderRadius.circular(8),
              ),
              padding: const EdgeInsets.all(12),
              child: Column(
                children: <Widget>[
                  // أي حاجة بتغيّر الإجمالي لازم تبان، وإلا العميل بيشوف
                  // «المجموع 64 والإجمالي 59» من غير تفسير. نفس منطق الإيصال:
                  // المجموع الفرعي، وبعده الخصم/الضريبة لو موجودين، وبعده
                  // الإجمالي — عشان الحساب يقفل على الشاشة.
                  // أي فرق بين المجموع الفرعي والإجمالي لازم يتفسّر: خصم
                  // فاتورة، ضريبة، أو خصم اتحسب على البنود نفسها.
                  if (sale.discount > 0 ||
                      sale.taxAmount > 0 ||
                      (sale.subtotal - sale.total).abs() > 0.005) ...[
                    _row(
                      scheme,
                      L10n.current.subtotal,
                      AppFormatters.money(sale.subtotal),
                    ),
                    if (sale.discount > 0)
                      _row(
                        scheme,
                        L10n.current.discount,
                        AppFormatters.money(-sale.discount),
                        color: const Color(0xFF1B7F3B),
                      ),
                    if (sale.taxAmount > 0)
                      _row(
                        scheme,
                        L10n.current.tax,
                        AppFormatters.money(sale.taxAmount),
                      ),
                    if (lineItemsDiscount > 0.005)
                      _row(
                        scheme,
                        L10n.current.lineItemsDiscount,
                        AppFormatters.money(-lineItemsDiscount),
                        color: const Color(0xFF1B7F3B),
                      ),
                    const Divider(height: 20),
                  ],

                  _row(
                    scheme,
                    L10n.current.invoiceTotal,
                    AppFormatters.money(sale.total),
                    emphasized: !hasPrevious,
                  ),

                  if (hasPrevious) ...[
                    const Divider(height: 20),
                    _row(
                      scheme,
                      L10n.current.previousBalance,
                      AppFormatters.money(previous.abs()),
                      color:
                          previous > 0 ? scheme.error : const Color(0xFF0F7B6C),
                    ),
                    const Divider(height: 20),
                    _row(
                      scheme,
                      L10n.current.due,
                      AppFormatters.money(required),
                      emphasized: true,
                    ),
                  ],

                  const Divider(height: 20),

                  // Loading, failure and "no legs" are three different facts.
                  // A failed read used to fall through to «آجل», which told the
                  // cashier the customer paid nothing when the truth was that
                  // the request had failed.
                  if (paymentsAsync.isLoading) ...[
                    _row(
                      scheme,
                      L10n.current.paymentMethod,
                      'جارٍ التحميل…',
                    ),
                  ] else if (paymentsAsync.hasError) ...[
                    _row(
                      scheme,
                      L10n.current.paymentMethod,
                      'تعذّر تحميل تفاصيل الدفع',
                      color: scheme.error,
                    ),
                  ] else if (payments.isNotEmpty) ...[
                    if (payments.length == 1)
                      _row(scheme, L10n.current.paymentMethod,
                          _methodLabel(payments.first.method))
                    else
                      ...payments.map((p) => _row(
                          scheme,
                          _methodLabel(p.method),
                          AppFormatters.money(p.amount))),
                  ] else if (sale.paidAmount > 0) ...[
                    // Money was taken but no tender was recorded. Saying «آجل»
                    // here would tell the cashier the customer paid nothing
                    // while the paid amount sits right below it.
                    _row(
                      scheme,
                      L10n.current.paymentMethod,
                      'طريقة الدفع غير مسجّلة',
                      color: scheme.error,
                    ),
                  ] else ...[
                    _row(scheme, L10n.current.paymentMethod,
                        L10n.current.credit),
                  ],

                  const Divider(height: 20),

                  // نفس تعريف شاشة الفواتير: الأعلى بين paid_amount ومجموع
                  // الدفعات، عشان الشاشتين ما يطلعوش رقمين مختلفين.
                  // فاتورة ملغاة: الرقم تاريخيًا صح لكنه مربك جنب «ملغاة»،
                  // فبنعرض «—» بدل رقم مدفوع على مستند ملغي.
                  _row(
                    scheme,
                    L10n.current.paid,
                    sale.isCancelled ? '—' : AppFormatters.money(paidTotal),
                  ),

                  // المتبقي على الفاتورة **نفسها**: إجمالي − مدفوع − مرتجعات.
                  // ده الرقم اللي بيقفل بلوك حساب الفاتورة، واللي العميل بيسأل
                  // عنه. المرتجعات من نفس مزوّد كارت المرتجعات تحت، فمفيش طلب
                  // زيادة على الشاشة.
                  // المتبقي على الفاتورة صافي بعد المرتجعات والإشعارات
                  // الدائنة. لو المرتجع عدّى المدفوع، العميل **ليه** فلوس
                  // عندنا — وده بيتقال صريح بدل ما يطلع رقم سالب.
                  if (!sale.isCancelled && remaining >= 0)
                    _row(
                      scheme,
                      L10n.current.remainingOnInvoice,
                      AppFormatters.money(remaining),
                      emphasized: true,
                      color: remaining > 0 ? scheme.error : null,
                    ),
                  if (!sale.isCancelled && remaining < 0) ...[
                    _row(
                      scheme,
                      L10n.current.netDue,
                      AppFormatters.money(0),
                    ),
                    _row(
                      scheme,
                      L10n.current.customerCreditBalance,
                      AppFormatters.money(-remaining),
                      emphasized: true,
                      color: const Color(0xFF1B7F3B),
                    ),
                  ],

                  if (accountOwner != null &&
                      !hasSnapshot &&
                      !servedFromCache) ...[
                    const Divider(height: 20),
                    Text(
                      L10n.current.balanceFiguresWereNotSavedForThisInvoice,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (accountOwner != null &&
                      !hasSnapshot &&
                      servedFromCache) ...[
                    const Divider(height: 20),
                    // The row on screen came from the device cache: it can be
                    // older than the invoice, so a missing snapshot here is not
                    // evidence the server has none.
                    Text(
                      'الأرقام دي من نسخة محفوظة على الجهاز — اضغط للتحديث',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(ColorScheme scheme, String label, String value,
      {bool emphasized = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: emphasized ? FontWeight.bold : FontWeight.normal,
                color: color,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: emphasized ? FontWeight.bold : FontWeight.normal,
              fontSize: emphasized ? 16 : 14,
              color: color ?? (emphasized ? scheme.primary : null),
            ),
          ),
        ],
      ),
    );
  }

  static String _methodLabel(String method) => switch (method) {
        'cash' => L10n.current.cash,
        'card' => L10n.current.card,
        'instapay' => 'InstaPay',
        'bank_transfer' => L10n.current.bankTransfer,
        _ => L10n.current.other,
      };
}

// ============================================================================
// Header & Actions
// ============================================================================

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({
    required this.sale,
    this.embedded = false,
    required this.customerName,
    required this.sellerLabel,
    this.cancellerLabel,
  });

  final Sale sale;
  final String customerName;

  /// جوه كارت الفاتورة الموحّد: من غير إطار ولا حواف مدوّرة.
  final bool embedded;

  /// Who sold the invoice, already resolved to a readable name.
  final String sellerLabel;

  /// Who cancelled the invoice, already resolved to a readable name. Null on
  /// an invoice that is not cancelled, or one cancelled without a signed-in
  /// user.
  final String? cancellerLabel;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final (Color badgeBg, Color badgeFg) = _statusColors(scheme, sale.status);

    return _SectionShell(
      embedded: embedded,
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
                    L10n.current.seller(sellerLabel),
                    style: theme.textTheme.bodyMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            if (cancellerLabel != null) ...<Widget>[
              const SizedBox(height: 6),
              CancelledByRow(label: cancellerLabel!, at: sale.cancelledAt),
            ],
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

    if (!showEdit && !showConfirm && !showCancel) {
      return const SizedBox.shrink();
    }

    final List<Widget> buttons = <Widget>[];

    if (showEdit) {
      buttons.add(
        Expanded(
          child: AppButton(
            label: L10n.current.edit,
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
            label: L10n.current.confirm,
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
          message: L10n.current.cancelInvoice,
          child: IconButton(
            key: const Key('sale-cancel-action'),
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

/// زرار «إلغاء» مضغوط (28px) بلون الخطر، بيدخل في شريط الأدوات المدمج في
/// بانل الديسكتوب وفي الـAppBar على الموبايل.
class _CancelInvoiceAction extends StatelessWidget {
  const _CancelInvoiceAction({
    super.key,
    required this.enabled,
    required this.onPressed,
  });

  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color fg =
        enabled ? scheme.error : scheme.onSurfaceVariant.withValues(alpha: 0.4);
    return Tooltip(
      message: L10n.current.cancelInvoice,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: enabled ? onPressed : null,
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: fg.withValues(alpha: 0.4)),
            color: enabled ? scheme.error.withValues(alpha: 0.06) : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(Icons.cancel_outlined, size: 15, color: fg),
              const SizedBox(width: 6),
              Text(
                L10n.current.cancel,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ItemsCard extends StatelessWidget {
  const _ItemsCard({
    required this.items,
    this.embedded = false,
    required this.productNames,
    required this.unitNames,
  });

  final List<SaleItem> items;
  final bool embedded;
  final Map<String, String> productNames;
  final Map<String, String> unitNames;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return _SectionShell(
      embedded: embedded,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              L10n.current.lines(AppFormatters.integer(items.length)),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 10),
            if (items.isEmpty)
              Text(
                L10n.current.noLines,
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
                        _cell(L10n.current.text,
                            bold: true, align: TextAlign.center),
                        _cell(L10n.current.item,
                            bold: true, align: TextAlign.right),
                        _cell(L10n.current.quantity,
                            bold: true, align: TextAlign.center),
                        _cell(L10n.current.price,
                            bold: true, align: TextAlign.center),
                        _cell(L10n.current.total,
                            bold: true, align: TextAlign.center),
                      ],
                    ),
                    // Data Rows
                    for (int i = 0; i < items.length; i++)
                      TableRow(
                        children: <Widget>[
                          _cell('${i + 1}', align: TextAlign.center),
                          _cell(
                              productNames[items[i].productId] ??
                                  L10n.current.deletedProduct,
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
                      L10n.current
                          .returns(AppFormatters.integer(returns.length)),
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
        title: Text(L10n.current.cancelReturn),
        content: Text(
          wasConfirmed
              ? L10n.current.theReturnWillBeCancelledAndTheQuantitiesPutBackI2
              : L10n.current.theReturnWillBeCancelledThisCannotBeUndone,
        ),
        actions: <Widget>[
          AppButton(
            label: L10n.current.back2,
            variant: AppButtonVariant.text,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          AppButton(
            label: L10n.current.cancelReturn,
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
          SnackBar(content: Text(L10n.current.returnCancelled)),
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
          SnackBar(content: Text(L10n.current.couldNotCancelTheReturnTryAgain)),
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
        _returnStatusColors(scheme, saleReturn.status);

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
                tooltip: L10n.current.cancelReturn,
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
      return L10n.current.draft;
    case SaleStatus.confirmed:
      return L10n.current.confirmed;
    case SaleStatus.cancelled:
      return L10n.current.cancelled;
    default:
      return L10n.current.unknown;
  }
}

(Color background, Color foreground) _statusColors(
  ColorScheme scheme,
  String status,
) {
  switch (status) {
    case SaleStatus.draft:
      return (scheme.surfaceContainerHighest, scheme.onSurfaceVariant);
    case SaleStatus.confirmed:
      return (scheme.primaryContainer, scheme.onPrimaryContainer);
    case SaleStatus.cancelled:
      return (scheme.errorContainer, scheme.onErrorContainer);
    default:
      return (scheme.surfaceContainerHighest, scheme.onSurfaceVariant);
  }
}

String _returnStatusLabel(String status) {
  switch (status) {
    case ReturnStatus.draft:
      return L10n.current.draft;
    case ReturnStatus.confirmed:
      return L10n.current.confirmed2;
    case ReturnStatus.cancelled:
      return L10n.current.cancelled2;
    default:
      return L10n.current.unknown2;
  }
}

(Color background, Color foreground) _returnStatusColors(
  ColorScheme scheme,
  String status,
) {
  switch (status) {
    case ReturnStatus.draft:
      return (scheme.surfaceContainerHighest, scheme.onSurfaceVariant);
    case ReturnStatus.confirmed:
      return (scheme.primaryContainer, scheme.onPrimaryContainer);
    case ReturnStatus.cancelled:
      return (scheme.errorContainer, scheme.onErrorContainer);
    default:
      return (scheme.surfaceContainerHighest, scheme.onSurfaceVariant);
  }
}

String _refundMethodLabel(String method) {
  switch (method) {
    case RefundMethod.cash:
      return L10n.current.cash;
    case RefundMethod.card:
      return L10n.current.card;
    case RefundMethod.creditNote:
      return L10n.current.balance;
    case RefundMethod.none:
      return L10n.current.noRefund;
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
  return L10n.current.somethingUnexpectedWentWrongTryAgain;
}

String _failureMessage(SalesFailureType type) => switch (type) {
      SalesFailureType.network =>
        L10n.current.couldNotReachTheServerCheckYourInternetConnectio,
      SalesFailureType.unauthorized =>
        L10n.current.theSessionExpiredOrYouDoNotHavePermissionSignInA,
      SalesFailureType.notFound =>
        L10n.current.thatInvoiceDoesNotExistOrWasDeleted,
      SalesFailureType.invalidStatusTransition =>
        L10n.current.thisCannotBeDoneToTheInvoiceInItsCurrentState,
      SalesFailureType.emptySale =>
        L10n.current.anInvoiceNeedsAtLeastOneLineToBeConfirmed,
      SalesFailureType.invoiceNumberConflict =>
        L10n.current.anotherInvoiceInThisCompanyAlreadyHasThatNumber,
      SalesFailureType.customerNotFound =>
        L10n.current.theSelectedCustomerIsNotAvailablePickThemAgain,
      SalesFailureType.branchNotFound =>
        L10n.current.theSelectedBranchIsNotAvailablePickItAgain,
      SalesFailureType.productNotFound =>
        L10n.current.oneOfTheSelectedProductsIsNotAvailable,
      SalesFailureType.unitNotFound =>
        L10n.current.oneOfTheSelectedUnitsIsNotAvailable,
      SalesFailureType.insufficientStock =>
        L10n.current.notEnoughStockTheInvoiceCannotGoThrough,
      SalesFailureType.invalidPayment =>
        L10n.current.theAmountPaidIsMoreThanTheInvoiceTotal,
      SalesFailureType.shiftRequired =>
        L10n.current.cashCannotBeRecordedWithoutAnOpenShiftOpenAShift,
      SalesFailureType.paymentLegsMissing =>
        L10n.current.thisInvoiceHasNoPaymentsRecordedEnterThePaymentsFirst,
      SalesFailureType.shiftPreviousDayOpen =>
        L10n.current.aShiftFromAnEarlierDayIsStillOpenCloseItFirstCou,
      SalesFailureType.refreshFailed =>
        L10n.current.saleRecordedButTheDataCouldNotBeRefreshedDoNotSe,
      SalesFailureType.invalidResponse =>
        L10n.current.couldNotReadTheInvoiceDataTryAgainLater,
      SalesFailureType.serverOutOfDate =>
        L10n.current.theServerIsBehindTheAppTryAgain,
      SalesFailureType.unknown => L10n.current.thatDidNotGoThroughTryAgain,
    };

String _returnFailureMessage(ReturnFailureType type) {
  switch (type) {
    case ReturnFailureType.network:
      return L10n.current.couldNotReachTheServer;
    case ReturnFailureType.unauthorized:
      return L10n.current.theSessionExpiredOrYouDoNotHavePermission;
    case ReturnFailureType.notFound:
      return L10n.current.theReturnDoesNotExist;
    case ReturnFailureType.saleNotConfirmed:
      return L10n.current.theOriginalInvoiceIsNotConfirmed;
    case ReturnFailureType.emptyReturn:
      return L10n.current.theReturnHasNoLines;
    case ReturnFailureType.excessiveQuantity:
      return L10n.current.theQuantityIsMoreThanWhatIsAvailable;
    case ReturnFailureType.standaloneReturnRequiresCustomer:
      return 'اختر عميلًا للمرتجع المستقل.';
    case ReturnFailureType.refundExceedsCollected:
      return 'قيمة المرتجع أكبر من المدفوع على الفاتورة، ومفيش عميل يتقيّد على رصيده.';
    case ReturnFailureType.creditNoteRequiresCustomer:
      return L10n.current.refundingABalanceNeedsACustomer;
    case ReturnFailureType.invalidStatusTransition:
      return L10n.current.itCannotBeEditedInItsCurrentState;
    case ReturnFailureType.immutableConfirmedReturn:
      return L10n.current.aConfirmedReturnCannotBeEdited;
    case ReturnFailureType.referenceNotFound:
      return L10n.current.oneOfTheReferencesDoesNotExist;
    case ReturnFailureType.shiftRequired:
      return L10n.current.cashCannotBeRecordedWithoutAnOpenShiftOpenAShift;
    case ReturnFailureType.shiftPreviousDayOpen:
      return L10n.current.aShiftFromAnEarlierDayIsStillOpenCloseItFirstCou;
    case ReturnFailureType.invalidResponse:
      return L10n.current.couldNotReadTheData;
    case ReturnFailureType.unknown:
      return L10n.current.thatDidNotGoThrough;
  }
}
