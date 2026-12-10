// lib/features/backup/data/services/backup_file_service_web.dart

// Only compiled for web (see backup_file_service.dart), where dart:html is the
// shortest path to a Blob download.
// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:html' as html;
import 'dart:typed_data';

import 'backup_file_service_base.dart';

/// Web storage: the file goes to the browser's downloads.
///
/// The browser does not let the page list what it downloaded, so the list on
/// this platform is empty and the page says the file is in Downloads. That is
/// a real limitation, not a hidden failure.
class WebBackupFileService implements BackupFileService {
  const WebBackupFileService();

  @override
  Future<SavedBackupFile> save({
    required String fileName,
    required Uint8List bytes,
  }) async {
    final html.Blob blob =
        html.Blob(<Object>[bytes], 'application/octet-stream');
    final String url = html.Url.createObjectUrlFromBlob(blob);
    final html.AnchorElement anchor = html.AnchorElement(href: url)
      ..download = fileName
      ..style.display = 'none';
    html.document.body?.children.add(anchor);
    anchor.click();
    anchor.remove();
    html.Url.revokeObjectUrl(url);
    return SavedBackupFile(
      fileName: fileName,
      location: 'تنزيلات المتصفح',
      byteSize: bytes.length,
      modifiedAt: DateTime.now(),
    );
  }

  @override
  Future<List<SavedBackupFile>> listLocalFiles() async =>
      const <SavedBackupFile>[];

  /// The browser gave the file to Downloads; the page cannot read it back.
  @override
  Future<Uint8List?> read(String fileName) async => null;

  @override
  Future<Map<String, BackupDriveRecord>> driveRecords() async =>
      Map<String, BackupDriveRecord>.from(_records);

  @override
  Future<void> saveDriveRecord(String fileName, BackupDriveRecord record) async {
    _records[fileName] = record;
  }
}

/// The page keeps its own record of what it uploaded in this session.
final Map<String, BackupDriveRecord> _records = <String, BackupDriveRecord>{};

BackupFileService createBackupFileService() => const WebBackupFileService();
