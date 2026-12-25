// test/features/expenses/expenses_totals_from_server_test.dart
//
// الرقم اللي فوق قايمة المصروفات لازم يوصف الصفوف اللي تحته.
// الاختبار بيدّي المستودع إجماليين مختلفين عن مجموع الصفوف المحمّلة:
// الصفوف مجموعها 300، والسيرفر بيقول 4,219.25. الشاشة لازم تعرض رقم السيرفر،
// ولما تكتب في البحث لازم تقول إنه إجمالي النتائج المفلترة.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/core/utils/formatters.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/expenses/domain/entities/expense.dart';
import 'package:hesabi/features/expenses/domain/repositories/expense_repository.dart';
import 'package:hesabi/features/expenses/presentation/pages/expenses_page.dart';
import 'package:hesabi/features/expenses/presentation/providers/expense_providers.dart';

final DateTime _day = DateTime(2026, 12, 12);

Expense _expense(String id, double amount, String description) => Expense(
      id: id,
      companyId: 'company-1',
      description: description,
      amount: amount,
      expenseDate: _day,
      paymentMethod: 'cash',
      createdAt: _day,
      updatedAt: _day,
    );

class _FakeExpenseRepository implements ExpenseRepository {
  _FakeExpenseRepository({required this.serverTotal, required this.serverCount});

  double serverTotal;
  int serverCount;
  String? lastSearch;

  @override
  Future<Expense> createExpense({
    required String companyId,
    String? branchId,
    String? categoryId,
    required String description,
    required double amount,
    required DateTime expenseDate,
    required String paymentMethod,
    String? reference,
    String? notes,
  }) async {
    // السيرفر بقى فيه مصروف جديد، فالإجمالي والعدد بيتغيّروا.
    serverTotal += amount;
    serverCount += 1;
    return _expense('e-new', amount, description);
  }

  @override
  Future<List<Expense>> listExpenses({
    required String companyId,
    DateTime? fromDate,
    DateTime? toDate,
    int limit = 200,
  }) async =>
      <Expense>[
        _expense('e1', 100, 'كهرباء'),
        _expense('e2', 200, 'إيجار'),
      ];

  @override
  Future<ExpensesTotals> expensesTotals({
    required String companyId,
    String? branchId,
    DateTime? fromDate,
    DateTime? toDate,
    String? search,
  }) async {
    lastSearch = search;
    if (search != null && search.trim().isNotEmpty) {
      return const ExpensesTotals(count: 1, total: 4219.25);
    }
    return ExpensesTotals(count: serverCount, total: serverTotal);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CompanyContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        currentCompany: Company(
          id: 'company-1',
          name: 'شركة اختبار',
          currency: 'EGP',
          timezone: 'Africa/Cairo',
          isActive: true,
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 1, 1),
        ),
      );
}

Future<_FakeExpenseRepository> _pump(
  WidgetTester tester, {
  double serverTotal = 4219.25,
  int serverCount = 37,
}) async {
  final _FakeExpenseRepository repo = _FakeExpenseRepository(
    serverTotal: serverTotal,
    serverCount: serverCount,
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        expenseRepositoryProvider.overrideWithValue(repo),
        companyContextProvider.overrideWith(_CompanyContext.new),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('ar'),
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: ExpensesPage(),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  return repo;
}

void main() {
  testWidgets('the figure above the list is the server total, not the rows',
      (WidgetTester tester) async {
    await _pump(tester);

    // الصفوف المحمّلة مجموعها 300 فقط.
    expect(find.text(AppFormatters.money(4219.25)), findsWidgets,
        reason: 'الرقم لازم يكون رقم السيرفر');
    expect(find.text(AppFormatters.money(300)), findsNothing);
    expect(find.text('عدد المصروفات'), findsOneWidget);
    expect(find.text('الإجمالي'), findsOneWidget);
  });

  testWidgets('searching relabels the figure as the filtered total',
      (WidgetTester tester) async {
    final _FakeExpenseRepository repo = await _pump(tester);

    await tester.enterText(find.byType(TextField).first, 'كهرباء');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(repo.lastSearch, 'كهرباء',
        reason: 'البحث لازم يوصل للسيرفر مع نفس الفلتر');
    expect(find.text('إجمالي النتائج المفلترة'), findsOneWidget);
    expect(find.text('عدد النتائج المفلترة'), findsOneWidget);
    expect(find.text('الإجمالي'), findsNothing);
  });

  testWidgets('إضافة مصروف بتحدّث هيدر العدد والإجمالي', (WidgetTester tester) async {
    // اختبار يوم المحل: مصروف 500 مسجل والصف ظاهر، والهيدر «عدد المصروفات 0»
    // و«الإجمالي 0.00» — لأن الإجمالي بيتقرا من السيرفر ومكانش بينضّف بعد
    // الإضافة.
    await _pump(tester, serverTotal: 0, serverCount: 0);
    expect(find.text(AppFormatters.money(0)), findsWidgets);

    final ProviderContainer container =
        ProviderScope.containerOf(tester.element(find.byType(ExpensesPage)));
    await container.read(expensesProvider.notifier).create(
          description: 'إيجار',
          amount: 500,
          expenseDate: DateTime(2026, 12, 25),
          paymentMethod: 'cash',
        );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text(AppFormatters.money(500)), findsWidgets,
        reason: 'الهيدر لازم يعرض 500 بعد إضافة المصروف');
    expect(find.text(AppFormatters.integer(1)), findsWidgets,
        reason: 'عدد المصروفات لازم يبقى 1');
  });
}
