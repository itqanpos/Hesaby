// lib/features/backup/presentation/pages/backup_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

    return AppShell(
      pageActions: <PageAction>[
        PageAction(
          icon: Icons.restore,
          label: 'استرجاع نسخة',
          onSelected: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const RestorePage()),
          ),
        ),
      ],
      appBar: AppBar(title: const Text('النسخ الاحتياطي')),
      body: companyId == null || companyName == null
          ? const Center(child: Text('اختار شركة الأول'))
          : BackupExportPanel(
              companyId: companyId,
              companyName: companyName,
            ),
    );
  }
}
