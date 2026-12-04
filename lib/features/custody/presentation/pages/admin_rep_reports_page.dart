// lib/features/custody/presentation/pages/admin_rep_reports_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../data/custody_repository.dart' show translateCustodyError;
import '../providers/custody_providers.dart';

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
    return Scaffold(
      appBar: AppBar(
        title: Text('تقرير: ${widget.repName}'),
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.date_range),
            onPressed: () async {
              final DateTimeRange? range = await showDateRangePicker(
                context: context,
                firstDate: DateTime(2020),
                lastDate: DateTime.now(),
                initialDateRange:
                    DateTimeRange(start: _from, end: _to),
              );
              if (range != null) {
                setState(() {
                  _from = range.start;
                  _to = range.end;
                });
                await _load(); // ⬅️ إصلاح: await
              }
            },
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(_error!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)),
                  ),
                )
              : _data == null
                  ? const Center(child: Text('لا توجد بيانات'))
                  : _buildContent(),
    );
  }

  double _num(dynamic v) => (v as num?)?.toDouble() ?? 0;

  Widget _buildContent() {
    final Map<String, dynamic> d = _data!;
    final double sales = _num(d['total_sales']);
    final double collections = _num(d['total_collections']);
    final int invoices =
        (d['invoices_count'] as num?)?.toInt() ?? 0;
    final int visits = (d['visits_count'] as num?)?.toInt() ?? 0;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: _KpiCard(
                  icon: Icons.trending_up,
                  title: 'إجمالي المبيعات',
                  value: sales.toStringAsFixed(2),
                  color: const Color(0xFF0F7B6C),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _KpiCard(
                  icon: Icons.payments,
                  title: 'إجمالي التحصيلات',
                  value: collections.toStringAsFixed(2),
                  color: const Color(0xFF0288D1),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: _KpiCard(
                  icon: Icons.receipt_long,
                  title: 'عدد الفواتير',
                  value: invoices.toString(),
                  color: const Color(0xFFEF6C00),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _KpiCard(
                  icon: Icons.location_on,
                  title: 'عدد الزيارات',
                  value: visits.toString(),
                  color: const Color(0xFF6A1B9A),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          // ملاحظة: إذا كانت كل الأرقام = 0، أرسل نتيجة الاستعلام أدناه
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.amber.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: Colors.amber.withValues(alpha: 0.4)),
            ),
            child: const Row(
              children: <Widget>[
                Icon(Icons.info_outline, color: Colors.orange, size: 20),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'إذا ظهرت كل الأرقام 0، فهذا يعني أن أسماء الحقول في RPC مختلفة. أرسل لنا ناتج استعلام التشخيص لضبطها.',
                    style: TextStyle(fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  final Color color;

  const _KpiCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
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
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: color),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: color),
          ),
        ],
      ),
    );
  }
}
