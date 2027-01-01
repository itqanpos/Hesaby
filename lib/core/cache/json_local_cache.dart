// lib/core/cache/json_local_cache.dart

import 'dart:convert';

import '../storage/local_blob_store.dart';
import '../utils/logger.dart';

/// Generic JSON-based local cache backed by [LocalBlobStore].
///
/// **القراءة متزامنة عن قصد.** المستودعات (المنتجات والعملاء) بتقرا الكاش
/// جوه مسار الفشل من غير `await`، فلو خليها `Future` كان كل استدعاء محتاج
/// تعديل. عشان كده المحتوى بيتقرا مرة واحدة في [load] وبيقعد في الذاكرة
/// (`_mirror`)، والكتابة بتمشي على المخزن والذاكرة مع بعض.
///
/// المخزن نفسه على الويب هو IndexedDB (سقف أكبر بكتير من خمس ميجا
/// localStorage) — شوف `local_blob_store_provider.dart`.
class JsonLocalCache {
  JsonLocalCache(this._store);

  final LocalBlobStore _store;

  /// نسخة القراءة السريعة. أي مفتاح اتكتب بيتحط هنا قبل ما يتكتب في المخزن.
  final Map<String, String> _mirror = <String, String>{};

  bool _loaded = false;

  static const int _schemaVersion = 1;
  static const String _keyPrefix = 'hesabi.cache.';

  String _key(String prefix, String companyId) => '$_keyPrefix$prefix.$companyId';

  /// بيحمّل كل مفاتيح الكاش من المخزن مرة واحدة. لازم يتنادى قبل أول قراءة.
  Future<void> load() async {
    if (_loaded) return;
    await _store.open();
    for (final String key in await _store.keys()) {
      if (!key.startsWith(_keyPrefix)) continue;
      final String? value = await _store.read(key);
      if (value != null) _mirror[key] = value;
    }
    _loaded = true;
  }

  Future<void> saveList({
    required String prefix,
    required String companyId,
    required List<Map<String, Object?>> items,
  }) async {
    final String key = _key(prefix, companyId);
    try {
      final String encoded = jsonEncode(<String, Object?>{
        'v': _schemaVersion,
        'saved_at': DateTime.now().toUtc().toIso8601String(),
        'items': items,
      });
      _mirror[key] = encoded;
      await _store.write(key, encoded);
    } on Object catch (error) {
      // الكاش مش بيانات: فشل الحفظ مايوقفش الشاشة، والنسخة اللي في الذاكرة
      // بتفضل صالحة للجلسة الحالية.
      AppLogger.warning(
        'JsonLocalCache: save failed for $prefix/$companyId: $error',
      );
    }
  }

  List<Map<String, dynamic>>? loadList({
    required String prefix,
    required String companyId,
  }) {
    try {
      final String? raw = _mirror[_key(prefix, companyId)];
      if (raw == null || raw.isEmpty) return null;

      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      if (decoded['v'] != _schemaVersion) return null;

      final Object? itemsRaw = decoded['items'];
      if (itemsRaw is! List) return null;

      return itemsRaw
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(growable: false);
    } on Object catch (error) {
      AppLogger.warning(
        'JsonLocalCache: load failed for $prefix/$companyId: $error',
      );
      return null;
    }
  }

  DateTime? savedAt({
    required String prefix,
    required String companyId,
  }) {
    try {
      final String? raw = _mirror[_key(prefix, companyId)];
      if (raw == null) return null;
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final Object? savedAtRaw = decoded['saved_at'];
      if (savedAtRaw is! String) return null;
      return DateTime.tryParse(savedAtRaw)?.toLocal();
    } on Object {
      return null;
    }
  }

  Future<void> clear({
    required String prefix,
    required String companyId,
  }) async {
    final String key = _key(prefix, companyId);
    _mirror.remove(key);
    await _store.delete(key);
  }

  Future<void> clearAllForCompany(String companyId) async {
    final String suffix = '.$companyId';
    final List<String> keys = _mirror.keys
        .where((String k) => k.startsWith(_keyPrefix) && k.endsWith(suffix))
        .toList(growable: false);
    for (final String key in keys) {
      _mirror.remove(key);
      await _store.delete(key);
    }
  }
}
