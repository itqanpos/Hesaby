// lib/features/accounting/presentation/pages/journal_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../app/router.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/role_gate.dart';
import '../../../reports/domain/entities/report_document.dart';
import '../../../reports/domain/entities/report_period.dart';
import '../../../reports/presentation/widgets/report_page_scaffold.dart';
import '../../../companies/domain/entities/member_permission.dart';
import '../../domain/entities/journal_entry.dart';
import '../providers/accounting_providers.dart';
import '../widgets/entry_detail_sheet.dart';

/// دفتر اليومية: القيود اللي اتولدت من المستندات، وقيود يدوية.
class JournalPage extends ConsumerStatefulWidget {
  const JournalPage({super.key});

  @override
  ConsumerState<JournalPage> createState() => _JournalPageState();
}

class _JournalPageState extends ConsumerState<JournalPage> {
  ReportPeriod _period = ReportPeriod.thisMonth();

  /// القيود كجدول: نفس السطور اللي في الشاشة، للويندوز وللطباعة.
  ReportDocument? _buildDocument(List<JournalEntryRow> entries) {
    if (entries.isEmpty) return null;
    final DateFormat dateFormat = DateFormat('yyyy-MM-dd');
    double total = 0;
    for (final JournalEntryRow entry in entries) {
      total += entry.debitTotal.toDouble();
    }

    return ReportDocument(
      title: 'دفتر اليومية',
      companyName: '—',
      generatedAt: DateTime.now(),
      sections: <ReportSection>[
        ReportSection(
          kpis: <ReportKpi>[
            ReportKpi(
              label: 'عدد القيود',
              value: AppFormatters.integer(entries.length),
              emphasized: true,
            ),
            ReportKpi(
              label: 'إجمالي المدين',
              value: AppFormatters.money(total),
              emphasized: true,
            ),
            ReportKpi(
              label: 'قيود معكوسة',
              value: AppFormatters.integer(
                entries.where((JournalEntryRow e) => e.status == 'reversed').length,
              ),
            ),
          ],
        ),
        ReportSection(
          title: 'القيود',
          table: ReportTable(
            headers: <String>[
              '#',
              'التاريخ',
              'المصدر',
              'البيان',
              'مدين',
              'دائن',
              'الحالة',
            ],
            flex: <double>[0.6, 1, 1.4, 3, 1, 1, 0.9],
            rows: <List<String>>[
              for (final JournalEntryRow entry in entries)
                <String>[
                  '${entry.entryNo}',
                  dateFormat.format(entry.entryDate),
                  glSourceLabel(entry.sourceType),
                  entry.memo ?? glSourceLabel(entry.sourceType),
                  AppFormatters.money(entry.debitTotal.toDouble()),
                  AppFormatters.money(entry.debitTotal.toDouble()),
                  entry.status == 'reversed' ? 'معكوس' : 'مرحّل',
                ],
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<JournalEntryRow>> entriesAsync =
        ref.watch(journalProvider(_period));

    return ReportPageScaffold(
      title: 'دفتر اليومية',
      period: _period,
      onPeriodChanged: (ReportPeriod value) => setState(() => _period = value),
      isLoading: entriesAsync.isLoading,
      errorMessage: entriesAsync.hasError ? '${entriesAsync.error}' : null,
      onRetry: () => ref.invalidate(journalProvider(_period)),
      desktopDocument: entriesAsync.maybeWhen(
        data: (List<JournalEntryRow> entries) => _buildDocument(entries),
        orElse: () => null,
      ),
      // القيد اليدوي كتابة في اليومية: بيظهر لصاحب accounting.manage بس.
      trailing: memberCan(ref, MemberPermission.accountingManage)
          ? IconButton(
              tooltip: 'قيد يدوي',
              onPressed: () =>
                  context.pushNamed(AppRouter.accountingManualEntryName),
              icon: const Icon(Icons.add),
            )
          : null,
      body: _JournalList(entries: entriesAsync.valueOrNull ?? const <JournalEntryRow>[]),
    );
  }
}

class _JournalList extends StatelessWidget {
  const _JournalList({required this.entries});

  final List<JournalEntryRow> entries;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('مفيش قيود في الفترة دي.', textAlign: TextAlign.center),
        ),
      );
    }

    final DateFormat dateFormat = DateFormat('yyyy-MM-dd');
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: entries.length,
      separatorBuilder: (BuildContext context, int index) =>
          const Divider(height: 1),
      itemBuilder: (BuildContext context, int index) {
        final JournalEntryRow entry = entries[index];
        final bool reversed = entry.status == 'reversed';
        return ListTile(
          dense: true,
          leading: Text(
            '#${entry.entryNo}',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          title: Text(
            entry.memo ?? glSourceLabel(entry.sourceType),
            style: TextStyle(
              decoration: reversed ? TextDecoration.lineThrough : null,
            ),
          ),
          subtitle: Text(
            '${dateFormat.format(entry.entryDate)} · '
            '${glSourceLabel(entry.sourceType)}'
            '${entry.isReversal ? ' · عكس قيد' : ''}'
            '${reversed ? ' · معكوس' : ''}',
          ),
          trailing: Text(AppFormatters.money(entry.debitTotal.toDouble())),
          onTap: () => showEntryDetailSheet(context, entry),
        );
      },
    );
  }
}
