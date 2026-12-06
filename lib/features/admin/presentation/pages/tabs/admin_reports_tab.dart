import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/errors/app_exception.dart';
import '../../utils/csv_saver.dart';

import '../../../../../shared/widgets/app_button.dart';

import '../../../data/services/admin_report_csv.dart';
import '../../providers/admin_reports_providers.dart';

// ============================================================================
// UI
// ============================================================================

class AdminReportsTab extends ConsumerWidget {
  const AdminReportsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: const <Widget>[
        _ReportCard(
          title: 'تقرير الشركات',
          description: 'قائمة كاملة بجميع الشركات المسجلة، مع تاريخ التسجيل وحالة النشاط.',
          icon: Icons.business,
          color: Color(0xFF0288D1),
          reportType: _ReportType.companies,
        ),
        SizedBox(height: 12),
        _ReportCard(
          title: 'تقرير الإيرادات',
          description:
              'كل عمليات الدفع والاشتراكات: الشركة، المبلغ، التاريخ، والملاحظات '
              '(الباقة وتاريخ الانتهاء بيتسجلوا جوّه الملاحظات).',
          icon: Icons.payments,
          color: Color(0xFF0F7B6C),
          reportType: _ReportType.revenue,
        ),
        SizedBox(height: 12),
        _ReportCard(
          title: 'تقرير المستخدمين',
          description: 'قائمة بجميع المستخدمين، مع بريدهم وحالة الحساب.',
          icon: Icons.people,
          color: Color(0xFF6A1B9A),
          reportType: _ReportType.users,
        ),
      ],
    );
  }
}

// ============================================================================
// Report Card
// ============================================================================

enum _ReportType { companies, revenue, users }

class _ReportCard extends ConsumerStatefulWidget {
  const _ReportCard({
    required this.title,
    required this.description,
    required this.icon,
    required this.color,
    required this.reportType,
  });

  final String title;
  final String description;
  final IconData icon;
  final Color color;
  final _ReportType reportType;

  @override
  ConsumerState<_ReportCard> createState() => _ReportCardState();
}

class _ReportCardState extends ConsumerState<_ReportCard> {
  bool _isExporting = false;

  Future<void> _export() async {
    setState(() => _isExporting = true);
    try {
      final String csvContent = await _generateCsv();
      final String stamp = DateTime.now()
          .toIso8601String()
          .substring(0, 19)
          .replaceAll(':', '-');
      final bool saved = await saveCsvFile('report-$stamp.csv', csvContent);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              saved
                  ? 'تم تنزيل التقرير كملف CSV.'
                  : 'تم نسخ التقرير إلى الحافظة. يمكنك لصقه في Excel أو محرر نصوص.',
            ),
          ),
        );
      }
    } on AppException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذّر التصدير: ${error.message}')),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<String> _generateCsv() async {
    switch (widget.reportType) {
      case _ReportType.companies:
        return companiesCsv(await ref.read(companiesReportProvider.future));
      case _ReportType.revenue:
        return revenueCsv(await ref.read(revenueReportProvider.future));
      case _ReportType.users:
        return usersCsv(await ref.read(usersReportProvider.future));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 48, height: 48,
                decoration: BoxDecoration(color: widget.color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                child: Icon(widget.icon, color: widget.color, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(widget.description, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: AppButton(
              label: _isExporting ? 'جاري التصدير...' : 'نسخ التقرير (CSV)',
              icon: Icons.copy,
              isLoading: _isExporting,
              onPressed: _isExporting ? null : _export,
            ),
          ),
        ],
      ),
    );
  }
}
