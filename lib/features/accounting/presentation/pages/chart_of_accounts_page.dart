// lib/features/accounting/presentation/pages/chart_of_accounts_page.dart

import 'package:flutter/material.dart';

import '../../../../shared/widgets/app_button.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../shared/widgets/app_empty.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../companies/domain/entities/member_permission.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/role_gate.dart';
import '../../domain/entities/gl_account.dart';
import '../providers/accounting_providers.dart';
import '../widgets/account_form_dialog.dart';
import 'chart_of_accounts_desktop_layout.dart';
import '../../../../shared/layouts/page_action.dart';

/// دليل الحسابات: كل حساب بكوده ونوعه، مع إضافة وتعديل وتعطيل.
class ChartOfAccountsPage extends ConsumerWidget {
  const ChartOfAccountsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<GlAccount>> accountsAsync =
        ref.watch(glAccountsProvider);
    final bool canManage = memberCan(ref, MemberPermission.accountingManage);

    // الويندوز: جدول كثيف ولوحة تفاصيل — نفس بيانات الشاشة.
    if (isDeskLayout(context)) {
      return AppShell(
        hideAppBar: true,
        constrainContentWidth: false,
        applyHorizontalPadding: false,
        body: accountsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (Object error, StackTrace _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('$error', textAlign: TextAlign.center),
            ),
          ),
          data: (List<GlAccount> accounts) => ChartOfAccountsDesktopLayout(
            accounts: accounts,
            canManage: canManage,
            onAdd: () => showAccountFormDialog(context, ref),
            onEdit: (GlAccount account) =>
                showAccountFormDialog(context, ref, account: account),
            onRefresh: () async => ref.invalidate(glAccountsProvider),
          ),
        ),
      );
    }

    return AppShell(
      appBar: AppBar(
        title: const Text('دليل الحسابات'),
        leading: BackButton(onPressed: () => context.go('/accounting')),
      ),
      // الهيدر: رجوع + إشعارات + ⋮ بس. «تحديث» و«حساب جديد» بقوا بنود جوه ⋮.
      pageActions: <PageAction>[
        PageAction(
          icon: Icons.refresh,
          label: 'تحديث',
          onSelected: () => ref.invalidate(glAccountsProvider),
        ),
      ],
      body: accountsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object error, StackTrace _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('$error', textAlign: TextAlign.center),
          ),
        ),
        data: (List<GlAccount> accounts) => _ChartList(
          accounts: accounts,
          onAdd: canManage ? () => showAccountFormDialog(context, ref) : null,
        ),
      ),
    );
  }
}

class _ChartList extends ConsumerWidget {
  const _ChartList({required this.accounts, this.onAdd});

  final List<GlAccount> accounts;

  /// فتح فورم «حساب جديد». null = المستخدم مش عنده صلاحية، فالزرار مايظهرش.
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (accounts.isEmpty) {
      return const AppEmptyView(
        icon: Icons.account_tree_outlined,
        message: 'مفيش دليل حسابات للشركة دي لسه.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // صف الفلتر: الإضافة الأساسية فوق القايمة، مش مدفونة في ⋮.
        if (onAdd != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppSpacing.s16, AppSpacing.s8, AppSpacing.s16, 0),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton(
                label: 'حساب جديد',
                icon: Icons.add,
                onPressed: onAdd,
              ),
            ),
          ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.only(bottom: 88),
      itemCount: accounts.length,
      itemBuilder: (BuildContext context, int index) {
        final GlAccount account = accounts[index];
        final bool newGroup =
            index == 0 || accounts[index - 1].kind != account.kind;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (newGroup)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Text(
                  glKindLabel(account.kind),
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
            ListTile(
              dense: true,
              leading: SizedBox(width: 48, child: Text(account.code)),
              title: Text(
                account.name,
                style: TextStyle(
                  color: account.isActive ? null : AppColors.neutralGrey,
                  decoration: account.isActive
                      ? null
                      : TextDecoration.lineThrough,
                ),
              ),
              subtitle: account.isPostable
                  ? null
                  : const Text('حساب تجميعي — ميقبلش قيود'),
              trailing: account.isActive
                  ? const Icon(Icons.chevron_left, size: 18)
                  : const Icon(Icons.block, size: 18, color: AppColors.neutralGrey),
              onTap: memberCan(ref, MemberPermission.accountingManage)
                  ? () => showAccountFormDialog(context, ref, account: account)
                  : null,
            ),
            const Divider(height: 1),
          ],
        );
      },
          ),
        ),
      ],
    );
  }
}
