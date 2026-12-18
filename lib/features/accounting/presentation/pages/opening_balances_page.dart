// lib/features/accounting/presentation/pages/opening_balances_page.dart

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/money/money.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../domain/entities/gl_account.dart';
import '../../domain/entities/journal_entry.dart';
import '../../domain/entities/opening_balances.dart';
import '../providers/accounting_providers.dart';
import 'opening_balances_desktop_layout.dart';

/// الأرصدة الافتتاحية: قيد واحد متوازن في بداية السنة المالية.
///
/// التاريخ اختياري دايمًا؛ بداية السنة المالية هي القيمة الافتراضية بس.
class OpeningBalancesPage extends ConsumerStatefulWidget {
  const OpeningBalancesPage({super.key});

  @override
  ConsumerState<OpeningBalancesPage> createState() =>
      _OpeningBalancesPageState();
}

class _OpeningBalancesPageState extends ConsumerState<OpeningBalancesPage> {
  final Map<String, TextEditingController> _debit =
      <String, TextEditingController>{};
  final Map<String, TextEditingController> _credit =
      <String, TextEditingController>{};
  DateTime? _asOf;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final TextEditingController c in _debit.values) {
      c.dispose();
    }
    for (final TextEditingController c in _credit.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _controller(
    Map<String, TextEditingController> map,
    String code,
  ) =>
      map.putIfAbsent(code, () => TextEditingController());

  Money _total(Map<String, TextEditingController> map) {
    Money sum = Money.zero;
    for (final TextEditingController c in map.values) {
      sum = sum + Money.parseOrZero(c.text);
    }
    return sum;
  }

  DateTime _defaultDate(int fiscalMonth) {
    final DateTime now = DateTime.now();
    final int year = now.month < fiscalMonth ? now.year - 1 : now.year;
    return DateTime(year, fiscalMonth, 1);
  }

  Future<void> _save() async {
    final String? companyId = ref.read(activeCompanyIdProvider);
    if (companyId == null) {
      setState(() => _error = 'مفيش شركة مختارة.');
      return;
    }

    final List<JournalLine> lines = <JournalLine>[];
    for (final String code in _debit.keys.toList()) {
      final Money d = Money.parseOrZero(_debit[code]!.text);
      final Money c = Money.parseOrZero(
          _credit[code]?.text ?? '');
      if (d.units > 0 && c.units > 0) {
        setState(() => _error = 'الحساب $code عليه مدين ودائن مع بعض.');
        return;
      }
      if (d.units > 0) {
        lines.add(JournalLine(accountCode: code, debit: d));
      } else if (c.units > 0) {
        lines.add(JournalLine(accountCode: code, credit: c));
      }
    }
    for (final String code in _credit.keys.toList()) {
      if (_debit.containsKey(code)) {
        continue;
      }
      final Money c = Money.parseOrZero(_credit[code]!.text);
      if (c.units > 0) {
        lines.add(JournalLine(accountCode: code, credit: c));
      }
    }

    if (lines.isEmpty) {
      setState(() => _error = 'مفيش أرصدة مدخلة.');
      return;
    }
    if (_total(_debit) != _total(_credit)) {
      setState(() => _error =
          'الأرصدة مش متوازنة: مدين ${AppFormatters.money(_total(_debit).toDouble())} '
          'مقابل دائن ${AppFormatters.money(_total(_credit).toDouble())}');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await AccountingActions(ref).postOpeningBalances(
        companyId: companyId,
        lines: lines,
        asOf: _asOf,
      );
      if (mounted) {
        setState(() => _saving = false);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = '$error';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<GlAccount>> accountsAsync =
        ref.watch(glAccountsProvider);
    final AsyncValue<OpeningBalances?> openingAsync =
        ref.watch(openingBalancesProvider);
    final int fiscalMonth = ref.watch(fiscalYearStartProvider).valueOrNull ?? 1;
    final DateTime date = _asOf ?? _defaultDate(fiscalMonth);

    // الويندوز: جدول حسابات بأعمدة مدين ودائن، والإجمالي ثابت تحت.
    if (isDeskLayout(context)) {
      return AppShell(
        hideAppBar: true,
        constrainContentWidth: false,
        applyHorizontalPadding: false,
        body: openingAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (Object error, StackTrace _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('$error', textAlign: TextAlign.center),
            ),
          ),
          data: (OpeningBalances? opening) {
            if (opening != null) {
              return _PostedView(opening: opening);
            }
            final List<GlAccount> accounts = (accountsAsync.valueOrNull ??
                    const <GlAccount>[])
                .where((GlAccount a) => a.isPostable && a.isActive)
                .toList(growable: false);
            if (accounts.isEmpty) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('مفيش دليل حسابات للشركة دي لسه.',
                      textAlign: TextAlign.center),
                ),
              );
            }
            return OpeningBalancesDesktopLayout(
              accounts: accounts,
              debitFor: (String code) => _controller(_debit, code),
              creditFor: (String code) => _controller(_credit, code),
              debitTotal: _total(_debit),
              creditTotal: _total(_credit),
              dateLabel: DateFormat('yyyy-MM-dd').format(date),
              onPickDate: () async {
                final DateTime? picked = await showDatePicker(
                  context: context,
                  initialDate: date,
                  firstDate: DateTime(2015),
                  lastDate: DateTime.now().add(const Duration(days: 1)),
                );
                if (picked != null) {
                  setState(() => _asOf = picked);
                }
              },
              onChanged: () => setState(() {}),
              onSave: _save,
              saving: _saving,
              error: _error,
            );
          },
        ),
      );
    }

    return AppShell(
      appBar: AppBar(
        title: const Text('الأرصدة الافتتاحية'),
        leading: BackButton(onPressed: () => context.go('/accounting')),
      ),
      body: openingAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object error, StackTrace _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('$error', textAlign: TextAlign.center),
          ),
        ),
        data: (OpeningBalances? opening) {
          if (opening != null) {
            return _PostedView(opening: opening);
          }
          final List<GlAccount> accounts = (accountsAsync.valueOrNull ??
                  const <GlAccount>[])
              .where((GlAccount a) => a.isPostable && a.isActive)
              .toList(growable: false);
          if (accounts.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('مفيش دليل حسابات للشركة دي لسه.',
                    textAlign: TextAlign.center),
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: <Widget>[
              ListTile(
                title: const Text('تاريخ الأرصدة'),
                subtitle: Text(DateFormat('yyyy-MM-dd').format(date)),
                trailing: TextButton.icon(
                  onPressed: () async {
                    final DateTime? picked = await showDatePicker(
                      context: context,
                      initialDate: date,
                      firstDate: DateTime(2015),
                      lastDate: DateTime.now().add(const Duration(days: 1)),
                    );
                    if (picked != null) {
                      setState(() => _asOf = picked);
                    }
                  },
                  icon: const Icon(Icons.event),
                  label: const Text('تغيير'),
                ),
              ),
              const Divider(),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Row(
                  children: <Widget>[
                    Expanded(child: Text('الحساب')),
                    SizedBox(width: 76, child: Text('مدين')),
                    SizedBox(width: 76, child: Text('دائن')),
                  ],
                ),
              ),
              for (final GlAccount account in accounts)
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          '${account.code} ${account.name}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      SizedBox(
                        width: 76,
                        child: TextField(
                          controller: _controller(_debit, account.code),
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: const InputDecoration(
                            isDense: true,
                            hintText: '0',
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 76,
                        child: TextField(
                          controller: _controller(_credit, account.code),
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: const InputDecoration(
                            isDense: true,
                            hintText: '0',
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ],
                  ),
                ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'مدين ${AppFormatters.money(_total(_debit).toDouble())} · '
                        'دائن ${AppFormatters.money(_total(_credit).toDouble())}',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: _total(_debit) == _total(_credit) &&
                                  _total(_debit).units > 0
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _ImbalanceHint(
                debit: _total(_debit).toDouble(),
                credit: _total(_credit).toDouble(),
                accounts: accounts,
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    _error!,
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? '...' : 'ترحيل الأرصدة الافتتاحية'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// After the opening entry is posted the form is replaced by it, so it cannot
/// be posted twice. To change it, reverse it and post again.
class _PostedView extends ConsumerWidget {
  const _PostedView({required this.opening});

  final OpeningBalances opening;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('الأرصدة الافتتاحية مرحّلة',
                    style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                Text('قيد #${opening.entryNo} — '
                    '${DateFormat('yyyy-MM-dd').format(opening.entryDate.toLocal())}'),
                const SizedBox(height: 4),
                Text('مدين ${AppFormatters.money(opening.debitTotal.toDouble())} · '
                    'دائن ${AppFormatters.money(opening.creditTotal.toDouble())}'),
                if (opening.debitTotal != opening.creditTotal)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'القيد مش متوازن!',
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'لتعديل الأرصدة: اعكس القيد الأول، وبعدها الشاشة هترجع للنموذج من جديد.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () async {
            try {
              await AccountingActions(ref).reverseEntry(opening.entryId);
            } catch (error) {
              if (context.mounted) {
                ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: Text('$error')));
              }
            }
          },
          icon: const Icon(Icons.undo),
          label: const Text('عكس الأرصدة الافتتاحية'),
        ),
      ],
    );
  }
}

/// تنبيه الفرق في الأرصدة الافتتاحية.
///
/// «الأرصدة مش متوازنة» لوحدها مش بتقول للمستخدم يعمل إيه. هنا بنقول الفرق
/// بالظبط، وعلى أي ناحية (مدين ولا دائن)، وبنقترح الحساب المقابل الافتراضي
/// (رأس المال 3101) — **من غير ما نمنع** أي حاجة: الترحيل نفسه لسه محتاج
/// توازن لأن القيد المزدوج ما ينفعش يتكتب ناقص.
class _ImbalanceHint extends StatelessWidget {
  const _ImbalanceHint({
    required this.debit,
    required this.credit,
    required this.accounts,
  });

  final double debit;
  final double credit;
  final List<GlAccount> accounts;

  @override
  Widget build(BuildContext context) {
    final double diff = debit - credit;
    if (diff.abs() < 0.005) {
      return const SizedBox.shrink();
    }

    final ThemeData theme = Theme.of(context);
    final bool debitHeavier = diff > 0;
    final String side = debitHeavier ? 'دائن' : 'مدين';
    final String amount = AppFormatters.money(diff.abs());

    // الحساب المقترح: رأس المال (3101) لو موجود، وإلا أول حساب من نوع حقوق.
    GlAccount? suggested;
    for (final GlAccount account in accounts) {
      if (account.code == '3101') {
        suggested = account;
        break;
      }
    }
    if (suggested == null) {
      for (final GlAccount account in accounts) {
        if (account.kind == GlAccountKind.equity) {
          suggested = account;
          break;
        }
      }
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.warning.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.warning.withValues(alpha: 0.30)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Icon(
                Icons.balance_outlined,
                size: 18,
                color: AppColors.warning,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  suggested == null
                      ? 'ناقص سطر $side بـ $amount عشان القيد يتوازن.'
                      : 'ناقص سطر $side بـ $amount — الحساب المقترح: '
                          '${suggested.code} ${suggested.name}.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.warning,
                    fontWeight: FontWeight.w600,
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
