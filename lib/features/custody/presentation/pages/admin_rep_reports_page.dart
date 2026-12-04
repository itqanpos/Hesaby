import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../data/custody_repository.dart' show translateCustodyError;
import '../providers/custody_providers.dart';

class AdminRepReportsPage extends ConsumerStatefulWidget {
  final String repId;
  final String repName;
  const AdminRepReportsPage({super.key, required this.repId, required this.repName});

  @override
  ConsumerState<AdminRepReportsPage> createState() => _AdminRepReportsPageState();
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
    setState(() { _loading = true; _error = null; });
    try {
      final companyId = ref.read(companyContextProvider).currentCompany?.id;
      if (companyId == null) throw Exception('اختر شركة');
      
      final res = await ref.read(custodyRepositoryProvider).getRepReports(
        companyId: companyId, repId: widget.repId, from: _from, to: _to,
      );
      setState(() => _data = res);
    } catch (e) {
      setState(() => _error = translateCustodyError(e));
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('تقرير: ${widget.repName}'),
        actions: [
          IconButton(
            icon: const Icon(Icons.date_range),
            onPressed: () async {
              final range = await showDateRangePicker(
                context: context, firstDate: DateTime(2020), lastDate: DateTime.now(),
                initialDateRange: DateTimeRange(start: _from, end: _to),
              );
              if (range != null) {
                setState(() { _from = range.start; _to = range.end; });
                _load();
              }
            },
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : _data == null
                  ? const Center(child: Text('لا توجد بيانات'))
                  : _buildContent(),
    );
  }

  Widget _buildContent() {
    final sales = _data!['total_sales'] as num? ?? 0;
    final collections = _data!['total_collections'] as num? ?? 0;
    final visits = _data!['visits_count'] as num? ?? 0;
    final invoices = _data!['invoices_count'] as num? ?? 0;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(child: _KpiCard(title: 'إجمالي المبيعات', value: sales.toStringAsFixed(2), color: Colors.green)),
            const SizedBox(width: 12),
            Expanded(child: _KpiCard(title: 'إجمالي التحصيلات', value: collections.toStringAsFixed(2), color: Colors.blue)),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _KpiCard(title: 'عدد الفواتير', value: invoices.toString(), color: Colors.orange)),
            const SizedBox(width: 12),
            Expanded(child: _KpiCard(title: 'عدد الزيارات', value: visits.toString(), color: Colors.purple)),
          ],
        ),
      ],
    );
  }
}

class _KpiCard extends StatelessWidget {
  final String title, value;
  final Color color;
  const _KpiCard({required this.title, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: color)),
          const SizedBox(height: 8),
          Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: color)),
        ],
      ),
    );
  }
}
