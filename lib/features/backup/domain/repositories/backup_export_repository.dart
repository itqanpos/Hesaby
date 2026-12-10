// lib/features/backup/domain/repositories/backup_export_repository.dart

import '../entities/company_backup.dart';

/// Builds a company backup on the server and hands it back ready to write.
///
/// The server does all the reading: the app never asks for another tenant's
/// rows and never assembles the table list itself. The function behind this is
/// read-only and refuses anyone who is not an owner or an admin of the company.
abstract class BackupExportRepository {
  Future<CompanyBackup> export({
    required String companyId,
    required String appVersion,
  });
}
