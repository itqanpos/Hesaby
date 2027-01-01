// lib/features/custody/presentation/pages/rep_custody_detail_page.dart
//
// صفحة المندوب: العهدة الحالية، أرقامها، وحركاتها — بالشكل المعتمد من محمد.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../targets/domain/entities/rep_target_info.dart';
import '../../../targets/presentation/providers/targets_providers.dart';
import '../../../targets/presentation/widgets/rep_target_sheet.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/layouts/page_action.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../data/custody_repository.dart' show translateCustodyError;
import '../../domain/entities/custody_dashboard.dart';
import '../../domain/entities/custody_ledger_entry.dart';
import '../../domain/entities/stock_item.dart';
import '../../../../shared/widgets/mobile_split_table.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../reports/domain/entities/inventory_reports.dart';
import '../../../reports/presentation/providers/reports_providers.dart';
import '../providers/custody_providers.dart';
import '../widgets/custody_transfer_dialog.dart';
import 'admin_rep_reports_page.dart';
import 'custody_delivery_page.dart';
import 'custody_requests_page.dart';
import '../../../../shared/layouts/app_shell.dart';

class RepCustodyDetailPage extends ConsumerStatefulWidget {
  const RepCustodyDetailPage({required this.rep, super.key});

  final CustodyRepSummary rep;

  @override
  ConsumerState<RepCustodyDetailPage> createState() =>
      _RepCustodyDetailPageState();
}

enum _LedgerFilter { all, incoming, outgoing }

class _RepCustodyDetailPageState extends ConsumerState<RepCustodyDetailPage> {
  _LedgerFilter _filter = _LedgerFilter.all;

  /// آخر نسخة من صف المندوب جاية من قايمة العهد.
  ///
  /// الصفحة كانت بتقرا `widget.rep` — نسخة وقت الفتح — فبعد «تفعيل العهدة»
  /// القايمة كانت بتتحدّث (invalidateSelf) والصفحة تفضل زي ما هي: الزر
  /// يبان إنه مبيعملش حاجة، و«تحويل عهدة» مايظهرش. بقت بتاخد الصف الحالي
  /// من الپروڤايدر في كل بناء.
  late CustodyRepSummary _rep = widget.rep;

  CustodyRepSummary get rep => _rep;

  /// أحدث نسخة من الصف لنفس المندوب، أو null لو مش في القايمة (اتعطّل مثلًا).
  CustodyRepSummary? _freshRep(List<CustodyRepSummary>? list) {
    if (list == null) return null;
    for (final CustodyRepSummary r in list) {
      if (r.salesRepId == widget.rep.salesRepId) return r;
    }
    return null;
  }

  bool get _isActive => rep.isProvisioned && rep.isCustody;

  /// الرجوع من الصفحة.
  ///
  /// الشاشة بتتفتح بـ`goNamed` من قايمة العهد، و`go` بيستبدل الستاك: مفيش
  /// صفحة تحتها، فـ`Navigator.maybePop` (اللي `BackButton` بينده) بيرجع
  /// false والزرار بيبان ميت. لو فيه ستاك بنرجع طبيعي، ولو لأ بنروح لقايمة
  /// العهد — نفس وجهة زرار الرجوع في حالات التحميل والخطأ في الراوت.
  void _back() {
    final GoRouter router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
    } else {
      router.go(AppRouter.custodyPath);
    }
  }

  @override
  Widget build(BuildContext context) {
    final CustodyRepSummary? fresh =
        _freshRep(ref.watch(custodyRepsProvider).valueOrNull);
    if (fresh != null) _rep = fresh;

    final AsyncValue<List<CustodyStockMovement>> ledgerAsync =
        ref.watch(custodyRepStockLedgerProvider(rep.salesRepId));

    // على الديسكتوب الشاشة بتاخد هيدر الديسكتوب بتاعها (زي باقي الشاشات)
    // بدل شريط الموبايل: رجوع + الاسم + سطر «مندوب · الفرع» + تقرير الأداء.
    final bool desk = isDeskLayout(context);
    void openReports() => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => AdminRepReportsPage(
              repId: rep.salesRepId,
              repName: rep.fullName,
            ),
          ),
        );

    return AppShell(
      // الهندسة زي ما كانت: الهيدر بس هو اللي بيتوحّد.
      applyHorizontalPadding: false,
      constrainContentWidth: false,
      hideAppBar: desk,
      // الشريط الموحّد الوحيد في التطبيق: رجوع + العنوان + سطر «مندوب · الفرع»
      // + ⋮ بس. «تقرير الأداء» بند جوه ⋮.
      appBarSubtitle: desk ? null : 'مندوب · ${_branchName(context, ref)}',
      appBar: desk
          ? null
          : AppBar(
              title: Text(rep.fullName),
              leading: BackButton(onPressed: _back),
            ),
      pageActions: desk
          ? const <PageAction>[]
          : <PageAction>[
              PageAction(
                icon: Icons.bar_chart_outlined,
                label: 'تقرير الأداء',
                onSelected: openReports,
              ),
            ],
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(custodyRepStockLedgerProvider(rep.salesRepId));
          ref.invalidate(custodyRepLedgerProvider(rep.salesRepId));
          ref.invalidate(custodyRepCollectionProvider(rep.salesRepId));
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
          children: <Widget>[
            if (desk)
              _DeskHeader(
                title: rep.fullName,
                subtitle: 'مندوب · ${_branchName(context, ref)}',
                onBack: _back,
                onReports: openReports,
                onNotifications: () =>
                    context.goNamed(AppRouter.notificationsName),
              ),
            _ShiftStrip(rep: rep),
            const SizedBox(height: AppSpacing.s8),
            _StatsRow(rep: rep),
            const SizedBox(height: AppSpacing.s12),
            _CustodyProductsTable(rep: rep),
            const SizedBox(height: AppSpacing.s16),
            ledgerAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: AppLoader(),
              ),
              error: (Object e, StackTrace _) => AppErrorView(
                title: 'تعذّر تحميل الحركات',
                message: translateCustodyError(e),
                retryLabel: 'إعادة المحاولة',
                onRetry: () => ref.invalidate(
                    custodyRepStockLedgerProvider(rep.salesRepId)),
              ),
              data: _buildLedger,
            ),
            const SizedBox(height: AppSpacing.s16),
            _CollectionSection(rep: rep),
            const SizedBox(height: AppSpacing.s16),
            // الأهداف والعمولات: كانت تاب في «الفريق»، وبقت هنا (الموك):
            // نفس الأرقام ونفس إجراء «تعديل الهدف والعمولة».
            _TargetsSection(rep: rep),
            const SizedBox(height: AppSpacing.s16),
            _Actions(rep: rep, isActive: _isActive),
          ],
        ),
      ),
    );
  }

  String _branchName(BuildContext context, WidgetRef ref) {
    return ref.watch(companyContextProvider).currentBranch?.name ?? '—';
  }

  Widget _buildLedger(List<CustodyStockMovement> entries) {
    final List<CustodyStockMovement> filtered = switch (_filter) {
      _LedgerFilter.all => entries,
      _LedgerFilter.incoming =>
        entries.where((CustodyStockMovement m) => m.isIncoming).toList(),
      _LedgerFilter.outgoing =>
        entries.where((CustodyStockMovement m) => !m.isIncoming).toList(),
    };

    final ThemeData theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              'حركات العهدة',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const Spacer(),
            Text(
              '${entries.length} حركات',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.s8),
        _FilterChips(
          value: _filter,
          onChanged: (_LedgerFilter value) => setState(() => _filter = value),
        ),
        const SizedBox(height: AppSpacing.s8),
        if (filtered.isEmpty)
          const AppEmptyView(
            icon: Icons.history,
            title: 'مفيش حركات',
            message: 'مفيش حركة عهدة مطابقة.',
          )
        else
          DecoratedBox(
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(AppRadius.r12),
              border: Border.all(color: AppColors.cardBorder),
            ),
            child: Column(
              children: <Widget>[
                for (int i = 0; i < filtered.length; i++) ...<Widget>[
                  if (i > 0) Divider(height: 1, color: AppColors.line),
                  _StockRow(movement: filtered[i]),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _DeskHeader extends StatelessWidget {
  const _DeskHeader({
    required this.title,
    required this.subtitle,
    required this.onBack,
    required this.onReports,
    required this.onNotifications,
  });

  final String title;
  final String subtitle;
  final VoidCallback onBack;
  final VoidCallback onReports;
  final VoidCallback onNotifications;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Desk.pagePadding),
      child: Row(
        children: <Widget>[
          IconButton(
            onPressed: onBack,
            icon: const Icon(Icons.arrow_forward, size: Desk.iconSize),
            tooltip: 'رجوع',
            visualDensity: VisualDensity.compact,
          ),
          const SizedBox(width: Desk.hairGap),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                title,
                style: deskText(
                  size: Desk.titleFontSize,
                  weight: FontWeight.w800,
                ),
              ),
              Text(
                subtitle,
                style: deskText(
                  size: Desk.smallFontSize,
                  color: DeskColors.neutral,
                ),
              ),
            ],
          ),
          const Spacer(),
          // نفس ترتيب هيدر باقي صفحات الديسكتوب: رجوع · إشعارات · «⋮»
          // والإجراءات جوه القايمة (تقرير الأداء).
          DeskIconButton(
            icon: Icons.notifications_none,
            tooltip: 'الإشعارات',
            onPressed: onNotifications,
          ),
          const SizedBox(width: Desk.hairGap),
          PageActionsMenu(
            onDark: false,
            actions: <PageAction>[
              PageAction(
                icon: Icons.bar_chart_outlined,
                label: 'تقرير الأداء',
                onSelected: onReports,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ShiftStrip extends StatelessWidget {
  const _ShiftStrip({required this.rep});

  final CustodyRepSummary rep;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DateTime? opened = rep.shiftOpenedAt;
    final DateTime? last = rep.cashLastMovement;

    return Row(
      children: <Widget>[
        _Chip(
          label: rep.shiftOpen ? 'وردية مفتوحة' : 'وردية مقفولة',
          color: rep.shiftOpen ? AppColors.chipOkFg : AppColors.meta,
          background: rep.shiftOpen ? AppColors.chipOkBg : AppColors.lineSoft,
        ),
        if (opened != null) ...<Widget>[
          const SizedBox(width: AppSpacing.s6),
          Text(
            'بدأت ${AppFormatters.time(opened)}',
            style: theme.textTheme.bodySmall?.copyWith(color: AppColors.meta),
          ),
        ],
        const Spacer(),
        if (last != null)
          Text(
            'آخر حركة ${_time(last)}',
            style: theme.textTheme.bodySmall?.copyWith(color: AppColors.meta),
          ),
      ],
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.rep});

  final CustodyRepSummary rep;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool known = rep.isProvisioned && rep.isCustody;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s10),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.r12),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: IntrinsicHeight(
        child: Row(
          children: <Widget>[
            Expanded(
              child: _Stat(
                label: 'العهدة',
                value: known
                    ? AppFormatters.money(rep.stockValueCost)
                    : '—',
                highlight: true,
              ),
            ),
            VerticalDivider(width: 1, color: AppColors.line),
            Expanded(
              child: _Stat(
                label: 'النقدية في يده',
                value: known ? AppFormatters.money(rep.cashBalance) : '—',
              ),
            ),
            VerticalDivider(width: 1, color: AppColors.line),
            Expanded(
              child: _Stat(
                label: 'مبيعات النهارده',
                value: known ? AppFormatters.money(rep.todaySales) : '—',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8),
      child: Column(
        children: <Widget>[
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.s4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: highlight ? AppColors.tealAction : AppColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// جدول بضاعة العهدة: الصنف | الكمية | القيمة.
/// الكمية من مخزن عهدة المندوب (نفس مصدر عدد المنتجات/الكمية في الكارت)،
/// والقيمة = الكمية × متوسط التكلفة من تقرير تقييم المخزون.
class _CustodyProductsTable extends ConsumerWidget {
  const _CustodyProductsTable({required this.rep});

  final CustodyRepSummary rep;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final String? warehouseId = rep.warehouseId;
    if (warehouseId == null) return const SizedBox.shrink();

    final List<WarehouseStockItem> stock =
        ref.watch(warehouseStockProvider(warehouseId)).valueOrNull ??
            const <WarehouseStockItem>[];
    if (stock.isEmpty) return const SizedBox.shrink();

    final Map<String, StockValuationItem> valuationById =
        ref.watch(stockValuationProvider).maybeWhen(
              data: (StockValuationReport r) => <String, StockValuationItem>{
                for (final StockValuationItem i in r.items) i.productId: i,
              },
              orElse: () => const <String, StockValuationItem>{},
            );

    final List<WarehouseStockItem> rows = stock
        .where((WarehouseStockItem i) => i.quantityOnHand.abs() > 0.0001)
        .toList()
      ..sort((WarehouseStockItem a, WarehouseStockItem b) =>
          b.quantityOnHand.compareTo(a.quantityOnHand));

    double totalValue = 0;
    bool anyValue = false;
    for (final WarehouseStockItem item in rows) {
      final double? cost = valuationById[item.productId]?.averageCost;
      if (cost != null) {
        anyValue = true;
        totalValue += item.quantityOnHand * cost;
      }
    }

    double totalQty = 0;
    for (final WarehouseStockItem item in rows) {
      totalQty += item.quantityOnHand;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              'العهدة بالأصناف',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const Spacer(),
            Text(
              '${AppFormatters.integer(rows.length)} أصناف · '
              '${_qty(totalQty)} قطعة',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.s8),
        if (isDeskLayout(context))
          SizedBox(
            height: (rows.length * Desk.rowHeight + Desk.headerHeight + Desk.tableEdge)
                .clamp(120.0, 420.0),
            child: Container(
              decoration: deskPanelDecoration(context),
              clipBehavior: Clip.antiAlias,
              child: DesktopDataTable<WarehouseStockItem>(
                rows: rows,
                rowKey: (WarehouseStockItem i) => i.productId,
                columns: <DesktopDataColumn<WarehouseStockItem>>[
                  DesktopDataColumn<WarehouseStockItem>(
                    label: 'الصنف',
                    flex: 4,
                    sortValue: (WarehouseStockItem i) => i.productName,
                    cell: (BuildContext context, WarehouseStockItem i) => Text(
                      i.productName,
                      style: deskText(
                        size: Desk.fontSize,
                        weight: FontWeight.w700,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  DesktopDataColumn<WarehouseStockItem>(
                    label: 'الوحدة',
                    width: Desk.colQty,
                    cell: (BuildContext context, WarehouseStockItem i) => Text(
                      i.unitName ?? '—',
                      style: deskText(
                        size: Desk.fontSize,
                        color: DeskColors.neutral,
                      ),
                    ),
                  ),
                  DesktopDataColumn<WarehouseStockItem>(
                    label: 'الكمية',
                    width: Desk.colValue,
                    align: TextAlign.end,
                    sortValue: (WarehouseStockItem i) => i.quantityOnHand,
                    cell: (BuildContext context, WarehouseStockItem i) => Text(
                      AppFormatters.quantity(i.quantityOnHand),
                      style: deskText(size: Desk.fontSize, tabular: true),
                    ),
                  ),
                  DesktopDataColumn<WarehouseStockItem>(
                    label: 'القيمة',
                    width: Desk.colDate,
                    align: TextAlign.end,
                    cell: (BuildContext context, WarehouseStockItem i) =>
                        DeskMoneyText(_valueText(i, valuationById)),
                  ),
                ],
              ),
            ),
          )
        else
        MobileSplitTable(
          headers: const <String>['الصنف', 'الكمية', 'القيمة'],
          moneyColumn: 2,
          flex: const <double>[3, 1.2, 1.6],
          rows: <List<String>>[
            for (final WarehouseStockItem item in rows)
              <String>[
                item.productName,
                AppFormatters.quantity(item.quantityOnHand),
                _valueText(item, valuationById),
              ],
          ],
        ),
        const SizedBox(height: AppSpacing.s8),
        Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s12,
            vertical: AppSpacing.s10,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
          const Divider(height: AppSpacing.s12),
          _TotalRow(
            label: 'قيمة البضاعة',
            value: anyValue ? AppFormatters.money(totalValue) : '—',
          ),
          const SizedBox(height: AppSpacing.s4),
          // الفلوس اللي في خزنة المندوب منفصلة عن بضاعته — السطر ده بيمنع
          // إن «العهدة الحالية» فوق تبان متناقضة مع قيمة الجدول.
          _TotalRow(
            label: 'نقدية',
            value: AppFormatters.money(rep.cashBalance),
          ),
          const Divider(height: AppSpacing.s12),
          _TotalRow(
            label: 'الإجمالي (نقدية + بضاعة)',
            value: anyValue
                ? AppFormatters.money(rep.cashBalance + totalValue)
                : '—',
            emphasized: true,
          ),
            ],
          ),
        ),
      ],
    );
  }

  String _valueText(
    WarehouseStockItem item,
    Map<String, StockValuationItem> valuationById,
  ) {
    final double? cost = valuationById[item.productId]?.averageCost;
    if (cost == null) return '—';
    return AppFormatters.moneyPlain(item.quantityOnHand * cost);
  }
}

/// سطر إجمالي في جدول بضاعة العهدة.
class _TotalRow extends StatelessWidget {
  const _TotalRow({
    required this.label,
    required this.value,
    this.emphasized = false,
  });

  final String label;
  final String value;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Row(
      children: <Widget>[
        Expanded(
          flex: 8,
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: emphasized ? FontWeight.w800 : FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
        ),
        Expanded(
          flex: 4,
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: emphasized ? AppColors.tealAction : AppColors.ink,
            ),
          ),
        ),
      ],
    );
  }
}

class _FilterChips extends StatelessWidget {
  const _FilterChips({required this.value, required this.onChanged});

  final _LedgerFilter value;
  final ValueChanged<_LedgerFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      children: <Widget>[
        for (final (String label, _LedgerFilter option) in <(String, _LedgerFilter)>[
          ('الكل', _LedgerFilter.all),
          ('وارد', _LedgerFilter.incoming),
          ('منصرف', _LedgerFilter.outgoing),
        ])
          ChoiceChip(
            label: Text(label),
            selected: value == option,
            onSelected: (_) => onChanged(option),
          ),
      ],
    );
  }
}

class _StockRow extends StatelessWidget {
  const _StockRow({required this.movement});

  final CustodyStockMovement movement;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool incoming = movement.isIncoming;
    final Color tone = incoming ? AppColors.success : scheme.error;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s12,
        vertical: AppSpacing.s10,
      ),
      child: Row(
        children: <Widget>[
          DecoratedBox(
            decoration: BoxDecoration(
              color: tone.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(AppRadius.r8),
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.s8),
              child: Icon(
                incoming ? Icons.arrow_upward : Icons.arrow_downward,
                size: AppFontSize.f18,
                color: tone,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.s10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  movement.typeLabel,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.s2),
                Text(
                  _time(movement.movedAt),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.s8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Text(
                '${incoming ? '+' : '−'}${AppFormatters.money(movement.value.abs())}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: tone,
                ),
              ),
              const SizedBox(height: AppSpacing.s2),
              Text(
                'رصيد ${AppFormatters.money(movement.balanceAfter)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.color,
    required this.background,
  });

  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
              ),
        ),
      ),
    );
  }
}

/// زرار إجراء في صف الأزرار التلاتة: أيقونة فوق والنص تحتها في سطر واحد.
///
/// `OutlinedButton.icon` في صف ضيّق بيكسر النص حرف حرف وبيتحوّل دايرة،
/// فالشكل هنا متحكَّم فيه: ارتفاع ثابت وعرض متساوي.
class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.primary = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final Color fg = primary ? AppColors.onAction : AppColors.ink;
    return Material(
      color: primary ? AppColors.tealAction : AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.r12),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.r12),
        onTap: onPressed,
        child: Container(
          height: AppPosBar.actionHeight,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.r12),
            border: primary ? null : Border.all(color: AppColors.cardBorder),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(icon, size: AppFontSize.f18, color: fg),
              const SizedBox(height: AppSpacing.s4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s4),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: AppFontSize.f12,
                      fontWeight: FontWeight.w800,
                      color: fg,
                    ),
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

// ═══════════════════════════ التحصيل ═══════════════════════════

/// تحصيل المندوب النهارده: عدد العملاء · تحصيل النهارده · سلم للخزنة ·
/// النقدية في يده.
///
/// «سلم للخزنة» = مجموع الحركات النقدية الصادرة النهارده من عهدة المندوب
/// (استرجاع نقدي) — نفس كشف النقد الموجود، مفيش مصدر تاني.
class _CollectionSection extends ConsumerWidget {
  const _CollectionSection({required this.rep});

  final CustodyRepSummary rep;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final CustodyCollectionSummary? summary =
        ref.watch(custodyRepCollectionProvider(rep.salesRepId)).valueOrNull;
    final List<CustodyLedgerEntry> cash =
        ref.watch(custodyRepLedgerProvider(rep.salesRepId)).valueOrNull ??
            const <CustodyLedgerEntry>[];

    final DateTime now = DateTime.now();
    final DateTime today = DateTime(now.year, now.month, now.day);
    double delivered = 0;
    for (final CustodyLedgerEntry e in cash) {
      if (e.isIncoming) continue;
      if (e.transactionDate.isBefore(today)) continue;
      if (e.sourceType != 'custody_transfer_out') continue;
      delivered += e.amount;
    }

    final double collected =
        summary?.collectionsTotal ?? rep.todayCollections;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              'التحصيل',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const Spacer(),
            Text(
              summary == null ? '— عملاء' : '${summary.customersCount} عملاء',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.s8),
        DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(AppRadius.r12),
            border: Border.all(color: AppColors.cardBorder),
          ),
          child: Column(
            children: <Widget>[
              _CollectionRow(
                label: 'تحصيل النهارده',
                value: AppFormatters.money(collected),
                tone: AppColors.tealAction,
              ),
              Divider(height: 1, color: AppColors.line),
              _CollectionRow(
                label: 'سلم للخزنة',
                value: '−${AppFormatters.money(delivered)}',
                tone: AppColors.ink,
              ),
              Divider(height: 1, color: AppColors.line),
              _CollectionRow(
                label: 'النقدية في يده',
                value: AppFormatters.money(rep.cashBalance),
                tone: AppColors.ink,
                emphasized: true,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CollectionRow extends StatelessWidget {
  const _CollectionRow({
    required this.label,
    required this.value,
    required this.tone,
    this.emphasized = false,
  });

  final String label;
  final String value;
  final Color tone;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      color: emphasized ? AppColors.tealActionSurface : null,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s12,
        vertical: AppSpacing.s10,
      ),
      child: Row(
        children: <Widget>[
          Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: emphasized ? FontWeight.w800 : FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
          const Spacer(),
          Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: tone,
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════ Actions ═══════════════════════════

/// الأهداف والعمولات للمندوب — قسم في تفاصيله.
///
/// تاب «الأهداف والعمولات» اتشال من «الفريق» (بقى شئون موظفين)، وكل اللي
/// كان فيه موجود هنا: الهدف الشهري ونسبة الإنجاز، العمولة، صافي الشهر،
/// وزرار «تعديل الهدف والعمولة» اللي بيفتح نفس الشيت.
class _TargetsSection extends ConsumerWidget {
  const _TargetsSection({required this.rep});

  final CustodyRepSummary rep;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AsyncValue<RepTargetInfo> infoAsync =
        ref.watch(repTargetProvider(rep.salesRepId));

    return Container(
      padding: const EdgeInsets.all(AppSpacing.s14),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.r12),
        border: Border.all(color: scheme.outlineVariant, width: 0.6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'الأهداف',
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              TextButton.icon(
                onPressed: () async {
                  final bool? saved = await RepTargetSheet.show(
                    context,
                    companyId: rep.salesRepId.isEmpty
                        ? ''
                        : (ref.read(companyContextProvider).currentCompany?.id ??
                            ''),
                    salesRepId: rep.salesRepId,
                    repName: rep.fullName,
                  );
                  if (saved == true) {
                    ref.invalidate(repTargetProvider(rep.salesRepId));
                  }
                },
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('تعديل الهدف والعمولة'),
              ),
            ],
          ),
          infoAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.s8),
              child: AppLoader(),
            ),
            error: (Object error, StackTrace _) => Text(
              'تعذّر تحميل الأهداف',
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
            data: (RepTargetInfo info) => _numbers(theme, scheme, info),
          ),
        ],
      ),
    );
  }

  Widget _numbers(ThemeData theme, ColorScheme scheme, RepTargetInfo info) {
    if (!info.hasTarget) {
      return Text(
        'الهدف: مش محدد — اضغط «تعديل الهدف والعمولة».',
        style: theme.textTheme.bodySmall
            ?.copyWith(color: scheme.onSurfaceVariant),
      );
    }
    final double progress = (info.progressPercent / 100).clamp(0.0, 1.0);
    final double remaining = info.target - info.currentNetSales;
    final int daysLeft =
        (info.daysInMonth - info.daysElapsed).clamp(0, info.daysInMonth);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                'الهدف الشهري',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
            Text(
              '${AppFormatters.money(info.currentNetSales)} من '
              '${AppFormatters.money(info.target)}',
              style: theme.textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.s8),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.r8),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 8,
            backgroundColor: scheme.surfaceContainerHighest,
          ),
        ),
        const SizedBox(height: AppSpacing.s6),
        Row(
          children: <Widget>[
            Text(
              AppFormatters.percent(info.progressPercent),
              style: theme.textTheme.bodySmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const Spacer(),
            Text(
              remaining > 0
                  ? 'فاضل ${AppFormatters.money(remaining)} · $daysLeft يوم'
                  : 'الهدف اتحقق',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
        if (info.commissionRate > 0) ...<Widget>[
          const SizedBox(height: AppSpacing.s6),
          Text(
            'العمولة: ${info.commissionRate.toStringAsFixed(2)}%',
            style: theme.textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ],
    );
  }
}

class _Actions extends ConsumerWidget {
  const _Actions({required this.rep, required this.isActive});

  final CustodyRepSummary rep;
  final bool isActive;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (!isActive)
          FilledButton.tonalIcon(
            onPressed: () => _provision(context, ref),
            icon: const Icon(Icons.add, size: 16),
            label: const Text('تفعيل العهدة'),
          ),
        if (isActive)
          Row(
            children: <Widget>[
              Expanded(
                child: _ActionTile(
                  icon: Icons.swap_horiz,
                  label: 'تحويل عهدة',
                  primary: true,
                  onPressed: () => _openTransfer(context, ref),
                ),
              ),
              const SizedBox(width: AppSpacing.s8),
              Expanded(
                child: _ActionTile(
                  icon: Icons.payments_outlined,
                  label: 'تحصيل نقدي',
                  onPressed: () => _openCash(context, 'return'),
                ),
              ),
              const SizedBox(width: AppSpacing.s8),
              Expanded(
                child: _ActionTile(
                  icon: Icons.assignment_outlined,
                  label: 'طلب توريد',
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => const CustodyRequestsPage(),
                    ),
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }

  Future<void> _provision(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(custodyRepsProvider.notifier).grantCustody(rep.salesRepId);
      if (!context.mounted) return;
      showAppMessage(context, 'تم تفعيل العهدة');
    } on Object catch (e) {
      if (!context.mounted) return;
      showAppMessage(context, translateCustodyError(e),
          kind: AppMessageKind.error);
    }
  }

  /// «تحويل عهدة»: نوع التحويل الأول (بضاعة أو نقدية، تسليم أو استرجاع)،
  /// وبعدها نفس المسارات الموجودة — مفيش مسار جديد.
  Future<void> _openTransfer(BuildContext context, WidgetRef ref) async {
    final String? choice = await showDialog<String>(
      context: context,
      builder: (BuildContext ctx) => SimpleDialog(
        title: const Text('تحويل عهدة'),
        children: <Widget>[
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, 'stock_assign'),
            child: const Text('تسليم بضاعة'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, 'stock_return'),
            child: const Text('استرجاع بضاعة'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, 'cash_assign'),
            child: const Text('تسليم نقد'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, 'cash_return'),
            child: const Text('استرجاع نقد'),
          ),
        ],
      ),
    );
    if (choice == null || !context.mounted) return;
    switch (choice) {
      case 'stock_assign':
        await _openStock(context, ref, 'assign');
      case 'stock_return':
        await _openStock(context, ref, 'return');
      case 'cash_assign':
        await _openCash(context, 'assign');
      case 'cash_return':
        await _openCash(context, 'return');
    }
  }

  Future<void> _openCash(BuildContext context, String dir) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (_) => CustodyTransferDialog(
        repId: rep.salesRepId,
        repName: rep.fullName,
        direction: dir,
      ),
    );
    if (ok == true && context.mounted) {
      showAppMessage(context, dir == 'assign' ? 'تم التسليم' : 'تم الاسترجاع');
    }
  }

  Future<void> _openStock(
    BuildContext context,
    WidgetRef ref,
    String dir,
  ) async {
    String? src;
    String srcName = 'مخزن المندوب';
    final String? companyId =
        ref.read(companyContextProvider).currentCompany?.id;
    if (companyId == null) return;

    if (dir == 'assign') {
      final List<Map<String, dynamic>> whs =
          await ref.read(custodyRepositoryProvider).listWarehouses(companyId);
      for (final Map<String, dynamic> w in whs) {
        if (w['kind'] == 'main') {
          src = w['id'] as String;
          srcName = (w['name'] as String?) ?? srcName;
          break;
        }
      }
    } else {
      src = rep.warehouseId;
    }
    if (src == null || !context.mounted) return;

    final bool? ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => CustodyDeliveryPage(
          repId: rep.salesRepId,
          repName: rep.fullName,
          direction: dir,
          sourceWarehouseId: src!,
          sourceWarehouseName: srcName,
        ),
      ),
    );
    if (ok == true && context.mounted) {
      showAppMessage(
        context,
        dir == 'assign' ? 'تم تسليم البضاعة' : 'تم استرجاع البضاعة',
      );
    }
  }
}

/// الوقت زي الموك أب: «11:30 ص» / «أمس 09:15 م».
String _time(DateTime date) {
  final DateTime local = date.toLocal();
  final DateTime now = DateTime.now();
  final String clock = AppFormatters.time(local);
  final DateTime today = DateTime(now.year, now.month, now.day);
  final DateTime day = DateTime(local.year, local.month, local.day);
  final int diff = today.difference(day).inDays;
  if (diff == 0) return clock;
  if (diff == 1) return 'أمس $clock';
  return '${local.day}/${local.month} $clock';
}

String _qty(double value) => value == value.roundToDouble()
    ? value.toStringAsFixed(0)
    : value.toStringAsFixed(1);
