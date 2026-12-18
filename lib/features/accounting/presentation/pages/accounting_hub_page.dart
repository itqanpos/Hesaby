// lib/features/accounting/presentation/pages/accounting_hub_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../companies/domain/entities/member_permission.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/role_gate.dart';
import '../providers/accounting_providers.dart';
import 'accounting_hub_desktop_layout.dart';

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
                  const SizedBox(width: 12),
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
      ref.invalidate(fiscalYearStartProvider);
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$error')),
        );
      }
    }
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
            AccountingHubEntry(
              icon: Icons.account_tree_outlined,
              color: const Color(0xFF0F7B6C),
              title: 'دليل الحسابات',
              subtitle: 'الأصول والخصوم والإيرادات والمصروفات',
              onTap: () => context.pushNamed(AppRouter.accountingChartName),
            ),
            AccountingHubEntry(
              icon: Icons.menu_book_outlined,
              color: const Color(0xFF6A1B9A),
              title: 'دفتر اليومية',
              subtitle: 'كل قيد بطرفيه، وقيد يدوي',
              onTap: () => context.pushNamed(AppRouter.accountingJournalName),
            ),
            AccountingHubEntry(
              icon: Icons.menu_book_outlined,
              color: const Color(0xFF00695C),
              title: 'دفتر الأستاذ',
              subtitle: 'حركة حساب واحد بالرصيد الجاري',
              onTap: () =>
                  context.pushNamed(AppRouter.accountingLedgerName),
            ),
            AccountingHubEntry(
              icon: Icons.report_problem_outlined,
              color: const Color(0xFFC62828),
              title: 'أخطاء الترحيل',
              subtitle: 'مستندات اتحفظت من غير قيد',
              onTap: () => context.pushNamed(AppRouter.accountingErrorsName),
            ),
            AccountingHubEntry(
              icon: Icons.flag_outlined,
              color: const Color(0xFF8D6E63),
              title: 'الأرصدة الافتتاحية',
              subtitle: 'قيد واحد متوازن في بداية السنة',
              onTap: () => context.pushNamed(AppRouter.accountingOpeningName),
            ),
            AccountingHubEntry(
              icon: Icons.balance_outlined,
              color: const Color(0xFF0288D1),
              title: 'ميزان المراجعة',
              subtitle: 'أرصدة افتتاحية وحركة وأرصدة ختامية',
              onTap: () =>
                  context.pushNamed(AppRouter.accountingTrialBalanceName),
            ),
            AccountingHubEntry(
              icon: Icons.trending_up_outlined,
              color: const Color(0xFF2E7D32),
              title: 'الأرباح والخسائر',
              subtitle: 'الإيرادات في مواجهة التكاليف',
              onTap: () =>
                  context.pushNamed(AppRouter.reportProfitLossName),
            ),
            AccountingHubEntry(
              icon: Icons.account_balance_outlined,
              color: const Color(0xFFB71C1C),
              title: 'الميزانية',
              subtitle: 'الأصول في مواجهة الخصوم وحقوق الملكية',
              onTap: () =>
                  context.pushNamed(AppRouter.accountingBalanceSheetName),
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
            color: const Color(0xFF0F7B6C),
            title: 'دليل الحسابات',
            subtitle: 'الأصول والخصوم والإيرادات والمصروفات',
            routeName: AppRouter.accountingChartName,
          ),
          _Tile(
            icon: Icons.menu_book_outlined,
            color: const Color(0xFF6A1B9A),
            title: 'دفتر اليومية',
            subtitle: 'كل قيد بطرفيه، وقيد يدوي',
            routeName: AppRouter.accountingJournalName,
          ),
          _Tile(
            icon: Icons.report_problem_outlined,
            color: const Color(0xFFC62828),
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
            icon: Icons.balance_outlined,
            color: const Color(0xFF0288D1),
            title: 'ميزان المراجعة',
            subtitle: 'أرصدة افتتاحية وحركة وأرصدة ختامية',
            routeName: AppRouter.accountingTrialBalanceName,
          ),
          _Tile(
            icon: Icons.account_balance_outlined,
            color: const Color(0xFFB71C1C),
            title: 'الميزانية',
            subtitle: 'الأصول في مواجهة الخصوم وحقوق الملكية',
            routeName: AppRouter.accountingBalanceSheetName,
          ),
        ],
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
        onTap: () => context.pushNamed(routeName),
      ),
    );
  }
}
