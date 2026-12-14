// lib/features/backup/domain/repositories/backup_restore_repository.dart

/// What the server says about restoring one backup file.
class RestorePreview {
  const RestorePreview({
    required this.tables,
    required this.rebuilds,
    required this.warnings,
    this.exportedAt,
  });

  /// Row counts per table: in the file, and in the company right now.
  final List<RestoreTableCount> tables;

  /// Derived tables the server rebuilds instead of inserting.
  final List<String> rebuilds;

  /// Things the person confirming has to know before the data is replaced.
  final List<String> warnings;

  final String? exportedAt;

  int get rowsInFile =>
      tables.fold(0, (int sum, RestoreTableCount t) => sum + t.inFile);

  int get rowsInDb =>
      tables.fold(0, (int sum, RestoreTableCount t) => sum + t.inDb);
}

class RestoreTableCount {
  const RestoreTableCount({
    required this.table,
    required this.inFile,
    required this.inDb,
  });

  final String table;
  final int inFile;
  final int inDb;
}

/// Restoring a backup into the same company.
abstract class BackupRestoreRepository {
  Future<RestorePreview> preview({
    required String companyId,
    required Map<String, dynamic> payload,
  });

  /// Replaces the company's data with [payload]. One server-side transaction:
  /// either the whole file lands, or nothing changes.
  Future<void> restore({
    required String companyId,
    required Map<String, dynamic> payload,
  });
}
