// lib/core/version/app_version_text.dart
//
// Shows the version the installed build actually carries.
//
// Read from the platform, never typed in: Android answers with the versionName
// in the manifest, the web build with the version.json that `flutter build`
// writes. The CI builds that name as major.minor.<build number>, so this line
// is how someone holding the phone can tell us which build they are on.

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// The version the app reports is the versionName the CI gave the build
/// (`1.1.161`), so the number on screen is the build, without a separate suffix.
Future<String> readAppVersion() async {
  final PackageInfo info = await PackageInfo.fromPlatform();
  return info.version;
}

/// One line of text, safe to drop in a footer or a settings row: it renders
/// nothing until the platform answers.
class AppVersionText extends StatelessWidget {
  const AppVersionText({
    super.key,
    this.prefix = 'الإصدار ',
    this.style,
    this.textAlign,
  });

  final String prefix;
  final TextStyle? style;
  final TextAlign? textAlign;

  /// One platform read per process: the value cannot change while the app runs.
  static Future<String>? _version;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: _version ??= readAppVersion(),
      builder: (BuildContext context, AsyncSnapshot<String> snapshot) {
        final String value = snapshot.data ?? '';
        if (value.isEmpty) return const SizedBox.shrink();
        // The version is Latin digits and a plus sign inside Arabic text, so
        // without an isolate the bidi algorithm lays it out as 218+0.1.0.
        return Text(
          '$prefix\u2066$value\u2069',
          style: style,
          textAlign: textAlign,
        );
      },
    );
  }
}
