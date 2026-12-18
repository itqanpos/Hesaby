// lib/features/accounting/presentation/pages/journal_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../app/router.dart';
import '../../../../core/money/money.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/desktop/desktop_bars.dart';
import '../../../../shared/widgets/role_gate.dart';
import '../../../companies/domain/entities/company_member.dart';
import '../../../companies/domain/entities/member_permission.dart';
import '../../../companies/presentation/providers/members_providers.dart';
import '../../../reports/domain/entities/report_document.dart';
import '../../../reports/domain/entities/report_period.dart';
import '../../../reports/presentation/widgets/report_page_scaffold.dart';
import '../../../../shared/layouts/page_action.dart';
import '../../domain/entities/journal_entry.dart';
import '../providers/accounting_providers.dart';
import '../widgets/entry_detail_sheet.dart';
import '../widgets/journal_column_labels.dart';
import '../../../../shared/widgets/report_table_view.dart';

/// دفتر اليومية: القيود اللي اتولدت من المستندات، وقيود يدوية.
class JournalPage extends ConsumerStatefulWidget {
  const JournalPage({super.key});

  @override
  ConsumerState<JournalPage> createState() => _JournalPageState();
}

class _JournalPageState extends ConsumerState<JournalPage> {
  ReportPeriod _period = ReportPeriod.thisMonth();
  static const int _entriesSectionIndex = 1;

  /// القيود كجدول: نفس السطور اللي في الشاشة، للويندوز وللطباعة.
  ReportDocument? _buildDocument(List<JournalEntryRow> entries) {
    if (entries.isEmpty) return null;
    final DateFormat dateFormat = DateFormat('yyyy-MM-dd');
    Money total = Money.zero;
    for (final JournalEntryRow entry in entries) {
      total += entry.debitTotal;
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
              value: AppFormatters.money(total.toDouble()),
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
              kDebitColumnLabel,
              kCreditColumnLabel,
              'الحالة',
            ],
            flex: <double>[0.6, 1, 1.4, 3, 1, 1, 0.9],
            rows: <List<String>>[
              for (final JournalEntryRow entry in entries)
                <String>[
                  '${entry.entryNo}',
                  dateFormat.format(entry.entryDate.toLocal()),
                  glSourceLabel(entry.sourceType),
                  entry.memo ?? glSourceLabel(entry.sourceType),
                  AppFormatters.money(entry.debitTotal.toDouble()),
                  AppFormatters.money(entry.creditTotal.toDouble()),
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

    final List<JournalEntryRow>? desktopEntries = entriesAsync.maybeWhen(
      data: (List<JournalEntryRow> entries) => entries,
      orElse: () => null,
    );
    final CompanyMember? knownMember =
        ref.watch(currentMemberProvider).asData?.value;
    void openManualEntry() =>
        context.pushNamed(AppRouter.accountingManualEntryName);

    return ReportPageScaffold(
      onBack: () => context.go('/accounting'),
      title: 'دفتر اليومية',
      period: _period,
      onPeriodChanged: (ReportPeriod value) => setState(() => _period = value),
      isLoading: entriesAsync.isLoading,
      errorMessage: entriesAsync.hasError ? '${entriesAsync.error}' : null,
      onRetry: () => ref.invalidate(journalProvider(_period)),
      desktopDocument:
          desktopEntries == null ? null : _buildDocument(desktopEntries),
      desktopActions: <Widget>[
        // Keep the same permission, but wait for membership before showing
        // a write action on desktop.
        if (knownMember != null &&
            PermissionGate.allows(
                knownMember, MemberPermission.accountingManage))
          DesktopBarButton(
            label: 'قيد يدوي',
            icon: Icons.add,
            primary: true,
            onPressed: openManualEntry,
          ),
      ],
      onDesktopTableRowTap: desktopEntries == null
          ? null
          : (int sectionIndex, int rowIndex) {
              if (sectionIndex != _entriesSectionIndex) return;
              showEntryDetailSheet(context, desktopEntries[rowIndex]);
            },
      // القيد اليدوي كتابة في اليومية: بيظهر لصاحب accounting.manage بس.
      extraActions: memberCan(ref, MemberPermission.accountingManage)
          ? <PageAction>[
              PageAction(
                icon: Icons.add,
                label: 'قيد يدوي',
                onSelected: openManualEntry,
              ),
            ]
          : const <PageAction>[],
      body: _JournalList(
          entries: entriesAsync.valueOrNull ?? const <JournalEntryRow>[]),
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
    // الجدول الموحّد بدل ListTile: نفس ستايل جدول الفواتير، والضغط على أي
    // خلية بيفتح تفاصيل القيد زي الأول.
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        ReportTableView(
          headers: const <String>[
            '#', 'التاريخ', 'المصدر', 'البيان',
            kDebitColumnLabel, kCreditColumnLabel, 'الحالة',
          ],
          flex: const <double>[0.6, 1.5, 1.2, 2.4, 1.1, 1.1, 1.0],
          priorities: const <int>[1, 2, 1, 3, 9, 9, 1],
          rows: <List<String>>[
            for (final JournalEntryRow entry in entries)
              <String>[
                '${entry.entryNo}',
                dateFormat.format(entry.entryDate.toLocal()),
                glSourceLabel(entry.sourceType),
                entry.memo ?? glSourceLabel(entry.sourceType),
                AppFormatters.money(entry.debitTotal.toDouble()),
                AppFormatters.money(entry.creditTotal.toDouble()),
                entry.status == 'reversed' ? 'معكوس' : 'مرحّل',
              ],
          ],
          onRowTap: (int index) =>
              showEntryDetailSheet(context, entries[index]),
        ),
      ],
    );
  }
}
