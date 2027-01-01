// lib/core/storage/local_blob_store_provider.dart

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/logger.dart';
import 'indexed_db_blob_store.dart';
import 'legacy_local_storage_migration.dart';
import 'local_blob_store.dart';
import 'preferences_blob_store.dart';
import 'storage_pressure.dart';
import 'web_idb_factory.dart';

/// المخزن اللي الطابور والكاشات بيقعدوا فيه.
///
/// على الويب: IndexedDB، والقديم اللي في localStorage بيتنقل مرة واحدة.
/// على الموبايل والديسكتوب: SharedPreferences زي ما كان.
final FutureProvider<LocalBlobStore> localBlobStoreProvider =
    FutureProvider<LocalBlobStore>((Ref ref) async {
  final SharedPreferences preferences = await SharedPreferences.getInstance();
  final LocalBlobStore store = await openLocalBlobStore(preferences);
  ref.onDispose(() {
    unawaited(store.close());
  });
  return store;
});

/// بيختار المخزن المناسب للمنصة.
///
/// لو IndexedDB مش متاح (متصفح قديم، وضع خاص، أو المتصفح رافض يفتحه)
/// بنرجع لـlocalStorage بدل ما التطبيق يقف: الشغل بيكمل بس بسقف خمس ميجا،
/// والرسالة اللي بتظهر للمستخدم بتقول إن المساحة قربت تمتلي.
Future<LocalBlobStore> openLocalBlobStore(
  SharedPreferences preferences,
) async {
  if (!kIsWeb) {
    return PreferencesLocalBlobStore(preferences);
  }

  try {
    final IndexedDbLocalBlobStore store =
        IndexedDbLocalBlobStore(webIdbFactory());
    await store.open();

    final LegacyMigrationReport report = await LegacyLocalStorageMigration(
      legacy: SharedPreferencesLegacyStore(preferences),
      target: store,
    ).run();

    if (report.didAnything) {
      AppLogger.info(
        'Local storage moved to IndexedDB: '
        '${report.migratedKeys.length} key(s), ${report.bytesCopied} chars.',
      );
    }
    if (report.hasFailures) {
      // القديم لسه مكانه، والترحيل هيتكرر في الفتحة الجاية.
      AppLogger.warning(
        'Some local keys could not be moved to IndexedDB: '
        '${report.failedKeys.join(', ')}',
      );
    }

    return store;
  } on Object catch (error, stackTrace) {
    AppLogger.error(
      'IndexedDB is not available, keeping localStorage.',
      error,
      stackTrace,
    );
    return PreferencesLocalBlobStore(preferences);
  }
}

/// حالة المساحة، وبتتحدث مع كل كتابة.
final StreamProvider<StoragePressure> storagePressureStreamProvider =
    StreamProvider<StoragePressure>((Ref ref) {
  final LocalBlobStore? store = ref.watch(localBlobStoreProvider).valueOrNull;
  if (store == null) {
    return Stream<StoragePressure>.value(StoragePressure.unlimited);
  }
  return store.watchPressure();
});

/// آخر حالة معروفة للمساحة (بتقرا من غير `await`).
final Provider<StoragePressure> storagePressureProvider =
    Provider<StoragePressure>((Ref ref) {
  final StoragePressure? pressure =
      ref.watch(storagePressureStreamProvider).valueOrNull;
  return pressure ?? StoragePressure.unlimited;
});

/// هل لازم ننبّه المستخدم إن المساحة قربت تمتلي؟
final Provider<bool> offlineStorageWarningProvider = Provider<bool>((Ref ref) {
  return ref.watch(storagePressureProvider).level != StoragePressureLevel.ok;
});
