// test/features/cash/open_shift_cache_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/cash/data/local/open_shift_cache.dart';
import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// وردية «حالية»: قبل دلوقتي بساعة — جوه سقف [OpenShiftCache.openShiftMaxAge].
///
/// التاريخ **نسبي مش ثابت**: `read` بيقارن `openedAt` بالساعة الحقيقية،
/// فتاريخ مكتوب بالإيد في الماضي بيعدّي النهاردة ويفشل بكرة لما يعدّي السقف
/// (حصل فعلاً: التست كان متعلّق على ٢٥/١٢ ٦ص ووقع في ٢٦/١٢).
DateTime _recentOpen() =>
    DateTime.now().toUtc().subtract(const Duration(hours: 1));

Shift _shift({
  String id = 'shift-1',
  String companyId = 'company-1',
  String userId = 'user-1',
  DateTime? openedAt,
}) {
  return Shift(
    id: id,
    companyId: companyId,
    cashierId: 'cashier-1',
    userId: userId,
    openedAt: openedAt ?? _recentOpen(),
    openingBalance: 500,
    status: 'open',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('اللقطة المحلية للوردية المفتوحة', () {
    test('بتتحفظ وبتُقرأ لنفس الشركة والشخص', () async {
      final Shift shift = _shift();
      await OpenShiftCache.remember(shift);

      final CachedOpenShift? cached = await OpenShiftCache.read(
        companyId: 'company-1',
        userId: 'user-1',
      );

      expect(cached, isNotNull);
      expect(cached!.id, 'shift-1');
      // الكاش بيحفظ مللي ثانية، فالدايركتين بنقارن بنفس الدقة.
      expect(
        cached.openedAt,
        DateTime.fromMillisecondsSinceEpoch(
          shift.openedAt.toUtc().millisecondsSinceEpoch,
          isUtc: true,
        ),
      );
    });

    test('بتتجاهل لو الشخص مختلف', () async {
      await OpenShiftCache.remember(_shift());

      expect(
        await OpenShiftCache.read(companyId: 'company-1', userId: 'user-2'),
        isNull,
      );
    });

    test('بتتجاهل لو الشركة مختلفة', () async {
      await OpenShiftCache.remember(_shift());

      expect(
        await OpenShiftCache.read(companyId: 'company-2', userId: 'user-1'),
        isNull,
      );
    });

    test('بتتجاهل لو أقدم من السقف', () async {
      await OpenShiftCache.remember(
        _shift(openedAt: DateTime.now().toUtc().subtract(const Duration(hours: 20))),
      );

      expect(
        await OpenShiftCache.read(companyId: 'company-1', userId: 'user-1'),
        isNull,
      );
    });

    test('الإقفال بيمسحها', () async {
      await OpenShiftCache.remember(_shift());
      await OpenShiftCache.forget();

      expect(
        await OpenShiftCache.read(companyId: 'company-1', userId: 'user-1'),
        isNull,
      );
    });
  });

  group('اختيار الوردية للحركة', () {
    final CachedOpenShift cached = CachedOpenShift(
      id: 'cached-shift',
      companyId: 'company-1',
      userId: 'user-1',
      openedAt: DateTime.utc(2026, 12, 25, 6),
    );

    test('الوردية الحية بتغلب اللقطة', () {
      expect(
        OpenShiftCache.pickShiftId(
          activeShiftId: 'live-shift',
          cached: cached,
          at: DateTime.utc(2026, 12, 25, 8),
        ),
        'live-shift',
      );
    });

    test('من غير وردية حية بترجع اللقطة لو الحركة بعد الافتتاح', () {
      expect(
        OpenShiftCache.pickShiftId(
          activeShiftId: null,
          cached: cached,
          at: DateTime.utc(2026, 12, 25, 9),
        ),
        'cached-shift',
      );
    });

    test('حركة قبل ما الوردية تفتح مش بتاخدها', () {
      expect(
        OpenShiftCache.pickShiftId(
          activeShiftId: null,
          cached: cached,
          at: DateTime.utc(2026, 12, 25, 5),
        ),
        isNull,
      );
    });

    test('لقطة أقدم من السقف مش بتُستخدم', () {
      expect(
        OpenShiftCache.pickShiftId(
          activeShiftId: null,
          cached: cached,
          at: DateTime.utc(2026, 12, 26, 1),
        ),
        isNull,
      );
    });

    test('من غير لقطة ومن غير وردية حية: مفيش وردية', () {
      expect(
        OpenShiftCache.pickShiftId(
          activeShiftId: null,
          cached: null,
          at: DateTime.utc(2026, 12, 25, 9),
        ),
        isNull,
      );
    });
  });
}
