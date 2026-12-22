// lib/features/accounting/presentation/widgets/entry_detail_sheet.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../companies/domain/entities/member_permission.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/role_gate.dart';
import '../../domain/entities/journal_entry.dart';
import '../providers/accounting_providers.dart';
import 'journal_column_labels.dart';
import '../../../../../shared/widgets/app_feedback.dart';

/// Shows the two sides of one entry. A posted entry can be reversed from here;
/// nothing is ever deleted.
Future<void> showEntryDetailSheet(
  BuildContext context,
  JournalEntryRow entry,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (BuildContext context) => _EntryDetailSheet(entry: entry),
  );
}

class _EntryDetailSheet extends ConsumerWidget {
  const _EntryDetailSheet({required this.entry});

  final JournalEntryRow entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<JournalEntryLine>> linesAsync =
        ref.watch(entryLinesProvider(entry.id));
    final ThemeData theme = Theme.of(context);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'قيد #${entry.entryNo} — ${glSourceLabel(entry.sourceType)}',
              style: theme.textTheme.titleMedium,
            ),
            if (entry.memo != null) ...<Widget>[
              const SizedBox(height: AppSpacing.s4),
              Text(entry.memo!, style: theme.textTheme.bodySmall),
            ],
            const SizedBox(height: AppSpacing.s12),
            linesAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (Object error, StackTrace _) => Text('$error'),
              data: (List<JournalEntryLine> lines) =>
                  _LinesView(lines: lines),
            ),
            if (entry.status == 'posted' &&
                !entry.isReversal &&
                memberCan(ref, MemberPermission.accountingManage)) ...<Widget>[
              const SizedBox(height: AppSpacing.s16),
              OutlinedButton.icon(
                onPressed: () => _reverse(context, ref),
                icon: const Icon(Icons.undo),
                label: const Text('عكس القيد'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _reverse(BuildContext context, WidgetRef ref) async {
    try {
      await AccountingActions(ref).reverseEntry(entry.id);
      if (context.mounted) {
        Navigator.of(context).pop();
      }
    } catch (error) {
      if (context.mounted) {
        showAppMessage(context, '$error', kind: AppMessageKind.error);
      }
    }
  }
}

class _LinesView extends StatelessWidget {
  const _LinesView({required this.lines});

  final List<JournalEntryLine> lines;

  @override
  Widget build(BuildContext context) {
    final TextStyle headerStyle = TextStyle(
      fontSize: AppFontSize.f11,
      fontWeight: FontWeight.w800,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    double debitTotal = 0;
    double creditTotal = 0;
    for (final JournalEntryLine line in lines) {
      debitTotal += line.debit.toDouble();
      creditTotal += line.credit.toDouble();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // هيدر الأعمدة: من غيره العمودين أرقام بلا عنوان، وطارق قرأ قيود
        // الشراء والدفع بالعكس وكتب تقرير كامل على الأساس الغلط. العمودين
        // بنفس عرض خلايا الأرقام تحت (84) عشان العناوين تقعد فوقهم بالظبط.
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(
            children: <Widget>[
              const Expanded(child: Text('الحساب')),
              SizedBox(
                width: 84,
                child: Text(
                  kDebitColumnLabel,
                  textAlign: TextAlign.end,
                  style: headerStyle,
                ),
              ),
              SizedBox(
                width: 84,
                child: Text(
                  kCreditColumnLabel,
                  textAlign: TextAlign.end,
                  style: headerStyle,
                ),
              ),
            ],
          ),
        ),
        for (final JournalEntryLine line in lines)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text('${line.accountCode} ${line.accountName}'),
                ),
                SizedBox(
                  width: 84,
                  child: Text(
                    line.debit.isZero
                        ? ''
                        : AppFormatters.money(line.debit.toDouble()),
                    textAlign: TextAlign.end,
                  ),
                ),
                SizedBox(
                  width: 84,
                  child: Text(
                    line.credit.isZero
                        ? ''
                        : AppFormatters.money(line.credit.toDouble()),
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ),
          ),
        const Divider(),
        Row(
          children: <Widget>[
            const Expanded(child: Text('الإجمالي')),
            SizedBox(
              width: 84,
              child: Text(
                AppFormatters.money(debitTotal),
                textAlign: TextAlign.end,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            SizedBox(
              width: 84,
              child: Text(
                AppFormatters.money(creditTotal),
                textAlign: TextAlign.end,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
