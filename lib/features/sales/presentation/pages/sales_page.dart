// lib/features/sales/presentation/pages/sales_page.dart

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../shared/layouts/page_action.dart';
import '../../../../shared/widgets/row_actions.dart';
import '../../../../core/invalidation/data_invalidation.dart';
import '../../../../core/responsive/responsive_helper.dart';
import '../../../../core/network/presentation/pending_operations_badge.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/app_search_field.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../companies/presentation/widgets/branch_required_view.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/domain/entities/unit.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../../products/presentation/providers/unit_providers.dart';
import '../../domain/entities/sale_entities.dart';
import '../../domain/pending_sale_row.dart';
import '../../domain/repositories/sales_repository.dart';
import '../dialogs/sales_filter_sheet.dart';
import '../providers/sales_providers.dart';
import '../seller_names.dart';
import '../services/sale_print_actions.dart';
import '../widgets/pending_sales_banner.dart';
import '../widgets/sales_kpi_row.dart';
import 'sales_desktop_view.dart';
import '../../../../shared/utils/server_error_message.dart';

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

  /// الفاتورة المفتوحة في لوحة التفاصيل على الديسكتوب.
  String? _selectedSaleId;

  /// المسودات صفوف حقيقية في القاعدة، وكانت بتتشال من القايمة فالحفظ يبان
  /// كأنه فشل. بتظهر بشارة «مسودة»، والمستخدم يقدر يخفيها.

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  bool get _hasActiveFilters =>
      _filter.isNotEmpty || _searchQuery.trim().isNotEmpty;

  /// البحث والفلترة بيحصلوا على السيرفر، والكتابة بتستنى 400ms قبل ما
  /// تتبعت — طلب لكل حرف كان بيحرق الحصة ويقلب القايمة وهي بتتكتب.
  Timer? _searchDebounce;

  /// بيبلّغ القايمة بالفلتر الحالي، فأي تغيير بيعيد قراءة الصفحة الأولى.
  void _pushQuery() {
    ref.read(salesListQueryProvider.notifier).state = SalesListQuery(
      search: _searchQuery,
      status: _filter.status,
      paymentStatus: _filter.payment,
      fromDate: _filter.fromDate,
      toDate: _filter.toDate,
      excludeDrafts: _filter.hideDrafts,
    );
  }

  void _onSearchChanged(String value) {
    setState(() => _searchQuery = value);
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      if (mounted) _pushQuery();
    });
  }

  Future<void> _openFilterSheet() async {
    final SalesFilter? result = await showSalesFilterSheet(
      context: context,
      current: _filter,
    );
    if (result == null || !mounted) {
      return;
    }
    setState(() => _filter = result);
    _searchDebounce?.cancel();
    _pushQuery();
  }

  void _clearAllFilters() {
    _searchController.clear();
    _searchDebounce?.cancel();
    setState(() {
      _searchQuery = '';
      _filter = const SalesFilter();
    });
    _pushQuery();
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
    // المسودات مش بتتشال هنا: البوابة الوحيدة هي شيب «إخفاء المسودات».
    // الاستبعاد المزدوج (هنا + في القايمة) هو اللي خلّى «حفظ كمسودة» يبان
    // كأنه فشل رغم إن الصف بيتكتب.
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

    // البحث نفسه اتنقل للسيرفر (SalesListQuery.search): الصفوف اللي وصلت
    // مطابقة خلاص، وإعادة الفلترة هنا كانت هتخفي صف مطابق بالاسم لو خريطة
    // الأسماء المحلية لسه ما اتحمّلتش.
    return true;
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
    showAppMessage(context, message);
  }

  /// الديسكتوب بيرجّع جدول بارتفاع كامل، فالبانر بيتحط فوقه في عمود.
  Widget _withPendingSales(Widget view, List<PendingSaleRow> rows) {
    if (rows.isEmpty) return view;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.s8),
          child: PendingSalesBanner(rows: rows),
        ),
        Expanded(child: view),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final CompanyContextState contextState = ref.watch(companyContextProvider);
    final String? branchId = contextState.currentBranch?.id;

    final AsyncValue<List<Sale>> salesAsync = ref.watch(salesProvider);
    // بيع لسه على الجهاز: بيتعرض فوق القايمة عشان الكاشير ما يفتكرش إنه ضاع.
    final List<PendingSaleRow> pendingSales = ref.watch(pendingSalesProvider);
    final AsyncValue<List<Customer>> customersAsync =
        ref.watch(customersProvider);
    final Map<String, String> sellerNames = ref.watch(saleSellerNamesProvider);
    final String? currentUserId = ref.watch(
      authProvider.select((AuthState state) => state.session?.userId),
    );

    final bool anyLoading = salesAsync.isLoading || customersAsync.isLoading;
    final Object? firstError = salesAsync.error ?? customersAsync.error;

    final bool isDesktopLayout =
        ResponsiveHelper.deviceTypeOfContext(context) == DeviceType.desktop ||
        ResponsiveHelper.deviceTypeOfContext(context) == DeviceType.wideDesktop;
    // على الديسكتوب الجدول بيمتد على العرض كله.
    return AppShell(
      constrainContentWidth: !isDesktopLayout,
      appBar: AppBar(
        title: const Text('فواتير البيع'),
        actions: <Widget>[
          const PendingOperationsBadge(),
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
            return const BranchRequiredView(
              message:
                  'فواتير البيع بتتعرض لكل فرع لوحده — اختار الفرع اللي تشتغل عليه.',
            );
          }

          final List<Sale> allSales = salesAsync.value ?? const <Sale>[];
          final List<Customer> customers =
              customersAsync.value ?? const <Customer>[];

          // «إخفاء المسودات» بقى في الاستعلام (SalesListQuery.excludeDrafts):
          // الفلترة هنا بعد صفحة واحدة كانت بتخلي القايمة تبان ناقصة لأن
          // المسودات بتاخد مكان في الصفحة اللي رجعت من السيرفر.
          final List<Sale> realSales = allSales;

          final Map<String, String> customerNames = <String, String>{
            for (final Customer c in customers) c.id: c.name,
          };

          final List<Sale> filtered = realSales
              .where((Sale s) => _matches(s, customerNames))
              .toList(growable: false);

          // كارت «متبقي» بيتحسب بنفس نافذة الشهر اللي «مبيعات» و«مدفوع»
          // بيحسبوا عليها (`dashboard_totals`)، مش بفلتر القايمة — الاتنين
          // في صف واحد، فلازم يكونوا بنفس النطاق الزمني.
          final ({DateTime from, DateTime to}) monthWindow =
              salesMonthWindow();

          // الديسكتوب: نفس الفلاتر والبحث، بس جدول كثيف ولوحة تفاصيل جنبه.
          if (ResponsiveHelper.deviceTypeOfContext(context) ==
                  DeviceType.desktop ||
              ResponsiveHelper.deviceTypeOfContext(context) ==
                  DeviceType.wideDesktop) {
            final String? companyId = contextState.currentCompany?.id;
            final AsyncValue<SalesMoneyMaps> moneyMapsAsync =
                ref.watch(salesMoneyMapsProvider);
            return _withPendingSales(
              SalesDesktopView(
              emptyMessage: _searchQuery.trim().isNotEmpty
                  ? 'مفيش نتائج للبحث'
                  : (_filter.isNotEmpty
                      ? 'مفيش فواتير مطابقة للفلتر'
                      : null),
              sales: filtered,
              moneyMaps: moneyMapsAsync.value ?? SalesMoneyMaps.empty,
              moneyMapsPending: salesMoneyMapsPending(moneyMapsAsync),
              customerNames: customerNames,
              sellerNames: sellerNames,
              currentUserId: currentUserId,
              filter: _filter,
              searchController: _searchController,
              onSearchChanged: _onSearchChanged,
              onFilterChanged: (SalesFilter value) {
                setState(() => _filter = value);
                _searchDebounce?.cancel();
                _pushQuery();
              },
              onOpenFilterSheet: _openFilterSheet,
              onClearAllFilters: _clearAllFilters,
              onRefresh: _refresh,
              onNewSale: _openPos,
              onPrint: (Sale sale) => _handlePrint(sale, customerNames),
              onShare: (Sale sale) => _handleShare(sale, customerNames),
              printingIds: _printingIds,
              sharingIds: _sharingIds,
              hasMore: ref.watch(salesProvider).hasValue &&
                  ref.read(salesProvider.notifier).hasMore,
              loadingMore: salesAsync.isLoading,
              onLoadMore: () => ref.read(salesProvider.notifier).loadMore(),
              selectedSaleId: _selectedSaleId,
              // الضغط على الصف بيفتح الفاتورة، مش بيحددها بس: التحديد لوحده
              // كان بيسيب الصف من غير أي نتيجة على الشاشة.
              onSelect: (String id) {
                setState(() => _selectedSaleId = id);
                _openDetailById(context, id);
              },
              dayTotals: companyId == null
                  ? null
                  : ref
                      .watch(salesDayMonthTotalsProvider(
                        SalesDayMonthArgs(companyId: companyId, branchId: branchId),
                      ))
                      .valueOrNull,
              // «متبقي» بنفس نافذة الشهر بتاعة «مبيعات اليوم» و«هذا الشهر».
              // قبل كده كان إجمالي كل الفترات جنب كارتين على الشهر.
              uncollected: ref
                  .watch(salesUncollectedTotalsProvider(
                    SalesUncollectedArgs(
                      companyId: companyId ?? '',
                      branchId: branchId,
                      from: monthWindow.from,
                      to: monthWindow.to,
                    ),
                  ))
                  .valueOrNull,
              uncollectedAllTime: ref
                  .watch(salesUncollectedTotalsProvider(
                    SalesUncollectedArgs(
                      companyId: companyId ?? '',
                      branchId: branchId,
                    ),
                  ))
                  .valueOrNull,
              onRetryUncollected: () {
                ref.invalidate(
                  salesUncollectedTotalsProvider(
                    SalesUncollectedArgs(
                      companyId: companyId ?? '',
                      branchId: branchId,
                      from: monthWindow.from,
                      to: monthWindow.to,
                    ),
                  ),
                );
                ref.invalidate(
                  salesUncollectedTotalsProvider(
                    SalesUncollectedArgs(
                      companyId: companyId ?? '',
                      branchId: branchId,
                    ),
                  ),
                );
              },
              ),
              pendingSales,
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (pendingSales.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(
                      top: AppSpacing.s8, bottom: AppSpacing.s8),
                  child: PendingSalesBanner(rows: pendingSales),
                ),
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.s8, bottom: AppSpacing.s8),
                child: SalesKpiRow(
                  serverDayMonth: ref.watch(
                    salesDayMonthTotalsProvider(
                      SalesDayMonthArgs(
                        companyId: contextState.currentCompany?.id ?? '',
                        branchId: branchId,
                      ),
                    ),
                  ),
                  onRetryDayMonth: () => ref.invalidate(
                    salesDayMonthTotalsProvider(
                      SalesDayMonthArgs(
                        companyId: contextState.currentCompany?.id ?? '',
                        branchId: branchId,
                      ),
                    ),
                  ),
                  serverUncollected: ref.watch(
                    salesUncollectedTotalsProvider(
                      SalesUncollectedArgs(
                        companyId: contextState.currentCompany?.id ?? '',
                        branchId: branchId,
                        from: monthWindow.from,
                        to: monthWindow.to,
                      ),
                    ),
                  ),
                  // إجمالي كل الفترات: بيتطرح منه رقم الشهر عشان السطر اللي
                  // تحت الكارت يقول للمستخدم إن فيه مستحق قديم مش داخل الفلتر.
                  serverUncollectedAllTime: ref.watch(
                    salesUncollectedTotalsProvider(
                      SalesUncollectedArgs(
                        companyId: contextState.currentCompany?.id ?? '',
                        branchId: branchId,
                      ),
                    ),
                  ),
                  onRetryUncollected: () {
                    ref.invalidate(
                      salesUncollectedTotalsProvider(
                        SalesUncollectedArgs(
                          companyId: contextState.currentCompany?.id ?? '',
                          branchId: branchId,
                          from: monthWindow.from,
                          to: monthWindow.to,
                        ),
                      ),
                    );
                    ref.invalidate(
                      salesUncollectedTotalsProvider(
                        SalesUncollectedArgs(
                          companyId: contextState.currentCompany?.id ?? '',
                          branchId: branchId,
                        ),
                      ),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.s8),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: AppSearchField(
                        controller: _searchController,
                        hint: 'ابحث برقم الفاتورة أو اسم العميل',
                        onChanged: (String v) =>
                            setState(() => _searchQuery = v),
                        onClear: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                        filter: AppFilterButton(
                          count: _filter.activeCount,
                          onPressed: _openFilterSheet,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_filter.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.s8),
                  child: _ActiveFilterChips(
                    filter: _filter,
                    onClearAll: _clearAllFilters,
                  ),
                ),
              // صف الإجراء الأساسي: «بيع جديد» فوق القايمة مباشرة — مش في
              // الهيدر ولا مدفون في قائمة ⋮. القايمة الفاضية عندها زرارها
              // في الحالة الفاضية.
              if (filtered.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.s8),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: AppButton(
                      label: 'بيع جديد',
                      icon: Icons.add,
                      onPressed: _openPos,
                    ),
                  ),
                ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _refresh,
                  child: Builder(
                    builder: (BuildContext _) {
                      // القايمة فاضية *بسبب* بحث أو فلتر مش لأن مفيش فواتير:
                      // الرسالة القديمة كانت بتقول «ابدأ بأول فاتورة» في الحالة
                      // دي، فالمستخدم يفتكر إن الشاشة بايظة.
                      if (realSales.isEmpty && _hasActiveFilters) {
                        final bool searching =
                            _searchQuery.trim().isNotEmpty;
                        return _RefreshableMessage(
                          child: AppEmptyView(
                            icon: Icons.search_off_outlined,
                            title: searching
                                ? 'مفيش نتائج للبحث'
                                : 'مفيش فواتير مطابقة للفلتر',
                            message: searching
                                ? 'مفيش فاتورة برقم «${_searchQuery.trim()}» '
                                    'أو باسم/موبايل عميل مطابق.'
                                : 'الفلاتر المحددة مش مطابقة لأي فاتورة.',
                            action: AppButton(
                              label: 'مسح البحث والفلاتر',
                              icon: Icons.filter_alt_off_outlined,
                              variant: AppButtonVariant.secondary,
                              onPressed: _clearAllFilters,
                            ),
                          ),
                        );
                      }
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
                      final bool hasMore =
                          ref.read(salesProvider.notifier).hasMore;
                      return ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.only(bottom: AppSpacing.s24),
                        itemCount: filtered.length + (hasMore ? 1 : 0),
                        separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.s8),
                        itemBuilder: (BuildContext context, int index) {
                          if (index >= filtered.length) {
                            return _LoadMoreSalesButton(
                              loading: salesAsync.isLoading,
                              onPressed: () =>
                                  ref.read(salesProvider.notifier).loadMore(),
                            );
                          }
                          final Sale sale = filtered[index];
                          final AsyncValue<SalesMoneyMaps> mapsAsync =
                              ref.watch(salesMoneyMapsProvider);
                          final SalesMoneyMaps maps =
                              mapsAsync.value ?? SalesMoneyMaps.empty;
                          // الأرقام لسه بتحمّل: الحالة والمبلغ «—» مش محسوبين
                          // من الفاتورة نفسها.
                          final bool mapsPending =
                              salesMoneyMapsPending(mapsAsync);
                          return _SaleCard(
                            sale: sale,
                            remaining:
                                mapsPending ? null : maps.remainingFor(sale),
                            credit: mapsPending ? 0 : maps.creditFor(sale),
                            customerName: _resolveCardCustomerName(
                              customerNames,
                              sale.customerId,
                            ),
                            sellerLabel: saleSellerLabel(
                              createdBy: sale.createdBy,
                              names: sellerNames,
                              currentUserId: currentUserId,
                            ),
                            cancellerLabel:
                                sale.isCancelled && sale.cancelledBy != null
                                    ? saleSellerLabel(
                                        createdBy: sale.cancelledBy,
                                        names: sellerNames,
                                        currentUserId: currentUserId,
                                      )
                                    : null,
                            isPrinting: _printingIds.contains(sale.id),
                            isSharing: _sharingIds.contains(sale.id),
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
    await _openDetailById(context, sale.id);
  }

  /// فتح تفاصيل الفاتورة بالمعرّف — نفس المسار للموبايل والديسكتوب.
  Future<void> _openDetailById(BuildContext context, String id) async {
    if (id.isEmpty) return;
    await context.pushNamed(
      AppRouter.saleDetailName,
      pathParameters: <String, String>{'id': id},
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
            if (i < chips.length - 1) const SizedBox(width: AppSpacing.s6),
          ],
          const SizedBox(width: AppSpacing.s6),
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
    required this.remaining,
    required this.credit,
    required this.customerName,
    required this.sellerLabel,
    this.cancellerLabel,
    required this.isPrinting,
    required this.isSharing,
    required this.onTap,
    required this.onPrint,
    required this.onShare,
  });

  final Sale sale;
  final String customerName;

  /// صافي المستحق على الفاتورة. `null` معناها المدفوعات والمرتجعات لسه
  /// بتحمّل، فالحالة والمبلغ بيتعرضوا «—» بدل ادّعاء.
  final double? remaining;

  /// رصيد دائن للعميل على الفاتورة (إشعار دائن أكبر من المدفوع). صفر لو مفيش.
  final double credit;

  /// Who sold the invoice, already resolved to a readable name.
  final String sellerLabel;

  /// Who cancelled the invoice, already resolved to a readable name. Null on
  /// an invoice that is not cancelled.
  final String? cancellerLabel;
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

    // الشيب في السطر التالت: حالة السداد للفاتورة السارية (اللي بتفرق في
    // قايمة فواتير)، وحالة المستند للملغاة/المسودة.
    final (String chipLabel, Color chipBg, Color chipFg) = sale.isCancelled
        ? ('ملغاة', scheme.errorContainer, scheme.onErrorContainer)
        : sale.isDraft
            ? ('مسودة', scheme.surfaceContainerHighest, scheme.onSurfaceVariant)
            // المدفوعات والمرتجعات لسه بتحمّل: «غير مدفوعة» ادّعاء غلط —
            // فاتورة اتغطت بمرتجع بتبقى `unpaid` في القاعدة.
            : remaining == null
                ? ('—', scheme.surfaceContainerHighest, scheme.onSurfaceVariant)
                : sale.isFullyPaid
                    ? ('مدفوعة', AppColors.tealActionSurface, AppColors.success)
                    : credit > 0
                        ? ('دائن للعميل', AppColors.tealActionSurface, AppColors.success)
                        // مش مدفوعة في القاعدة بس المرتجعات غطتها — نفس قاعدة
                        // شارة الديسكتوب (`salesPaymentBadge`).
                        : remaining! <= 0.005
                            ? ('مسددة بمرتجع', AppColors.tealActionSurface, AppColors.success)
                            : sale.isUnpaid
                                ? ('غير مدفوعة', scheme.errorContainer, scheme.onErrorContainer)
                                : sale.isPartiallyPaid
                                    ? ('مدفوع جزئيًا', scheme.tertiaryContainer, scheme.onTertiaryContainer)
                                    : ('مدفوعة', AppColors.tealActionSurface, AppColors.success);

    final String? invoice = sale.invoiceNumber;
    final String headerTitle =
        (invoice != null && invoice.isNotEmpty) ? invoice : 'بدون رقم فاتورة';

    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.cardBorder),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 10, 10),
          // كارت الفاتورة على الموبايل: ٣ سطور. (١) العميل · المبلغ · ⋮
          // (٢) رقم الفاتورة · التاريخ (٣) شيب الحالة تحت الاسم.
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      customerName,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s8),
                  Text(
                    AppFormatters.money(sale.total),
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (isPrinting || isSharing) ...<Widget>[
                    const SizedBox(width: AppSpacing.s6),
                    const SizedBox(
                      width: AppSpacing.s12,
                      height: 12,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ],
                  const SizedBox(width: AppSpacing.s4),
                  RowActionsButton(
                    size: 26,
                    iconSize: 15,
                    actions: <PageAction>[
                      PageAction(
                        icon: Icons.print_outlined,
                        label: 'طباعة',
                        isEnabled: !_actionsBusy,
                        onSelected: onPrint,
                      ),
                      PageAction(
                        icon: Icons.ios_share,
                        label: 'مشاركة',
                        isEnabled: !_actionsBusy,
                        onSelected: onShare,
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.s4),
              Row(
                children: <Widget>[
                  Flexible(
                    child: Text(
                      headerTitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    ' · ${AppFormatters.dateTime(sale.saleDate)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.s6),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: _PaymentBadge(
                  label: chipLabel,
                  background: chipBg,
                  foreground: chipFg,
                ),
              ),
            ],
          ),
        ),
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
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8, vertical: AppSpacing.s2),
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
// Localization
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
      SalesFailureType.paymentLegsMissing =>
        'الفاتورة دي مفيهاش دفعات مسجلة — أدخل الدفعات الأول.',
      SalesFailureType.invalidResponse =>
        'تعذّر قراءة بيانات الفواتير. يرجى المحاولة لاحقًا.',
      SalesFailureType.serverOutOfDate =>
        'تعذّر حفظ التعديل، جرّب تاني. لو اتكرر كلّم المسؤول.',
      SalesFailureType.offlineNotReady =>
        'التطبيق لسه ما جهّزش بيانات الشركة على الجهاز. افتح التطبيق مرة '
            'والنت شغال.',
      SalesFailureType.storageFull =>
        'مساحة التخزين على الجهاز اتملّت، والتعديل ما اتسجلش.',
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
      padding: const EdgeInsets.only(top: AppSpacing.s8),
      child: Column(
        children: <Widget>[
          Text(
            'دي آخر $salesListPageSize فاتورة محمّلة',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.s6),
          OutlinedButton.icon(
            onPressed: loading ? null : onPressed,
            icon: loading
                ? const SizedBox(
                    width: AppSpacing.s16,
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
