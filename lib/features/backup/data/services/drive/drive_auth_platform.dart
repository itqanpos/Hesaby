// lib/features/backup/data/services/drive/drive_auth_platform.dart

import 'package:http/http.dart' as http;

import 'drive_auth.dart';
import 'drive_auth_platform_io.dart'
    if (dart.library.html) 'drive_auth_platform_web.dart' as impl;
import 'drive_config.dart';
import 'drive_token_store.dart';

export 'drive_auth.dart';

/// Picks the authorization this platform can actually perform.
DriveAuth createDriveAuth({
  required DriveConfig config,
  required DriveTokenStore store,
  required http.Client client,
  Future<bool> Function(Uri uri)? openBrowser,
}) =>
    impl.createDriveAuth(
      config: config,
      store: store,
      client: client,
      openBrowser: openBrowser,
    );
