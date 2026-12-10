// test/features/backup/drive_upload_test.dart

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/backup/data/services/drive/drive_api.dart';
import 'package:hesabi/features/backup/data/services/drive/drive_config.dart';
import 'package:http/http.dart' as http;

/// A local server that speaks the parts of the Drive protocol this app uses.
///
/// The upload tests run real HTTP against it, so chunking, 308 handling, the
/// Range header and session restart are exercised for real instead of being
/// asserted against a mock's expectations.
class FakeDrive {
  FakeDrive({this.existingFolder = true});

  final bool existingFolder;
  late HttpServer _server;
  final List<String> requests = <String>[];
  final List<String> contentRanges = <String>[];
  int sessions = 0;
  int putCount = 0;

  /// Bytes the server has accepted for the current upload.
  int received = 0;
  int? total;

  /// Behaviour hooks, one per scenario.
  bool dropFirstPut = false;
  bool ackPartial = false;
  int expireFirstPut = 0;
  int failFirstPuts = 0;

  late Uint8List body = Uint8List(0);
  String uploadedName = '';

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen(_handle);
  }

  Future<void> stop() => _server.close(force: true);

  String get base => 'http://127.0.0.1:${_server.port}';

  GoogleEndpoints get endpoints => GoogleEndpoints(
        driveApi: '$base/drive/v3',
        driveUpload: '$base/upload/drive/v3',
      );

  Future<void> _handle(HttpRequest request) async {
    requests.add('${request.method} ${request.uri.path}${request.uri.query.isEmpty ? '' : '?${request.uri.query}'}');

    if (request.method == 'GET' && request.uri.path == '/drive/v3/files') {
      await _json(request, <String, dynamic>{
        'files': existingFolder
            ? <Map<String, String>>[
                <String, String>{'id': 'folder-1', 'name': kDriveFolderName},
              ]
            : <Map<String, String>>[],
      });
      return;
    }

    if (request.method == 'POST' && request.uri.path == '/drive/v3/files') {
      await _json(request, <String, dynamic>{
        'id': 'folder-new',
        'name': kDriveFolderName,
      });
      return;
    }

    if (request.method == 'POST' &&
        request.uri.path == '/upload/drive/v3/files') {
      sessions++;
      final Map<String, dynamic> meta =
          jsonDecode(await utf8.decoder.bind(request).join())
              as Map<String, dynamic>;
      uploadedName = meta['name'] as String? ?? '';
      total = int.tryParse(
          request.headers.value('x-upload-content-length') ?? '');
      request.response
        ..statusCode = 200
        ..headers.set('location', '$base/session/$sessions');
      await request.response.close();
      return;
    }

    if (request.method == 'PUT' && request.uri.path.startsWith('/session/')) {
      putCount++;
      final String? range = request.headers.value('content-range');
      if (range != null) contentRanges.add(range);
      final List<int> chunk = await request.fold<List<int>>(
        <int>[],
        (List<int> acc, List<int> data) => acc..addAll(data),
      );

      if (dropFirstPut && putCount == 1) {
        final Socket socket = await request.response.detachSocket();
        socket.destroy();
        return;
      }
      if (expireFirstPut > 0) {
        expireFirstPut--;
        request.response.statusCode = 404;
        await request.response.close();
        return;
      }
      if (failFirstPuts > 0) {
        failFirstPuts--;
        request.response.statusCode = 500;
        await request.response.close();
        return;
      }

      int accepted = chunk.length;
      if (ackPartial && putCount == 1) {
        // The server keeps only part of the chunk, as a real one may.
        accepted = chunk.length ~/ 2;
      }
      received += accepted;

      final int? size = total;
      if (size != null && received >= size) {
        await _json(request, <String, dynamic>{
          'id': 'file-1',
          'name': uploadedName,
          'webViewLink': 'https://drive.google.com/file/d/file-1/view',
          'size': '$size',
        });
        return;
      }

      request.response
        ..statusCode = 308
        ..headers.set('range', 'bytes=0-${received - 1}');
      await request.response.close();
      return;
    }

    request.response.statusCode = 500;
    await request.response.close();
  }

  Future<void> _json(HttpRequest request, Map<String, dynamic> body) async {
    request.response
      ..statusCode = 200
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(body));
    await request.response.close();
  }
}

Uint8List _bytes(int length) {
  final Uint8List bytes = Uint8List(length);
  for (int i = 0; i < length; i++) {
    bytes[i] = i % 251;
  }
  return bytes;
}

void main() {
  late FakeDrive drive;
  late http.Client client;

  setUp(() async {
    drive = FakeDrive();
    await drive.start();
    client = http.Client();
  });

  tearDown(() async {
    client.close();
    await drive.stop();
  });

  DriveApi api() => DriveApi(
        client: client,
        endpoints: drive.endpoints,
        chunkSize: 256 * 1024,
        sleep: (Duration _) async {},
      );

  test('finds the folder it created before instead of making a second one',
      () async {
    final DriveFileRef folder = await api().ensureFolder('token');

    expect(folder.id, 'folder-1');
    expect(drive.requests.where((String r) => r.startsWith('POST')), isEmpty);
    expect(drive.requests.first, startsWith('GET /drive/v3/files'));
    expect(drive.requests.first, contains('mimeType'));
    expect(drive.requests.first, contains('trashed'));
  });

  test('creates the folder the first time', () async {
    await drive.stop();
    drive = FakeDrive(existingFolder: false);
    await drive.start();

    final DriveFileRef folder = await api().ensureFolder('token');

    expect(folder.id, 'folder-new');
    expect(
      drive.requests.any((String r) => r == 'POST /drive/v3/files?fields=id,name,webViewLink,size'),
      isTrue,
    );
  });

  test('uploads in 256 KB chunks and reports progress', () async {
    final Uint8List bytes = _bytes(600 * 1024);
    final List<int> progress = <int>[];

    final DriveFileRef file = await api().uploadResumable(
      token: 'token',
      bytes: bytes,
      name: 'hesaby-test.hesaby',
      folderId: 'folder-1',
      onProgress: (int sent, int total) => progress.add(sent),
    );

    expect(file.id, 'file-1');
    expect(drive.contentRanges, <String>[
      'bytes 0-262143/614400',
      'bytes 262144-524287/614400',
      'bytes 524288-614399/614400',
    ]);
    expect(drive.received, bytes.length);
    expect(progress.first, 0);
    expect(progress.last, bytes.length);
    expect(progress, orderedEquals(<int>[...progress]..sort()));
  });

  test('resumes from the byte the server actually kept', () async {
    drive.ackPartial = true;
    final Uint8List bytes = _bytes(300 * 1024);

    await api().uploadResumable(
      token: 'token',
      bytes: bytes,
      name: 'partial.hesaby',
      folderId: 'folder-1',
    );

    // First chunk of 256 KB is half kept, so the next request must start at
    // 128 KB, not at 256 KB.
    expect(drive.contentRanges[1], 'bytes 131072-307199/307200');
    expect(drive.received, bytes.length);
  });

  test('retries the same offset after the connection drops', () async {
    drive.dropFirstPut = true;
    final Uint8List bytes = _bytes(300 * 1024);

    final DriveFileRef file = await api().uploadResumable(
      token: 'token',
      bytes: bytes,
      name: 'drop.hesaby',
      folderId: 'folder-1',
    );

    expect(file.id, 'file-1');
    expect(drive.contentRanges.first, drive.contentRanges[1]);
    expect(drive.received, bytes.length);
  });

  test('restarts the session when Google says it expired', () async {
    drive.expireFirstPut = 1;
    final Uint8List bytes = _bytes(300 * 1024);

    final DriveFileRef file = await api().uploadResumable(
      token: 'token',
      bytes: bytes,
      name: 'expired.hesaby',
      folderId: 'folder-1',
    );

    expect(file.id, 'file-1');
    expect(drive.sessions, 2);
    expect(drive.contentRanges.last, endsWith('/307200'));
    expect(drive.received, bytes.length);
  });

  test('waits and retries on a 5xx instead of giving up', () async {
    drive.failFirstPuts = 2;
    final Uint8List bytes = _bytes(1024);

    final DriveFileRef file = await api().uploadResumable(
      token: 'token',
      bytes: bytes,
      name: 'retry.hesaby',
      folderId: 'folder-1',
    );

    expect(file.id, 'file-1');
    expect(drive.putCount, 3);
  });

  test('gives up after the allowed attempts and says so', () async {
    drive.failFirstPuts = 99;

    expect(
      () => api().uploadResumable(
        token: 'token',
        bytes: _bytes(1024),
        name: 'dead.hesaby',
        folderId: 'folder-1',
      ),
      throwsA(isA<DriveUploadException>()),
    );
  });

  test('an expired token is reported as needing a reconnect', () async {
    await drive.stop();
    final HttpServer server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((HttpRequest request) async {
      request.response.statusCode = 401;
      await request.response.close();
    });
    addTearDown(() => server.close(force: true));

    final DriveApi unauthorized = DriveApi(
      client: client,
      endpoints: GoogleEndpoints(
        driveApi: 'http://127.0.0.1:${server.port}/drive/v3',
        driveUpload: 'http://127.0.0.1:${server.port}/upload/drive/v3',
      ),
      sleep: (Duration _) async {},
    );

    expect(
      () => unauthorized.ensureFolder('stale'),
      throwsA(
        isA<DriveUploadException>().having(
          (DriveUploadException e) => e.retryable,
          'retryable',
          isFalse,
        ),
      ),
    );
  });
}
