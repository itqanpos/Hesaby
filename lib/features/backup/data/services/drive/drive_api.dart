// lib/features/backup/data/services/drive/drive_api.dart

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'drive_config.dart';

/// A file or folder in the user's Drive.
class DriveFileRef {
  const DriveFileRef({required this.id, required this.name, this.webViewLink});

  final String id;
  final String name;
  final String? webViewLink;
}

/// An upload that could not be completed. [retryable] says whether trying
/// again with the same bytes has a chance.
class DriveUploadException implements Exception {
  const DriveUploadException(this.message, {this.retryable = true});

  final String message;
  final bool retryable;

  @override
  String toString() => 'DriveUploadException($message)';
}

/// The Drive REST calls this app needs, and nothing else.
///
/// Only two operations: find or create the app's own folder, and upload one
/// file into it with the resumable protocol. No listing of the user's Drive, no
/// delete, no update, no share.
class DriveApi {
  DriveApi({
    required http.Client client,
    GoogleEndpoints endpoints = GoogleEndpoints.google,
    this.chunkSize = 512 * 1024,
    this.maxAttempts = 4,
    Future<void> Function(Duration)? sleep,
  })  : _client = client,
        _endpoints = endpoints,
        _sleep = sleep ?? ((Duration d) => Future<void>.delayed(d));

  final http.Client _client;
  final GoogleEndpoints _endpoints;
  final Future<void> Function(Duration) _sleep;

  /// Google requires chunks in multiples of 256 KB, except the last one.
  final int chunkSize;
  final int maxAttempts;

  static const String _folderMime = 'application/vnd.google-apps.folder';
  static const String _fileFields = 'id,name,webViewLink,size';

  /// Finds the app's folder, creating it the first time.
  Future<DriveFileRef> ensureFolder(String token, {String name = kDriveFolderName}) async {
    final DriveFileRef? existing = await _findFolder(token, name);
    if (existing != null) return existing;

    final http.Response response = await _client.post(
      Uri.parse('${_endpoints.driveApi}/files?fields=$_fileFields'),
      headers: <String, String>{
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json; charset=UTF-8',
      },
      body: jsonEncode(<String, dynamic>{
        'name': name,
        'mimeType': _folderMime,
      }),
    );

    if (response.statusCode == 401) {
      throw const DriveUploadException('الجلسة انتهت. اربط Drive تاني.',
          retryable: false);
    }
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw DriveUploadException(
        'مش قادر أعمل فولدر النسخ في Drive (${response.statusCode}).',
      );
    }
    return _refFromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<DriveFileRef?> _findFolder(String token, String name) async {
    final String query =
        "name = '${name.replaceAll("'", r"\'")}' and mimeType = '$_folderMime' and trashed = false";
    final Uri uri = Uri.parse('${_endpoints.driveApi}/files').replace(
      queryParameters: <String, String>{
        'q': query,
        'spaces': 'drive',
        'fields': 'files(id,name,webViewLink)',
        'pageSize': '10',
      },
    );
    final http.Response response = await _client.get(
      uri,
      headers: <String, String>{'Authorization': 'Bearer $token'},
    );
    if (response.statusCode == 401) {
      throw const DriveUploadException('الجلسة انتهت. اربط Drive تاني.',
          retryable: false);
    }
    if (response.statusCode != 200) {
      throw DriveUploadException(
        'مش قادر أوصل لفولدر النسخ في Drive (${response.statusCode}).',
      );
    }
    final Object? body = jsonDecode(response.body);
    final Object? files = body is Map ? body['files'] : null;
    if (files is! List || files.isEmpty) return null;
    final Object? first = files.first;
    if (first is! Map) return null;
    return _refFromJson(Map<String, dynamic>.from(first));
  }

  /// Uploads [bytes] as [name] into [folderId], resuming after a drop.
  ///
  /// The bytes are read, never written: this method has no access to the file
  /// on disk, so a failure here cannot damage the local copy.
  Future<DriveFileRef> uploadResumable({
    required String token,
    required Uint8List bytes,
    required String name,
    required String folderId,
    void Function(int sent, int total)? onProgress,
  }) async {
    final int total = bytes.length;
    Uri session = await _startSession(
      token: token,
      name: name,
      folderId: folderId,
      total: total,
    );

    int start = 0;
    int failures = 0;
    onProgress?.call(0, total);

    while (true) {
      final int end = min(start + chunkSize, total);
      final http.Response response;
      try {
        response = await _client.put(
          session,
          headers: <String, String>{
            'Authorization': 'Bearer $token',
            'Content-Length': '${end - start}',
            'Content-Range': 'bytes $start-${end - 1}/$total',
          },
          body: bytes.sublist(start, end),
        );
      } catch (error) {
        failures++;
        if (failures > maxAttempts) {
          throw DriveUploadException('الرفع وقف بسبب الشبكة: $error');
        }
        await _sleep(_backoff(failures));
        continue;
      }

      if (response.statusCode == 200 || response.statusCode == 201) {
        onProgress?.call(total, total);
        return _refFromJson(jsonDecode(response.body) as Map<String, dynamic>);
      }

      if (response.statusCode == 308) {
        // Resume from what the server actually kept, not from what we sent.
        failures = 0;
        start = _received(response.headers['range']);
        onProgress?.call(start, total);
        continue;
      }

      if (response.statusCode == 404) {
        // The session expired (Google drops them after a week of inactivity).
        failures++;
        if (failures > maxAttempts) {
          throw const DriveUploadException(
            'جلسة الرفع انتهت. جرّب ترفع تاني.',
          );
        }
        session = await _startSession(
          token: token,
          name: name,
          folderId: folderId,
          total: total,
        );
        start = 0;
        onProgress?.call(0, total);
        continue;
      }

      if (response.statusCode >= 500) {
        failures++;
        if (failures > maxAttempts) {
          throw DriveUploadException(
            'Drive مش راضي يستقبل الملف (${response.statusCode}).',
          );
        }
        await _sleep(_backoff(failures));
        continue;
      }

      if (response.statusCode == 401) {
        throw const DriveUploadException('الجلسة انتهت. اربط Drive تاني.',
            retryable: false);
      }

      throw DriveUploadException(
        'Drive رفض الرفع (${response.statusCode}).',
        retryable: false,
      );
    }
  }

  Future<Uri> _startSession({
    required String token,
    required String name,
    required String folderId,
    required int total,
  }) async {
    final http.Response response = await _client.post(
      Uri.parse(
        '${_endpoints.driveUpload}/files?uploadType=resumable&fields=$_fileFields',
      ),
      headers: <String, String>{
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json; charset=UTF-8',
        'X-Upload-Content-Type': 'application/octet-stream',
        'X-Upload-Content-Length': '$total',
      },
      body: jsonEncode(<String, dynamic>{
        'name': name,
        'parents': <String>[folderId],
        'mimeType': 'application/octet-stream',
      }),
    );

    final String? location = response.headers['location'];
    if (response.statusCode == 401) {
      throw const DriveUploadException('الجلسة انتهت. اربط Drive تاني.',
          retryable: false);
    }
    if (response.statusCode != 200 || location == null) {
      throw DriveUploadException(
        'مش قادر أبدأ الرفع على Drive (${response.statusCode}).',
      );
    }
    return Uri.parse(location);
  }

  /// `Range: bytes=0-42` means 43 bytes are on the server. No header means
  /// none are.
  static int _received(String? rangeHeader) {
    if (rangeHeader == null) return 0;
    final int dash = rangeHeader.lastIndexOf('-');
    if (dash < 0) return 0;
    final int? last = int.tryParse(rangeHeader.substring(dash + 1).trim());
    return last == null ? 0 : last + 1;
  }

  static Duration _backoff(int failures) =>
      Duration(seconds: min(8, 1 << (failures - 1)));

  static DriveFileRef _refFromJson(Map<String, dynamic> json) => DriveFileRef(
        id: (json['id'] as String?) ?? '',
        name: (json['name'] as String?) ?? '',
        webViewLink: json['webViewLink'] as String?,
      );
}
