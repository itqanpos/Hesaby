// lib/features/accounting/presentation/pages/journal_page.dart

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../../app/theme/app_colors.dart';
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
import '../../../../shared/theme/report_palette.dart';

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
        context.goNamed(AppRouter.accountingManualEntryName);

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
    // كروت بدل الجدول: البيان والتاريخ على اليمين، والمبلغ على الشمال،
    // والضغط على السطر بيفتح تفاصيل القيد زي الأول.
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 16),
      children: <Widget>[
        DecoratedBox(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(ReportPalette.radius),
            border: Border.all(color: ReportPalette.divider, width: 0.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (int i = 0; i < entries.length; i++)
                _EntryRow(
                  entry: entries[i],
                  dateLabel: dateFormat.format(entries[i].entryDate.toLocal()),
                  showDivider: i != entries.length - 1,
                  onTap: () => showEntryDetailSheet(context, entries[i]),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({
    required this.entry,
    required this.dateLabel,
    required this.showDivider,
    required this.onTap,
  });

  final JournalEntryRow entry;
  final String dateLabel;
  final bool showDivider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool reversed = entry.status == 'reversed';
    final String memo = (entry.memo == null || entry.memo!.trim().isEmpty)
        ? glSourceLabel(entry.sourceType)
        : entry.memo!;

    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          children: <Widget>[
            Row(
              children: <Widget>[
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      AppFormatters.moneyPlain(entry.debitTotal.toDouble()),
                      textDirection: ui.TextDirection.ltr,
                      style: const TextStyle(
                        fontSize: ReportPalette.valueSize,
                        fontWeight: FontWeight.w800,
                        color: ReportPalette.ink,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.s3),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: reversed
                            ? const Color(0xFFFBEAEA)
                            : const Color(0xFFE8F3EC),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        reversed ? 'معكوس' : 'مرحّل',
                        style: TextStyle(
                          fontSize: AppFontSize.f10,
                          fontWeight: FontWeight.w700,
                          color: reversed
                              ? ReportPalette.red
                              : ReportPalette.green,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: AppSpacing.s8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      Text(
                        memo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          fontSize: ReportPalette.valueSize,
                          fontWeight: FontWeight.w700,
                          color: ReportPalette.ink,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.s3),
                      Text(
                        '#${entry.entryNo} · $dateLabel · '
                        '${glSourceLabel(entry.sourceType)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          fontSize: ReportPalette.codeSize,
                          color: ReportPalette.gray,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (showDivider)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Divider(
                  height: 0.5,
                  thickness: 0.5,
                  color: ReportPalette.divider,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
