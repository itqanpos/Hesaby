// lib/core/network/operation_queue.dart

import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../utils/logger.dart';
import 'pending_operation.dart';

/// Persistent FIFO queue of write operations awaiting delivery to the
/// server.
///
/// Storage: a single JSON blob in [SharedPreferences] under
/// [_storageKey]. The blob is a small object:
///
/// ```json
/// { "version": 1, "operations": [ {...}, {...} ] }
/// ```
///
/// **Reactivity:** the queue is mutable, so every successful mutation
/// bumps a monotonic [_revision] counter and emits a tick on [onChanged].
/// Riverpod consumers subscribe to that stream (see
/// `operationQueueRevisionProvider`) to rebuild whenever the queue
/// changes.
///
/// **Serialized writes.** A private lock guarantees that concurrent
/// mutations cannot interleave disk writes.
///
/// **Corruption-tolerant.** Individual operations that fail to decode
/// are dropped with a warning; the rest of the queue survives.
///
/// **Multi-tenant aware.** [forCompany] filters by `companyId` so a user
/// who is a member of more than one company sees only the operations of
/// the current tenant.
/// فشل حفظ الطابور على الجهاز.
///
/// **ده أهم استثناء في الملف**: معناه العملية **مش** على الجهاز. اللي بيستدعي
/// `enqueue` لازم يعرف، عشان ما يقولش للمستخدم «اتسجلت» وهي في الرام بس —
/// وقفل التطبيق بعدها يضيّعها.
class OperationQueueStorageException implements Exception {
  const OperationQueueStorageException(this.cause);

  final Object cause;

  @override
  String toString() =>
      'OperationQueueStorageException: تعذّر حفظ العملية على الجهاز ($cause)';
}

class OperationQueue {
  OperationQueue(this._prefs, {Future<bool> Function(String, String)? persist})
      : _persistOverride = persist;

  final SharedPreferences _prefs;

  /// نقطة حقن للاختبار: بتحاكي فشل التخزين (مساحة ممتلئة).
  final Future<bool> Function(String key, String value)? _persistOverride;

  /// Bump this when the on-disk shape changes in a way that is not
  /// backward-compatible. On mismatch, the queue is silently dropped.
  static const int _schemaVersion = 1;

  static const String _storageKey = 'hesabi.offline.queue.v1';

  /// آخر نسخة سليمة من الطابور، بتتكتب قبل أي كتابة جديدة.
  ///
  /// الكتابة الجديدة لو خرّبت الملف (أو التطبيق اتقفل في نصّها)، القراءة
  /// بترجع للنسخة دي بدل ما تمسح الطابور كله. ضياع فاتورة واحدة أسوأ من
  /// إعادة إرسال عملية (والسيرفر بيرفض التكرار بالـclient_uuid).
  static const String _backupKey = 'hesabi.offline.queue.v1.backup';

  /// In-memory cache. Always in sync with disk while [_loaded] is `true`.
  final List<PendingOperation> _cache = <PendingOperation>[];

  bool _loaded = false;

  /// Guards [_writeToDisk] against concurrent disk writes.
  Future<void>? _writeLock;

  // ---------------------------------------------------------------------------
  // Reactivity
  // ---------------------------------------------------------------------------

  int _revision = 0;

  final StreamController<void> _revisionController =
      StreamController<void>.broadcast();

  /// Monotonic counter incremented after every successful mutation.
  ///
  /// Consumers can compare two reads to detect changes without comparing
  /// the queue's contents.
  int get revision => _revision;

  /// Broadcast stream that emits once per successful mutation.
  ///
  /// Emits `void` — the current [revision] must be read from the queue.
  /// The stream is closed by [dispose].
  Stream<void> get onChanged => _revisionController.stream;

  /// Increments [_revision] and notifies listeners.
  void _bump() {
    _revision++;
    if (!_revisionController.isClosed) {
      _revisionController.add(null);
    }
  }

  /// Closes the internal stream. Call once when the queue is no longer
  /// needed (typically when the Riverpod container is disposed).
  ///
  /// Safe to call multiple times.
  Future<void> dispose() async {
    if (_revisionController.isClosed) return;
    await _revisionController.close();
  }

  // ---------------------------------------------------------------------------
  // Loading
  // ---------------------------------------------------------------------------

  /// Loads the queue from disk. Idempotent — subsequent calls are no-ops.
  ///
  /// Safe to call multiple times; only the first call touches disk.
  Future<void> load() async {
    if (_loaded) return;

    final String? raw = _prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) {
      _loaded = true;
      return;
    }

    // الملف الأساسي تلف؟ النسخة الاحتياطية قبل أي مسح.
    if (!_loadFrom(raw)) {
      final String? backup = _prefs.getString(_backupKey);
      if (backup != null && backup.isNotEmpty && _loadFrom(backup)) {
        AppLogger.warning(
          'OperationQueue: main blob was corrupt — restored the backup.',
        );
        await _prefs.setString(_storageKey, backup);
        _loaded = true;
        return;
      }
      AppLogger.warning(
        'OperationQueue: main blob and backup are both unusable — resetting.',
      );
      await _prefs.remove(_storageKey);
      _cache.clear();
      _loaded = true;
      return;
    }
    _loaded = true;
  }

  /// بيقرا blob في [_cache]. `false` = الملف تالف (أو نسخة مخطط قديمة).
  bool _loadFrom(String raw) {
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map<String, Object?>) return false;

      final Object? versionRaw = decoded['version'];
      if (versionRaw is! int || versionRaw != _schemaVersion) return false;

      final Object? opsRaw = decoded['operations'];
      if (opsRaw is! List) return false;

      final List<PendingOperation> parsed = <PendingOperation>[];
      for (final Object? entry in opsRaw) {
        if (entry is! Map) continue;
        final Map<String, Object?> map = <String, Object?>{
          for (final MapEntry<Object?, Object?> e in entry.entries)
            if (e.key is String) e.key! as String: e.value,
        };
        final PendingOperation? op = PendingOperation.tryFromJson(map);
        if (op == null) {
          AppLogger.warning('OperationQueue: skipping corrupt entry.');
          continue;
        }
        parsed.add(op);
      }

      _cache
        ..clear()
        ..addAll(parsed);
      return true;
    } on Object catch (error) {
      AppLogger.warning('OperationQueue: could not read the stored blob: $error');
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // Reads
  // ---------------------------------------------------------------------------

  /// Returns a defensive copy of every queued operation (all companies).
  List<PendingOperation> all() => List<PendingOperation>.unmodifiable(_cache);

  /// Returns every queued operation for [companyId], oldest first.
  List<PendingOperation> forCompany(String companyId) {
    final List<PendingOperation> filtered = _cache
        .where((PendingOperation op) => op.companyId == companyId)
        .toList(growable: false);
    filtered.sort(
      (PendingOperation a, PendingOperation b) =>
          a.createdAt.compareTo(b.createdAt),
    );
    return List<PendingOperation>.unmodifiable(filtered);
  }

  /// Returns every queued operation of [type] for [companyId], oldest
  /// first.
  List<PendingOperation> forCompanyAndType(
    String companyId,
    PendingOperationType type,
  ) {
    return forCompany(companyId)
        .where((PendingOperation op) => op.type == type)
        .toList(growable: false);
  }

  /// Looks up a single operation by its client UUID, or returns `null`.
  PendingOperation? byUuid(String clientUuid) {
    for (final PendingOperation op in _cache) {
      if (op.clientUuid == clientUuid) return op;
    }
    return null;
  }

  /// Count of operations currently queued for [companyId].
  int countForCompany(String companyId) {
    return _cache
        .where((PendingOperation op) => op.companyId == companyId)
        .length;
  }

  /// Count of operations marked [PendingOperationStatus.failed] for
  /// [companyId].
  int failedCountForCompany(String companyId) {
    return _cache
        .where(
          (PendingOperation op) =>
              op.companyId == companyId && op.isFailed,
        )
        .length;
  }

  // ---------------------------------------------------------------------------
  // Writes
  // ---------------------------------------------------------------------------

  /// Appends [operation] to the queue and persists the change.
  ///
  /// If an operation with the same [PendingOperation.clientUuid] already
  /// exists, the existing entry is replaced (idempotent enqueue).
  Future<void> enqueue(PendingOperation operation) async {
    _ensureLoaded();

    final int existingIndex = _cache.indexWhere(
      (PendingOperation op) => op.clientUuid == operation.clientUuid,
    );
    final PendingOperation? previous =
        existingIndex >= 0 ? _cache[existingIndex] : null;
    if (existingIndex >= 0) {
      _cache[existingIndex] = operation;
    } else {
      _cache.add(operation);
    }

    try {
      await _persist();
    } on Object {
      // الحفظ فشل (مساحة ممتلئة، أو تخزين بيرمي): بنرجّع الذاكرة زي ما كانت
      // وبنرمي. القاعدة: العملية اللي في الذاكرة بس مش «متسجلة» — لو سبناها،
      // الشاشة بتطبع ريسيت وتفضّي السلة والبيعة تضيع مع أول قفل للتطبيق.
      if (previous != null) {
        _cache[existingIndex] = previous;
      } else {
        _cache.removeWhere(
          (PendingOperation op) => op.clientUuid == operation.clientUuid,
        );
      }
      rethrow;
    }
    _bump();
  }

  /// Replaces an existing operation in place.
  ///
  /// No-op if the operation is not present in the queue.
  Future<void> update(PendingOperation operation) async {
    _ensureLoaded();

    final int index = _cache.indexWhere(
      (PendingOperation op) => op.clientUuid == operation.clientUuid,
    );
    if (index < 0) return;
    _cache[index] = operation;
    await _persist();
    _bump();
  }

  /// Removes the operation identified by [clientUuid].
  ///
  /// No-op if the operation is not present.
  Future<void> remove(String clientUuid) async {
    _ensureLoaded();

    final int index = _cache.indexWhere(
      (PendingOperation op) => op.clientUuid == clientUuid,
    );
    if (index < 0) return;
    _cache.removeAt(index);
    await _persist();
    _bump();
  }

  /// Removes every operation belonging to [companyId].
  Future<void> clearForCompany(String companyId) async {
    _ensureLoaded();

    final int before = _cache.length;
    _cache.removeWhere(
      (PendingOperation op) => op.companyId == companyId,
    );
    if (_cache.length == before) return;

    await _persist();
    _bump();
  }

  /// Removes every queued operation (all companies).
  ///
  /// Intended for sign-out and account-switch flows.
  Future<void> clearAll() async {
    _ensureLoaded();

    final bool hadAnything = _cache.isNotEmpty;
    _cache.clear();
    await _prefs.remove(_storageKey);
    if (hadAnything) {
      _bump();
    }
  }

  // ---------------------------------------------------------------------------
  // Persistence
  // ---------------------------------------------------------------------------

  void _ensureLoaded() {
    if (!_loaded) {
      throw StateError(
        'OperationQueue.load() must be called before any mutation. '
        'Use operationQueueProvider to obtain a loaded instance.',
      );
    }
  }

  /// Serializes [_cache] to disk.
  ///
  /// Uses a small internal lock so that two concurrent callers cannot
  /// interleave disk writes. Only one writer is allowed at a time.
  Future<void> _persist() {
    final Future<void> previous = _writeLock ?? Future<void>.value();
    // فشل كتابة قديمة مايقفلش الطابور: بعد ما التخزين يترجّع (المستخدم فضّى
    // مساحة) لازم الكتابة الجديدة تعدّي. من غير `catchError` ده، الـlock
    // بيفضل شايل future فاشل وكل `enqueue` بعده بيرمي نفس الخطأ القديم.
    final Future<void> next =
        previous.catchError((Object _) {}).then((_) => _writeToDisk());
    _writeLock = next;
    return next;
  }

  /// بيكتب الطابور على الجهاز، **وبيرمي** لو الكتابة ما حصلتش.
  ///
  /// `SharedPreferences.setString` بيرجّع `false` لما التخزين يرفض (مساحة
  /// ممتلئة على أندرويد)، وده كان بيتبلع في `try/catch` فالعملية تتحسب
  /// متسجلة وهي مش متسجلة. النتيجة: فاتورة بتطبع ريسيت وتضيع.
  Future<void> _writeToDisk() async {
    final Map<String, Object?> payload = <String, Object?>{
      'version': _schemaVersion,
      'operations': _cache
          .map((PendingOperation op) => op.toJson())
          .toList(growable: false),
    };

    final String encoded;
    try {
      encoded = jsonEncode(payload);
    } on Object catch (error, stackTrace) {
      AppLogger.error(
        'OperationQueue: could not encode the queue.',
        error,
        stackTrace,
      );
      throw OperationQueueStorageException(error);
    }

    // النسخة السليمة الحالية بتتحفظ قبل الكتابة فوقها (best-effort: فشلها
    // مايمنعش الكتابة الأساسية).
    try {
      final String? previous = _prefs.getString(_storageKey);
      if (previous != null && previous.isNotEmpty) {
        await _prefs.setString(_backupKey, previous);
      }
    } on Object catch (error) {
      AppLogger.warning('OperationQueue: backup write failed: $error');
    }

    try {
      final Future<bool> Function(String, String) write =
          _persistOverride ?? _prefs.setString;
      final bool saved = await write(_storageKey, encoded);
      if (!saved) {
        throw const OperationQueueStorageException('setString returned false');
      }
    } on OperationQueueStorageException {
      rethrow;
    } on Object catch (error, stackTrace) {
      AppLogger.error(
        'OperationQueue: persist failed.',
        error,
        stackTrace,
      );
      throw OperationQueueStorageException(error);
    }
  }
}
