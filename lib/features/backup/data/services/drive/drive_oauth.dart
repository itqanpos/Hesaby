// lib/features/backup/data/services/drive/drive_oauth.dart

import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'drive_config.dart';

/// What Google handed back for one user.
class OAuthTokens {
  const OAuthTokens({
    required this.accessToken,
    required this.expiresAt,
    this.refreshToken,
    this.scope,
  });

  final String accessToken;
  final DateTime expiresAt;
  final String? refreshToken;
  final String? scope;

  /// A minute of slack, so a token is never used right at its last second.
  bool get isFresh =>
      DateTime.now().toUtc().add(const Duration(minutes: 1)).isBefore(expiresAt);

  Map<String, dynamic> toJson() => <String, dynamic>{
        'access_token': accessToken,
        'expires_at': expiresAt.toUtc().toIso8601String(),
        'refresh_token': refreshToken,
        'scope': scope,
      };

  static OAuthTokens? fromJson(Map<String, dynamic> json) {
    final Object? access = json['access_token'];
    final Object? expires = json['expires_at'];
    if (access is! String || access.isEmpty || expires is! String) return null;
    final DateTime? at = DateTime.tryParse(expires);
    if (at == null) return null;
    return OAuthTokens(
      accessToken: access,
      expiresAt: at.toUtc(),
      refreshToken: json['refresh_token'] as String?,
      scope: json['scope'] as String?,
    );
  }
}

/// A Drive authorization problem with a message fit for the page.
class DriveAuthException implements Exception {
  const DriveAuthException(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => 'DriveAuthException($code): $message';
}

/// Random PKCE verifier: 43-128 characters from the unreserved set.
String createCodeVerifier([Random? random]) {
  final Random rng = random ?? Random.secure();
  const String alphabet =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
  final StringBuffer buffer = StringBuffer();
  for (int i = 0; i < 64; i++) {
    buffer.write(alphabet[rng.nextInt(alphabet.length)]);
  }
  return buffer.toString();
}

/// S256 challenge: BASE64URL(SHA256(verifier)), no padding.
String codeChallengeFor(String verifier) {
  final List<int> digest = sha256.convert(ascii.encode(verifier)).bytes;
  return base64Url.encode(digest).replaceAll('=', '');
}

/// The URL the system browser is sent to.
Uri authorizationUri({
  required DriveConfig config,
  required Uri redirectUri,
  required String challenge,
  required String state,
  String? loginHint,
}) {
  return Uri.parse(config.endpoints.authorization).replace(
    queryParameters: <String, String>{
      'client_id': config.clientId,
      'redirect_uri': redirectUri.toString(),
      'response_type': 'code',
      'scope': config.scope,
      'code_challenge': challenge,
      'code_challenge_method': 'S256',
      'state': state,
      'access_type': 'offline',
      // Without this Google only returns a refresh token on the very first
      // consent. Asking explicitly keeps the link alive after a re-connect.
      'prompt': 'consent',
      if (loginHint != null && loginHint.isNotEmpty) 'login_hint': loginHint,
    },
  );
}

/// Exchanges the authorization code for tokens.
Future<OAuthTokens> exchangeAuthorizationCode({
  required http.Client client,
  required DriveConfig config,
  required String code,
  required String verifier,
  required Uri redirectUri,
}) async {
  final Map<String, String> body = <String, String>{
    'code': code,
    'client_id': config.clientId,
    'redirect_uri': redirectUri.toString(),
    'grant_type': 'authorization_code',
    'code_verifier': verifier,
  };
  if (config.clientSecret.isNotEmpty) {
    body['client_secret'] = config.clientSecret;
  }
  return _postToken(client, config, body);
}

/// Trades the refresh token for a new access token.
Future<OAuthTokens> refreshAccessToken({
  required http.Client client,
  required DriveConfig config,
  required String refreshToken,
}) async {
  final Map<String, String> body = <String, String>{
    'refresh_token': refreshToken,
    'client_id': config.clientId,
    'grant_type': 'refresh_token',
  };
  if (config.clientSecret.isNotEmpty) {
    body['client_secret'] = config.clientSecret;
  }
  final OAuthTokens tokens = await _postToken(client, config, body);
  // Google omits the refresh token on a refresh; keep the one we have.
  return OAuthTokens(
    accessToken: tokens.accessToken,
    expiresAt: tokens.expiresAt,
    refreshToken: tokens.refreshToken ?? refreshToken,
    scope: tokens.scope,
  );
}

Future<OAuthTokens> _postToken(
  http.Client client,
  DriveConfig config,
  Map<String, String> body,
) async {
  final http.Response response = await client.post(
    Uri.parse(config.endpoints.token),
    headers: const <String, String>{
      'Content-Type': 'application/x-www-form-urlencoded',
    },
    body: body,
  );

  Map<String, dynamic> json = <String, dynamic>{};
  try {
    final Object? decoded = jsonDecode(response.body);
    if (decoded is Map<String, dynamic>) json = decoded;
  } catch (_) {
    // Falls through to the status check: a non-JSON body is a server problem.
  }

  if (response.statusCode != 200) {
    final String error = (json['error'] as String?) ?? 'http_${response.statusCode}';
    throw DriveAuthException(
      error == 'invalid_grant'
          ? 'الربط انتهى. اربط Google Drive تاني.'
          : 'Google رفض الطلب ($error).',
      code: error,
    );
  }

  final Object? access = json['access_token'];
  if (access is! String || access.isEmpty) {
    throw const DriveAuthException('Google رجّع رد مش متوقع.');
  }
  final int expiresIn = (json['expires_in'] as num?)?.toInt() ?? 3600;
  return OAuthTokens(
    accessToken: access,
    expiresAt: DateTime.now().toUtc().add(Duration(seconds: expiresIn)),
    refreshToken: json['refresh_token'] as String?,
    scope: json['scope'] as String?,
  );
}
