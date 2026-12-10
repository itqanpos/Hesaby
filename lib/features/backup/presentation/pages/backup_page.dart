// lib/features/backup/presentation/pages/backup_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/layouts/app_shell.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../widgets/backup_export_panel.dart';

/// Settings, then البيانات, then النسخ الاحتياطي.
///
/// This page is export only. Restoring a backup is not built yet: it is being
/// designed and tested against synthetic data first, so there is no restore
/// button here that could not keep its promise.
class BackupPage extends ConsumerWidget {
  const BackupPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final CompanyContextState ctx = ref.watch(companyContextProvider);
    final String? companyId = ctx.currentCompany?.id;
    final String? companyName = ctx.currentCompany?.name;

    return AppShell(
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
