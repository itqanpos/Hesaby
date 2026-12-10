// lib/features/backup/data/services/drive/drive_token_store.dart

import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'drive_oauth.dart';

/// Where the Drive tokens live between runs.
abstract class DriveTokenStore {
  Future<OAuthTokens?> read();

  Future<void> write(OAuthTokens tokens);

  Future<void> clear();
}

/// The OS keychain (Android Keystore, Windows credential store).
///
/// The refresh token is a long-lived credential, so it never goes into
/// SharedPreferences or a plain file.
class SecureDriveTokenStore implements DriveTokenStore {
  const SecureDriveTokenStore([this._storage = const FlutterSecureStorage()]);

  final FlutterSecureStorage _storage;

  static const String _key = 'hesaby.drive.tokens.v1';

  @override
  Future<OAuthTokens?> read() async {
    final String? raw = await _storage.read(key: _key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return OAuthTokens.fromJson(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(OAuthTokens tokens) =>
      _storage.write(key: _key, value: jsonEncode(tokens.toJson()));

  @override
  Future<void> clear() => _storage.delete(key: _key);
}

/// Used by tests and by platforms that cannot store a secret.
class MemoryDriveTokenStore implements DriveTokenStore {
  OAuthTokens? _tokens;

  @override
  Future<OAuthTokens?> read() async => _tokens;

  @override
  Future<void> write(OAuthTokens tokens) async => _tokens = tokens;

  @override
  Future<void> clear() async => _tokens = null;
}
