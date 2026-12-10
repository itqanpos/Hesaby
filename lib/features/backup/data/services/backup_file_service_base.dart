// lib/features/backup/data/services/backup_file_service_base.dart

import 'dart:typed_data';

/// A backup file the app wrote somewhere the user can reach.
class SavedBackupFile {
  const SavedBackupFile({
    required this.fileName,
    required this.location,
    required this.byteSize,
    this.modifiedAt,
  });

  final String fileName;

  /// Human readable destination: a download, or a folder path.
  final String location;
  final int byteSize;
  final DateTime? modifiedAt;
}

/// What the app knows about a file it also put in Drive.
class BackupDriveRecord {
  const BackupDriveRecord({
    required this.driveFileId,
    required this.uploadedAt,
    this.webViewLink,
  });

  final String driveFileId;
  final DateTime uploadedAt;
  final String? webViewLink;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'drive_file_id': driveFileId,
        'uploaded_at': uploadedAt.toUtc().toIso8601String(),
        'web_view_link': webViewLink,
      };

  static BackupDriveRecord? fromJson(Object? json) {
    if (json is! Map) return null;
    final Object? id = json['drive_file_id'];
    final Object? at = json['uploaded_at'];
    if (id is! String || at is! String) return null;
    final DateTime? parsed = DateTime.tryParse(at);
    if (parsed == null) return null;
    return BackupDriveRecord(
      driveFileId: id,
      uploadedAt: parsed,
      webViewLink: json['web_view_link'] as String?,
    );
  }
}

/// Where a saved backup lives, as far as this device knows.
enum BackupDestination { local, drive, both }

/// Writes `.hesaby` files on the user's device.
///
/// Export only: this build never reads, rewrites or deletes a file it saved.
/// Those files belong to the user.
abstract class BackupFileService {
  /// Writes [bytes] under [fileName], never overwriting an existing file.
  Future<SavedBackupFile> save({
    required String fileName,
    required Uint8List bytes,
  });

  /// Files this app saved on this device, newest first.
  Future<List<SavedBackupFile>> listLocalFiles();

  /// The bytes of a file this app wrote, or null when the platform cannot read
  /// them back (the browser hands the file to Downloads and cannot see it).
  /// Used to retry a Drive upload without asking for a new export.
  Future<Uint8List?> read(String fileName);

  /// Files this device knows it also put in Drive, keyed by file name.
  Future<Map<String, BackupDriveRecord>> driveRecords();

  /// Records one successful Drive upload. Never removes a record.
  Future<void> saveDriveRecord(String fileName, BackupDriveRecord record);
}
