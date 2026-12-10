// Reads the backup configuration the way a release build does: as AOT-compiled
// code.
//
// `String.fromEnvironment` is a const constructor. Called from a non-const
// place, an AOT binary does not throw: it quietly returns the default, so the
// client ID the build was compiled with is lost and Drive reports itself as
// not configured. This binary is compiled with a known value and fails if that
// value does not come back, so the mistake cannot ship inside an APK again.
import 'dart:io';

import 'package:hesabi/features/backup/data/services/drive/drive_config.dart';

/// Passed to `dart compile exe` as
/// `-DGOOGLE_DRIVE_CLIENT_ID=smoke-client`.
const String _expectedClientId = 'smoke-client';

void main() {
  final DriveConfig config = DriveConfig.fromEnvironment();
  stdout.writeln('client id: "${config.clientId}"');
  stdout.writeln('client secret present: ${config.clientSecret.isNotEmpty}');
  stdout.writeln('platform matches app: ${config.platformMatchesApp}');
  stdout.writeln('configured: ${config.isConfigured}');
  stdout.writeln('scope: ${config.scope}');

  if (config.clientId != _expectedClientId) {
    stderr.writeln(
      'AOT environment check failed: the build was compiled with '
      '"$_expectedClientId" but the code read "${config.clientId}". The '
      'environment read is not a const initializer.',
    );
    exit(1);
  }
  if (!config.isConfigured) {
    stderr.writeln(
      'AOT environment check failed: a client ID was compiled in but the '
      'configuration still reports itself as not configured.',
    );
    exit(1);
  }
}
