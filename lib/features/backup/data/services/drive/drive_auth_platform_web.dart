// lib/features/backup/data/services/drive/drive_auth_platform_web.dart

import 'package:http/http.dart' as http;

import 'drive_auth.dart';
import 'drive_config.dart';
import 'drive_token_store.dart';

/// The browser build has no Drive authorization yet.
///
/// Google's web flow needs the Identity Services script and a Web application
/// client ID, and neither exists yet, so this build says so instead of showing
/// a connect button that cannot work.
DriveAuth createDriveAuth({
  required DriveConfig config,
  required DriveTokenStore store,
  required http.Client client,
  Future<bool> Function(Uri uri)? openBrowser,
}) =>
    const UnavailableDriveAuth(
      'النسخ على Google Drive من المتصفح لسه مش متنفذ. النسخة بتتحفظ على '
      'جهازك، والرفع على Drive متاح في تطبيق الموبايل والويندوز.',
    );
