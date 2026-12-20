// lib/features/backup/domain/repositories/backup_restore_repository.dart

/// What the server says about restoring one backup file.
class RestorePreview {
  const RestorePreview({
    required this.tables,
    required this.rebuilds,
    required this.warnings,
    this.rowsInFile,
    this.rowsInDb,
    this.missingTables = const <String>[],
    this.extraTables = const <String>[],
    this.blocked = false,
    this.exportedAt,
  });

  /// Row counts per table: in the file, and in the company right now.
  final List<RestoreTableCount> tables;

  /// Derived values the server rebuilds instead of inserting.
  final List<String> rebuilds;

  /// Things the person confirming has to know before the data is replaced.
  final List<String> warnings;

  /// Every row the file will insert, as the server counted it. Falls back to
  /// the sum of the per-table counts when the server did not send a total.
  final int? rowsInFile;
  final int? rowsInDb;

  /// Company tables the live database has and the file does not. Non-empty
  /// means the restore is refused: the file cannot rebuild the company.
  final List<String> missingTables;

  /// Tables in the file that this database no longer has.
  final List<String> extraTables;

  /// True when the server will refuse this file.
  final bool blocked;

  final String? exportedAt;

  int get tableCount => tables.length;

  int get rowsInFileTotal =>
      rowsInFile ??
      tables.fold<int>(0, (int sum, RestoreTableCount t) => sum + t.inFile);

  int get rowsInDbTotal =>
      rowsInDb ?? tables.fold<int>(0, (int sum, RestoreTableCount t) => sum + t.inDb);
}

class RestoreTableCount {
  const RestoreTableCount({
    required this.table,
    required this.inFile,
    required this.inDb,
    this.role = 'source',
  });

  final String table;
  final int inFile;
  final int inDb;
  final String role;
}

/// What the server reports after a restore landed.
class RestoreResult {
  const RestoreResult({
    required this.rowsInserted,
    this.extraTablesInFile = const <String>[],
  });

  final int rowsInserted;

  /// Tables in the file this database no longer has. They were skipped.
  final List<String> extraTablesInFile;
}

/// Where the restore is right now.
enum RestorePhase {
  /// The file is going up into staging. The company is untouched.
  uploading,

  /// The server is applying everything in one transaction. The company is
  /// locked until it lands or rolls back.
  applying,

  /// Everything landed and the counts match the file.
  done,
}

/// What the screen can show while a restore runs.
class RestoreProgress {
  const RestoreProgress({
    required this.phase,
    required this.done,
    required this.total,
  });

  final RestorePhase phase;
  final int done;
  final int total;

  /// 0..1 for a progress bar.
  double get fraction => total <= 0 ? 0 : (done / total).clamp(0.0, 1.0);
}

/// Restoring a backup into the same company.
abstract class BackupRestoreRepository {
  /// Reads the manifest only: the file's own list of tables and row counts.
  /// The full payload goes up once, on [restore].
  Future<RestorePreview> preview({
    required String companyId,
    required Map<String, dynamic> manifest,
  });

  /// Replaces the company's data with [payload].
  ///
  /// The file is uploaded into staging first (the company is untouched), then
  /// the server applies it in one transaction, so a failure at any point
  /// leaves the company exactly as it was. [onProgress] is called as the
  /// upload and the apply move along.
  Future<RestoreResult> restore({
    required String companyId,
    required Map<String, dynamic> payload,
    void Function(RestoreProgress progress)? onProgress,
  });
}
