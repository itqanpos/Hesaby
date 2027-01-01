// lib/core/storage/local_blob_store.dart
//
// واجهة التخزين المحلي للنصوص: الطابور والكاشات بيقعدوا هنا.
//
// ليه واجهة أصلاً؟ لأن التخزين مكانه مختلف حسب المنصة:
//   * الويب: IndexedDB (سقف المتصفح لـlocalStorage خمس ميجا لكل موقع،
//     والطابور لوحده ممكن يوصلها بعد كام يوم بيع أوفلاين).
//   * الموبايل والديسكتوب: SharedPreferences زي ما هو.
// كل واحد فيهم ملف لوحده، والكود اللي فوق بيتعامل مع [LocalBlobStore] بس.
//
// الملف ده نقي من Flutter عن قصد (imports: dart:async, dart:convert) عشان
// يتختبر من غير Flutter.

import 'dart:async';
import 'dart:convert';

import 'storage_pressure.dart';

/// ستريم بيبدأ بالحالة الحالية، وبعدها كل تغيير.
///
/// الفرق عن `async* { yield current; yield* changes; }` إن الحالة بتتبعت
/// **لحظة** الاشتراك، وأي تغيير بيحصل في نفس اللحظة مابيضيعش: الاشتراك في
/// [changes] بيحصل قبل ما أول قيمة توصل للمستمع.
Stream<StoragePressure> watchStoragePressure({
  required StoragePressure Function() current,
  required Stream<StoragePressure> changes,
}) {
  late final StreamController<StoragePressure> controller;
  StreamSubscription<StoragePressure>? subscription;

  controller = StreamController<StoragePressure>(
    onListen: () {
      subscription = changes.listen(
        controller.add,
        onError: controller.addError,
      );
      controller.add(current());
    },
    onCancel: () async {
      await subscription?.cancel();
      subscription = null;
    },
  );

  return controller.stream;
}

/// تخزين مفتاح/نص (JSON) دائم.
abstract interface class LocalBlobStore {
  /// يفتح المخزن ويجهّزه. لازم يتنادى قبل أي قراءة أو كتابة.
  Future<void> open();

  /// بيرجع النص المحفوظ تحت [key]، أو `null` لو مش موجود.
  Future<String?> read(String key);

  /// بيحفظ [value] تحت [key]، ويستبدل اللي كان موجود.
  ///
  /// بيرمي [LocalStorageFullException] لو الكتابة هتعدّي سقف المخزن،
  /// واللي كان محفوظ بيفضل زي ما هو.
  Future<void> write(String key, String value);

  /// بيمسح [key]. مش بيرمي لو المفتاح مش موجود.
  Future<void> delete(String key);

  /// كل المفاتيح الموجودة في المخزن.
  Future<List<String>> keys();

  /// الحجم المستخدم بالبايت (صفر لو المخزن مش بيحسب).
  int get usedBytes;

  /// السقف بالبايت (صفر = بلا سقف).
  int get limitBytes;

  /// الحالة الحالية.
  StoragePressure get pressure;

  /// الحالة الحالية، وبعدها كل تغيير.
  Stream<StoragePressure> watchPressure();

  /// يقفل المخزن. آمن لو اتنداه أكتر من مرة.
  Future<void> close();
}

/// بترمي لما الكتابة تتعدّى سقف المخزن.
///
/// مش خطأ شبكة ومش خطأ بيانات: معناها إن الجهاز مبقاش قادر يستقبل عمليات
/// جديدة، ولازم المستخدم يرفع اللي في الطابور (يتصل بالنت) قبل ما يكمل بيع.
class LocalStorageFullException implements Exception {
  const LocalStorageFullException({
    required this.key,
    required this.usedBytes,
    required this.limitBytes,
    required this.attemptedBytes,
  });

  final String key;
  final int usedBytes;
  final int limitBytes;
  final int attemptedBytes;

  @override
  String toString() =>
      'LocalStorageFullException($key: used=$usedBytes, limit=$limitBytes, '
      'attempted=$attemptedBytes)';
}

/// مخزن في الذاكرة: للاختبارات وللأغراض المؤقتة.
class InMemoryLocalBlobStore implements LocalBlobStore {
  InMemoryLocalBlobStore({this.limitBytes = 0});

  final Map<String, String> _values = <String, String>{};
  final StreamController<StoragePressure> _pressureController =
      StreamController<StoragePressure>.broadcast();

  @override
  final int limitBytes;

  int _usedBytes = 0;

  @override
  int get usedBytes => _usedBytes;

  @override
  StoragePressure get pressure => StoragePressure(
        usedBytes: _usedBytes,
        limitBytes: limitBytes,
        level: StoragePressure.levelFor(
          usedBytes: _usedBytes,
          limitBytes: limitBytes,
        ),
      );

  @override
  Future<void> open() async {}

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async {
    final int bytes = utf8.encode(value).length;
    final String? previousValue = _values[key];
    final int previous = previousValue == null
        ? 0
        : utf8.encode(previousValue).length;
    final int projected = _usedBytes - previous + bytes;
    if (limitBytes > 0 && projected > limitBytes) {
      throw LocalStorageFullException(
        key: key,
        usedBytes: _usedBytes,
        limitBytes: limitBytes,
        attemptedBytes: bytes,
      );
    }

    final StoragePressure before = pressure;
    _values[key] = value;
    _usedBytes = projected;
    _emitIfChanged(before);
  }

  @override
  Future<void> delete(String key) async {
    final String? previousValue = _values.remove(key);
    if (previousValue == null) return;
    final StoragePressure before = pressure;
    _usedBytes -= utf8.encode(previousValue).length;
    if (_usedBytes < 0) _usedBytes = 0;
    _emitIfChanged(before);
  }

  @override
  Future<List<String>> keys() async =>
      _values.keys.toList(growable: false)..sort();

  @override
  Stream<StoragePressure> watchPressure() => watchStoragePressure(
        current: () => pressure,
        changes: _pressureController.stream,
      );

  @override
  Future<void> close() async {
    if (_pressureController.isClosed) return;
    await _pressureController.close();
  }

  void _emitIfChanged(StoragePressure before) {
    final StoragePressure after = pressure;
    if (after == before) return;
    if (_pressureController.isClosed) return;
    _pressureController.add(after);
  }
}
