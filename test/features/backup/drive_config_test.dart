import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'package:hesabi/features/backup/data/services/drive/drive_api.dart';
import 'package:hesabi/features/backup/data/services/drive/drive_auth.dart';
import 'package:hesabi/features/backup/data/services/drive/drive_config.dart';
import 'package:hesabi/features/backup/data/services/drive/drive_link_service_impl.dart';
import 'package:hesabi/features/backup/data/services/drive/drive_platform.dart';
import 'package:hesabi/features/backup/data/services/drive/drive_oauth.dart';
import 'package:hesabi/features/backup/domain/services/drive_link_service.dart';

/// A build with no Google account behind it.
class _Auth implements DriveAuth {
  _Auth({this.available = true, this.silent});

  final bool available;
  final OAuthTokens? silent;

  @override
  bool get isAvailable => available;

  @override
  String get unavailableReason => available ? '' : 'Drive مش متنفذ في النسخة دي.';

  @override
  Future<OAuthTokens?> silentToken() async => silent;

  @override
  Future<OAuthTokens> connect() async =>
      throw const DriveAuthException('مش مطلوب في الاختبار.');

  @override
  Future<void> disconnect() async {}
}

GoogleDriveLinkService _service(DriveConfig config, {DriveAuth? auth}) =>
    GoogleDriveLinkService(
      config: config,
      auth: auth ?? _Auth(),
      api: DriveApi(client: http.Client()),
    );

void main() {
  group('DriveConfig', () {
    test('a build with no client ID and no package matching has no Drive', () {
      const DriveConfig config = DriveConfig(clientId: '');
      expect(config.isConfigured, isFalse);
    });

    test('a client ID is enough', () {
      const DriveConfig config =
          DriveConfig(clientId: '123.apps.googleusercontent.com');
      expect(config.isConfigured, isTrue);
    });

    test('a platform that matches package and certificate needs no client ID',
        () {
      const DriveConfig config = DriveConfig(clientId: '', platformMatchesApp: true);
      expect(config.isConfigured, isTrue);
    });

    test('reading the build configuration does not throw', () {
      // A release build reads these as constants. Anything else can throw at
      // runtime instead of returning the value the build was compiled with.
      final DriveConfig config = DriveConfig.fromEnvironment();
      expect(config.scope, kDriveFileScope);
      expect(config.platformMatchesApp, drivePlatformMatchesApp);
    });

    test('whitespace is not a client ID', () {
      const DriveConfig config = DriveConfig(clientId: '   ');
      expect(config.isConfigured, isFalse);
    });
  });

  group('the backup page offers to connect on a platform that matches the app',
      () {
    test('Android with no client ID is ready to connect, not "unavailable"',
        () async {
      const DriveConfig config =
          DriveConfig(clientId: '', platformMatchesApp: true);
      final DriveLinkState state = await _service(config).state();

      expect(state.status, DriveLinkStatus.notLinked);
      expect(state.canConnect, isTrue);
      expect(state.canUpload, isFalse);
    });

    test('the same build without package matching says Drive is unavailable',
        () async {
      const DriveConfig config =
          DriveConfig(clientId: '', platformMatchesApp: false);
      final DriveLinkState state = await _service(config).state();

      expect(state.status, DriveLinkStatus.notConfigured);
      expect(state.canConnect, isFalse);
    });

    test('a platform that cannot authorize Drive says so even when configured',
        () async {
      const DriveConfig config =
          DriveConfig(clientId: '123.apps.googleusercontent.com');
      final DriveLinkState state =
          await _service(config, auth: _Auth(available: false)).state();

      expect(state.status, DriveLinkStatus.notConfigured);
      expect(state.message, isNotEmpty);
    });

    test('an existing token is linked, with the folder named', () async {
      const DriveConfig config =
          DriveConfig(clientId: '', platformMatchesApp: true);
      final DriveLinkState state = await _service(
        config,
        auth: _Auth(
          silent: OAuthTokens(
            accessToken: 'ya29.test',
            expiresAt: DateTime.utc(2030),
          ),
        ),
      ).state();

      expect(state.status, DriveLinkStatus.linked);
      expect(state.canUpload, isTrue);
      expect(state.folderName, kDriveFolderName);
    });
  });
}
