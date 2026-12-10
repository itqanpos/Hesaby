// lib/features/backup/domain/services/drive_link_service.dart

import 'dart:typed_data';

/// State of the user's own Google Drive connection.
///
/// Drive is a separate authorization from the Hesaby sign-in: linking it never
/// changes which user is signed in, and unlinking it leaves the account alone.
/// [DriveLinkStatus.notConfigured] is a real state, not a placeholder for a
/// hidden failure.
enum DriveLinkStatus {
  /// This build has no way to authorize Drive (no client ID, or a platform
  /// whose flow is not built).
  notConfigured,

  /// Ready to connect.
  notLinked,

  /// A connection existed and Google no longer accepts it.
  expired,

  /// Connected; an upload can start now.
  linked,
}

class DriveLinkState {
  const DriveLinkState({
    required this.status,
    this.message,
    this.folderName,
  });

  final DriveLinkStatus status;

  /// What to tell the user, in his words. Null when there is nothing to say.
  final String? message;

  /// The Drive folder the app writes into, once known.
  final String? folderName;

  bool get canUpload => status == DriveLinkStatus.linked;
  bool get canConnect =>
      status == DriveLinkStatus.notLinked || status == DriveLinkStatus.expired;
}

/// Where a file ended up in Drive.
class DriveUploadResult {
  const DriveUploadResult({
    required this.fileId,
    required this.fileName,
    this.webViewLink,
  });

  final String fileId;
  final String fileName;
  final String? webViewLink;
}

/// A Drive problem with a message that can be shown as is.
class DriveLinkException implements Exception {
  const DriveLinkException(this.message, {this.retryable = true});

  final String message;
  final bool retryable;

  @override
  String toString() => 'DriveLinkException($message)';
}

/// The user's own Drive: connect, disconnect, and put one file in it.
///
/// Upload only. There is no delete, no overwrite and no listing of anything the
/// app did not create, and the scope is `drive.file` for the same reason.
abstract class DriveLinkService {
  Future<DriveLinkState> state();

  /// Interactive: opens Google's consent and waits for the result.
  Future<DriveLinkState> link();

  Future<void> unlink();

  /// Uploads [bytes] as [fileName] into the app's folder.
  ///
  /// Throws [DriveLinkException]. It never touches the local copy: the bytes
  /// are handed in, and this method has no access to the file on disk.
  Future<DriveUploadResult> upload({
    required Uint8List bytes,
    required String fileName,
    void Function(int sent, int total)? onProgress,
  });
}

/// Used where Drive upload is not built.
class UnconfiguredDriveLinkService implements DriveLinkService {
  const UnconfiguredDriveLinkService([this.reason = defaultReason]);

  static const String defaultReason =
      'النسخ على Google Drive لسه مش متنفذ في النسخة دي. النسخة بتتحفظ على '
      'جهازك، وDrive هيبقى إذن منفصل بعد كده ومش بيغيّر المستخدم اللي داخل بيه.';

  final String reason;

  @override
  Future<DriveLinkState> state() async =>
      DriveLinkState(status: DriveLinkStatus.notConfigured, message: reason);

  @override
  Future<DriveLinkState> link() async =>
      DriveLinkState(status: DriveLinkStatus.notConfigured, message: reason);

  @override
  Future<void> unlink() async {}

  @override
  Future<DriveUploadResult> upload({
    required Uint8List bytes,
    required String fileName,
    void Function(int sent, int total)? onProgress,
  }) async =>
      throw DriveLinkException(reason, retryable: false);
}
