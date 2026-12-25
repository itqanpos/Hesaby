// test/features/visits/last_visit_label_calendar_day_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:hesaby/features/visits/domain/entities/visit_entities.dart';

/// سبب الملف: شاشة الزيارات → «خطة اليوم» كانت بتكتب «آخر زيارة امبارح» على
/// زيارة ٢٣/١٢ الساعة ٢:٠٢ م واليوم ٢٥/١٢ — يعني قبل يومين. السبب إن
/// `difference().inDays` بيقصّ الكسر (٤٢ ساعة = ١)، مش إن الوقت UTC.
///
/// التواريخ هنا محلية (مش UTC) عشان الاختبار يبقى واحد على أي جهاز/CI.
void main() {
  // «دلوقتي» = ٢٥/١٢/٢٠٢٦ الساعة ٨:٥٦ ص.
  final DateTime now = DateTime(2026, 12, 25, 8, 56);

  test('زيارة ٢٣/١٢ ٢:٠٢ م يوم ٢٥/١٢ ٨:٥٦ ص = قبل يومين مش امبارح', () {
    expect(
      lastVisitLabel(DateTime(2026, 12, 23, 14, 2), now: now),
      'آخر زيارة من يومين',
    );
  });

  test('زيارة امبارح بالليل بتفضل «امبارح» مش «النهاردة»', () {
    expect(
      lastVisitLabel(DateTime(2026, 12, 24, 22), now: now),
      'آخر زيارة امبارح',
    );
  });

  test('زيارة النهاردة', () {
    expect(
      lastVisitLabel(DateTime(2026, 12, 25, 7), now: now),
      'اتزار النهاردة',
    );
  });

  test('من ٣ لـ ١٠ أيام', () {
    expect(
      lastVisitLabel(DateTime(2026, 12, 18, 9), now: now),
      'آخر زيارة من 7 أيام',
    );
  });

  test('أقدم من ١٠ أيام: «من 11 يوم»', () {
    expect(
      lastVisitLabel(DateTime(2026, 12, 14, 9), now: now),
      'آخر زيارة من 11 يوم',
    );
  });

  test('مفيش زيارة', () {
    expect(lastVisitLabel(null, now: now), 'ما اتزارش قبل كده');
  });
}
