// test/core/network/operation_queue_store_test.dart
//
// الطابور بقى بيقعد في [LocalBlobStore] (IndexedDB على الويب) بدل
// SharedPreferences مباشرة. الاختبارات دي بتغطي الطبقة اللي اتغيرت: القراءة
// والكتابة والمساحة الممتلية.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/network/operation_queue.dart';
import 'package:hesabi/core/network/pending_operation.dart';
import 'package:hesabi/core/storage/local_blob_store.dart';

PendingOperation _operation({
  String uuid = 'u1',
  String companyId = 'c1',
  String notes = 'بيع',
  DateTime? createdAt,
}) {
  return PendingOperation(
    clientUuid: uuid,
    type: PendingOperationType.sale,
    companyId: companyId,
    payload: <String, Object?>{'notes': notes},
    createdAt: createdAt ?? DateTime.utc(2027, 1, 1, 10),
  );
}

Future<OperationQueue> _loadedQueue(LocalBlobStore store) async {
  final OperationQueue queue = OperationQueue(store);
  await queue.load();
  return queue;
}

void main() {
  test('الطابور بيحفظ ويقرا من المخزن', () async {
    final InMemoryLocalBlobStore store = InMemoryLocalBlobStore();
    final OperationQueue queue = await _loadedQueue(store);

    expect(queue.all(), isEmpty);
    await queue.enqueue(_operation(uuid: 'u1'));
    await queue.enqueue(_operation(uuid: 'u2'));

    expect(await store.read('hesabi.offline.queue.v1'), isNotNull);

    // طابور جديد على نفس المخزن (زي إعادة فتح التطبيق).
    final OperationQueue reopened = await _loadedQueue(store);
    expect(
      reopened.all().map((PendingOperation op) => op.clientUuid).toSet(),
      <String>{'u1', 'u2'},
    );
  });

  test('enqueue بنفس الـuuid بيستبدل مش بيضيف', () async {
    final InMemoryLocalBlobStore store = InMemoryLocalBlobStore();
    final OperationQueue queue = await _loadedQueue(store);

    await queue.enqueue(_operation(uuid: 'u1', notes: 'أول'));
    await queue.enqueue(_operation(uuid: 'u1', notes: 'تاني'));

    expect(queue.all(), hasLength(1));
    expect(queue.all().single.payload['notes'], 'تاني');
  });

  test('مساحة امتلت: enqueue بترمي والطابور بيرجع زي ما كان', () async {
    // سقف يكفي عملية واحدة بس.
    final InMemoryLocalBlobStore store = InMemoryLocalBlobStore(limitBytes: 400);
    final OperationQueue queue = await _loadedQueue(store);

    await queue.enqueue(_operation(uuid: 'u1'));
    final int countAfterFirst = queue.all().length;
    final int revisionAfterFirst = queue.revision;

    await expectLater(
      queue.enqueue(_operation(uuid: 'u2', notes: 'x' * 200)),
      throwsA(isA<LocalStorageFullException>()),
    );

    // العملية الجديدة مااتحسبتش، واللي كان محفوظ فضل زي ما هو.
    expect(queue.all(), hasLength(countAfterFirst));
    expect(queue.byUuid('u2'), isNull);
    expect(queue.revision, revisionAfterFirst);

    final OperationQueue reopened = await _loadedQueue(store);
    expect(reopened.all(), hasLength(countAfterFirst));
    expect(reopened.byUuid('u2'), isNull);
  });

  test('بعد فشل الكتابة، الكتابة اللي بعدها بتنجح', () async {
    final InMemoryLocalBlobStore store = InMemoryLocalBlobStore(limitBytes: 400);
    final OperationQueue queue = await _loadedQueue(store);

    await expectLater(
      queue.enqueue(_operation(uuid: 'big', notes: 'x' * 500)),
      throwsA(isA<LocalStorageFullException>()),
    );

    await queue.enqueue(_operation(uuid: 'small'));
    expect(queue.byUuid('small'), isNotNull);

    final OperationQueue reopened = await _loadedQueue(store);
    expect(reopened.byUuid('small'), isNotNull);
  });

  test('update و remove بيمشوا على المخزن', () async {
    final InMemoryLocalBlobStore store = InMemoryLocalBlobStore();
    final OperationQueue queue = await _loadedQueue(store);
    await queue.enqueue(_operation(uuid: 'u1'));

    await queue.update(
      _operation(uuid: 'u1').copyWith(status: PendingOperationStatus.failed),
    );
    expect((await _loadedQueue(store)).byUuid('u1')?.status,
        PendingOperationStatus.failed);

    await queue.remove('u1');
    expect((await _loadedQueue(store)).byUuid('u1'), isNull);
  });

  test('clearAll بيمسح المفتاح من المخزن', () async {
    final InMemoryLocalBlobStore store = InMemoryLocalBlobStore();
    final OperationQueue queue = await _loadedQueue(store);
    await queue.enqueue(_operation(uuid: 'u1'));

    await queue.clearAll();

    expect(await store.read('hesabi.offline.queue.v1'), isNull);
    expect((await _loadedQueue(store)).all(), isEmpty);
  });

  test('شكل بيانات بنسخة مختلفة بيتجاهل مش بيتفسّر', () async {
    final InMemoryLocalBlobStore store = InMemoryLocalBlobStore();
    await store.write(
      'hesabi.offline.queue.v1',
      '{"version":99,"operations":[{"client_uuid":"u1"}]}',
    );

    final OperationQueue queue = await _loadedQueue(store);
    expect(queue.all(), isEmpty);
  });

  test('بيانات تالفة في عملية واحدة مابتضيّعش الباقي', () async {
    final InMemoryLocalBlobStore store = InMemoryLocalBlobStore();
    await store.write(
      'hesabi.offline.queue.v1',
      '{"version":1,"operations":['
          '{"client_uuid":"u1","type":"sale","company_id":"c1",'
          '"payload":{},"created_at":"2027-01-01T10:00:00.000Z"},'
          '{"type":"sale"}'
          ']}',
    );

    final OperationQueue queue = await _loadedQueue(store);
    expect(queue.all().map((PendingOperation op) => op.clientUuid), <String>['u1']);
  });

  test('forCompany بيرجع عمليات الشركة مرتبة بالتاريخ', () async {
    final InMemoryLocalBlobStore store = InMemoryLocalBlobStore();
    final OperationQueue queue = await _loadedQueue(store);

    await queue.enqueue(
      _operation(uuid: 'late', createdAt: DateTime.utc(2027, 1, 1, 12)),
    );
    await queue.enqueue(
      _operation(uuid: 'early', createdAt: DateTime.utc(2027, 1, 1, 9)),
    );
    await queue.enqueue(_operation(uuid: 'other', companyId: 'c2'));

    expect(
      queue.forCompany('c1').map((PendingOperation op) => op.clientUuid),
      <String>['early', 'late'],
    );
    expect(queue.countForCompany('c2'), 1);
  });
}
