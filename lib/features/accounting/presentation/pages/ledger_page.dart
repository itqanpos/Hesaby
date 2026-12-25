// lib/features/accounting/presentation/pages/ledger_page.dart

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../core/money/money.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../reports/domain/entities/report_document.dart';
import '../../../reports/domain/entities/report_period.dart';
import '../../../reports/presentation/widgets/report_page_scaffold.dart';
import '../../domain/entities/gl_account.dart';
import '../../domain/entities/ledger.dart';
import '../providers/accounting_providers.dart';
import '../widgets/ledger_table.dart';
import '../../../../shared/theme/report_palette.dart';

/// دفتر الأستاذ: حركات حساب واحد بالترتيب، برصيد جاري بعد كل حركة.
class LedgerPage extends ConsumerStatefulWidget {
  const LedgerPage({super.key});

  @override
  ConsumerState<LedgerPage> createState() => _LedgerPageState();
}

class _LedgerPageState extends ConsumerState<LedgerPage> {
  ReportPeriod _period = ReportPeriod.thisMonth();
  String? _accountCode;

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<GlAccount>> accountsAsync =
        ref.watch(glAccountsProvider);

    return accountsAsync.when(
      loading: () => ReportPageScaffold(
        onBack: () => context.go('/accounting'),
        title: 'دفتر الأستاذ',
        period: _period,
        onPeriodChanged: _noop,
        isLoading: true,
        body: const SizedBox.shrink(),
      ),
      error: (Object error, StackTrace stack) => ReportPageScaffold(
        onBack: () => context.go('/accounting'),
        title: 'دفتر الأستاذ',
        period: _period,
        onPeriodChanged: _noop,
        errorMessage: 'تعذّر تحميل دليل الحسابات.',
        onRetry: () => ref.invalidate(glAccountsProvider),
        body: const SizedBox.shrink(),
      ),
      data: (List<GlAccount> accounts) => _build(context, accounts),
    );
  }

  static void _noop(ReportPeriod _) {}

  Widget _build(BuildContext context, List<GlAccount> accounts) {
    final List<GlAccount> postable =
        accounts.where((GlAccount a) => a.isPostable).toList(growable: false);
    final String? code = _accountCode ??
        (postable.isNotEmpty ? postable.first.code : null);

    if (code == null) {
      return ReportPageScaffold(
        onBack: () => context.go('/accounting'),
        title: 'دفتر الأستاذ',
        period: _period,
        onPeriodChanged: _noop,
        body: const AppEmptyView(
          icon: Icons.menu_book_outlined,
          title: 'مفيش حسابات',
          message: 'دليل الحسابات فاضي — ابدأ بإعداد الشجرة الأول.',
        ),
      );
    }

    final ({DateTime from, DateTime to}) window = _window(_period);
    final AsyncValue<Ledger?> ledgerAsync = ref.watch(
      ledgerProvider(
        LedgerArgs(accountCode: code, from: window.from, to: window.to),
      ),
    );

    final Ledger? ledger = ledgerAsync.valueOrNull;
    return ReportPageScaffold(
      onBack: () => context.go('/accounting'),
      title: 'دفتر الأستاذ',
      period: _period,
      onPeriodChanged: (ReportPeriod value) => setState(() => _period = value),
      // مش بنعلّق الصفحة على اللودر: اختيار الحساب لازم يبان دايمًا،
      // وحركة الحساب بتحمّل جوّه الجسم.
      isLoading: false,
      errorMessage: ledgerAsync.hasError ? 'تعذّر تحميل حركة الحساب.' : null,
      onRetry: () => ref.invalidate(glAccountsProvider),
      emptyMessage: 'مفيش حركة على الحساب في الفترة دي.',
      // الديسكتوب بيرسم `desktopDocument` مش `body`؛ من غيره الشاشة كانت
      // بتطلع «مفيش حركة» على ويندوز حتى وفيه حركة (اتلقط في رندر 1366).
      desktopDocument: _buildDocument(
        ledger,
        '$code — ${_accountName(postable, code)}',
      ),
      // الشريط على الديسكتوب بيدّي كل فلتر عرضه من عنده؛ من غير عرض ثابت
      // الـdropdown بيطلع بعرض صفر (اتشاف في رندر 1366).
      desktopFilters: <Widget>[
        SizedBox(
          width: 280,
          child: _accountPicker(postable, code, compact: true),
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: _accountPicker(postable, code),
          ),
          if (ledger == null && ledgerAsync.isLoading)
            const Padding(
              padding: EdgeInsets.only(top: 40),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
          // الحساب اللي مالوش حركة في الفترة كان بيسيب الشاشة بيضا فاضية من غير
          // أي كلام (اتشاف في جولة التحقق 23/12 على 5401 و2201 و2101). الرسالة
          // بتقول للمستخدم إن ده طبيعي وإن فيه حاجة يعملها: يغيّر الحساب أو
          // يوسّع الفترة. نفس نص الرسالة اللي الديسكتوب بيعرضها.
          if (!ledgerAsync.isLoading &&
              !ledgerAsync.hasError &&
              (ledger == null || ledger.rows.isEmpty))
            const Expanded(
              child: AppEmptyView(
                icon: Icons.menu_book_outlined,
                title: 'مفيش حركة على الحساب',
                message: 'الحساب ده مالوش أي حركة في الفترة المختارة. '
                    'جرّب حساب تاني من القايمة فوق، أو وسّع الفترة.',
              ),
            ),
          if (ledger != null && ledger.rows.isNotEmpty) ...<Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: _SummaryBar(ledger: ledger),
            ),
            const SizedBox(height: AppSpacing.s8),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(ReportPalette.radius),
                    border: Border.all(
                      color: ReportPalette.divider,
                      width: 0.5,
                    ),
                  ),
                  child: LedgerTable(ledger: ledger),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String _accountName(List<GlAccount> accounts, String code) {
    for (final GlAccount account in accounts) {
      if (account.code == code) return account.name;
    }
    return '';
  }

  /// مستند التقرير اللي الديسكتوب بيرسمه: نفس أرقام وترتيب شاشة الموبايل.
  ReportDocument? _buildDocument(Ledger? ledger, String accountLabel) {
    if (ledger == null || ledger.rows.isEmpty) return null;
    String money(Money value) => AppFormatters.money(value.toDouble());
    return ReportDocument(
      title: 'دفتر الأستاذ',
      companyName: '—',
      generatedAt: DateTime.now(),
      periodLabel: _period.label,
      sections: <ReportSection>[
        ReportSection(
          kpis: <ReportKpi>[
            ReportKpi(label: 'رصيد افتتاحي', value: money(ledger.opening)),
            ReportKpi(label: 'إجمالي مدين', value: money(ledger.totalDebit)),
            ReportKpi(label: 'إجمالي دائن', value: money(ledger.totalCredit)),
            ReportKpi(
              label: 'الرصيد الختامي',
              value: money(ledger.closing),
              emphasized: true,
            ),
          ],
        ),
        ReportSection(
          title: accountLabel,
          table: ReportTable(
            headers: <String>[
              'التاريخ',
              'قيد',
              'البيان',
              'مدين',
              'دائن',
              'الرصيد',
            ],
            flex: <double>[1.1, 0.7, 2.6, 1, 1, 1.1],
            leftAlignedColumns: const <int>[3, 4, 5],
            rows: <List<String>>[
              for (final LedgerRow row in ledger.rows)
                <String>[
                  AppFormatters.date(row.date),
                  '#${row.entryNo}',
                  row.memo ?? row.sourceType,
                  row.debit.isZero ? '' : money(row.debit),
                  row.credit.isZero ? '' : money(row.credit),
                  money(row.running),
                ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _accountPicker(
    List<GlAccount> accounts,
    String code, {
    bool compact = false,
  }) {
    return DropdownButtonFormField<String>(
      initialValue: code,
      isExpanded: true,
      decoration: InputDecoration(
        // في شريط الديسكتوب مفيش مكان لعنوان عايم فوق الخانة (بيتقص)؛
        // بنستخدم hint جواها بدله.
        labelText: compact ? null : 'الحساب',
        hintText: compact ? 'الحساب' : null,
        isDense: true,
      ),
      items: <DropdownMenuItem<String>>[
        for (final GlAccount account in accounts)
          DropdownMenuItem<String>(
            value: account.code,
            child: Text('${account.code} — ${account.name}'),
          ),
      ],
      onChanged: (String? value) {
        if (value != null) {
          setState(() => _accountCode = value);
        }
      },
    );
  }

  static ({DateTime from, DateTime to}) _window(ReportPeriod period) {
    final DateTime now = DateTime.now();
    final DateTime toRaw = period.toDate ?? now;
    final DateTime fromRaw = period.fromDate ??
        DateTime(toRaw.year, toRaw.month, toRaw.day)
            .subtract(const Duration(days: 89));
    // **بداية اليوم، مش الوقت الحالي.** الفترة دي بتدخل في مفتاح
    // `ledgerProvider`، و`DateTime.now()` بيتغيّر مع كل build — فكل build
    // بيبقى مفتاح جديد، والـprovider بيعيد النداء، والصفحة تفضل على اللودر
    // في لوب مالوش نهاية (شوفناه على 758: ~3.5 طلب في الثانية).
    return (
      from: DateTime(fromRaw.year, fromRaw.month, fromRaw.day),
      to: DateTime(toRaw.year, toRaw.month, toRaw.day),
    );
  }
}

/// إجمالي مدين ودائن ورصيد آخر الفترة، باتجاه طبيعة الحساب.
class _SummaryBar extends StatelessWidget {
  const _SummaryBar({required this.ledger});

  final Ledger ledger;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final String direction =
        ledger.normalSide == GlNormalSide.debit ? 'مدين' : 'دائن';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(ReportPalette.radius),
        border: Border.all(color: ReportPalette.divider, width: 0.5),
      ),
      // أربع خلايا على 390 مش بتدخل في سطر: صفين اتنين.
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: _Cell(
                  label: 'رصيد افتتاحي',
                  value: AppFormatters.moneyPlain(ledger.opening.toDouble()),
                ),
              ),
              Container(width: 0.5, height: 30, color: ReportPalette.divider),
              Expanded(
                child: _Cell(
                  label: 'إجمالي مدين',
                  value: AppFormatters.moneyPlain(ledger.totalDebit.toDouble()),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s10),
          Row(
            children: <Widget>[
              Expanded(
                child: _Cell(
                  label: 'إجمالي دائن',
                  value:
                      AppFormatters.moneyPlain(ledger.totalCredit.toDouble()),
                ),
              ),
              Container(width: 0.5, height: 30, color: ReportPalette.divider),
              Expanded(
                child: _Cell(
                  label: 'الرصيد الختامي ($direction)',
                  value: AppFormatters.moneyPlain(
                    ledger.closing.units.abs() / Money.unitsPerUnit,
                  ),
                  emphasized: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({
    required this.label,
    required this.value,
    this.emphasized = false,
  });

  final String label;
  final String value;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          label,
          style: theme.textTheme.bodySmall
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: AppSpacing.s2),
        Text(
          value,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: emphasized ? FontWeight.w800 : FontWeight.w600,
            color: emphasized ? theme.colorScheme.primary : null,
          ),
        ),
      ],
    );
  }
}
