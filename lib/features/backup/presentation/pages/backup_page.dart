// lib/features/backup/presentation/pages/backup_page.dart

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/layouts/page_action.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../widgets/backup_export_panel.dart';
import 'restore_page.dart';

/// Settings, then البيانات, then النسخ الاحتياطي.
///
/// Export, then restore: الاسترجاع بيفتح شاشة معاينة قبل أي كتابة.
class BackupPage extends ConsumerWidget {
  const BackupPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final CompanyContextState ctx = ref.watch(companyContextProvider);
    final String? companyId = ctx.currentCompany?.id;
    final String? companyName = ctx.currentCompany?.name;

    final bool desk = isDeskLayout(context);

    return AppShell(
      hideAppBar: desk,
      constrainContentWidth: !desk,
      backgroundColor: desk ? Theme.of(context).scaffoldBackgroundColor : null,
      pageActions: <PageAction>[
        PageAction(
          icon: Icons.restore,
          label: 'استرجاع نسخة',
          onSelected: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const RestorePage()),
          ),
        ),
      ],
      appBar: AppBar(
        leading: BackButton(
          onPressed: () => context.go(AppRouter.settingsName),
        ),
        title: const Text('النسخ الاحتياطي')),
      body: companyId == null || companyName == null
          ? const Center(child: Text('اختار شركة الأول'))
          : desk
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _deskHeader(context, companyName),
                    Expanded(
                      child: BackupExportPanel(
                        companyId: companyId,
                        companyName: companyName,
                      ),
                    ),
                  ],
                )
              : BackupExportPanel(
                  companyId: companyId,
                  companyName: companyName,
                ),
    );
  }
  /// شريط عنوان الويندوز: رجوع + العنوان + وصف + «استرجاع نسخة».
  Widget _deskHeader(BuildContext context, String companyName) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
      child: Row(
        children: <Widget>[
          IconButton(
            onPressed: () {
              if (context.mounted) {
                Navigator.of(context).maybePop();
              }
            },
            icon: const Icon(Icons.arrow_forward),
            tooltip: 'رجوع',
          ),
          const SizedBox(width: 4),
          Text(
            'النسخ الاحتياطي',
            style: theme.textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'نسخة كاملة من بيانات الشركة على الجهاز، ومعاينة الاسترجاع '
              'قبل أي كتابة.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const RestorePage()),
            ),
            icon: const Icon(Icons.restore, size: 18),
            label: const Text('استرجاع نسخة'),
          ),
        ],
      ),
    );
  }

}
