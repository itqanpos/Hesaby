// lib/features/custody/presentation/pages/admin_rep_reports_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../data/custody_repository.dart' show translateCustodyError;
import '../providers/custody_providers.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/phone_copy.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_search_field.dart';
import '../../../../shared/widgets/app_empty.dart';

class AdminRepReportsPage extends ConsumerStatefulWidget {
  final String repId;
  final String repName;
  const AdminRepReportsPage({
    super.key,
    required this.repId,
    required this.repName,
  });

  @override
  ConsumerState<AdminRepReportsPage> createState() =>
      _AdminRepReportsPageState();
}

class _AdminRepReportsPageState extends ConsumerState<AdminRepReportsPage> {
  DateTime _from = DateTime.now().subtract(const Duration(days: 30));
  DateTime _to = DateTime.now();
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final String? companyId =
          ref.read(companyContextProvider).currentCompany?.id;
      if (companyId == null) throw Exception('اختر شركة');

      final Map<String, dynamic> res =
          await ref.read(custodyRepositoryProvider).getRepReports(
                companyId: companyId,
                repId: widget.repId,
                from: _from,
                to: _to,
              );
      if (!mounted) return;
      setState(() {
        _data = res;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = translateCustodyError(e);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool desk = isDeskLayout(context);
    return AppShell(
      constrainContentWidth: !desk,
      applyHorizontalPadding: !desk,
      appBar: AppBar(
        title: Text('تقرير: ${widget.repName}'),
      ),
      // اختيار الفترة بقى زرار فلتر (مش زرار في الهيدر).
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppFilterButton(
                count: 1,
                onPressed: () => _pickPeriod(context),
              ),
            ),
          ),
          Expanded(child: _body()),
        ],
      ),
    );
  }

  Future<void> _pickPeriod(BuildContext context) async {
    final DateTimeRange? range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: DateTimeRange(start: _from, end: _to),
    );
    if (range == null) return;
    setState(() {
      _from = range.start;
      _to = range.end;
    });
    await _load();
  }

  Widget _body() {
    return _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error),
                    ),
                  ),
                )
              : _data == null
                  ? const AppEmptyView(
                      icon: Icons.bar_chart_outlined,
                      message: 'لا توجد بيانات',
                    )
                  : _buildContent();
  }

  double _num(dynamic v) => (v as num?)?.toDouble() ?? 0;
  int _int(dynamic v) => (v as num?)?.toInt() ?? 0;

  String _dateLabel(DateTime d) =>
      '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';

  Widget _buildContent() {
    final Map<String, dynamic> d = _data!;
    final double salesTotal = _num(d['sales_total']);
    final double collectionsTotal = _num(d['collections_total']);
    final double returnsTotal = _num(d['returns_total']);
    final double netTotal = _num(d['net_total']);
    final double debtsTotal = _num(d['debts_total']);
    final int salesCount = _int(d['sales_count']);
    final int collectionsCount = _int(d['collections_count']);
    final int returnsCount = _int(d['returns_count']);

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(12),
        children: <Widget>[
          // ─── فترة التقرير ───
          // شريط الفترة نفسه بيفتح منتقي التاريخ — على الويندوز ده أسرع من
          // ما المستخدم يدوّر على زرار الفلتر فوق.
          Material(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _pickPeriod(context),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: <Widget>[
                    const Icon(Icons.date_range, size: 16),
                    const SizedBox(width: AppSpacing.s6),
                    Expanded(
                      child: Text(
                        'الفترة: ${_dateLabel(_from)} → ${_dateLabel(_to)}',
                        style: const TextStyle(fontSize: AppFontSize.f12),
                      ),
                    ),
                    if (isDeskLayout(context))
                      const Text(
                        'تغيير الفترة',
                        style: TextStyle(fontSize: AppFontSize.f11_5),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.s12),

          // ─── KPIs الأساسية ───
          Row(
            children: <Widget>[
              Expanded(
                child: _KpiCard(
                  icon: Icons.trending_up,
                  title: 'إجمالي المبيعات',
                  value: salesTotal.toStringAsFixed(2),
                  subtitle: '$salesCount فاتورة',
                  color: AppColors.tealAction,
                ),
              ),
              const SizedBox(width: AppSpacing.s8),
              Expanded(
                child: _KpiCard(
                  icon: Icons.payments,
                  title: 'إجمالي التحصيلات',
                  value: collectionsTotal.toStringAsFixed(2),
                  subtitle: '$collectionsCount عملية',
                  color: AppColors.info,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s8),
          Row(
            children: <Widget>[
              Expanded(
                child: _KpiCard(
                  icon: Icons.assignment_return,
                  title: 'المرتجعات',
                  value: returnsTotal.toStringAsFixed(2),
                  subtitle: '$returnsCount مرتجع',
                  color: DeskColors.danger,
                ),
              ),
              const SizedBox(width: AppSpacing.s8),
              Expanded(
                child: _KpiCard(
                  icon: Icons.account_balance_wallet,
                  title: 'المديونيات',
                  value: debtsTotal.toStringAsFixed(2),
                  subtitle: 'إجمالي مستحقات العملاء',
                  color: AppColors.pending,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s12),

          // ─── صافي المبيعات ───
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: <Color>[AppColors.tealAction, AppColors.tealStrong],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: <Widget>[
                const Icon(Icons.analytics_outlined,
                    color: AppColors.onBrand, size: 32),
                const SizedBox(width: AppSpacing.s12),
                const Expanded(
                  child: Text(
                    'صافي المبيعات',
                    style: TextStyle(
                      color: AppColors.onBrand,
                      fontWeight: FontWeight.w700,
                      fontSize: AppFontSize.f14,
                    ),
                  ),
                ),
                Text(
                  '${netTotal.toStringAsFixed(2)}${AppFormatters.amountSuffix}',
                  style: const TextStyle(
                    color: AppColors.onBrand,
                    fontWeight: FontWeight.w900,
                    fontSize: AppFontSize.f20,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.s16),

          // ─── الأقسام الأربعة ───
          // الويندوز: قسمين في كل صف بدل أربعة تحت بعض.
          if (isDeskLayout(context))
            LayoutBuilder(
              builder: (BuildContext context, BoxConstraints c) {
                final int columns = c.maxWidth >= 900 ? 2 : 1;
                const double gap = 12;
                final double width =
                    (c.maxWidth - gap * (columns - 1)) / columns;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: <Widget>[
                    SizedBox(
                      width: width,
                      child: _buildDailySales(d['daily_sales']),
                    ),
                    SizedBox(
                      width: width,
                      child: _buildTopProducts(d['top_products']),
                    ),
                    SizedBox(
                      width: width,
                      child: _buildTopCustomers(d['top_customers']),
                    ),
                    SizedBox(width: width, child: _buildDebts(d['debts'])),
                  ],
                );
              },
            )
          else ...<Widget>[
            // ─── المبيعات اليومية ───
            _buildDailySales(d['daily_sales']),
            const SizedBox(height: AppSpacing.s16),

            // ─── أفضل المنتجات ───
            _buildTopProducts(d['top_products']),
            const SizedBox(height: AppSpacing.s16),

            // ─── أفضل العملاء ───
            _buildTopCustomers(d['top_customers']),
            const SizedBox(height: AppSpacing.s16),

            // ─── العملاء المدينون ───
            _buildDebts(d['debts']),
            const SizedBox(height: AppSpacing.s16),
          ],
        ],
      ),
    );
  }

  Widget _buildDailySales(dynamic raw) {
    if (raw is! List || raw.isEmpty) return const SizedBox.shrink();
    return _SectionCard(
      title: 'المبيعات اليومية',
      icon: Icons.calendar_today,
      children: raw.map((dynamic e) {
        final Map<String, dynamic> m = e as Map<String, dynamic>;
        final double total = _num(m['total']);
        final int invoices = _int(m['invoices']);
        return ListTile(
          dense: true,
          title: Text((m['day'] ?? '').toString()),
          subtitle: Text('$invoices فاتورة'),
          trailing: Text(
            '${total.toStringAsFixed(2)}${AppFormatters.amountSuffix}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildTopProducts(dynamic raw) {
    if (raw is! List || raw.isEmpty) return const SizedBox.shrink();
    return _SectionCard(
      title: 'أفضل المنتجات',
      icon: Icons.inventory_2_outlined,
      children: raw.map((dynamic e) {
        final Map<String, dynamic> m = e as Map<String, dynamic>;
        final String name = (m['product_name'] ?? '').toString();
        final double qty = _num(m['qty']);
        final double total = _num(m['total']);
        return ListTile(
          dense: true,
          title: Text(name),
          subtitle: Text('الكمية: ${qty.toStringAsFixed(2)}'),
          trailing: Text(
            '${total.toStringAsFixed(2)}${AppFormatters.amountSuffix}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildTopCustomers(dynamic raw) {
    if (raw is! List || raw.isEmpty) return const SizedBox.shrink();
    return _SectionCard(
      title: 'أفضل العملاء',
      icon: Icons.people_outline,
      children: raw.map((dynamic e) {
        final Map<String, dynamic> m = e as Map<String, dynamic>;
        return ListTile(
          dense: true,
          title: Text((m['customer_name'] ?? '').toString()),
          subtitle: Text('${_int(m['invoices'])} فاتورة'),
          trailing: Text(
            '${_num(m['total']).toStringAsFixed(2)}${AppFormatters.amountSuffix}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildDebts(dynamic raw) {
    if (raw is! List || raw.isEmpty) return const SizedBox.shrink();
    return _SectionCard(
      title: 'عملاء مدينون',
      icon: Icons.warning_amber_outlined,
      children: raw.map((dynamic e) {
        final Map<String, dynamic> m = e as Map<String, dynamic>;
        return ListTile(
          dense: true,
          title: Text((m['customer_name'] ?? '').toString()),
          subtitle: Text(phoneForDisplay((m['phone'] ?? '').toString())),
          trailing: Text(
            '${_num(m['balance']).toStringAsFixed(2)}${AppFormatters.amountSuffix}',
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.dangerVivid,
            ),
          ),
        );
      }).toList(),
    );
  }
}

// ═══════════════════════ Widgets مساعدة ═══════════════════════

class _KpiCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  final String subtitle;
  final Color color;

  const _KpiCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.subtitle,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(icon, size: 16, color: color),
              const SizedBox(width: AppSpacing.s6),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                      fontSize: AppFontSize.f11,
                      fontWeight: FontWeight.bold,
                      color: color),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s6),
          Text(
            value,
            style: TextStyle(
                fontSize: AppFontSize.f18,
                fontWeight: FontWeight.w900,
                color: color),
          ),
          Text(
            subtitle,
            style: TextStyle(fontSize: AppFontSize.f10, color: color.withValues(alpha: 0.8)),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<Widget> children;

  const _SectionCard({
    required this.title,
    required this.icon,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
            color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Row(
              children: <Widget>[
                Icon(icon, size: 18),
                const SizedBox(width: AppSpacing.s8),
                Text(
                  title,
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: AppFontSize.f14),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          ...children,
        ],
      ),
    );
  }
}
