// lib/features/backup/data/services/backup_file_service_io.dart

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'backup_file_service_base.dart';

/// Device storage for desktop and mobile builds.
///
/// Files land in the app documents folder under `backups/`, which the user can
/// reach from a file manager, and the app only ever lists what it wrote there.
/// Nothing is deleted or overwritten.
class IoBackupFileService implements BackupFileService {
  const IoBackupFileService();

  static const String _extension = '.hesaby';

  Future<Directory> _backupDir() async {
    final Directory base = await getApplicationDocumentsDirectory();
    final Directory dir = Directory('${base.path}/backups');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Keeps an existing backup intact: a second export in the same minute gets
  /// a numbered name instead of replacing the first file.
  Future<File> _freeFile(Directory dir, String fileName) async {
    final int dot = fileName.lastIndexOf('.');
    final String stem = dot <= 0 ? fileName : fileName.substring(0, dot);
    final String extension = dot <= 0 ? '' : fileName.substring(dot);

    File candidate = File('${dir.path}/$fileName');
    int counter = 2;
    while (await candidate.exists()) {
      candidate = File('${dir.path}/$stem-$counter$extension');
      counter++;
    }
    return candidate;
  }

  @override
  Future<SavedBackupFile> save({
    required String fileName,
    required Uint8List bytes,
  }) async {
    final Directory dir = await _backupDir();
    final File file = await _freeFile(dir, fileName);
    await file.writeAsBytes(bytes, flush: true);
    return SavedBackupFile(
      fileName: file.uri.pathSegments.last,
      location: dir.path,
      byteSize: bytes.length,
      modifiedAt: (await file.stat()).modified,
    );
  }

  @override
  Future<List<SavedBackupFile>> listLocalFiles() async {
    final Directory dir = await _backupDir();
    final List<FileSystemEntity> entities = await dir.list().toList();
    final List<SavedBackupFile> files = <SavedBackupFile>[];
    for (final FileSystemEntity entity in entities) {
      if (entity is! File || !entity.path.endsWith(_extension)) {
        continue;
      }
      final FileStat stat = await entity.stat();
      files.add(SavedBackupFile(
        fileName: entity.uri.pathSegments.last,
        location: dir.path,
        byteSize: stat.size,
        modifiedAt: stat.modified,
      ));
    }
    files.sort((SavedBackupFile a, SavedBackupFile b) =>
        (b.modifiedAt ?? DateTime(0)).compareTo(a.modifiedAt ?? DateTime(0)));
    return files;
  }

  static const String _recordsFile = 'drive_links.json';

  Future<File> _recordsPath() async {
    final Directory dir = await _backupDir();
    return File('${dir.path}/$_recordsFile');
  }

  @override
  Future<Uint8List?> read(String fileName) async {
    final Directory dir = await _backupDir();
    final File file = File('${dir.path}/$fileName');
    if (!await file.exists()) return null;
    return file.readAsBytes();
  }

  @override
  Future<Map<String, BackupDriveRecord>> driveRecords() async {
    final File file = await _recordsPath();
    if (!await file.exists()) return <String, BackupDriveRecord>{};
    try {
      final Object? decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return <String, BackupDriveRecord>{};
      final Map<String, BackupDriveRecord> records = <String, BackupDriveRecord>{};
      for (final MapEntry<Object?, Object?> entry in decoded.entries) {
        final BackupDriveRecord? record = BackupDriveRecord.fromJson(entry.value);
        if (record != null) records[entry.key.toString()] = record;
      }
      return records;
    } catch (_) {
      return <String, BackupDriveRecord>{};
    }
  }

  @override
  Future<void> saveDriveRecord(String fileName, BackupDriveRecord record) async {
    final Map<String, BackupDriveRecord> records = await driveRecords();
    records[fileName] = record;
    final File file = await _recordsPath();
    await file.writeAsString(
      jsonEncode(records.map((String key, BackupDriveRecord value) =>
          MapEntry<String, dynamic>(key, value.toJson()))),
      flush: true,
    );
  }
}

BackupFileService createBackupFileService() => const IoBackupFileService();
