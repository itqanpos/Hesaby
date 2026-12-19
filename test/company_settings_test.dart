// test/company_settings_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/settings/domain/entities/company_settings.dart';

void main() {
  group('CompanySettings', () {
    test('defaults showCurrencySymbol to true', () {
      final settings = CompanySettings.defaults('c1');
      expect(settings.showCurrencySymbol, isTrue);
    });

    test('copyWith updates showCurrencySymbol', () {
      final settings = CompanySettings.defaults('c1');
      final updated = settings.copyWith(showCurrencySymbol: false);
      
      expect(updated.showCurrencySymbol, isFalse);
      expect(settings.showCurrencySymbol, isTrue); // الأصل لم يتغير
    });
  });

  _restWeekdayTests();
}

// ---------------------------------------------------------------------------
// يوم الراحة الأسبوعي (19 ديسمبر)
// ---------------------------------------------------------------------------

void _restWeekdayTests() {
  test('isRestWeekday بيطابق يوم الأسبوع الصح', () {
    // 18 ديسمبر 2026 = الجمعة (DateTime.weekday = 5)
    expect(DateTime(2026, 12, 18).weekday, 5);
    expect(isRestWeekday(DateTime(2026, 12, 18), 5), isTrue);
    expect(isRestWeekday(DateTime(2026, 12, 18), 6), isFalse);
    expect(isRestWeekday(DateTime(2026, 12, 18), null), isFalse);
  });

  test('copyWith بيحط اليوم وبيشيله', () {
    final CompanySettings base = CompanySettings.defaults('c1');
    expect(base.restWeekday, isNull, reason: 'الافتراضي مفيش يوم راحة');

    final CompanySettings friday = base.copyWith(restWeekday: 5);
    expect(friday.restWeekday, 5);

    final CompanySettings none = friday.copyWith(clearRestWeekday: true);
    expect(none.restWeekday, isNull);
  });
}
