// test/treasury_cache_test.dart
//
// خزنة الشركة على الجهاز + سطر «بيانات آخر تحديث».
//
// الكاشير بيفتح الخزنة عشان يعرف معاه كام. أوفلاين لازم يلاقي آخر رقم معروف،
// والسطر بيقول له الرقم ده من إمتى — عشان ما يقفلش وردية على رقم قديم وهو
// فاكره لحظي.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/cash/data/treasury_cache.dart';
import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/presentation/widgets/data_as_of_banner.dart';

void main() {
  group('تخزين الخزنة', () {
    test('الترميز والقراءة بيرجّعوا نفس الأرقام', () {
      final List<TreasuryBalance> balances = <TreasuryBalance>[
        const TreasuryBalance(
          treasuryId: 't-1',
          name: 'خزنة الفرع',
          kind: 'main',
          cashAccountId: 'acc-1',
          balance: 1250.75,
          branchId: 'b-1',
        ),
        const TreasuryBalance(
          treasuryId: 't-2',
          name: 'عهدة مندوب',
          kind: 'rep_custody',
          cashAccountId: 'acc-2',
          balance: 300,
          salesRepName: 'أحمد',
        ),
      ];

      final List<TreasuryBalance> back =
          decodeTreasuryBalances(encodeTreasuryBalances(balances));

      expect(back, hasLength(2));
      expect(back.first.name, 'خزنة الفرع');
      expect(back.first.balance, 1250.75);
      expect(back.first.branchId, 'b-1');
      expect(back.last.isRepCustody, isTrue);
      expect(back.last.salesRepName, 'أحمد');
      expect(back.last.branchId, isNull);
    });

    test('قايمة فاضية تفضل فاضية', () {
      expect(decodeTreasuryBalances(encodeTreasuryBalances(<TreasuryBalance>[])),
          isEmpty);
    });
  });

  group('سطر «بيانات آخر تحديث»', () {
    testWidgets('مابيعرضش حاجة لما مفيش نسخة محفوظة',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: DataAsOfBanner(asOf: null)),
        ),
      );

      expect(find.textContaining('بيانات آخر تحديث'), findsNothing);
    });

    testWidgets('بيعرض الوقت لما النسخة موجودة', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DataAsOfBanner(asOf: DateTime(2027, 1, 1, 21, 15)),
          ),
        ),
      );

      expect(find.textContaining('بيانات آخر تحديث'), findsOneWidget);
      expect(find.byIcon(Icons.history), findsOneWidget);
    });
  });
}
