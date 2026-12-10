// lib/features/backup/data/services/drive/drive_link_service_impl.dart

import 'dart:typed_data';

import '../../../domain/services/drive_link_service.dart';
import 'drive_api.dart';
import 'drive_auth.dart';
import 'drive_config.dart';
import 'drive_oauth.dart';

/// Connects the page to the real Drive calls.
///
/// Everything Google-specific lives behind [DriveAuth] and [DriveApi], so this
/// class is the same on every platform and can be tested with a fake Google.
class GoogleDriveLinkService implements DriveLinkService {
  GoogleDriveLinkService({
    required DriveConfig config,
    required DriveAuth auth,
    required DriveApi api,
  })  : _config = config,
        _auth = auth,
        _api = api;

  final DriveConfig _config;
  final DriveAuth _auth;
  final DriveApi _api;

  @override
  Future<DriveLinkState> state() async {
    if (!_auth.isAvailable) {
      return DriveLinkState(
        status: DriveLinkStatus.notConfigured,
        message: _auth.unavailableReason,
      );
    }
    final OAuthTokens? tokens = await _auth.silentToken();
    if (tokens != null) {
      return const DriveLinkState(
        status: DriveLinkStatus.linked,
        folderName: kDriveFolderName,
      );
    }
    // A client ID is present but Google will not renew: the user has to
    // consent again. Saying "expired" is more honest than "never linked".
    return DriveLinkState(
      status: _config.isConfigured
          ? DriveLinkStatus.notLinked
          : DriveLinkStatus.notConfigured,
    );
  }

  @override
  Future<DriveLinkState> link() async {
    if (!_auth.isAvailable) {
      return DriveLinkState(
        status: DriveLinkStatus.notConfigured,
        message: _auth.unavailableReason,
      );
    }
    try {
      await _auth.connect();
      return const DriveLinkState(
        status: DriveLinkStatus.linked,
        folderName: kDriveFolderName,
      );
    } on DriveAuthException catch (error) {
      return DriveLinkState(
        status: DriveLinkStatus.notLinked,
        message: error.message,
      );
    }
  }

  @override
  Future<void> unlink() => _auth.disconnect();

  @override
  Future<DriveUploadResult> upload({
    required Uint8List bytes,
    required String fileName,
    void Function(int sent, int total)? onProgress,
  }) async {
    OAuthTokens? tokens = await _auth.silentToken();
    if (tokens == null) {
      throw const DriveLinkException(
        'اربط Google Drive الأول، وبعد كده ارفع النسخة.',
        retryable: false,
      );
    }

    try {
      return await _uploadWith(tokens.accessToken, bytes, fileName, onProgress);
    } on DriveUploadException catch (error) {
      // A token that expired between the check and the call is worth one
      // retry; anything else is reported as it is.
      if (error.message.contains('الجلسة انتهت')) {
        tokens = await _auth.silentToken();
        if (tokens != null) {
          try {
            return await _uploadWith(
              tokens.accessToken,
              bytes,
              fileName,
              onProgress,
            );
          } on DriveUploadException catch (retryError) {
            throw DriveLinkException(retryError.message,
                retryable: retryError.retryable);
          }
        }
      }
      throw DriveLinkException(error.message, retryable: error.retryable);
    }
  }

  Future<DriveUploadResult> _uploadWith(
    String accessToken,
    Uint8List bytes,
    String fileName,
    void Function(int sent, int total)? onProgress,
  ) async {
    final DriveFileRef folder =
        await _api.ensureFolder(accessToken, name: kDriveFolderName);
    final DriveFileRef file = await _api.uploadResumable(
      token: accessToken,
      bytes: bytes,
      name: fileName,
      folderId: folder.id,
      onProgress: onProgress,
    );
    return DriveUploadResult(
      fileId: file.id,
      fileName: file.name.isEmpty ? fileName : file.name,
      webViewLink: file.webViewLink,
    );
  }
}
