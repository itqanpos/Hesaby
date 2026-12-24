// test/goldens/returns_desktop_actions_golden_test.dart
//
// إجراءات المرتجع على الديسكتوب: اللوحة هي مكان الإجراءات، مفيش ⋯ على الصف.
//
// القاعدة:
//   مؤكد  → طباعة + إلغاء المرتجع
//   مسودة → طباعة + حذف المسودة
//   ملغي  → طباعة بس

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/companies/domain/entities/company_member.dart';
import 'package:hesabi/features/companies/presentation/providers/members_providers.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/products/domain/entities/unit.dart';
import 'package:hesabi/features/products/presentation/providers/product_providers.dart';
import 'package:hesabi/features/products/presentation/providers/unit_providers.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/domain/entities/sale_return.dart';
import 'package:hesabi/features/sales/presentation/pages/returns_page.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';
import 'package:hesabi/features/settings/domain/entities/user_profile.dart';
import 'package:hesabi/features/settings/presentation/providers/user_profile_providers.dart';

import 'golden_harness.dart';

SaleReturn _ret(String id, String number, String status) => SaleReturn(
      id: id,
      companyId: 'co-1',
      branchId: 'br-1',
      returnDate: DateTime(2026, 12, 20, 10, 30),
      status: status,
      subtotal: 100,
      discount: 0,
      taxAmount: 0,
      total: 100,
      refundMethod: 'cash',
      createdAt: DateTime(2026, 12, 20, 10, 30),
      updatedAt: DateTime(2026, 12, 20, 10, 30),
      returnNumber: number,
    );

// كل مصدر غير متزامن في الصفحة بيتحط هنا ببيانات ثابتة.
//
// السبب: `pumpAndSettle` بينضّف الفريمات المجدولة، لكن مصدر بيرجّع Future
// بيخلص على مؤقّت حقيقي — في رن سريع بيخلص قبل اللقطة، وفي رن بطيء بيخلص
// بعدها، فالصورة تختلف بـ1-2 بكسل (رن CI فشل بـ0.06٪ ونجح في رن تاني).
// القاعدة: الـgolden ما يعتمدش على توقيت — كل حاجة جاهزة قبل أول pump.
class _FakeSales extends SalesNotifier {
  @override
  Future<List<Sale>> build() async => const <Sale>[];
}

class _FakeCustomers extends CustomersNotifier {
  @override
  Future<List<Customer>> build() async => const <Customer>[];
}

class _FakeProducts extends ProductsNotifier {
  @override
  Future<List<Product>> build() async => const <Product>[];
}

class _FakeUnits extends UnitsNotifier {
  @override
  Future<List<Unit>> build() async => const <Unit>[];
}

class _FakeReturnItems extends ReturnItemsNotifier {
  @override
  Future<List<SaleReturnItem>> build(String returnId) async =>
      const <SaleReturnItem>[];
}

/// أسماء البائعين بتتجمّع من `membersProvider` و`userProfileProvider`، ولو
/// فضلوا على حالهم الحقيقي بيحاولوا شبكة. اللوحة بتقرا الخريطة دي، فأي وصول
/// متأخر بيغيّر فريم اللقطة.
class _FakeMembers extends MembersNotifier {
  @override
  Future<List<CompanyMember>> build() async => const <CompanyMember>[];
}

class _FakeUserProfile extends UserProfileNotifier {
  @override
  Future<UserProfile?> build() async => null;
}

class _FakeReturns extends ReturnsNotifier {
  _FakeReturns(this._rows);
  final List<SaleReturn> _rows;
  @override
  Future<List<SaleReturn>> build() async => _rows;
}

/// لقطة حتمية: بنصوّر بعد عدد فريمات ثابت بدل ما نسيب أي حاجة معلّقة.
///
/// `pumpAndSettle` بينضّف الفريمات المجدولة بس؛ أي Future بيخلص على مؤقّت
/// حقيقي (طلب فاشل، صورة، مزوّد بيانات) ممكن يوصل بعد آخر فريم في رن سريع
/// وقبلها في رن بطيء — وده اللي عمل فرق ٠.٠٦٪ بين رنّين على نفس الكوميت.
/// كل المصادر هنا متحطة ببيانات ثابتة، والـpump ده بيثبّت آخر فريم كمان.
Future<void> _settle(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
}

/// قبل أي لقطة: مفيش «تحميل» ومفيش «تعذّر» على الشاشة.
///
/// دي شبكة أمان: لو أي مزوّد غير متزامن رجع لسلوكه الحقيقي، التست يفشل
/// برسالة واضحة بدل ما الصورة تفرق ٠.٠٦٪ ويبقى السبب غامض.
void _expectNothingPending() {
  expect(
    find.textContaining('تعذّر'),
    findsNothing,
    reason: 'فيه رسالة فشل تحميل على الشاشة — مصدر غير متزامن مش متحوّط',
  );
  expect(
    find.byType(CircularProgressIndicator),
    findsNothing,
    reason: 'الشاشة لسه بتحمّل — اللقطة مش حتمية',
  );
  expect(
    find.byType(LinearProgressIndicator),
    findsNothing,
    reason: 'الشاشة لسه بتحمّل — اللقطة مش حتمية',
  );
}

Future<void> _pump(WidgetTester tester) async {
  await pumpGolden(
    tester,
    const ReturnsPage(),
    size: const Size(1280, 800),
    overrides: <Override>[
      membersProvider.overrideWith(_FakeMembers.new),
      userProfileProvider.overrideWith(_FakeUserProfile.new),
      salesProvider.overrideWith(_FakeSales.new),
      customersProvider.overrideWith(_FakeCustomers.new),
      productsProvider.overrideWith(_FakeProducts.new),
      unitsProvider.overrideWith(_FakeUnits.new),
      returnItemsProvider.overrideWith(_FakeReturnItems.new),
      returnsProvider.overrideWith(
        () => _FakeReturns(<SaleReturn>[
          _ret('r1', 'RET-0001', ReturnStatus.confirmed),
          _ret('r2', 'RET-0002', ReturnStatus.draft),
          _ret('r3', 'RET-0003', ReturnStatus.cancelled),
        ]),
      ),
    ],
  );
}

void main() {
  setUpAll(() async {
    await loadGoldenFonts();
    // #667: الخطوط مثبّتة فوق، وده سقف صريح لضوضاء الـanti-aliasing بس.
    useTolerantGoldens();
  });

  testWidgets('الديسكتوب — مؤكد عنده إلغاء', (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.text('RET-0001').first);
    await tester.pumpAndSettle();

    // الاجراء مكتوب بنصه، مش ايقونة غامضة في كورنر اللوحة.
    expect(find.text('إلغاء المرتجع'), findsOneWidget);
    expect(find.byTooltip('إلغاء المرتجع'), findsOneWidget);
    expect(find.text('حذف المسودة'), findsNothing);
  });

  testWidgets('الديسكتوب — مسودة عندها حذف', (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.text('RET-0002').first);
    await tester.pumpAndSettle();

    expect(find.text('حذف المسودة'), findsOneWidget);
    expect(find.byTooltip('حذف المسودة'), findsOneWidget);
    expect(find.text('إلغاء المرتجع'), findsNothing);
  });

  testWidgets('الديسكتوب — ملغي مالوش إجراء', (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.text('RET-0003').first);
    await _settle(tester);

    expect(find.text('إلغاء المرتجع'), findsNothing);
    expect(find.text('حذف المسودة'), findsNothing);
    expect(find.byTooltip('طباعة'), findsWidgets);

    _expectNothingPending();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/returns_desktop_actions_1280.png'),
    );
  });

  testWidgets('الديسكتوب — رندر التأكيد على المؤكد', (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.text('RET-0001').first);
    await _settle(tester);

    _expectNothingPending();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/returns_desktop_confirmed_1280.png'),
    );
  });

  testWidgets('الديسكتوب — رندر المسودة', (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.text('RET-0002').first);
    await _settle(tester);

    _expectNothingPending();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/returns_desktop_draft_1280.png'),
    );
  });
}
