// lib/features/backup/data/services/drive/drive_auth_platform_io.dart

import 'dart:io';

import 'package:http/http.dart' as http;

import 'drive_auth.dart';
import 'drive_auth_google_signin.dart';
import 'drive_auth_loopback.dart';
import 'drive_config.dart';
import 'drive_token_store.dart';

/// Android asks Google Sign-In, because Google no longer accepts a custom
/// scheme or a loopback redirect on Android. Desktop uses the browser plus
/// loopback, which is Google's flow for installed apps.
DriveAuth createDriveAuth({
  required DriveConfig config,
  required DriveTokenStore store,
  required http.Client client,
  Future<bool> Function(Uri uri)? openBrowser,
}) {
  if (Platform.isAndroid || Platform.isIOS) {
    return GoogleSignInDriveAuth(config: config);
  }
  return LoopbackDriveAuth(
    config: config,
    store: store,
    client: client,
    openBrowser: openBrowser,
  );
}
