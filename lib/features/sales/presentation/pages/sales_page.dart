// lib/features/sales/presentation/pages/sales_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../core/invalidation/data_invalidation.dart';
import '../../../../core/responsive/responsive_helper.dart';
import '../../../../core/network/presentation/pending_operations_badge.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/domain/entities/unit.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../../products/presentation/providers/unit_providers.dart';
import '../../domain/entities/sale_entities.dart';
import '../../domain/repositories/sales_repository.dart';
import '../dialogs/sales_filter_sheet.dart';
import '../providers/sales_providers.dart';
import '../seller_names.dart';
import '../services/sale_print_actions.dart';
import '../widgets/sales_kpi_row.dart';

/// Sales list page.
class SalesPage extends ConsumerStatefulWidget {
  const SalesPage({super.key});

  @override
  ConsumerState<SalesPage> createState() => _SalesPageState();
}

class _SalesPageState extends ConsumerState<SalesPage> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  SalesFilter _filter = const SalesFilter();

  final Set<String> _printingIds = <String>{};
  final Set<String> _sharingIds = <String>{};

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool get _hasActiveFilters =>
      _filter.isNotEmpty || _searchQuery.trim().isNotEmpty;

  Future<void> _openFilterSheet() async {
    final SalesFilter? result = await showSalesFilterSheet(
      context: context,
      current: _filter,
    );
    if (result == null || !mounted) {
      return;
    }
    setState(() => _filter = result);
  }

  void _clearAllFilters() {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _filter = const SalesFilter();
    });
  }

  Future<void> _refresh() async {
    DataInvalidation.afterSale(ref);
    await Future.wait(<Future<void>>[
      ref.refresh(salesProvider.future),
      ref.refresh(customersProvider.future),
    ]);
  }

  Future<void> _openPos() async {
    await context.pushNamed(AppRouter.posName);
  }

  bool _matches(Sale sale, Map<String, String> customerNames) {
    if (sale.isDraft) {
      return false;
    }

    if (_filter.status != null && sale.status != _filter.status) {
      return false;
    }
    if (_filter.payment != null && sale.paymentStatus != _filter.payment) {
      return false;
    }

    final DateTime localDate = sale.saleDate.toLocal();
    final DateTime? fromDate = _filter.fromDate;
    final DateTime? toDate = _filter.toDate;
    if (fromDate != null && localDate.isBefore(fromDate)) {
      return false;
    }
    if (toDate != null && localDate.isAfter(toDate)) {
      return false;
    }

    final String trimmed = _searchQuery.trim().toLowerCase();
    if (trimmed.isEmpty) {
      return true;
    }

    final String invoice = (sale.invoiceNumber ?? '').toLowerCase();
    if (invoice.contains(trimmed)) {
      return true;
    }

    final String? customerId = sale.customerId;
    if (customerId != null) {
      final String name = customerNames[customerId] ?? '';
      if (name.toLowerCase().contains(trimmed)) {
        return true;
      }
    }

    return false;
  }

  // ---------------------------------------------------------------------------
  // Quick actions (Using the Central Print Engine)
  // ---------------------------------------------------------------------------

  Future<void> _handlePrint(
    Sale sale,
    Map<String, String> customerNames,
  ) async {
    if (_printingIds.contains(sale.id)) return;
    setState(() => _printingIds.add(sale.id));

    try {
      final List<SaleItem> items =
          await ref.read(saleItemsProvider(sale.id).future);
      if (!mounted) return;
      if (items.isEmpty) {
        _snack('لا يمكن طباعة فاتورة بدون بنود.');
        return;
      }

      final List<Product> products = await ref.read(productsProvider.future);
      final List<Unit> units = await ref.read(unitsProvider.future);
      if (!mounted) return;

      // ✅ استدعاء المحرك الاحترافي (forceShare: false)
      await handleSalePrintFlow(
        context: context,
        ref: ref,
        sale: sale,
        items: items,
        customerName: _resolveCardCustomerName(customerNames, sale.customerId),
        productNames: <String, String>{
          for (final Product p in products) p.id: p.name,
        },
        unitNames: <String, String>{
          for (final Unit u in units) u.id: u.name,
        },
        forceShare: false,
      );
    } on Object {
      if (!mounted) return;
      _snack('تعذّر تحضير الفاتورة للطباعة.');
    } finally {
      if (mounted) {
        setState(() => _printingIds.remove(sale.id));
      }
    }
  }

  Future<void> _handleShare(
    Sale sale,
    Map<String, String> customerNames,
  ) async {
    if (_sharingIds.contains(sale.id)) return;
    setState(() => _sharingIds.add(sale.id));

    try {
      final List<SaleItem> items =
          await ref.read(saleItemsProvider(sale.id).future);
      if (!mounted) return;
      if (items.isEmpty) {
        _snack('لا يمكن مشاركة فاتورة بدون بنود.');
        return;
      }

      final List<Product> products = await ref.read(productsProvider.future);
      final List<Unit> units = await ref.read(unitsProvider.future);
      if (!mounted) return;

      // ✅ استدعاء المحرك الاحترافي (forceShare: true)
      await handleSalePrintFlow(
        context: context,
        ref: ref,
        sale: sale,
        items: items,
        customerName: _resolveCardCustomerName(customerNames, sale.customerId),
        productNames: <String, String>{
          for (final Product p in products) p.id: p.name,
        },
        unitNames: <String, String>{
          for (final Unit u in units) u.id: u.name,
        },
        forceShare: true,
      );
    } on Object {
      if (!mounted) return;
      _snack('تعذّرت مشاركة الفاتورة.');
    } finally {
      if (mounted) {
        setState(() => _sharingIds.remove(sale.id));
      }
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final CompanyContextState contextState = ref.watch(companyContextProvider);
    final String? branchId = contextState.currentBranch?.id;

    final AsyncValue<List<Sale>> salesAsync = ref.watch(salesProvider);
    final AsyncValue<List<Customer>> customersAsync =
        ref.watch(customersProvider);
    final Map<String, String> sellerNames = ref.watch(saleSellerNamesProvider);
    final String? currentUserId = ref.watch(
      authProvider.select((AuthState state) => state.session?.userId),
    );

    final bool anyLoading = salesAsync.isLoading || customersAsync.isLoading;
    final Object? firstError = salesAsync.error ?? customersAsync.error;

    return AppShell(
      appBar: AppBar(
        title: const Text('فواتير البيع'),
        actions: <Widget>[
          const PendingOperationsBadge(),
          IconButton(
            tooltip: 'بيع جديد (نقطة البيع)',
            onPressed: anyLoading || firstError != null || branchId == null
                ? null
                : _openPos,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: Builder(
        builder: (BuildContext context) {
          // اللودر الكامل للتحميل الأول بس. أثناء «تحميل المزيد» القايمة بتفضل
          // مكانها والزر هو اللي بيلف.
          if (anyLoading && salesAsync.value == null) {
            return const AppLoader();
          }

          if (firstError != null) {
            return AppErrorView(
              title: 'تعذّر تحميل فواتير البيع',
              message: _errorMessage(firstError),
              retryLabel: 'إعادة المحاولة',
              onRetry: _refresh,
            );
          }

          if (branchId == null) {
            return const AppEmptyView(
              icon: Icons.store_mall_directory_outlined,
              title: 'لم يتم اختيار فرع',
              message: 'اختر فرعًا من الصفحة الرئيسية لعرض فواتير البيع.',
            );
          }

          final List<Sale> allSales = salesAsync.value ?? const <Sale>[];
          final List<Customer> customers =
              customersAsync.value ?? const <Customer>[];

          final List<Sale> realSales =
              allSales.where((Sale s) => !s.isDraft).toList(growable: false);

          final Map<String, String> customerNames = <String, String>{
            for (final Customer c in customers) c.id: c.name,
          };

          final List<Sale> filtered = realSales
              .where((Sale s) => _matches(s, customerNames))
              .toList(growable: false);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 8),
                child: SalesKpiRow(
                  sales: realSales,
                  serverDayMonth: ref
                      .watch(
                        salesDayMonthTotalsProvider(
                          SalesDayMonthArgs(
                            companyId: contextState.currentCompany?.id ?? '',
                            branchId: branchId,
                          ),
                        ),
                      )
                      .valueOrNull,
                  serverUncollected: ref
                      .watch(
                        salesUncollectedTotalsProvider(
                          SalesUncollectedArgs(
                            companyId: contextState.currentCompany?.id ?? '',
                            branchId: branchId,
                            from: _filter.fromDate,
                            to: _filter.toDate,
                            search: _searchQuery,
                          ),
                        ),
                      )
                      .valueOrNull,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: AppTextField(
                        controller: _searchController,
                        hint: 'ابحث برقم الفاتورة أو اسم العميل',
                        prefixIcon: Icons.search,
                        suffixIcon: _searchQuery.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'مسح البحث',
                                icon: const Icon(Icons.close),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _searchQuery = '');
                                },
                              ),
                        onChanged: (String v) =>
                            setState(() => _searchQuery = v),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _FilterButton(
                      activeCount: _filter.activeCount,
                      onPressed: _openFilterSheet,
                    ),
                  ],
                ),
              ),
              if (_filter.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _ActiveFilterChips(
                    filter: _filter,
                    onClearAll: _clearAllFilters,
                  ),
                ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _refresh,
                  child: Builder(
                    builder: (BuildContext _) {
                      if (realSales.isEmpty) {
                        return _RefreshableMessage(
                          child: AppEmptyView(
                            icon: Icons.point_of_sale_outlined,
                            title: 'لا توجد فواتير بيع',
                            message:
                                'ابدأ بتسجيل أول فاتورة بيع من نقطة البيع.',
                            action: AppButton(
                              label: 'فتح نقطة البيع',
                              icon: Icons.point_of_sale_outlined,
                              onPressed: _openPos,
                            ),
                          ),
                        );
                      }
                      if (filtered.isEmpty) {
                        return _RefreshableMessage(
                          child: AppEmptyView(
                            icon: Icons.search_off_outlined,
                            title: 'لا نتائج',
                            message: 'لم تُطابق أي فاتورة الفلاتر المحددة.',
                            action: _hasActiveFilters
                                ? AppButton(
                                    label: 'مسح الفلاتر',
                                    icon: Icons.filter_alt_off_outlined,
                                    variant: AppButtonVariant.secondary,
                                    onPressed: _clearAllFilters,
                                  )
                                : null,
                          ),
                        );
                      }
                      // القايمة بتيجي على دفعات من السيرفر، فلو وصلنا لآخر
                      // الدفعة بنقول للمستخدم إن فيه أقدم منها ونخليه يطلبها،
                      // بدل ما الفواتير القديمة تختفي من غير ما حد يعرف.
                      final int pageLimit = ref.watch(salesListLimitProvider);
                      final bool hasMore = realSales.length >= pageLimit;
                      // On a desktop window the card is wider than the
                      // information inside it, so the same invoices are laid
                      // out as a table with one row per invoice. Mobile and
                      // tablet keep the card.
                      final bool asTable = context.isDesktopOrWider;
                      return ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.only(bottom: 24),
                        itemCount: filtered.length +
                            (hasMore ? 1 : 0) +
                            (asTable ? 1 : 0),
                        separatorBuilder: (_, __) =>
                            SizedBox(height: asTable ? 1 : 8),
                        itemBuilder: (BuildContext context, int index) {
                          if (asTable && index == 0) {
                            return const _SalesTableHeader();
                          }
                          final int row = asTable ? index - 1 : index;
                          if (row >= filtered.length) {
                            return _LoadMoreSalesButton(
                              loading: salesAsync.isLoading,
                              onPressed: () =>
                                  ref.read(salesProvider.notifier).loadMore(),
                            );
                          }
                          final Sale sale = filtered[row];
                          final String customerName = _resolveCardCustomerName(
                            customerNames,
                            sale.customerId,
                          );
                          final String sellerLabel = saleSellerLabel(
                            createdBy: sale.createdBy,
                            names: sellerNames,
                            currentUserId: currentUserId,
                          );
                          final bool isPrinting = _printingIds.contains(sale.id);
                          final bool isSharing = _sharingIds.contains(sale.id);

                          if (asTable) {
                            return _SaleTableRow(
                              sale: sale,
                              customerName: customerName,
                              sellerLabel: sellerLabel,
                              isPrinting: isPrinting,
                              isSharing: isSharing,
                              onTap: () => _openDetail(context, sale),
                              onPrint: () => _handlePrint(sale, customerNames),
                              onShare: () => _handleShare(sale, customerNames),
                            );
                          }

                          return _SaleCard(
                            sale: sale,
                            customerName: customerName,
                            sellerLabel: sellerLabel,
                            isPrinting: isPrinting,
                            isSharing: isSharing,
                            onTap: () => _openDetail(context, sale),
                            onPrint: () => _handlePrint(sale, customerNames),
                            onShare: () => _handleShare(sale, customerNames),
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _openDetail(BuildContext context, Sale sale) async {
    await context.pushNamed(
      AppRouter.saleDetailName,
      pathParameters: <String, String>{'id': sale.id},
    );
  }

  static String _resolveCardCustomerName(
    Map<String, String> customerNames,
    String? customerId,
  ) {
    if (customerId == null) {
      return 'عميل نقدي';
    }
    return customerNames[customerId] ?? 'عميل محذوف';
  }
}

// -----------------------------------------------------------------------------
// Refreshable wrapper
// -----------------------------------------------------------------------------

class _RefreshableMessage extends StatelessWidget {
  const _RefreshableMessage({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: child,
          ),
        );
      },
    );
  }
}

// -----------------------------------------------------------------------------
// Filter button
// -----------------------------------------------------------------------------

class _FilterButton extends StatelessWidget {
  const _FilterButton({required this.activeCount, required this.onPressed});

  final int activeCount;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isActive = activeCount > 0;

    return Material(
      color: isActive ? scheme.primary : scheme.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onPressed,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isActive ? scheme.primary : scheme.outlineVariant,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.tune,
                size: 20,
                color: isActive ? scheme.onPrimary : scheme.onSurface,
              ),
              if (isActive) ...<Widget>[
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.onPrimary,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    AppFormatters.integer(activeCount),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Active filter chips
// -----------------------------------------------------------------------------

class _ActiveFilterChips extends StatelessWidget {
  const _ActiveFilterChips({
    required this.filter,
    required this.onClearAll,
  });

  final SalesFilter filter;
  final VoidCallback onClearAll;

  @override
  Widget build(BuildContext context) {
    final List<Widget> chips = <Widget>[];

    if (filter.dateFilter != SalesDateFilter.all) {
      chips.add(_chip(context, _dateLabel()));
    }
    if (filter.status != null) {
      chips.add(_chip(context, _statusLabel(filter.status!)));
    }
    if (filter.payment != null) {
      chips.add(_chip(context, _paymentLabel(filter.payment!)));
    }

    if (chips.isEmpty) {
      return const SizedBox.shrink();
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: <Widget>[
          for (int i = 0; i < chips.length; i++) ...<Widget>[
            chips[i],
            if (i < chips.length - 1) const SizedBox(width: 6),
          ],
          const SizedBox(width: 6),
          ActionChip(
            avatar: const Icon(Icons.filter_alt_off_outlined, size: 16),
            label: const Text('مسح'),
            onPressed: onClearAll,
          ),
        ],
      ),
    );
  }

  Widget _chip(BuildContext context, String label) {
    return Chip(
      label: Text(label),
      visualDensity: VisualDensity.compact,
    );
  }

  String _dateLabel() {
    switch (filter.dateFilter) {
      case SalesDateFilter.all:
        return 'الكل';
      case SalesDateFilter.today:
        return 'اليوم';
      case SalesDateFilter.thisWeek:
        return 'هذا الأسبوع';
      case SalesDateFilter.thisMonth:
        return 'هذا الشهر';
      case SalesDateFilter.thisYear:
        return 'هذا العام';
      case SalesDateFilter.custom:
        if (filter.customRange != null) {
          return '${AppFormatters.date(filter.customRange!.start)} → '
              '${AppFormatters.date(filter.customRange!.end)}';
        }
        return 'نطاق مخصص';
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case SaleStatus.draft:
        return 'مسودة';
      case SaleStatus.confirmed:
        return 'مؤكدة';
      case SaleStatus.cancelled:
        return 'ملغاة';
      default:
        return status;
    }
  }

  String _paymentLabel(String payment) {
    switch (payment) {
      case PaymentStatus.unpaid:
        return 'غير مدفوع';
      case PaymentStatus.partial:
        return 'مدفوع جزئيًا';
      case PaymentStatus.paid:
        return 'مدفوع';
      default:
        return payment;
    }
  }
}

// -----------------------------------------------------------------------------
// Sale card
// -----------------------------------------------------------------------------

class _SaleCard extends StatelessWidget {
  const _SaleCard({
    required this.sale,
    required this.customerName,
    required this.sellerLabel,
    required this.isPrinting,
    required this.isSharing,
    required this.onTap,
    required this.onPrint,
    required this.onShare,
  });

  final Sale sale;
  final String customerName;

  /// Who sold the invoice, already resolved to a readable name.
  final String sellerLabel;
  final bool isPrinting;
  final bool isSharing;
  final VoidCallback onTap;
  final VoidCallback onPrint;
  final VoidCallback onShare;

  bool get _actionsBusy => isPrinting || isSharing;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final (Color badgeBg, Color badgeFg) = _statusColors(
      scheme,
      sale.status,
    );
    final String statusLabel = _statusLabel(sale.status);

    final String? invoice = sale.invoiceNumber;
    final String headerTitle =
        (invoice != null && invoice.isNotEmpty) ? invoice : 'بدون رقم فاتورة';

    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  CircleAvatar(
                    backgroundColor: badgeBg,
                    foregroundColor: badgeFg,
                    child: const Icon(Icons.point_of_sale_outlined),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                headerTitle,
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
                                  vertical: 2,
                                ),
                                child: Text(
                                  statusLabel,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: badgeFg,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          customerName,
                          style: theme.textTheme.bodyMedium,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: <Widget>[
                            Icon(
                              Icons.person_outline,
                              size: 14,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                'البائع: $sellerLabel',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        // A Wrap, not a Row: at 360 the payment badge used to
                        // overflow the card and get clipped to «ير مدفوعة».
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: <Widget>[
                            Text(
                              AppFormatters.dateTime(sale.saleDate),
                              style: theme.textTheme.bodySmall,
                            ),
                            Text(
                              AppFormatters.money(sale.total),
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: scheme.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (sale.isUnpaid)
                              _PaymentBadge(
                                label: 'غير مدفوعة',
                                background: scheme.errorContainer,
                                foreground: scheme.onErrorContainer,
                              )
                            else if (sale.isPartiallyPaid)
                              _PaymentBadge(
                                label: 'مدفوع جزئيًا '
                                    '(${AppFormatters.money(sale.amountDue)} '
                                    'متبقٍ)',
                                background: scheme.tertiaryContainer,
                                foreground: scheme.onTertiaryContainer,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Divider(height: 1, color: scheme.outlineVariant),
              const SizedBox(height: 6),
              Row(
                children: <Widget>[
                  _QuickAction(
                    icon: Icons.print_outlined,
                    label: 'طباعة',
                    isLoading: isPrinting,
                    onPressed: _actionsBusy ? null : onPrint,
                  ),
                  const SizedBox(width: 6),
                  _QuickAction(
                    icon: Icons.ios_share,
                    label: 'مشاركة',
                    isLoading: isSharing,
                    onPressed: _actionsBusy ? null : onShare,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.isLoading,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool isLoading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool enabled = onPressed != null;

    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: isLoading
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(icon, size: 18),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        foregroundColor: enabled ? scheme.primary : scheme.onSurfaceVariant,
        side: BorderSide(
          color: enabled
              ? scheme.primary.withValues(alpha: 0.5)
              : scheme.outlineVariant,
        ),
        textStyle: theme.textTheme.labelMedium,
      ),
    );
  }
}

class _PaymentBadge extends StatelessWidget {
  const _PaymentBadge({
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
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: foreground,
              ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Desktop table
// -----------------------------------------------------------------------------

/// Column header for the desktop invoice table. Same order as
/// [_SaleTableRow]: الحالة | رقم الفاتورة | العميل | التاريخ والوقت | الإجمالي | أزرار.
class _SalesTableHeader extends StatelessWidget {
  const _SalesTableHeader();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextStyle? style = theme.textTheme.labelMedium?.copyWith(
      color: scheme.onSurfaceVariant,
      fontWeight: FontWeight.w600,
    );

    Widget cell(String text, int flex, {bool end = false}) => Expanded(
          flex: flex,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              text,
              style: style,
              textAlign: end ? TextAlign.end : TextAlign.start,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: SizedBox(
        height: 40,
        child: Row(
          children: <Widget>[
            cell('الحالة', 2),
            cell('رقم الفاتورة', 3),
            cell('العميل', 3),
            cell('التاريخ والوقت', 3),
            cell('الإجمالي', 2, end: true),
            const SizedBox(width: 96),
          ],
        ),
      ),
    );
  }
}

/// One invoice as a table row. 52px tall, so a desktop window shows about
/// ten invoices instead of two cards.
class _SaleTableRow extends StatelessWidget {
  const _SaleTableRow({
    required this.sale,
    required this.customerName,
    required this.sellerLabel,
    required this.isPrinting,
    required this.isSharing,
    required this.onTap,
    required this.onPrint,
    required this.onShare,
  });

  final Sale sale;
  final String customerName;

  /// Kept for parity with the card; the table does not show the seller.
  final String sellerLabel;
  final bool isPrinting;
  final bool isSharing;
  final VoidCallback onTap;
  final VoidCallback onPrint;
  final VoidCallback onShare;

  bool get _actionsBusy => isPrinting || isSharing;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final (Color badgeBg, Color badgeFg) = _statusColors(scheme, sale.status);
    final String invoice = sale.invoiceNumber ?? '';
    final String invoiceLabel =
        invoice.isNotEmpty ? invoice : 'بدون رقم فاتورة';

    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: SizedBox(
          height: 52,
          child: Row(
            children: <Widget>[
              Expanded(
                flex: 2,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: DecoratedBox(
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
                          style: theme.textTheme.labelSmall
                              ?.copyWith(color: badgeFg),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    invoiceLabel,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    customerName,
                    style: theme.textTheme.bodyMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    AppFormatters.dateTime(sale.saleDate),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    AppFormatters.money(sale.total),
                    textAlign: TextAlign.end,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              SizedBox(
                width: 96,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    IconButton(
                      tooltip: 'طباعة',
                      visualDensity: VisualDensity.compact,
                      onPressed: _actionsBusy ? null : onPrint,
                      icon: isPrinting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.print_outlined, size: 20),
                    ),
                    IconButton(
                      tooltip: 'مشاركة',
                      visualDensity: VisualDensity.compact,
                      onPressed: _actionsBusy ? null : onShare,
                      icon: isSharing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.ios_share, size: 20),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Localization
// -----------------------------------------------------------------------------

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

// -----------------------------------------------------------------------------
// Load more
// -----------------------------------------------------------------------------

class _LoadMoreSalesButton extends StatelessWidget {
  const _LoadMoreSalesButton({required this.loading, required this.onPressed});

  final bool loading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        children: <Widget>[
          Text(
            'دي آخر $salesListPageSize فاتورة محمّلة',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            onPressed: loading ? null : onPressed,
            icon: loading
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.expand_more, size: 18),
            label: const Text('تحميل المزيد'),
          ),
        ],
      ),
    );
  }
}
