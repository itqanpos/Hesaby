// lib/features/accounting/presentation/pages/manual_entry_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../core/money/money.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../domain/entities/gl_account.dart';
import '../../domain/entities/journal_entry.dart';
import '../providers/accounting_providers.dart';
import 'manual_entry_desktop_layout.dart';

/// قيد يدوي: تاريخ وبيان وسطور مدينة ودائنة، وميتحفظش غير لو متوازن.
class ManualEntryPage extends ConsumerStatefulWidget {
  const ManualEntryPage({super.key});

  @override
  ConsumerState<ManualEntryPage> createState() => _ManualEntryPageState();
}

class _DraftLine {
  _DraftLine({this.isDebit = true});

  final TextEditingController amount = TextEditingController();
  String? accountCode;
  bool isDebit;
}

class _ManualEntryPageState extends ConsumerState<ManualEntryPage> {
  final TextEditingController _memo = TextEditingController();
  final List<_DraftLine> _lines = <_DraftLine>[
    _DraftLine(),
    _DraftLine(isDebit: false),
  ];
  DateTime _date = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _memo.dispose();
    for (final _DraftLine line in _lines) {
      line.amount.dispose();
    }
    super.dispose();
  }

  Money get _debitTotal => _lines
      .where((_DraftLine l) => l.isDebit)
      .fold(Money.zero, (Money sum, _DraftLine l) => sum + Money.parseOrZero(l.amount.text));

  Money get _creditTotal => _lines
      .where((_DraftLine l) => !l.isDebit)
      .fold(Money.zero, (Money sum, _DraftLine l) => sum + Money.parseOrZero(l.amount.text));

  bool get _balanced =>
      _debitTotal.units > 0 && _debitTotal == _creditTotal;

  Future<void> _save() async {
    final String? companyId = ref.read(activeCompanyIdProvider);
    if (companyId == null) {
      setState(() => _error = 'مفيش شركة مختارة.');
      return;
    }

    final List<JournalLine> lines = <JournalLine>[];
    for (final _DraftLine line in _lines) {
      final Money amount = Money.parseOrZero(line.amount.text);
      if (amount.units == 0 || line.accountCode == null) {
        continue;
      }
      lines.add(
        JournalLine(
          accountCode: line.accountCode!,
          debit: line.isDebit ? amount : Money.zero,
          credit: line.isDebit ? Money.zero : amount,
        ),
      );
    }

    final JournalEntryDraft draft = JournalEntryDraft(
      entryDate: _date,
      sourceType: 'manual',
      memo: _memo.text.trim().isEmpty ? null : _memo.text.trim(),
      lines: lines,
    );

    try {
      draft.validate();
    } catch (error) {
      setState(() => _error = error is JournalImbalanceException
          ? 'القيد مش متوازن: مدين ${AppFormatters.money(draft.totalDebit.toDouble())} '
              'مقابل دائن ${AppFormatters.money(draft.totalCredit.toDouble())}'
          : 'القيد محتاج سطور مدينة ودائنة بأرقام.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await AccountingActions(ref).postManualEntry(
        companyId: companyId,
        date: _date,
        memo: draft.memo ?? '',
        lines: lines,
        clientUuid: const Uuid().v4(),
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = '$error';
        });
      }
      return;
    }
    // القيد اترحّل: القفل بره الـtry.
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<GlAccount>> accountsAsync =
        ref.watch(glAccountsProvider);
    final List<GlAccount> accounts = (accountsAsync.valueOrNull ??
            const <GlAccount>[])
        .where((GlAccount a) => a.isPostable && a.isActive)
        .toList(growable: false);

    // الويندوز: السطور في جدول بأعمدة، والإجمالي والزرار فوق.
    if (isDeskLayout(context)) {
      return AppShell(
        hideAppBar: true,
        constrainContentWidth: false,
        applyHorizontalPadding: false,
        body: ManualEntryDesktopLayout(
          accounts: accounts,
          memoController: _memo,
          lines: <ManualEntryLineView>[
            for (final _DraftLine line in _lines)
              ManualEntryLineView(
                amount: line.amount,
                accountCode: line.accountCode,
                isDebit: line.isDebit,
              ),
          ],
          dateLabel: DateFormat('yyyy-MM-dd').format(_date),
          onPickDate: () async {
            final DateTime? picked = await showDatePicker(
              context: context,
              initialDate: _date,
              firstDate: DateTime(2020),
              lastDate: DateTime.now().add(const Duration(days: 1)),
            );
            if (picked != null) {
              setState(() => _date = picked);
            }
          },
          onChanged: () => setState(() {}),
          onAddLine: () => setState(() => _lines.add(_DraftLine())),
          onRemoveLine: (int index) => setState(() => _lines.removeAt(index)),
          onToggleSide: (int index) =>
              setState(() => _lines[index].isDebit = !_lines[index].isDebit),
          onSelectAccount: (int index, String? code) =>
              setState(() => _lines[index].accountCode = code),
          debitTotal: _debitTotal,
          creditTotal: _creditTotal,
          balanced: _balanced,
          onSave: _save,
          saving: _saving,
          error: _error,
        ),
      );
    }

    return AppShell(
      appBar: AppBar(
        title: const Text('قيد يدوي'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  DateFormat('yyyy-MM-dd').format(_date),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              TextButton.icon(
                onPressed: () async {
                  final DateTime? picked = await showDatePicker(
                    context: context,
                    initialDate: _date,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now().add(const Duration(days: 1)),
                  );
                  if (picked != null) {
                    setState(() => _date = picked);
                  }
                },
                icon: const Icon(Icons.event),
                label: const Text('التاريخ'),
              ),
            ],
          ),
          TextField(
            controller: _memo,
            decoration: const InputDecoration(labelText: 'البيان'),
          ),
          const SizedBox(height: AppSpacing.s16),
          for (int i = 0; i < _lines.length; i++) _lineRow(i, accounts),
          OutlinedButton.icon(
            onPressed: () => setState(() => _lines.add(_DraftLine())),
            icon: const Icon(Icons.add),
            label: const Text('سطر جديد'),
          ),
          const SizedBox(height: AppSpacing.s16),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'مدين ${AppFormatters.money(_debitTotal.toDouble())} · '
                  'دائن ${AppFormatters.money(_creditTotal.toDouble())}',
                  style: TextStyle(
                    color: _balanced
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
            ],
          ),
          if (_error != null) ...<Widget>[
            const SizedBox(height: AppSpacing.s12),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: AppSpacing.s16),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? '...' : 'ترحيل القيد'),
          ),
        ],
      ),
    );
  }

  Widget _lineRow(int index, List<GlAccount> accounts) {
    final _DraftLine line = _lines[index];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            flex: 4,
            child: DropdownButtonFormField<String>(
              value: line.accountCode,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'الحساب'),
              items: <DropdownMenuItem<String>>[
                for (final GlAccount account in accounts)
                  DropdownMenuItem<String>(
                    value: account.code,
                    child: Text(
                      '${account.code} ${account.name}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (String? value) =>
                  setState(() => line.accountCode = value),
            ),
          ),
          const SizedBox(width: AppSpacing.s8),
          Expanded(
            flex: 2,
            child: TextField(
              controller: line.amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'المبلغ'),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(width: AppSpacing.s8),
          IconButton(
            tooltip: line.isDebit ? 'مدين' : 'دائن',
            onPressed: () => setState(() => line.isDebit = !line.isDebit),
            icon: Text(
              line.isDebit ? 'مدين' : 'دائن',
              style: TextStyle(
                color: line.isDebit ? Colors.teal : Colors.deepOrange,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          IconButton(
            onPressed: _lines.length <= 2
                ? null
                : () => setState(() => _lines.removeAt(index)),
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
    );
  }
}
