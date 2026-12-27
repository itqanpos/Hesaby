// lib/features/accounting/presentation/pages/accounting_hub_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../app/router.dart';
import '../../../companies/domain/entities/member_permission.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/role_gate.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/entities/unposted_cash.dart';
import '../providers/accounting_providers.dart';
import '../widgets/ledger_table.dart';
import 'accounting_hub_desktop_layout.dart';
import '../../../../../shared/widgets/app_feedback.dart';
import '../../../../core/utils/post_commit.dart';

/// مدخل المحاسبة: أربع شاشات، وإعداد السنة المالية للشركة.
class AccountingHubPage extends ConsumerWidget {
  const AccountingHubPage({super.key});

  static const List<String> _months = <String>[
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];

  Future<void> _pickFiscalMonth(
    BuildContext context,
    WidgetRef ref,
    int current,
  ) async {
    final int? picked = await showDialog<int>(
      context: context,
      builder: (BuildContext context) => SimpleDialog(
        title: const Text('بداية السنة المالية'),
        children: <Widget>[
          for (int i = 0; i < _months.length; i++)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(i + 1),
              child: Row(
                children: <Widget>[
                  Icon(
                    i + 1 == current
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    size: 20,
                  ),
                  const SizedBox(width: AppSpacing.s12),
                  Text('١ ${_months[i]}'),
                ],
              ),
            ),
        ],
      ),
    );
    if (picked == null || picked == current) {
      return;
    }
    try {
      await ref.read(accountingRepositoryProvider).setFiscalYearStartMonth(
            ref.read(activeCompanyIdProvider) ?? '',
            picked,
          );
    } catch (error) {
      if (context.mounted) {
        showAppMessage(context, '$error', kind: AppMessageKind.error);
      }
      return;
    }
    // الشهر اتسجل: تحديث الشاشة بعد الكتابة، مش جوه الـtry.
    PostCommit.runSync(
      'تحديث بداية السنة المالية',
      () => ref.invalidate(fiscalYearStartProvider),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<int> fiscalAsync = ref.watch(fiscalYearStartProvider);
    final bool canEditFiscal =
        memberCan(ref, MemberPermission.settingsCompany);

    // الويندوز: كروت الشاشات في شبكة بدل القايمة الطويلة.
    if (isDeskLayout(context)) {
      return AppShell(
        hideAppBar: true,
        constrainContentWidth: false,
        applyHorizontalPadding: false,
        body: AccountingHubDesktopLayout(
          fiscalYearLabel: fiscalAsync.when(
            data: (int month) => 'تبدأ في ١ ${_months[month - 1]}',
            loading: () => '...',
            error: (Object error, StackTrace _) => 'تعذّر القراءة',
          ),
          canEditFiscalYear: canEditFiscal,
          onPickFiscalMonth: () => _pickFiscalMonth(
            context,
            ref,
            fiscalAsync.valueOrNull ?? 1,
          ),
          entries: <AccountingHubEntry>[
            // المصروفات من هنا، مش من الإعدادات (قرار 19 ديسمبر).
            if (memberCan(ref, MemberPermission.expensesView))
              AccountingHubEntry(
                icon: Icons.receipt_long_outlined,
                color: AppColors.warningFgStrong,
                title: 'المصروفات',
                subtitle: 'الإيجار والكهرباء والصيانة ومصاريف التشغيل',
                group: 'المصاريف',
                onTap: () => context.goNamed(AppRouter.expensesName),
              ),
            AccountingHubEntry(
              group: 'دفاتر وإعدادات',
              icon: Icons.account_tree_outlined,
              color: AppColors.tealAction,
              title: 'دليل الحسابات',
              subtitle: 'الأصول والخصوم والإيرادات والمصروفات',
              onTap: () => context.goNamed(AppRouter.accountingChartName),
            ),
            AccountingHubEntry(
              icon: Icons.menu_book_outlined,
              color: DeskColors.invoice,
              title: 'دفتر اليومية',
              subtitle: 'كل قيد بطرفيه، وقيد يدوي',
              onTap: () => context.goNamed(AppRouter.accountingJournalName),
            ),
            AccountingHubEntry(
              icon: Icons.menu_book_outlined,
              color: AppColors.tealStrong,
              title: 'دفتر الأستاذ',
              subtitle: 'حركة حساب واحد بالرصيد الجاري',
              onTap: () =>
                  context.goNamed(AppRouter.accountingLedgerName),
            ),
            AccountingHubEntry(
              icon: Icons.report_problem_outlined,
              color: DeskColors.danger,
              title: 'أخطاء الترحيل',
              subtitle: 'مستندات اتحفظت من غير قيد',
              onTap: () => context.goNamed(AppRouter.accountingErrorsName),
            ),
            AccountingHubEntry(
              icon: Icons.flag_outlined,
              color: const Color(0xFF8D6E63),
              title: 'الأرصدة الافتتاحية',
              subtitle: 'قيد واحد متوازن في بداية السنة',
              onTap: () => context.goNamed(AppRouter.accountingOpeningName),
            ),
            AccountingHubEntry(
              icon: Icons.balance_outlined,
              color: AppColors.info,
              title: 'ميزان المراجعة',
              subtitle: 'أرصدة افتتاحية وحركة وأرصدة ختامية',
              onTap: () =>
                  context.goNamed(AppRouter.accountingTrialBalanceName),
            ),
            AccountingHubEntry(
              icon: Icons.trending_up_outlined,
              color: DeskColors.success,
              title: 'الأرباح والخسائر',
              subtitle: 'الإيرادات في مواجهة التكاليف',              // الأرباح والخسائر شاشة تقارير ليها مدخلين: من هنا بنروح
              // ليها كراوت حقيقي (المسار بيتغيّر والتحديث بيفضل عليها)،
              // والرجوع جوّاها بيرجع للمحاسبة لأنها جاية بالـgo.
              onTap: () =>
                  context.goNamed(AppRouter.reportProfitLossName),
            ),
            AccountingHubEntry(
              icon: Icons.account_balance_outlined,
              color: AppColors.dangerDeep,
              title: 'الميزانية',
              subtitle: 'الأصول في مواجهة الخصوم وحقوق الملكية',
              onTap: () =>
                  context.goNamed(AppRouter.accountingBalanceSheetName),
            ),
            AccountingHubEntry(
              icon: Icons.trending_up_outlined,
              color: AppColors.success,
              title: 'قائمة الدخل',
              subtitle: 'الإيرادات والمصروفات من الدفاتر',
              onTap: () => context
                  .goNamed(AppRouter.accountingIncomeStatementName),
            ),
            AccountingHubEntry(
              icon: Icons.receipt_outlined,
              color: AppColors.warningFgStrong,
              title: 'ضريبة القيمة المضافة',
              subtitle: 'المخرجات والمدخلات ومطابقة الفواتير',
              onTap: () => context.goNamed(AppRouter.accountingVatName),
            ),
          ],
        ),
      );
    }

    return AppShell(
      appBar: AppBar(title: const Text('المحاسبة')),
      body: ListView(
        padding: const EdgeInsets.only(top: 8, bottom: 24),
        children: <Widget>[
          // سطر واحد بس، وبيبان لما يكون فيه حركة خزنة بلا قيد فعلًا.
          // لو صفر مفيش كارت خالص — مفيش ضوضاء.
          const _UnpostedCashCard(),
          // بداية السنة المالية إعداد شركة مش عملية محاسبة (بتكتب
          // fiscal_year_start_month في company_settings)، فشرطها
          // settings.company — نفس شرط gl_set_fiscal_year في السيرفر.
          if (memberCan(ref, MemberPermission.settingsCompany))
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: ListTile(
                leading: const Icon(Icons.event_repeat_outlined),
                title: const Text('بداية السنة المالية'),
                subtitle: Text(
                  fiscalAsync.when(
                    data: (int month) => 'تبدأ في ١ ${_months[month - 1]}',
                    loading: () => '...',
                    error: (Object error, StackTrace _) => 'تعذّر القراءة',
                  ),
                ),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => _pickFiscalMonth(
                  context,
                  ref,
                  fiscalAsync.valueOrNull ?? 1,
                ),
              ),
            ),
          _Tile(
            icon: Icons.account_tree_outlined,
            color: AppColors.tealAction,
            title: 'دليل الحسابات',
            subtitle: 'الأصول والخصوم والإيرادات والمصروفات',
            routeName: AppRouter.accountingChartName,
          ),
          _Tile(
            icon: Icons.menu_book_outlined,
            color: DeskColors.invoice,
            title: 'دفتر اليومية',
            subtitle: 'كل قيد بطرفيه، وقيد يدوي',
            routeName: AppRouter.accountingJournalName,
          ),
          _Tile(
            icon: Icons.report_problem_outlined,
            color: DeskColors.danger,
            title: 'أخطاء الترحيل',
            subtitle: 'مستندات اتحفظت من غير قيد',
            routeName: AppRouter.accountingErrorsName,
          ),
          _Tile(
            icon: Icons.flag_outlined,
            color: const Color(0xFF8D6E63),
            title: 'الأرصدة الافتتاحية',
            subtitle: 'قيد واحد متوازن في بداية السنة',
            routeName: AppRouter.accountingOpeningName,
          ),
          _Tile(
            icon: Icons.menu_book_outlined,
            color: AppColors.tealStrong,
            title: 'دفتر الأستاذ',
            subtitle: 'حركة حساب واحد بالرصيد الجاري',
            routeName: AppRouter.accountingLedgerName,
          ),
          _Tile(
            icon: Icons.balance_outlined,
            color: AppColors.info,
            title: 'ميزان المراجعة',
            subtitle: 'أرصدة افتتاحية وحركة وأرصدة ختامية',
            routeName: AppRouter.accountingTrialBalanceName,
          ),
          _Tile(
            icon: Icons.trending_up_outlined,
            color: DeskColors.success,
            title: 'الأرباح والخسائر',
            subtitle: 'الإيرادات في مواجهة التكاليف',
            routeName: AppRouter.reportProfitLossName,
          ),
          _Tile(
            icon: Icons.account_balance_outlined,
            color: AppColors.dangerDeep,
            title: 'الميزانية',
            subtitle: 'الأصول في مواجهة الخصوم وحقوق الملكية',
            routeName: AppRouter.accountingBalanceSheetName,
          ),
          _Tile(
            icon: Icons.summarize_outlined,
            color: AppColors.success,
            title: 'قائمة الدخل',
            subtitle: 'الإيرادات والمصروفات من الدفاتر',
            routeName: AppRouter.accountingIncomeStatementName,
          ),
          _Tile(
            icon: Icons.receipt_outlined,
            color: AppColors.warningFgStrong,
            title: 'ضريبة القيمة المضافة',
            subtitle: 'المخرجات والمدخلات ومطابقة الفواتير',
            routeName: AppRouter.accountingVatName,
          ),
          // المصروفات من هنا، مش من الإعدادات (قرار 19 ديسمبر). آخر القايمة
          // عن قصد: الترتيب اللي فوق زي ما هو، فمفيش كارت بيتزحزح عن مكانه.
          if (memberCan(ref, MemberPermission.expensesView)) ...<Widget>[
            const SizedBox(height: AppSpacing.s10),
            const _GroupLabel('المصاريف'),
            _Tile(
              icon: Icons.receipt_long_outlined,
              color: AppColors.warningFgStrong,
              title: 'المصروفات',
              subtitle: 'الإيجار والكهرباء والصيانة ومصاريف التشغيل',
              routeName: AppRouter.expensesName,
            ),
          ],
        ],
      ),
    );
  }
}

/// عنوان مجموعة في قايمة الموبايل.
class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
      child: Text(
        title,
        style: theme.textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w800,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.routeName,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final String routeName;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.12),
          child: Icon(icon, color: color),
        ),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => context.goNamed(routeName),
      ),
    );
  }
}

/// «N حركة نقدية بلا قيد» — سطر واحد، وقايمة عند الضغط.
///
/// الحركة بتتحفظ والفلوس بتتحرك، ولو قيدها ماجاتش الدفتر بيشوف طرف واحد
/// والرصيد يطلع غلط. السطر ده بيقول للمستخدم فيه كام، بدل ما يلاقي رقم
/// غريب من غير تفسير.
class _UnpostedCashCard extends ConsumerWidget {
  const _UnpostedCashCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<UnpostedCashRow> rows =
        ref.watch(unpostedCashProvider).valueOrNull ??
            const <UnpostedCashRow>[];
    if (rows.isEmpty) {
      return const SizedBox.shrink();
    }

    final int total = rows.fold<int>(
      0,
      (int sum, UnpostedCashRow row) => sum + row.movements,
    );
    if (total == 0) {
      return const SizedBox.shrink();
    }

    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Material(
        color: scheme.errorContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _showDetails(context, rows),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: <Widget>[
                Icon(Icons.link_off, size: 18, color: scheme.error),
                const SizedBox(width: AppSpacing.s8),
                Expanded(
                  child: Text(
                    '$total حركة نقدية بلا قيد',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Icon(Icons.chevron_left, size: 18, color: scheme.error),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showDetails(BuildContext context, List<UnpostedCashRow> rows) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext context) {
        final ThemeData theme = Theme.of(context);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'حركات نقدية بلا قيد',
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: AppSpacing.s4),
                Text(
                  'اتسجلت في الخزنة من غير قيد محاسبي، فالدفتر مش شايفها.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: AppSpacing.s12),
                for (final UnpostedCashRow row in rows)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            ledgerSourceLabel(row.sourceType),
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                        Text(
                          '${row.movements}',
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(width: AppSpacing.s12),
                        Text(
                          AppFormatters.money(row.amount.toDouble()),
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
