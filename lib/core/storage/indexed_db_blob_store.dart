// lib/core/storage/indexed_db_blob_store.dart
//
// مخزن الطابور والكاشات على الويب: IndexedDB بدل localStorage.
//
// ليه؟ localStorage سقفه خمس ميجا لكل موقع، والكتابة فيه متزامنة (بتوقف
// الواجهة). طابور أوفلاين فيه كام يوم بيع + كاش المنتجات والعملاء بيقرب من
// السقف ده، وأول ما يوصلها الكتابة بترمي QuotaExceededError والبيعة بتضيع.
//
// الملف ده نقي من Flutter: بياخد [IdbFactory] من بره، فالاختبارات بتشتغل
// بذاكرة ([idbFactoryMemory]) من غير متصفح.

import 'dart:async';
import 'dart:convert';

import 'package:idb_shim/idb.dart';

import 'local_blob_store.dart';
import 'storage_pressure.dart';

/// [LocalBlobStore] فوق IndexedDB.
///
/// الشكل: مخزن واحد للنصوص (`blobs`) ومخزن تاني للأحجام (`sizes`)، فحساب
/// المستخدم بيقرا أرقام صغيرة بس بدل ما يقرا كل المحتوى عند كل إقلاع.
class IndexedDbLocalBlobStore implements LocalBlobStore {
  IndexedDbLocalBlobStore(
    this._factory, {
    this.databaseName = 'hesabi_local',
    this.storeName = 'blobs',
    this.sizesStoreName = 'sizes',
    this.limitBytes = StorageLimits.offlineLimitBytes,
  });

  /// رقم نسخة قاعدة IndexedDB نفسها (مش نسخة شكل البيانات جوه).
  ///
  /// بيزيد بس لو أضفنا مخزن جديد؛ شكل البيانات نفسه بيتحكم فيه
  /// `version` في الطابور والكاشات.
  static const int _databaseVersion = 1;

  final IdbFactory _factory;
  final String databaseName;
  final String storeName;
  final String sizesStoreName;

  @override
  final int limitBytes;

  final Map<String, int> _sizes = <String, int>{};
  final StreamController<StoragePressure> _pressureController =
      StreamController<StoragePressure>.broadcast();

  Database? _database;
  int _usedBytes = 0;
  StoragePressure _pressure = StoragePressure.unlimited;

  @override
  int get usedBytes => _usedBytes;

  @override
  StoragePressure get pressure => _pressure;

  Database get _db {
    final Database? database = _database;
    if (database == null) {
      throw StateError('IndexedDbLocalBlobStore.open() must be called first.');
    }
    return database;
  }

  @override
  Future<void> open() async {
    if (_database != null) return;
    _database = await _factory.open(
      databaseName,
      version: _databaseVersion,
      onUpgradeNeeded: _onUpgradeNeeded,
    );
    await _loadSizes();
  }

  void _onUpgradeNeeded(VersionChangeEvent event) {
    final Database database = event.database;
    final Iterable<String> existing = database.objectStoreNames;
    if (!existing.contains(storeName)) {
      database.createObjectStore(storeName);
    }
    if (!existing.contains(sizesStoreName)) {
      database.createObjectStore(sizesStoreName);
    }
  }

  /// بيقرا الأحجام المحفوظة وبيجمعها مرة واحدة عند الفتح.
  Future<void> _loadSizes() async {
    final Transaction transaction = _db.transaction(
      sizesStoreName,
      idbModeReadOnly,
    );
    final List<Object> records =
        await transaction.objectStore(sizesStoreName).getAll();
    await transaction.completed;

    _sizes.clear();
    int total = 0;
    for (final Object record in records) {
      if (record is! Map) continue;
      final Object? key = record['key'];
      final Object? bytes = record['bytes'];
      if (key is! String || bytes is! int) continue;
      _sizes[key] = bytes;
      total += bytes;
    }
    _usedBytes = total;
    _recomputePressure(notify: false);
  }

  @override
  Future<String?> read(String key) async {
    final Transaction transaction = _db.transaction(
      storeName,
      idbModeReadOnly,
    );
    final Object? value = await transaction.objectStore(storeName).getObject(key);
    await transaction.completed;
    return value is String ? value : null;
  }

  @override
  Future<void> write(String key, String value) async {
    final int bytes = utf8.encode(value).length;
    final int previous = _sizes[key] ?? 0;
    final int projected = _usedBytes - previous + bytes;
    if (limitBytes > 0 && projected > limitBytes) {
      throw LocalStorageFullException(
        key: key,
        usedBytes: _usedBytes,
        limitBytes: limitBytes,
        attemptedBytes: bytes,
      );
    }

    final Transaction transaction = _db.transactionList(
      <String>[storeName, sizesStoreName],
      idbModeReadWrite,
    );
    unawaited(transaction.objectStore(storeName).put(value, key));
    unawaited(
      transaction
          .objectStore(sizesStoreName)
          .put(<String, Object?>{'key': key, 'bytes': bytes}, key),
    );
    await transaction.completed;

    _sizes[key] = bytes;
    _usedBytes = projected;
    _recomputePressure();
  }

  @override
  Future<void> delete(String key) async {
    final Transaction transaction = _db.transactionList(
      <String>[storeName, sizesStoreName],
      idbModeReadWrite,
    );
    unawaited(transaction.objectStore(storeName).delete(key));
    unawaited(transaction.objectStore(sizesStoreName).delete(key));
    await transaction.completed;

    final int removed = _sizes.remove(key) ?? 0;
    _usedBytes -= removed;
    if (_usedBytes < 0) _usedBytes = 0;
    _recomputePressure();
  }

  @override
  Future<List<String>> keys() async {
    final Transaction transaction = _db.transaction(
      storeName,
      idbModeReadOnly,
    );
    final List<Object> keys =
        await transaction.objectStore(storeName).getAllKeys();
    await transaction.completed;
    return keys.whereType<String>().toList(growable: false);
  }

  @override
  Stream<StoragePressure> watchPressure() => watchStoragePressure(
        current: () => _pressure,
        changes: _pressureController.stream,
      );

  @override
  Future<void> close() async {
    _database?.close();
    _database = null;
    if (_pressureController.isClosed) return;
    await _pressureController.close();
  }

  void _recomputePressure({bool notify = true}) {
    final StoragePressure next = StoragePressure(
      usedBytes: _usedBytes,
      limitBytes: limitBytes,
      level: StoragePressure.levelFor(
        usedBytes: _usedBytes,
        limitBytes: limitBytes,
      ),
    );
    if (next == _pressure) return;
    _pressure = next;
    if (!notify) return;
    if (_pressureController.isClosed) return;
    _pressureController.add(next);
  }
}
