// lib/features/backup/data/services/drive/drive_auth_loopback.dart

import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import 'drive_auth.dart';
import 'drive_config.dart';
import 'drive_oauth.dart';
import 'drive_token_store.dart';

/// Desktop authorization: the system browser plus a listener on loopback.
///
/// This is Google's flow for installed apps. The app opens the consent page in
/// the real browser (so it never sees the password), receives the redirect on
/// `http://127.0.0.1:<random port>`, and exchanges the code with PKCE. The
/// refresh token then lives in the OS keychain, which is what keeps the link
/// alive between runs.
class LoopbackDriveAuth implements DriveAuth {
  LoopbackDriveAuth({
    required DriveConfig config,
    required DriveTokenStore store,
    required http.Client client,
    Future<bool> Function(Uri uri)? openBrowser,
    this.timeout = const Duration(minutes: 5),
  })  : _config = config,
        _store = store,
        _client = client,
        _openBrowser = openBrowser ?? _launchExternally;

  final DriveConfig _config;
  final DriveTokenStore _store;
  final http.Client _client;
  final Future<bool> Function(Uri uri) _openBrowser;
  final Duration timeout;

  static Future<bool> _launchExternally(Uri uri) =>
      launchUrl(uri, mode: LaunchMode.externalApplication);

  @override
  bool get isAvailable => _config.isConfigured;

  @override
  String get unavailableReason => _config.isConfigured
      ? ''
      : 'النسخ على Google Drive محتاج معرّف تطبيق من Google (client ID) في '
          'النسخة اللي بتستخدمها. النسخة بتتحفظ على جهازك.';

  @override
  Future<OAuthTokens?> silentToken() async {
    final OAuthTokens? stored = await _store.read();
    if (stored == null) return null;
    if (stored.isFresh) return stored;

    final String? refresh = stored.refreshToken;
    if (refresh == null || refresh.isEmpty) return null;

    try {
      final OAuthTokens renewed = await refreshAccessToken(
        client: _client,
        config: _config,
        refreshToken: refresh,
      );
      await _store.write(renewed);
      return renewed;
    } on DriveAuthException {
      // The grant is gone (revoked, or a testing-mode token expired). Keep the
      // stored value out of the way so the page offers a fresh connect.
      await _store.clear();
      return null;
    }
  }

  @override
  Future<OAuthTokens> connect() async {
    if (!_config.isConfigured) {
      throw DriveAuthException(unavailableReason, code: 'not_configured');
    }

    final HttpServer server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    try {
      final Uri redirectUri = Uri.parse('http://127.0.0.1:${server.port}');
      final String verifier = createCodeVerifier();
      final String state = _randomState();

      final Uri authorizationUrl = authorizationUri(
        config: _config,
        redirectUri: redirectUri,
        challenge: codeChallengeFor(verifier),
        state: state,
      );

      final Future<HttpRequest> pending = server.first;
      final bool opened = await _openBrowser(authorizationUrl);
      if (!opened) {
        throw const DriveAuthException(
          'مش قادر أفتح المتصفح لربط Google Drive.',
          code: 'browser_unavailable',
        );
      }

      final HttpRequest request = await pending.timeout(
        timeout,
        onTimeout: () => throw const DriveAuthException(
          'الربط ماخلصش. جرّب تاني ووافق على الإذن في المتصفح.',
          code: 'timeout',
        ),
      );

      final String? error = request.uri.queryParameters['error'];
      final String? code = request.uri.queryParameters['code'];
      final String? returnedState = request.uri.queryParameters['state'];

      request.response
        ..statusCode = 200
        ..headers.contentType = ContentType.html
        ..write(_closingPage(error == null));
      await request.response.close();

      if (error != null) {
        throw DriveAuthException(
          error == 'access_denied'
              ? 'إنت لغيت الإذن، فمفيش ربط.'
              : 'Google رجّع خطأ في الربط ($error).',
          code: error,
        );
      }
      if (code == null || returnedState != state) {
        throw const DriveAuthException(
          'رد الربط مش مطابق للطلب. جرّب تاني.',
          code: 'bad_response',
        );
      }

      final OAuthTokens tokens = await exchangeAuthorizationCode(
        client: _client,
        config: _config,
        code: code,
        verifier: verifier,
        redirectUri: redirectUri,
      );
      await _store.write(tokens);
      return tokens;
    } finally {
      await server.close(force: true);
    }
  }

  @override
  Future<void> disconnect() => _store.clear();

  static String _randomState([Random? random]) {
    final Random rng = random ?? Random.secure();
    final StringBuffer buffer = StringBuffer();
    for (int i = 0; i < 24; i++) {
      buffer.write(rng.nextInt(10));
    }
    return buffer.toString();
  }

  /// The tab the user lands on after consenting. Arabic, and it says the only
  /// thing they need to know: go back to the app.
  static String _closingPage(bool ok) => '''
<!doctype html>
<html lang="ar" dir="rtl"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Hesaby</title>
<style>
 body{font-family:system-ui,-apple-system,"Segoe UI",sans-serif;background:#f7f7f7;
      margin:0;display:flex;min-height:100vh;align-items:center;justify-content:center}
 .card{background:#fff;border:1px solid #e3e3e3;border-radius:16px;padding:28px;
       max-width:420px;text-align:center;color:#1b1b1b}
 h1{font-size:20px;margin:0 0 8px}
 p{margin:0;color:#5a5a5a;line-height:1.7}
</style></head><body><div class="card">
<h1>${ok ? 'تم ربط Google Drive' : 'الربط ماتمّش'}</h1>
<p>${ok ? 'ارجع لتطبيق Hesaby وكمّل.' : 'ارجع للتطبيق وجرّب تاني.'}</p>
</div></body></html>''';
}
