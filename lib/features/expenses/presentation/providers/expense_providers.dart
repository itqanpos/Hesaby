import 'dart:async';

// lib/features/expenses/presentation/providers/expense_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/invalidation/data_invalidation.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show SupabaseClient;

import '../../../../core/network/supabase_client_provider.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../data/datasources/expense_remote_datasource.dart';
import '../../data/repositories/expense_repository_impl.dart';
import '../../domain/entities/expense.dart';
import '../../domain/repositories/expense_repository.dart';
import '../../../../core/utils/post_commit.dart';

final Provider<ExpenseRepository> expenseRepositoryProvider =
    Provider<ExpenseRepository>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  return ExpenseRepositoryImpl(ExpenseRemoteDataSource(client));
});

/// Optional date filter for the expenses list.
class ExpenseFilter {
  const ExpenseFilter({this.fromDate, this.toDate});

  final DateTime? fromDate;
  final DateTime? toDate;

  bool get isEmpty => fromDate == null && toDate == null;

  @override
  bool operator ==(Object other) =>
      other is ExpenseFilter &&
      other.fromDate == fromDate &&
      other.toDate == toDate;

  @override
  int get hashCode => Object.hash(fromDate, toDate);
}

class ExpenseFilterNotifier extends Notifier<ExpenseFilter> {
  @override
  ExpenseFilter build() => const ExpenseFilter();

  void setRange(DateTime? from, DateTime? to) {
    state = ExpenseFilter(fromDate: from, toDate: to);
  }

  void clear() {
    state = const ExpenseFilter();
  }
}

final NotifierProvider<ExpenseFilterNotifier, ExpenseFilter>
    expenseFilterProvider =
    NotifierProvider<ExpenseFilterNotifier, ExpenseFilter>(
  ExpenseFilterNotifier.new,
);

/// What the search box holds. The list and the figure above it both read it,
/// so they cannot describe different sets of expenses.
final StateProvider<String> expenseSearchProvider =
    StateProvider<String>((Ref ref) => '');

/// The count and total of the expenses matching the current filter, read from
/// the database. The screen used to add up the rows the device had loaded and
/// ignore the search box, so the number and the rows disagreed.
final FutureProvider<ExpensesTotals> expensesTotalsProvider =
    FutureProvider<ExpensesTotals>((Ref ref) async {
  final String? companyId = ref.watch(
    companyContextProvider.select(
      (CompanyContextState s) => s.currentCompany?.id,
    ),
  );
  final ExpenseFilter filter = ref.watch(expenseFilterProvider);
  final String search = ref.watch(expenseSearchProvider);

  // من غير شركة مفيش أرقام: بنفضل معلّقين بدل إجمالي صفر كاذب.
  if (companyId == null) return Completer<ExpensesTotals>().future;

  return ref.read(expenseRepositoryProvider).expensesTotals(
        companyId: companyId,
        fromDate: filter.fromDate,
        toDate: filter.toDate,
        search: search,
      );
});

/// The list of expenses for the current company.
class ExpensesNotifier extends AsyncNotifier<List<Expense>> {
  @override
  Future<List<Expense>> build() async {
    final String? companyId = ref.watch(
      companyContextProvider.select(
        (CompanyContextState s) => s.currentCompany?.id,
      ),
    );
    final ExpenseFilter filter = ref.watch(expenseFilterProvider);

    if (companyId == null) return const <Expense>[];

    return ref.read(expenseRepositoryProvider).listExpenses(
          companyId: companyId,
          fromDate: filter.fromDate,
          toDate: filter.toDate,
        );
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }

  Future<Expense> create({
    String? branchId,
    String? categoryId,
    required String description,
    required double amount,
    required DateTime expenseDate,
    required String paymentMethod,
    String? reference,
    String? notes,
  }) async {
    final String companyId = _requireCompanyId();
    final Expense created =
        await ref.read(expenseRepositoryProvider).createExpense(
              companyId: companyId,
              branchId: branchId,
              categoryId: categoryId,
              description: description,
              amount: amount,
              expenseDate: expenseDate,
              paymentMethod: paymentMethod,
              reference: reference,
              notes: notes,
            );
    // المصروف بيحرّك الخزنة وبيغيّر «المصروفات التشغيلية» في الأرباح والخسائر.
    DataInvalidation.afterExpenseFromNotifier(ref);
    await PostCommit.run('تحديث قايمة المصروفات', refresh);
    _refreshTotals();
    return created;
  }

  Future<Expense> updateExpense({
    required String expenseId,
    String? categoryId,
    bool clearCategory = false,
    String? description,
    double? amount,
    DateTime? expenseDate,
    String? paymentMethod,
    String? reference,
    bool clearReference = false,
    String? notes,
    bool clearNotes = false,
  }) async {
    final Expense updated =
        await ref.read(expenseRepositoryProvider).updateExpense(
              expenseId: expenseId,
              categoryId: categoryId,
              clearCategory: clearCategory,
              description: description,
              amount: amount,
              expenseDate: expenseDate,
              paymentMethod: paymentMethod,
              reference: reference,
              clearReference: clearReference,
              notes: notes,
              clearNotes: clearNotes,
            );
    // التعديل بيغيّر الإجمالي والأرباح زي الإضافة بالظبط.
    DataInvalidation.afterExpenseFromNotifier(ref);
    await PostCommit.run('تحديث قايمة المصروفات', refresh);
    _refreshTotals();
    return updated;
  }

  Future<void> delete(String expenseId) async {
    await ref.read(expenseRepositoryProvider).deleteExpense(expenseId);
    DataInvalidation.afterExpenseFromNotifier(ref);
    await PostCommit.run('تحديث قايمة المصروفات', refresh);
    _refreshTotals();
  }

  /// الهيدر (العدد والإجمالي) بيتقرا من `expenses_totals` في الداتابيز، مش من
  /// الصفوف اللي على الشاشة. كان بيتحسب مرة واحدة وقت فتح الشاشة ومش
  /// بينضّف بعد الإضافة ولا التعديل ولا الحذف، فكان بيفضل «عدد المصروفات 0»
  /// والإجمالي 0.00 والصف بـ−500 ظاهر تحته (اختبار يوم المحل).
  void _refreshTotals() => ref.invalidate(expensesTotalsProvider);

  String _requireCompanyId() {
    final CompanyContextState ctx = ref.read(companyContextProvider);
    final String? id = ctx.currentCompany?.id;
    if (id == null) {
      throw const ExpenseException(
        type: ExpenseFailureType.unauthorized,
        cause: 'No company selected.',
      );
    }
    return id;
  }
}

final AsyncNotifierProvider<ExpensesNotifier, List<Expense>>
    expensesProvider =
    AsyncNotifierProvider<ExpensesNotifier, List<Expense>>(
  ExpensesNotifier.new,
);
