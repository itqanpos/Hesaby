// lib/core/storage/preferences_blob_store.dart

import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import 'legacy_local_storage_migration.dart';
import 'local_blob_store.dart';
import 'storage_pressure.dart';

/// [LocalBlobStore] فوق SharedPreferences — المنصة غير الويب.
///
/// على الموبايل والديسكتوب مفيش سقف عملي قريب، فمفيش حساب حجم ولا تنبيه
/// ([StoragePressure.unlimited])، والسلوك زي ما كان قبل التغيير بالظبط.
class PreferencesLocalBlobStore implements LocalBlobStore {
  PreferencesLocalBlobStore(this._preferences);

  final SharedPreferences _preferences;

  @override
  Future<void> open() async {}

  @override
  Future<String?> read(String key) async => _preferences.getString(key);

  @override
  Future<void> write(String key, String value) =>
      _preferences.setString(key, value);

  @override
  Future<void> delete(String key) => _preferences.remove(key);

  @override
  Future<List<String>> keys() async =>
      _preferences.getKeys().toList(growable: false);

  @override
  int get usedBytes => 0;

  @override
  int get limitBytes => 0;

  @override
  StoragePressure get pressure => StoragePressure.unlimited;

  @override
  Stream<StoragePressure> watchPressure() => const Stream<StoragePressure>.empty();

  @override
  Future<void> close() async {}
}

/// [LegacyStringStore] فوق SharedPreferences — اللي الترحيل بيقرا منه.
///
/// الترحيل بيقرا المفاتيح القديمة من هنا ويمسحها بعد ما تتنسخ، فلو اتشغّل
/// تاني بيلاقيها مش موجودة وخلاص.
class SharedPreferencesLegacyStore implements LegacyStringStore {
  const SharedPreferencesLegacyStore(this._preferences);

  final SharedPreferences _preferences;

  @override
  String? read(String key) => _preferences.getString(key);

  @override
  Set<String> keys() => _preferences.getKeys();

  @override
  Future<void> remove(String key) => _preferences.remove(key);
}
