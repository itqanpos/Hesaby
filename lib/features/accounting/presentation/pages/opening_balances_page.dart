// lib/features/accounting/presentation/pages/opening_balances_page.dart

import '../../../../core/time/app_clock.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../shared/widgets/app_empty.dart';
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
import '../../../cash/domain/entities/cash_entities.dart';
import '../../../cash/presentation/providers/cash_providers.dart';
import '../../../reports/domain/entities/inventory_reports.dart';
import '../../../reports/presentation/providers/reports_providers.dart';
import '../../../sales/domain/entities/sale_entities.dart';
import '../../../sales/presentation/providers/sales_providers.dart';
import '../../../suppliers/presentation/providers/supplier_stats_providers.dart';
import '../../domain/opening_balance_suggestion.dart';
import '../../domain/entities/opening_balances.dart';
import '../providers/accounting_providers.dart';
import 'opening_balances_desktop_layout.dart';
import '../../../../../shared/widgets/app_feedback.dart';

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
  bool _calculating = false;
  String? _error;
  String? _note;
  String? _info;

  /// التوليد الأوتوماتيك بيحصل مرة واحدة أول ما الشاشة تفتح.
  bool _autoFilled = false;

  /// مؤقّت سقف قراءة الأرصدة (١٥ ثانية).
  ///
  /// `Future.timeout` بيسيب تايمره شغال لحد ما الـfuture يكمل: لو الشاشة
  /// اتقفلت والأرصدة لسه بتحمّل، التايمر بيفضل معلّق بعد `dispose` — تسريب
  /// حقيقي (وفي التستات بيطلع «Timer is still pending»). بنحتفظ بالمؤقّت هنا
  /// عشان نلغيه مع الشاشة.
  Timer? _calcDeadline;

  /// بيقفل الـfuture اللي `_calculateFromCurrent` مستنيه، فمفيش `await` بيفضل
  /// معلّق بعد `dispose`.
  void Function()? _abortCalculation;

  @override
  void initState() {
    super.initState();
    // أول فريم بس: لو الشركة عندها قيد افتتاحي محفوظ، أو المستخدم بدأ يكتب،
    // مش بنلمس أي خانة.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // الشاشة ممكن تكون اتقفلت قبل الفريم الأول (تنقّل سريع): مش بنبدأ
      // أي قراءة أصلًا.
      if (!mounted) {
        return;
      }
      _autoFillOnce();
    });
  }

  /// «تتولد أوتوماتيك من وضع الشركة»: نفس زرار «احسب من الوضع الحالي»، بس
  /// بيتنفذ لوحده أول ما الشاشة تفتح **لو مفيش قيد افتتاحي محفوظ**.
  ///
  /// ليه الأول وبس: بعد ما المستخدم يرحّل مرة، الخانات بتيجي من القيد المحفوظ،
  /// والتشغيل التاني كان هيمسح تعديلاته اليدوية. والترحيل نفسه لسه زرار لوحده
  /// — التوليد بيملا معاينة، مش بيرحّل.
  Future<void> _autoFillOnce() async {
    if (_autoFilled || !mounted) {
      return;
    }
    _autoFilled = true;

    OpeningBalances? saved;
    try {
      saved = await ref.read(openingBalancesProvider.future);
    } catch (_) {
      // مقدرناش نعرف إذا كان فيه قيد محفوظ: مانلمسش الخانات، المستخدم
      // يقدر يدوس «احسب» بنفسه. التخمين هنا معناه مسح شغل يدوي.
      return;
    }
    if (!mounted) {
      return;
    }
    // قيد محفوظ فيه أرقام = شغل المستخدم، مانلمسوش.
    //
    // قيد محفوظ كله أصفار (زي اللي محمد شافه: تاريخ 2026-01-01 وكل الحسابات
    // صفر) مش شغل مستخدم — ده أثر فتح الشاشة قبل ما التوليد الأوتوماتيك
    // يتعمل. بنتعامل معاه كإنه مش موجود، فالمعاينة بتتملا من الوضع الحالي.
    // الترحيل لسه زرار لوحده، فمفيش أي حفظ بيحصل من غير كلمة المستخدم.
    if (saved != null &&
        !(saved.debitTotal.isZero && saved.creditTotal.isZero)) {
      return;
    }
    if (_hasAnyInput) {
      return;
    }
    // مفيش شركة مختارة: مفيش «وضع حالي» نقراه. الشاشة بتقول للمستخدم يدخل
    // الأرصدة بنفسه بدل ما تفضل معلّقة على مزوّدات مربوطة بشركة مش موجودة
    // (ونفس الرسالة اللي كانت بتطلع لما القراءة ترجع فاضية). زرار «احسب»
    // لسه بيحاول يقرا لو المستخدم داسه.
    if (ref.read(activeCompanyIdProvider) == null) {
      final OpeningSuggestion nothingToRead = suggestOpeningBalances(
        stockValue: 0,
        cashTotal: 0,
        receivables: 0,
        payables: 0,
        accountCodes: const <String>{},
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _note = nothingToRead.warnings.isEmpty
            ? null
            : nothingToRead.warnings.join('\n');
        _info = nothingToRead.notes.isEmpty
            ? null
            : nothingToRead.notes.join('\n');
      });
      return;
    }
    await _calculateFromCurrent();
  }

  @override
  void dispose() {
    // مفيش تايمر ولا `await` بيفضل شغال بعد ما الشاشة تتقفل.
    _abortCalculation?.call();
    _calcDeadline?.cancel();
    _calcDeadline = null;
    _abortCalculation = null;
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
    final DateTime now = AppClock.now();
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
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = '$error';
        });
      }
      return;
    }
    // الأرصدة الافتتاحية اترحلت: تحديث الواجهة بره الـtry.
    if (mounted) {
      setState(() => _saving = false);
    }
  }

  bool get _hasAnyInput {
    bool any(Map<String, TextEditingController> map) => map.values
        .any((TextEditingController c) => c.text.trim().isNotEmpty);
    return any(_debit) || any(_credit);
  }

  /// سقف زمني بمؤقّت في إيدنا — بديل `.timeout()` اللي تايمره بيفضل معلّق
  /// بعد `dispose` لما الـfuture مايكملش.
  Future<T> _withDeadline<T>(Future<T> future, Duration limit) {
    final Completer<T> result = Completer<T>();
    void release() {
      _calcDeadline?.cancel();
      _calcDeadline = null;
      _abortCalculation = null;
    }

    _calcDeadline = Timer(limit, () {
      release();
      if (!result.isCompleted) {
        result.completeError(TimeoutException('read deadline', limit));
      }
    });
    _abortCalculation = () {
      release();
      if (!result.isCompleted) {
        result.completeError(TimeoutException('page disposed', limit));
      }
    };
    future.then(
      (T value) {
        release();
        if (!result.isCompleted) {
          result.complete(value);
        }
      },
      onError: (Object error, StackTrace stack) {
        release();
        if (!result.isCompleted) {
          result.completeError(error, stack);
        }
      },
    );
    return result.future;
  }

  /// «احسب من الوضع الحالي»: بيقرا المخزون والنقدية والعملاء والموردين،
  /// ويملا الخانات كمعاينة بس. مفيش ترحيل من هنا — الترحيل زراره لوحده.
  Future<void> _calculateFromCurrent() async {
    if (_calculating || !mounted) {
      return;
    }
    setState(() {
      _calculating = true;
      _error = null;
      _note = null;
      _info = null;
    });
    try {
      // الأربعة بيتقروا مع بعض مش واحد ورا التاني، وبسقف 15 ثانية:
      // لو واحد منهم علّق، الزرار مايفضلش «...» للأبد.
      final (StockValuationReport stock, CashOverview cash,
          List<Customer> customers,
          Map<String, SupplierBalance> suppliers) = await _withDeadline(
        (
          ref.read(stockValuationProvider.future),
          ref.read(cashOverviewProvider.future),
          ref.read(customersProvider.future),
          ref.read(supplierBalancesProvider.future),
        ).wait,
        const Duration(seconds: 15),
      );
      final List<GlAccount> accounts =
          ref.read(glAccountsProvider).valueOrNull ?? const <GlAccount>[];

      // الإجمالي مش الصافي: الأرصدة المعكوسة (عميل دفع زيادة، مورد دفعنا له
      // زيادة) بترحّل في الجهة المقابلة بدل ما تتشال وتتحوّل لرأس مال.
      double receivablesDebit = 0;
      double customerCredits = 0;
      for (final Customer c in customers) {
        if (c.balance > 0) {
          receivablesDebit += c.balance;
        } else if (c.balance < 0) {
          customerCredits += -c.balance;
        }
      }
      double payablesCredit = 0;
      double supplierDebits = 0;
      for (final SupplierBalance b in suppliers.values) {
        if (b.balance > 0) {
          payablesCredit += b.balance;
        } else if (b.balance < 0) {
          supplierDebits += -b.balance;
        }
      }

      final OpeningSuggestion suggestion = suggestOpeningBalances(
        stockValue: stock.totalValue,
        cashTotal: cash.totalBalance,
        receivables: receivablesDebit,
        payables: payablesCredit,
        customerCredits: customerCredits,
        supplierDebits: supplierDebits,
        accountCodes: accounts.map((GlAccount a) => a.code).toSet(),
      );

      for (final TextEditingController c in _debit.values) {
        c.text = '';
      }
      for (final TextEditingController c in _credit.values) {
        c.text = '';
      }
      for (final OpeningSuggestionLine line in suggestion.lines) {
        if (line.isDebit) {
          _controller(_debit, line.code).text = line.debit.toStringAsFixed(2);
        } else {
          _controller(_credit, line.code).text = line.credit.toStringAsFixed(2);
        }
      }

      if (!mounted) {
        return;
      }
      setState(() {
        _calculating = false;
        _note =
            suggestion.warnings.isEmpty ? null : suggestion.warnings.join('\n');
        _info = suggestion.notes.isEmpty ? null : suggestion.notes.join('\n');
      });
    } on TimeoutException {
      if (!mounted) {
        return;
      }
      setState(() {
        _calculating = false;
        _error = 'مقدرتش أقرا الأرصدة في الوقت المناسب، جرّب تاني.';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _calculating = false;
        _error = 'مقدرتش أقرا الأرصدة، جرّب تاني.';
      });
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
              return OpeningPostedView(opening: opening);
            }
            final List<GlAccount> accounts = (accountsAsync.valueOrNull ??
                    const <GlAccount>[])
                .where((GlAccount a) => a.isPostable && a.isActive)
                .toList(growable: false);
            if (accounts.isEmpty) {
              return const AppEmptyView(
                icon: Icons.account_tree_outlined,
                message: 'مفيش دليل حسابات للشركة دي لسه.',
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
              onCalculate: _calculateFromCurrent,
              calculating: _calculating,
              note: _note,
              info: _info,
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
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // إجراء الترحيل في صف لوحده فوق القايمة مباشرة — مش في الهيدر ولا
          // آخر القايمة. بيختفي بعد الترحيل (شاشة الأرصدة المرحّلة بتحل محلها).
          if (openingAsync.valueOrNull == null)
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.s16, AppSpacing.s12, AppSpacing.s16, AppSpacing.s8),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: FilledButton(
                  onPressed:
                      (openingAsync.isLoading || _saving) ? null : _save,
                  child: Text(_saving ? '...' : 'ترحيل الأرصدة الافتتاحية'),
                ),
              ),
            ),
          Expanded(
            child: openingAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object error, StackTrace _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('$error', textAlign: TextAlign.center),
          ),
        ),
        data: (OpeningBalances? opening) {
          if (opening != null) {
            return OpeningPostedView(opening: opening);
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
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: <Widget>[
                    TextButton.icon(
                      onPressed: _calculating ? null : _calculateFromCurrent,
                      icon: const Icon(Icons.calculate_outlined, size: AppSpacing.s18),
                      label: Text(_calculating
                          ? '...'
                          : (_hasAnyInput
                              ? 'احسب من جديد'
                              : 'احسب من الوضع الحالي')),
                    ),
                  ],
                ),
              ),
              if (_info != null)
                Container(
                  margin: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.s16, vertical: AppSpacing.s4),
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.s12, vertical: AppSpacing.s8),
                  decoration: BoxDecoration(
                    // معلومة مش خطأ: سطح محايد، مش أحمر.
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(AppSpacing.s8),
                  ),
                  child: Text(
                    _info!,
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: AppFontSize.f12),
                  ),
                ),
              if (_note != null)
                Container(
                  margin:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _note!,
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.onErrorContainer,
                        fontSize: AppFontSize.f12),
                  ),
                ),
              const Divider(),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Row(
                  children: <Widget>[
                    Expanded(flex: 3, child: Text('الحساب')),
                    Expanded(flex: 2, child: Text('مدين', textAlign: TextAlign.end)),
                    SizedBox(width: AppSpacing.s8),
                    Expanded(flex: 2, child: Text('دائن', textAlign: TextAlign.end)),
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
                        flex: 3,
                        child: Text(
                          '${account.code} ${account.name}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      // الخانات بتاخد نصيب من عرض السطر بدل 76px ثابتة:
                      // الأرقام الكبيرة (20,757.00) كانت بتتقص.
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _controller(_debit, account.code),
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          textAlign: TextAlign.end,
                          style: Theme.of(context).textTheme.bodyMedium,
                          decoration: const InputDecoration(
                            isDense: true,
                            hintText: '0',
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.s8),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _controller(_credit, account.code),
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          textAlign: TextAlign.end,
                          style: Theme.of(context).textTheme.bodyMedium,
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
            ],
          );
        },
      ),
          ),
        ],
      ),
    );
  }
}

/// After the opening entry is posted the form is replaced by it, so it cannot
/// be posted twice. To change it, reverse it and post again.
class OpeningPostedView extends ConsumerWidget {
  const OpeningPostedView({required this.opening, super.key});

  final OpeningBalances opening;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final String? companyId = ref.watch(activeCompanyIdProvider);
    final AsyncValue<List<OpeningLine>> linesAsync = companyId == null
        ? const AsyncValue<List<OpeningLine>>.data(<OpeningLine>[])
        : ref.watch(openingLinesProvider(companyId));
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
                const SizedBox(height: AppSpacing.s8),
                Text('قيد #${opening.entryNo} — '
                    '${DateFormat('yyyy-MM-dd').format(opening.entryDate.toLocal())}'),
                const SizedBox(height: AppSpacing.s4),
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
        const SizedBox(height: AppSpacing.s8),
        // السطور نفسها: «مرحّل» + إجمالي واحد مش معلومة كافية. المستخدم لازم
        // يشوف المخزون والعملاء والنقدية والموردين بأرقامهم.
        linesAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.s12),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (Object error, StackTrace _) => Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.s8),
            child: Row(
              children: <Widget>[
                const Expanded(
                  child: Text('مش قادر أجيب سطور القيد'),
                ),
                TextButton(
                  onPressed: () {
                    if (companyId != null) {
                      ref.invalidate(openingLinesProvider(companyId));
                    }
                  },
                  child: const Text('إعادة المحاولة'),
                ),
              ],
            ),
          ),
          data: (List<OpeningLine> lines) {
            if (lines.isEmpty) {
              return const SizedBox.shrink();
            }
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text('تفصيل الحسابات',
                        style: theme.textTheme.titleSmall),
                    const SizedBox(height: AppSpacing.s8),
                    // عناوين الأعمدة: من غيرها المستخدم بيشوف رقمين جانب بعض
                    // ومايعرفش أنهي مدين وأنهي دائن.
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.s6),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            flex: 4,
                            child: Text('الحساب',
                                style: theme.textTheme.labelMedium),
                          ),
                          Expanded(
                            flex: 3,
                            child: Text('مدين',
                                textAlign: TextAlign.right,
                                style: theme.textTheme.labelMedium),
                          ),
                          Expanded(
                            flex: 3,
                            child: Text('دائن',
                                textAlign: TextAlign.right,
                                style: theme.textTheme.labelMedium),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    const SizedBox(height: AppSpacing.s6),
                    for (final OpeningLine line in lines)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.s6),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              flex: 4,
                              child: Text(
                                '${line.accountCode} — ${line.accountName}',
                                style: theme.textTheme.bodyMedium,
                              ),
                            ),
                            Expanded(
                              flex: 3,
                              child: Text(
                                AppFormatters.money(line.debit),
                                textAlign: TextAlign.right,
                                style: theme.textTheme.bodyMedium,
                              ),
                            ),
                            Expanded(
                              flex: 3,
                              child: Text(
                                AppFormatters.money(line.credit),
                                textAlign: TextAlign.right,
                                style: theme.textTheme.bodyMedium,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: AppSpacing.s8),
        Text(
          'لتعديل الأرصدة: اعكس القيد الأول، وبعدها الشاشة هترجع للنموذج من جديد.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: AppSpacing.s16),
        OutlinedButton.icon(
          onPressed: () async {
            try {
              await AccountingActions(ref).reverseEntry(opening.entryId);
            } catch (error) {
              if (context.mounted) {
                showAppMessage(context, '$error', kind: AppMessageKind.error);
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
      padding: const EdgeInsets.fromLTRB(AppSpacing.s16, AppSpacing.s0, AppSpacing.s16, AppSpacing.s8),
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
              const SizedBox(width: AppSpacing.s8),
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
