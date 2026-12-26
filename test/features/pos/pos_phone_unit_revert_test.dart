// رجوع سلوك الوحدة على الموبايل (طلب محمد بعد تجربة #752 على تليفونه):
// الموبايل بيفتح شيت الوحدات وقت الإضافة زي الأول، والديسكتوب سايب
// الإضافة بالوحدة الأساسية وتغيير الوحدة من سطر السلة. الفوكس مش جزء من
// الرجوع: بيرجع لخانة البحث في الاتنين.

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/presentation/services/pos_product_add_flow.dart';

void main() {
  group('posIsCompactLayout — الموبايل ولا الديسكتوب', () {
    Future<bool> at(WidgetTester tester, double width) async {
      late bool compact;
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(size: Size(width, 800)),
          child: Builder(
            builder: (BuildContext context) {
              compact = posIsCompactLayout(context);
              return const SizedBox();
            },
          ),
        ),
      );
      return compact;
    }

    testWidgets('تليفون 390 → مضغوط', (WidgetTester tester) async {
      expect(await at(tester, 390), isTrue);
    });

    testWidgets('تابلت 800 → مضغوط', (WidgetTester tester) async {
      expect(await at(tester, 800), isTrue);
    });

    testWidgets('ديسكتوب 1366 → مش مضغوط', (WidgetTester tester) async {
      expect(await at(tester, 1366), isFalse);
    });

    testWidgets('حد الـ1024 → ديسكتوب', (WidgetTester tester) async {
      expect(await at(tester, 1024), isFalse);
    });
  });

  group('posShouldOpenUnitSheet — الشيت ولا إضافة على طول', () {
    test('موبايل وصنف ليه أكتر من وحدة → الشيت', () {
      expect(posShouldOpenUnitSheet(compact: true, hasExtras: true), isTrue);
    });

    test('موبايل وصنف بوحدة واحدة → إضافة على طول', () {
      expect(posShouldOpenUnitSheet(compact: true, hasExtras: false), isFalse);
    });

    test('ديسكتوب والأساسية متاحة → إضافة على طول', () {
      expect(
        posShouldOpenUnitSheet(
            compact: false, hasExtras: true, baseUnitUsable: true),
        isFalse,
      );
    });

    test('ديسكتوب والأساسية مش متاحة → الشيت', () {
      expect(
        posShouldOpenUnitSheet(
            compact: false, hasExtras: true, baseUnitUsable: false),
        isTrue,
      );
    });
  });
}
