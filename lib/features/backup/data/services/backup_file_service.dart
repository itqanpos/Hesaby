// lib/features/backup/data/services/backup_file_service.dart

import 'backup_file_service_base.dart';
import 'backup_file_service_io.dart'
    if (dart.library.html) 'backup_file_service_web.dart' as impl;

export 'backup_file_service_base.dart';

/// Device-side file access for backup files, resolved per platform.
BackupFileService createBackupFileService() => impl.createBackupFileService();
