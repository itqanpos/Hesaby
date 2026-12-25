// lib/features/sales/presentation/pages/sales_desktop_view.dart
//
// Desktop body of the invoices screen: one filter bar, a KPI strip from the
// server aggregates, a dense invoices table and the selected invoice in a side
// panel. The phone layout in sales_page.dart is untouched.

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../domain/entities/sale_entities.dart';
import '../../domain/sales_kpi_text.dart';
import '../dialogs/sales_filter_sheet.dart';
import '../providers/sales_providers.dart';
import '../seller_names.dart';
import 'sale_detail_page.dart';
import '../widgets/cancelled_by_row.dart';
import '../widgets/sales_payment_badge.dart';
import '../../../../app/theme/app_colors.dart';

class SalesDesktopView extends StatelessWidget {
  const SalesDesktopView({
    super.key,
    required this.sales,
    required this.customerNames,
    required this.sellerNames,
    required this.currentUserId,
    required this.filter,
    required this.searchController,
    required this.onSearchChanged,
    required this.onFilterChanged,
    required this.onOpenFilterSheet,
    required this.onClearAllFilters,
    required this.onRefresh,
    this.emptyMessage,
    required this.onNewSale,
    required this.onPrint,
    required this.onShare,
    required this.printingIds,
    required this.sharingIds,
    required this.hasMore,
    required this.loadingMore,
    required this.onLoadMore,
    required this.selectedSaleId,
    required this.onSelect,
    required this.dayTotals,
    required this.uncollected,
    this.uncollectedAllTime,
    required this.onRetryUncollected,
    this.moneyMaps = SalesMoneyMaps.empty,
    this.moneyMapsPending = false,
  });

  final List<Sale> sales;
  final Map<String, String> customerNames;
  final Map<String, String> sellerNames;
  final String? currentUserId;
  final SalesFilter filter;

  /// رسالة القايمة الفاضية. الصفحة بتبعت رسالة صادقة حسب السبب (بحث/فلتر/
  /// مفيش فواتير فعلًا) بدل «لا توجد فواتير في الفترة المحددة» في كل حالة.
  final String? emptyMessage;
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<SalesFilter> onFilterChanged;
  final VoidCallback onOpenFilterSheet;
  final VoidCallback onClearAllFilters;
  final Future<void> Function() onRefresh;
  final VoidCallback onNewSale;
  final void Function(Sale sale) onPrint;
  final void Function(Sale sale) onShare;
  final Set<String> printingIds;
  final Set<String> sharingIds;
  final bool hasMore;
  final bool loadingMore;
  final VoidCallback onLoadMore;
  final String? selectedSaleId;
  final ValueChanged<String> onSelect;
  final SalesDayMonthTotals? dayTotals;

  /// «متبقي» على فواتير الشهر الحالي — نفس نافذة «مبيعات» و«مدفوع».
  final SalesUncollectedTotals? uncollected;

  /// «متبقي» على كل الفترات، بيتطرح منه رقم الشهر عشان السطر اللي تحت
  /// الكارت يوضّح إن فيه مستحق قديم مش داخل الفلتر.
  final SalesUncollectedTotals? uncollectedAllTime;

  final VoidCallback onRetryUncollected;

  /// المدفوع والمرتجعات المؤكدة لكل فاتورة، بتعريف واحد مشترك مع شاشة
  /// تفاصيل الفاتورة.
  final SalesMoneyMaps moneyMaps;

  /// خرائط المدفوعات/المرتجعات لسه ما وصلتش. وقتها الصف بيعرض «—» في
  /// «صافي المستحق» و«—» في شارة الدفع بدل رقم وحالة محسوبين من الفاتورة
  /// نفسها: فاتورة اتغطت بمرتجع بتطلع `unpaid` في القاعدة، فالرقم المحلي
  /// بيقول للكاشير إن العميل لسه مديون ١٠٠ وهو مش مديون.
  final bool moneyMapsPending;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
        // قِسنا على ١٠٢٤ بالسكة المطوية: المحتوى ٩٥٦، والجدول بياخد ٦٤٦ بعد
    // لوحة ٢٨٠ — وعند ٦٤٦ شارات «مدفوعة/غير مدفوعة» وأرقام الفواتير بتتقص
    // (كل عمود ٨٠ بكسل، والشارة محتاجة ٧٨ + حشو ١٦). فتحت ١١٠٠ اللوحة
    // بتتشال والجدول بياخد ٩٢٤. فوق ١١٠٠ اللوحة موجودة زي الأصل.
    final bool showSidePanel = MediaQuery.sizeOf(context).width >= 1100;
    final String? selected = selectedSaleId ??
        (sales.isNotEmpty ? sales.first.id : null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: AppSpacing.s8),
        _FilterBar(
          filter: filter,
          searchController: searchController,
          onSearchChanged: onSearchChanged,
          onFilterChanged: onFilterChanged,
          onOpenFilterSheet: onOpenFilterSheet,
          onClearAllFilters: onClearAllFilters,
          onRefresh: onRefresh,
          onNewSale: onNewSale,
        ),
        const SizedBox(height: AppSpacing.s8),
        _KpiRow(
          day: dayTotals,
          uncollected: uncollected,
          uncollectedAllTime: uncollectedAllTime,
          onRetryUncollected: onRetryUncollected,
          periodLabel: _periodLabel(filter),
        ),
        const SizedBox(height: AppSpacing.s8),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: DesktopPanel(
                  title: 'فواتير البيع',
                  subtitle: '${DeskFormat.count(sales.length)} فاتورة',
                  child: _SalesTable(
                    emptyMessage: emptyMessage,
                    sales: sales,
                    moneyMaps: moneyMaps,
                    moneyMapsPending: moneyMapsPending,
                    customerNames: customerNames,
                    sellerNames: sellerNames,
                    currentUserId: currentUserId,
                    selectedSaleId: selected,
                    onSelect: onSelect,
                    onPrint: onPrint,
                    onShare: onShare,
                    printingIds: printingIds,
                    sharingIds: sharingIds,
                    hasMore: hasMore,
                    loadingMore: loadingMore,
                    onLoadMore: onLoadMore,
                  ),
                ),
              ),
              // أقل من ١١٠٠ اللوحة الجانبية بتتشال خالص والجدول بياخد العرض
              // كله: على ١٠٢٤ الجدول + اللوحة مش بيسدّوا مع بعض، فكانت
              // الأعمدة بتتقطع (التاريخ والبائع بيختفوا). الضغط على الصف
              // بيفتح صفحة الفاتورة كاملة أصلاً، فاللوحة هنا زيادة.
              if (showSidePanel) ...<Widget>[
              const SizedBox(width: AppSpacing.s8),
              SizedBox(
                width: MediaQuery.sizeOf(context).width < 1200 ? 280 : 382,
                child: Container(
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    borderRadius: BorderRadius.circular(Desk.radius),
                    border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.7)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: selected == null
                      ? const DeskEmpty(
                          icon: Icons.receipt_long_outlined,
                          message: 'اختر فاتورة من القائمة لعرض تفاصيلها',
                        )
                      : SaleDetailContent(saleId: selected, embedded: true),
                ),
              ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.s6),
        DesktopShortcutBar(
          items: const <(String, String)>[
            ('F2', 'بحث'),
            ('F3', 'فلاتر'),
            ('F5', 'تحديث'),
            ('F7', 'طباعة'),
            ('F8', 'مشاركة'),
            ('Esc', 'رجوع'),
          ],
        ),
      ],
    );
  }

  static String _periodLabel(SalesFilter filter) {
    final DateTime? from = filter.fromDate;
    final DateTime? to = filter.toDate;
    if (from == null && to == null) return 'كل الفترات';
    final String fromText = from == null ? 'البداية' : AppFormatters.date(from);
    final String toText = to == null ? 'النهاردة' : AppFormatters.date(to);
    return '$fromText - $toText';
  }
}

// ============================================================================
// Filter bar
// ============================================================================

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.filter,
    required this.searchController,
    required this.onSearchChanged,
    required this.onFilterChanged,
    required this.onOpenFilterSheet,
    required this.onClearAllFilters,
    required this.onRefresh,
    required this.onNewSale,
  });

  final SalesFilter filter;
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<SalesFilter> onFilterChanged;
  final VoidCallback onOpenFilterSheet;
  final VoidCallback onClearAllFilters;
  final Future<void> Function() onRefresh;
  final VoidCallback onNewSale;

  @override
  Widget build(BuildContext context) {
    // أقل من ١٢٠٠: الشرايط بتتلف في سكرول أفقي والبحث بيضيق، بدل ما الصف
    // يتقص عند حافة السايدبار. فوق ١٢٠٠ الشكل زي ما هو بالحرف.
    final bool compact = MediaQuery.sizeOf(context).width < 1200;
    final List<Widget> chips = <Widget>[
      DeskChip(
        label: 'اليوم',
        selected: filter.dateFilter == SalesDateFilter.today,
        onTap: () => onFilterChanged(
          SalesFilter(dateFilter: SalesDateFilter.today, status: filter.status, payment: filter.payment),
        ),
      ),
      const SizedBox(width: AppSpacing.s4),
      DeskChip(
        label: 'هذا الأسبوع',
        selected: filter.dateFilter == SalesDateFilter.thisWeek,
        onTap: () => onFilterChanged(
          SalesFilter(dateFilter: SalesDateFilter.thisWeek, status: filter.status, payment: filter.payment),
        ),
      ),
      const SizedBox(width: AppSpacing.s4),
      DeskChip(
        label: 'هذا الشهر',
        selected: filter.dateFilter == SalesDateFilter.thisMonth,
        onTap: () => onFilterChanged(
          SalesFilter(dateFilter: SalesDateFilter.thisMonth, status: filter.status, payment: filter.payment),
        ),
      ),
      const SizedBox(width: AppSpacing.s4),
      DeskChip(
        label: 'كل الفترات',
        selected: filter.dateFilter == SalesDateFilter.all,
        onTap: () => onFilterChanged(
          SalesFilter(status: filter.status, payment: filter.payment),
        ),
      ),
      Container(
        width: 1,
        height: 18,
        margin: const EdgeInsets.symmetric(horizontal: AppSpacing.s10),
        color: Theme.of(context).colorScheme.outlineVariant,
      ),
      DeskChip(
        label: 'الكل',
        selected: filter.payment == null,
        onTap: () => onFilterChanged(SalesFilter(
          dateFilter: filter.dateFilter,
          customRange: filter.customRange,
          status: filter.status,
        )),
      ),
      const SizedBox(width: AppSpacing.s4),
      DeskChip(
        label: 'مدفوع',
        selected: filter.payment == PaymentStatus.paid,
        onTap: () => onFilterChanged(SalesFilter(
          dateFilter: filter.dateFilter,
          customRange: filter.customRange,
          status: filter.status,
          payment: PaymentStatus.paid,
        )),
      ),
      const SizedBox(width: AppSpacing.s4),
      DeskChip(
        label: 'جزئي',
        selected: filter.payment == PaymentStatus.partial,
        onTap: () => onFilterChanged(SalesFilter(
          dateFilter: filter.dateFilter,
          customRange: filter.customRange,
          status: filter.status,
          payment: PaymentStatus.partial,
        )),
      ),
      const SizedBox(width: AppSpacing.s4),
      DeskChip(
        label: 'غير مدفوع',
        selected: filter.payment == PaymentStatus.unpaid,
        onTap: () => onFilterChanged(SalesFilter(
          dateFilter: filter.dateFilter,
          customRange: filter.customRange,
          status: filter.status,
          payment: PaymentStatus.unpaid,
        )),
      ),
    ];

    return Row(
      children: <Widget>[
        // الشرايط بتاخد المساحة الفاضية وبتبقى قابلة للسحب أفقيًا. على
        // ١٣٦٦ المحتوى بيسع فمفيش سكرول ظاهر، والشكل ما بيتغيرش.
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: chips),
          ),
        ),
        const SizedBox(width: AppSpacing.s6),
        SizedBox(
          width: compact ? 190 : 260,
          child: DesktopSearchBox(
            controller: searchController,
            hint: 'رقم الفاتورة أو اسم العميل',
            shortcut: 'F2',
            onChanged: onSearchChanged,
            onClear: () {
              searchController.clear();
              onSearchChanged('');
            },
          ),
        ),
        const SizedBox(width: AppSpacing.s6),
        DeskIconButton(
          icon: Icons.filter_alt_outlined,
          tooltip: 'كل الفلاتر',
          onPressed: onOpenFilterSheet,
        ),
        const SizedBox(width: AppSpacing.s6),
        DeskIconButton(
          icon: Icons.refresh,
          tooltip: 'تحديث',
          onPressed: () => onRefresh(),
        ),
        if (filter.isNotEmpty) ...<Widget>[
          const SizedBox(width: AppSpacing.s6),
          DeskIconButton(
            icon: Icons.filter_alt_off_outlined,
            tooltip: 'مسح الفلاتر',
            onPressed: onClearAllFilters,
          ),
        ],
        const SizedBox(width: AppSpacing.s8),
        SizedBox(
          height: 30,
          child: FilledButton.icon(
            onPressed: onNewSale,
            icon: const Icon(Icons.add, size: 16),
            label: const Text('فاتورة جديدة', style: TextStyle(fontSize: AppFontSize.f12)),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12),
              visualDensity: VisualDensity.compact,
            ),
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// KPI strip
// ============================================================================

class _KpiRow extends StatelessWidget {
  const _KpiRow({
    required this.day,
    required this.uncollected,
    this.uncollectedAllTime,
    required this.onRetryUncollected,
    required this.periodLabel,
  });

  final SalesDayMonthTotals? day;
  final SalesUncollectedTotals? uncollected;
  final SalesUncollectedTotals? uncollectedAllTime;
  final VoidCallback onRetryUncollected;
  final String periodLabel;

  @override
  Widget build(BuildContext context) {
    // نفس التلات كروت اللي فوق في الموبايل: نفس الأرقام، نفس الفترة (الشهر)،
    // ونفس الجملة تحت كل رقم — من `sales_kpi_text.dart` المشترك.
    // قبل كده الشريط ده كان بيحسب «اليوم» والكروت بتحسب «الشهر»، فكان في صف
    // واحد رقمين لنفس الحاجة بفترتين مختلفتين.
    final String monthValue =
        day == null ? '—' : DeskFormat.money(day!.monthTotal);
    final String monthNote =
        day == null ? '' : monthInvoicesNote(day!.monthCount);
    final String paidValue =
        day?.monthPaid == null ? '—' : DeskFormat.money(day!.monthPaid!);
    final String paidNote = day?.monthPaid == null ? 'غير متاح' : 'الشهر';
    final String uncollectedValue =
        uncollected == null ? '—' : DeskFormat.money(uncollected!.total);
    final String uncollectedNote = uncollected == null
        ? ''
        : (uncollectedInvoicesSubtitle(uncollected!.count) ?? '');
    // الفرق بين إجمالي كل الفترات ورقم الشهر: مستحق على فواتير خارج الشهر.
    final double outsidePeriod =
        (uncollectedAllTime?.total ?? 0) - (uncollected?.total ?? 0);
    return DesktopKpiStrip(
      items: <DeskKpi>[
        // «مبيعات الشهر» مش «مبيعات»: الرقم على الشهر، ووجود «الشهر» في
        // العنوان بيمنع أي قراءة على إنه رقم اليوم (شريحة الفلتر جنبه فيها
        // «اليوم»). «مدفوع» و«متبقي» بيفضلوا زي الموبايل بالحرف.
        DeskKpi('مبيعات الشهر', monthValue,
            color: DeskColors.invoice, note: monthNote),
        DeskKpi('مدفوع', paidValue, note: paidNote),
        DeskKpi('متبقي', uncollectedValue,
            color: DeskColors.warning, note: uncollectedNote),
      ],
      trailing: <Widget>[
        if (uncollected == null)
          GestureDetector(
            onTap: onRetryUncollected,
            child: Text(
              'إعادة المحاولة',
              style: deskText(size: Desk.smallFontSize, color: DeskColors.warning),
            ),
          ),
        if (outsidePeriod > 0.005)
          Text(
            'منها ${DeskFormat.money(outsidePeriod)} مستحق على فواتير خارج الشهر',
            style: deskText(size: Desk.smallFontSize, color: DeskColors.warning),
          ),
        Text('الفترة: $periodLabel', style: deskText(size: Desk.smallFontSize, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        // معلومة زيادة للديسكتوب بس: الموبايل مش بيعرضها، والتلات أرقام
        // الأساسية فوق لازم تفضل مطابقة للموبايل بالحرف.
        if (day?.cancelledThisMonthCount != null)
          Text(
            'ملغاة هذا الشهر ${DeskFormat.count(day!.cancelledThisMonthCount!)}',
            style: deskText(size: Desk.smallFontSize, color: DeskColors.danger),
          ),
      ],
    );
  }
}

// ============================================================================
// Invoices table
// ============================================================================

class _SalesTable extends StatelessWidget {
  const _SalesTable({
    this.emptyMessage,
    required this.sales,
    required this.moneyMaps,
    required this.moneyMapsPending,
    required this.customerNames,
    required this.sellerNames,
    required this.currentUserId,
    required this.selectedSaleId,
    required this.onSelect,
    required this.onPrint,
    required this.onShare,
    required this.printingIds,
    required this.sharingIds,
    required this.hasMore,
    required this.loadingMore,
    required this.onLoadMore,
  });

  /// رسالة القايمة الفاضية (بحث/فلتر/مفيش فواتير).
  final String? emptyMessage;

  final List<Sale> sales;
  final SalesMoneyMaps moneyMaps;
  final bool moneyMapsPending;
  final Map<String, String> customerNames;
  final Map<String, String> sellerNames;
  final String? currentUserId;
  final String? selectedSaleId;
  final ValueChanged<String> onSelect;
  final void Function(Sale sale) onPrint;
  final void Function(Sale sale) onShare;
  final Set<String> printingIds;
  final Set<String> sharingIds;
  final bool hasMore;
  final bool loadingMore;
  final VoidCallback onLoadMore;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool compact = MediaQuery.sizeOf(context).width < 1200;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        DesktopTableHeader(
          columns: <DesktopColumn>[
            // أقل من ١٢٠٠: كل الأعمدة بتقسم العرض بنسبة، فبتضيق بدل ما
            // تتقطع. التاريخ والبائع بيفضلوا موجودين — مش بيتخفوا.
            DesktopColumn('رقم الفاتورة', width: compact ? null : 100, flex: compact ? 4 : 1),
            DesktopColumn('العميل', flex: compact ? 4 : 3),
            DesktopColumn('البائع', width: compact ? null : 72, flex: compact ? 3 : 1),
            DesktopColumn('التاريخ', width: compact ? null : 92, flex: compact ? 4 : 1),
            // أوسع شارة في العمود بقت «مسددة بمرتجع»: قِستها بخط Cairo 11/700
            // = 71.7 للنص + 23 حشو ونقطة = 94.7، والخلية بتسيب 16 حشو
            // (`Desk.cellPadding` × ٢)، فالعرض محتاج 111. الـ100 القديمة كانت
            // بتقصّها لـ«مسددة لبـ...».
            DesktopColumn('الدفع', width: compact ? null : 112, flex: compact ? 3 : 1),
            DesktopColumn('الإجمالي', width: compact ? null : 80, flex: compact ? 3 : 1, align: TextAlign.end),
            DesktopColumn('صافي المستحق', width: compact ? null : 108, flex: compact ? 4 : 1, align: TextAlign.end),
            DesktopColumn('الحالة', width: compact ? null : 104, flex: compact ? 3 : 1),
          ],
        ),
        Expanded(
          child: sales.isEmpty
              ? DeskEmpty(
                  icon: Icons.receipt_long_outlined,
                  message: emptyMessage ?? 'لا توجد فواتير في الفترة المحددة',
                )
              : ListView.builder(
                  itemExtent: Desk.rowHeight,
                  itemCount: sales.length,
                  itemBuilder: (BuildContext context, int index) {
                    final Sale sale = sales[index];
                    final String customer = sale.customerId == null
                        ? 'عميل نقدي'
                        : (customerNames[sale.customerId] ?? 'عميل محذوف');
                    final String seller = saleSellerLabel(
                      createdBy: sale.createdBy,
                      names: sellerNames,
                      currentUserId: currentUserId,
                    );
                    final String? canceller =
                        sale.isCancelled && sale.cancelledBy != null
                            ? saleSellerLabel(
                                createdBy: sale.cancelledBy,
                                names: sellerNames,
                                currentUserId: currentUserId,
                              )
                            : null;
                    // «null» معناها الأرقام لسه بتحمّل — مش صفر.
                    final double? remaining = moneyMapsPending
                        ? null
                        : moneyMaps.remainingFor(sale);
                    return DesktopTableRow(
                      selected: sale.id == selectedSaleId,
                      onTap: () => onSelect(sale.id),
                      cells: <Widget>[
                        DeskCell(
                          Text(
                            sale.invoiceNumber ?? '—',
                            style: deskText(size: 11.5, weight: FontWeight.w700, tabular: true),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          width: compact ? null : 100,
                          flex: compact ? 4 : 1,
                        ),
                        DeskCell(
                          Text(
                            customer,
                            style: deskText(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          flex: compact ? 4 : 3,
                        ),
                        DeskCell(
                          Text(
                            seller,
                            style: deskText(size: Desk.smallFontSize, color: scheme.onSurfaceVariant),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          width: compact ? null : 72,
                          flex: compact ? 3 : 1,
                        ),
                        DeskCell(
                          Text(
                            DateFormat('dd/MM HH:mm', 'en_US').format(sale.saleDate.toLocal()),
                            style: deskText(size: Desk.smallFontSize, color: scheme.onSurfaceVariant, tabular: true),
                            maxLines: 1,
                          ),
                          width: compact ? null : 92,
                          flex: compact ? 4 : 1,
                        ),
                        DeskCell(_paymentBadge(sale, remaining), width: 112),
                        DeskCell(
                          Text(
                            DeskFormat.amount(sale.total),
                            style: deskText(weight: FontWeight.w700, tabular: true),
                          ),
                          width: compact ? null : 80,
                          flex: compact ? 3 : 1,
                          align: TextAlign.end,
                        ),
                        DeskCell(
                          Text(
                            // الرصيد الدائن مش «صفر»: العميل ليه فلوس عندنا،
                            // فلازم يبان بدل ما يتخفي ورا «—».
                            // مسافة غير قابلة للكسر: «دائن» والرقم سطر واحد،
                            // وإلا الصف بيطول عن باقي الجدول.
                            // «null» = الأرقام لسه بتحمّل: «—» بدل رقم من
                            // الفاتورة نفسها.
                            remaining == null
                                ? '—'
                                : (remaining < 0
                                    ? 'دائن\u00A0${DeskFormat.amount(-remaining)}'
                                    : (remaining == 0
                                        ? '—'
                                        : DeskFormat.amount(remaining))),
                            style: deskText(
                              weight: FontWeight.w600,
                              tabular: true,
                              color: remaining == null || remaining == 0
                                  ? scheme.onSurfaceVariant
                                  : (remaining < 0
                                      ? DeskColors.success
                                      : DeskColors.warning),
                            ),
                          ),
                          // نفس عرض عنوان العمود (108) — 62 كان بيقطع
                          // «دائن 32.00» على سطرين، و92 كان بيقصّ العنوان.
                          width: compact ? null : 108,
                          flex: compact ? 4 : 1,
                          align: TextAlign.end,
                        ),
                        // الملغاة بتبان معاها مين لغاها، جنب الشارة نفسها.
                        DeskCell(
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              _statusBadge(sale),
                              if (canceller != null)
                                CancelledByRow(
                                  label: canceller,
                                  compact: true,
                                  textColor: scheme.error,
                                ),
                            ],
                          ),
                          width: compact ? null : 104,
                          flex: compact ? 3 : 1,
                        ),
                      ],
                    );
                  },
                ),
        ),
        Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s10),
          decoration: BoxDecoration(
            color: DeskColors.headerBg,
            border: Border(top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6))),
          ),
          child: Row(
            children: <Widget>[
              Text(
                '${DeskFormat.count(sales.length)} فاتورة معروضة',
                style: deskText(size: Desk.smallFontSize, color: scheme.onSurfaceVariant, tabular: true),
              ),
              const Spacer(),
              if (hasMore)
                TextButton.icon(
                  onPressed: loadingMore ? null : onLoadMore,
                  icon: loadingMore
                      ? const SizedBox(width: AppSpacing.s12, height: 12, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.expand_more, size: 16),
                  label: const Text('تحميل المزيد', style: TextStyle(fontSize: AppFontSize.f11_5)),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8),
                    minimumSize: const Size(0, 24),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _paymentBadge(Sale sale, double? remaining) {
    // الملغاة بتطلع «—» مش «مدفوعة» — شوف `salesPaymentBadge`.
    final ({String label, Color foreground, Color background}) badge =
        salesPaymentBadge(sale, remaining: remaining);
    return DeskBadge(
      label: badge.label,
      foreground: badge.foreground,
      background: badge.background,
    );
  }

  Widget _statusBadge(Sale sale) {
    if (sale.isCancelled) {
      return const DeskBadge(label: 'ملغاة', foreground: DeskColors.danger, background: DeskColors.dangerBg);
    }
    if (sale.isDraft) {
      return const DeskBadge(label: 'مسودة', foreground: DeskColors.neutral, background: DeskColors.neutralBg);
    }
    return const DeskBadge(label: 'مؤكدة', foreground: DeskColors.success, background: DeskColors.successBg);
  }
}
