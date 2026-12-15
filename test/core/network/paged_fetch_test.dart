// test/core/network/paged_fetch_test.dart
//
// كشف حساب العميل كان بيتقطع عند 1000 صف لأن PostgREST بيرجّع صفحة واحدة
// (max-rows) ولو الاستعلام مش طالب `.range()`. الرصيد اللي بيتحسب من نص
// الحركات بيطلع غلط، والفرق بيبان أكتر مع عميل قديم.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/network/paged_fetch.dart';

/// بيرجّع صفحات من قائمة ثابتة، وبيعمل نفس اللي PostgREST بيعمله: قصّ عند
/// آخر القائمة وردّ صفحة ناقصة.
List<Map<String, dynamic>> _slice(
  List<Map<String, dynamic>> all,
  int from,
  int to,
) {
  if (from >= all.length) return <Map<String, dynamic>>[];
  final int end = (to + 1) > all.length ? all.length : to + 1;
  return all.sublist(from, end);
}

List<Map<String, dynamic>> _rows(int count) =>
    List<Map<String, dynamic>>.generate(
      count,
      (int i) => <String, dynamic>{'id': 'row-$i'},
    );

void main() {
  test('صفحة واحدة ناقصة = كل الصفوف', () async {
    final List<Map<String, dynamic>> all = _rows(12);
    final List<Map<String, dynamic>> out = await pageAll(
      (int from, int to) async => _slice(all, from, to),
      pageSize: 10,
    );
    expect(out.length, 12);
    expect(out.first['id'], 'row-0');
    expect(out.last['id'], 'row-11');
  });

  test('أكتر من صفحة: مفيش صف ضايع ولا صف مكرر', () async {
    final List<Map<String, dynamic>> all = _rows(2345);
    final List<Map<String, dynamic>> out = await pageAll(
      (int from, int to) async => _slice(all, from, to),
      pageSize: 500,
    );
    expect(out.length, 2345);
    expect(out.map((Map<String, dynamic> r) => r['id']).toSet().length, 2345);
  });

  test('العدد مضاعف بالظبط لصفحة كاملة: بيقف عند آخر صف', () async {
    final List<Map<String, dynamic>> all = _rows(1000);
    int calls = 0;
    final List<Map<String, dynamic>> out = await pageAll(
      (int from, int to) async {
        calls++;
        return _slice(all, from, to);
      },
      pageSize: 500,
    );
    expect(out.length, 1000);
    // 2 صفحات كاملة + صفحة فاضية بتأكد إن مفيش باقي.
    expect(calls, 3);
  });

  test('قائمة فاضية: طلب واحد وبيرجع فاضي', () async {
    int calls = 0;
    final List<Map<String, dynamic>> out = await pageAll(
      (int from, int to) async {
        calls++;
        return _slice(_rows(0), from, to);
      },
    );
    expect(out, isEmpty);
    expect(calls, 1);
  });

  test('كل نداء بيبني استعلام جديد بالنطاق الصح', () async {
    final List<(int, int)> ranges = <(int, int)>[];
    await pageAll(
      (int from, int to) async {
        ranges.add((from, to));
        return from == 0 ? _rows(4) : <Map<String, dynamic>>[];
      },
      pageSize: 4,
    );
    expect(ranges, <(int, int)>[(0, 3), (4, 7)]);
  });
}
