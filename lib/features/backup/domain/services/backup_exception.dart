// lib/features/backup/domain/services/backup_exception.dart

/// Why a backup file could not be read or written.
enum BackupFailureType {
  /// The bytes are not gzip at all.
  unreadable,

  /// gzip but not the JSON layout a backup uses.
  corrupt,

  /// The payload no longer matches the checksum in the header.
  checksumMismatch,

  /// Written by a newer format than this build understands.
  unsupportedVersion,

  /// The file holds no rows.
  emptyPayload,

  /// The server refused: the signed-in user is not an owner or an admin.
  notAuthorized,

  /// The server could not be reached, or returned something unexpected.
  serverUnavailable,
}

class BackupException implements Exception {
  const BackupException(this.type, this.message);

  final BackupFailureType type;
  final String message;

  @override
  String toString() => 'BackupException($type): $message';
}
