// lib/features/sales/presentation/providers/sales_providers.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/network/supabase_client_provider.dart';
import '../../../../core/utils/logger.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../data/datasources/sales_remote_datasource.dart';
import '../../data/repositories/cached_customer_repository.dart';
import '../../data/repositories/customer_repository_impl.dart';
import '../../data/repositories/returns_repository_impl.dart';
import '../../data/repositories/sales_repository_impl.dart';
import '../../data/services/sales_cache_service.dart';
import '../../domain/entities/customer_adjustment.dart';
import '../../domain/entities/customer_payment.dart';
import '../../domain/entities/customer_statement.dart';
import '../../domain/entities/sale_entities.dart';
import '../../domain/entities/sale_payment.dart';
import '../../domain/entities/sale_return.dart';
import '../../domain/repositories/sales_repository.dart';

final Provider<CustomerRepository> customerRepositoryProvider = Provider<CustomerRepository>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  final CustomerRepository remote = CustomerRepositoryImpl(SalesRemoteDataSource(client));
  return CachedCustomerRepositoryImpl(remote: remote, ref: ref);
});

final Provider<SalesRepository> salesRepositoryProvider = Provider<SalesRepository>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  return SalesRepositoryImpl(SalesRemoteDataSource(client));
});

final Provider<ReturnsRepository> returnsRepositoryProvider = Provider<ReturnsRepository>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  return ReturnsRepositoryImpl(SalesRemoteDataSource(client));
});

/// Payment rows recorded against one sale, read through the sales repository.
///
/// Receipts need these to print the real payment method; without them the
/// printed receipt falls back to "آجل" for every sale. A failure is logged and
/// reported as "no payment rows", which keeps the receipt printable.
final salePaymentsProvider =
    FutureProvider.family<List<SalePayment>, String>(
  (ref, saleId) async {
    try {
      return await ref.watch(salesRepositoryProvider).listSalePayments(saleId);
    } on SaleException catch (error, stackTrace) {
      AppLogger.error('Failed to load sale payments', error, stackTrace);
      return const <SalePayment>[];
    }
  },
);

final FutureProvider<SalesCacheService?> salesCacheServiceProvider = FutureProvider<SalesCacheService?>((Ref ref) async {
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return SalesCacheService(prefs);
  } on Object catch (error, stackTrace) {
    AppLogger.error('salesCacheServiceProvider: init failed.', error, stackTrace);
    return null;
  }
});

class CustomersNotifier extends AsyncNotifier<List<Customer>> {
  @override
  Future<List<Customer>> build() async {
    final String? companyId = ref.watch(companyContextProvider.select((CompanyContextState state) => state.currentCompany?.id));
    if (companyId == null) return const <Customer>[];
    // ✅ التعديل: جلب جميع العملاء (النشطين والمعطلين)
    return ref.read(customerRepositoryProvider).listCustomers(
      companyId,
      includeInactive: true,
    );
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }

  Future<Customer> createCustomer({required String name, String? code, String? phone, String? email, String? address, String? notes}) async {
    final String companyId = _requireCurrentCompanyId();
    final Customer created = await ref.read(customerRepositoryProvider).createCustomer(
      companyId: companyId, name: name, code: code, phone: phone, email: email, address: address, notes: notes,
    );
    await _reload();
    return created;
  }

  Future<Customer> updateCustomer({
    required String customerId, String? name, String? code, bool clearCode = false,
    String? phone, bool clearPhone = false, String? email, bool clearEmail = false,
    String? address, bool clearAddress = false, String? notes, bool clearNotes = false, bool? isActive,
  }) async {
    final Customer updated = await ref.read(customerRepositoryProvider).updateCustomer(
      customerId: customerId, name: name, code: code, clearCode: clearCode,
      phone: phone, clearPhone: clearPhone, email: email, clearEmail: clearEmail,
      address: address, clearAddress: clearAddress, notes: notes, clearNotes: clearNotes, isActive: isActive,
    );
    await _reload();
    return updated;
  }

  Future<void> deleteCustomer(String customerId) async {
    await ref.read(customerRepositoryProvider).deleteCustomer(customerId);
    await _reload();
  }

  Future<CustomerPayment> recordPayment({required String customerId, required double amount, required String method, String? reference, String? notes, String? shiftId}) async {
    final String companyId = _requireCurrentCompanyId();
    final CustomerPayment payment = await ref.read(customerRepositoryProvider).recordPayment(
      companyId: companyId, customerId: customerId, amount: amount, method: method, reference: reference, notes: notes, shiftId: shiftId,
    );
    ref.invalidate(customerPaymentsProvider(customerId));
    _invalidateStatements();
    await _reload();
    return payment;
  }

  Future<CustomerAdjustment> addAdjustment({required String customerId, required double amount, required String reason, String? notes}) async {
    final String companyId = _requireCurrentCompanyId();
    final CustomerAdjustment adjustment = await ref.read(customerRepositoryProvider).addAdjustment(
      companyId: companyId, customerId: customerId, amount: amount, reason: reason, notes: notes,
    );
    _invalidateStatements();
    await _reload();
    return adjustment;
  }

  String _requireCurrentCompanyId() {
    final CompanyContextState context = ref.read(companyContextProvider);
    final String? companyId = context.currentCompany?.id;
    if (companyId == null) {
      throw const CustomerException(type: CustomerFailureType.unauthorized, cause: 'No company is currently selected.');
    }
    return companyId;
  }

  void _invalidateStatements() { ref.invalidate(customerStatementProvider); }
  Future<void> _reload() async { ref.invalidateSelf(); await future; }
}

final AsyncNotifierProvider<CustomersNotifier, List<Customer>> customersProvider = AsyncNotifierProvider<CustomersNotifier, List<Customer>>(CustomersNotifier.new);

class CustomerPaymentsNotifier extends FamilyAsyncNotifier<List<CustomerPayment>, String> {
  @override
  Future<List<CustomerPayment>> build(String customerId) async {
    if (customerId.isEmpty) return const <CustomerPayment>[];
    return ref.read(customerRepositoryProvider).listPayments(customerId);
  }
  Future<void> refresh() async { ref.invalidateSelf(); await future; }
}
final customerPaymentsProvider = AsyncNotifierProvider.family<CustomerPaymentsNotifier, List<CustomerPayment>, String>(CustomerPaymentsNotifier.new);

@immutable
class CustomerStatementArgs extends Equatable {
  const CustomerStatementArgs({required this.customerId, this.fromDate, this.toDate});
  final String customerId;
  final DateTime? fromDate;
  final DateTime? toDate;
  @override
  List<Object?> get props => <Object?>[customerId, fromDate, toDate];
}

class CustomerStatementNotifier extends FamilyAsyncNotifier<CustomerStatement, CustomerStatementArgs> {
  @override
  Future<CustomerStatement> build(CustomerStatementArgs args) async {
    if (args.customerId.isEmpty) throw const CustomerException(type: CustomerFailureType.notFound, cause: 'Cannot build a statement without a customer id.');
    return ref.read(customerRepositoryProvider).buildStatement(customerId: args.customerId, fromDate: args.fromDate, toDate: args.toDate);
  }
  Future<void> refresh() async { ref.invalidateSelf(); await future; }
}
final customerStatementProvider = AsyncNotifierProvider.family<CustomerStatementNotifier, CustomerStatement, CustomerStatementArgs>(CustomerStatementNotifier.new);

/// عدد الفواتير في الصفحة الواحدة.
///
/// القايمة بتتقري من السيرفر صفحة ورا صفحة (offset + limit) بدل ما الـlimit
/// يكبر: الطلب بيفضل صغير، وبيقدر يتخطى سقف الرد بتاع السيرفر (1000 صف).
const int salesListPageSize = 100;

/// هل فيه صفحة فواتير أقدم لسه ما اتحمّلتش؟
final StateProvider<bool> salesHasMoreProvider = StateProvider<bool>((ref) => false);

/// الفلترة اللي القايمة شغالة بيها دلوقتي (بحث + فلاتر)، وبتتنفّذ على السيرفر.
class SalesListQuery extends Equatable {
  const SalesListQuery({
    this.search = '',
    this.status,
    this.payment,
    this.fromDate,
    this.toDate,
  });

  final String search;
  final String? status;
  final String? payment;
  final DateTime? fromDate;
  final DateTime? toDate;

  bool get isEmpty =>
      search.trim().isEmpty &&
      status == null &&
      payment == null &&
      fromDate == null &&
      toDate == null;

  @override
  List<Object?> get props => <Object?>[search, status, payment, fromDate, toDate];
}

class SalesNotifier extends AsyncNotifier<List<Sale>> {
  SalesListQuery _query = const SalesListQuery();
  bool _loadingMore = false;

  /// الفلترة اللي القايمة شغالة بيها دلوقتي.
  SalesListQuery get query => _query;

  @override
  Future<List<Sale>> build() async {
    final String? companyId = ref.watch(companyContextProvider.select((CompanyContextState state) => state.currentCompany?.id));
    if (companyId == null) return const <Sale>[];
    final SalesCacheService? cache = await ref.watch(salesCacheServiceProvider.future);
    return _fetchPage(companyId, offset: 0, cache: cache);
  }

  /// صفحة واحدة من السيرفر. [offset] هو عدد الفواتير المحمّلة بالفعل.
  Future<List<Sale>> _fetchPage(
    String companyId, {
    required int offset,
    SalesCacheService? cache,
  }) async {
    try {
      final List<Sale> sales = await ref.read(salesRepositoryProvider).listSales(
            companyId,
            status: _query.status,
            paymentStatus: _query.payment,
            fromDate: _query.fromDate,
            toDate: _query.toDate,
            search: _query.search.trim().isEmpty ? null : _query.search.trim(),
            limit: salesListPageSize,
            offset: offset,
          );
      ref.read(salesHasMoreProvider.notifier).state =
          sales.length >= salesListPageSize;
      // Only the unfiltered first page is worth keeping for offline reading.
      if (offset == 0 && _query.isEmpty && cache != null) {
        await cache.save(companyId, sales);
      }
      return sales;
    } on SaleException catch (error) {
      if (error.type == SalesFailureType.network) {
        if (offset == 0 && _query.isEmpty) {
          final List<Sale>? cached = await cache?.load(companyId);
          if (cached != null) return cached;
        }
        return const <Sale>[];
      }
      rethrow;
    }
  }

  /// الصفحة اللي بعدها. بتتضاف على المحمّل بدل ما تعيد تنزيل القايمة كلها.
  Future<void> loadMore() async {
    if (_loadingMore) return;
    final String? companyId =
        ref.read(companyContextProvider).currentCompany?.id;
    final List<Sale>? current = state.value;
    if (companyId == null || current == null) return;
    if (!ref.read(salesHasMoreProvider)) return;

    _loadingMore = true;
    try {
      final List<Sale> next =
          await _fetchPage(companyId, offset: current.length);
      state = AsyncData<List<Sale>>(<Sale>[...current, ...next]);
    } on Object {
      // The list stays as it is; the user can press «تحميل المزيد» again.
    } finally {
      _loadingMore = false;
    }
  }

  /// يعيد تحميل القايمة من أول صفحة ببحث/فلترة جديدة.
  Future<void> applyQuery(SalesListQuery query) async {
    _query = query;
    ref.invalidateSelf();
    await future;
  }

  Future<Sale> createSale({required String branchId, String? customerId, required DateTime saleDate, List<SaleItemDraft> items = const <SaleItemDraft>[], String? invoiceNumber, double discount = 0, double taxAmount = 0, double paidAmount = 0, String? notes, List<SalePayment> payments = const <SalePayment>[]}) async {
    final String companyId = _requireCurrentCompanyId();
    final Sale created = await ref.read(salesRepositoryProvider).createSale(
      companyId: companyId, branchId: branchId, customerId: customerId, saleDate: saleDate, items: items, invoiceNumber: invoiceNumber, discount: discount, taxAmount: taxAmount, paidAmount: paidAmount, notes: notes, payments: payments,
    );
    // The database write has succeeded. Don't turn a later list refresh into a
    // failed create, which can make callers queue or retry the same sale.
    ref.invalidateSelf();
    return created;
  }

  Future<Sale> updateDraft({required String saleId, required String branchId, String? customerId, required DateTime saleDate, required List<SaleItemDraft> items, String? invoiceNumber, double discount = 0, double taxAmount = 0, double paidAmount = 0, String? notes, List<SalePayment> payments = const <SalePayment>[]}) async {
    final String companyId = _requireCurrentCompanyId();
    final Sale updated = await ref.read(salesRepositoryProvider).updateDraft(
      saleId: saleId, companyId: companyId, branchId: branchId, customerId: customerId, saleDate: saleDate, items: items, invoiceNumber: invoiceNumber, discount: discount, taxAmount: taxAmount, paidAmount: paidAmount, notes: notes, payments: payments,
    );
    ref.invalidate(saleItemsProvider(saleId));
    await _reload();
    return updated;
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }

  Future<Sale> confirmSale(String saleId) async {
    final Sale confirmed = await ref.read(salesRepositoryProvider).confirmSale(saleId);
    ref.invalidate(saleItemsProvider(saleId));
    _invalidateSaleReturns(saleId);
    try {
      await _reload();
    } on Object catch (error, stackTrace) {
      AppLogger.error('Sale confirmed, but refreshing the sales list failed.', error, stackTrace);
      throw SaleException(
        type: SalesFailureType.refreshFailed,
        cause: confirmed,
        stackTrace: stackTrace,
      );
    }
    return confirmed;
  }

  Future<Sale> cancelSale(String saleId) async {
    final Sale cancelled = await ref.read(salesRepositoryProvider).cancelSale(saleId);
    ref.invalidate(saleItemsProvider(saleId));
    _invalidateSaleReturns(saleId);
    await _reload();
    return cancelled;
  }

  String _requireCurrentCompanyId() {
    final CompanyContextState context = ref.read(companyContextProvider);
    final String? companyId = context.currentCompany?.id;
    if (companyId == null) throw const SaleException(type: SalesFailureType.unauthorized, cause: 'No company is currently selected.');
    return companyId;
  }

  void _invalidateSaleReturns(String saleId) { ref.invalidate(saleReturnsProvider(saleId)); }
  Future<void> _reload() async { ref.invalidateSelf(); await future; }
}
final AsyncNotifierProvider<SalesNotifier, List<Sale>> salesProvider = AsyncNotifierProvider<SalesNotifier, List<Sale>>(SalesNotifier.new);

class SaleItemsNotifier extends FamilyAsyncNotifier<List<SaleItem>, String> {
  @override
  Future<List<SaleItem>> build(String saleId) async {
    if (saleId.isEmpty) return const <SaleItem>[];
    return ref.read(salesRepositoryProvider).listSaleItems(saleId);
  }
  Future<void> refresh() async { ref.invalidateSelf(); await future; }
}
final saleItemsProvider = AsyncNotifierProvider.family<SaleItemsNotifier, List<SaleItem>, String>(SaleItemsNotifier.new);

class ReturnsNotifier extends AsyncNotifier<List<SaleReturn>> {
  @override
  Future<List<SaleReturn>> build() async {
    final String? companyId = ref.watch(companyContextProvider.select((CompanyContextState state) => state.currentCompany?.id));
    if (companyId == null) return const <SaleReturn>[];
    return ref.read(returnsRepositoryProvider).listReturns(companyId);
  }

  Future<SaleReturn> createReturn({required String branchId, required String saleId, String? customerId, required DateTime returnDate, required List<SaleReturnItemDraft> items, String refundMethod = 'credit_note', String? notes}) async {
    final String companyId = _requireCurrentCompanyId();
    final SaleReturn created = await ref.read(returnsRepositoryProvider).createReturn(
      companyId: companyId, branchId: branchId, saleId: saleId, customerId: customerId, returnDate: returnDate, items: items, refundMethod: refundMethod, notes: notes,
    );
    ref.invalidate(saleReturnsProvider(saleId));
    await _reload();
    return created;
  }

  Future<SaleReturn> updateDraft({required String returnId, required String branchId, required String saleId, String? customerId, required DateTime returnDate, required List<SaleReturnItemDraft> items, String refundMethod = 'credit_note', String? notes}) async {
    final String companyId = _requireCurrentCompanyId();
    final SaleReturn updated = await ref.read(returnsRepositoryProvider).updateDraft(
      returnId: returnId, companyId: companyId, branchId: branchId, saleId: saleId, customerId: customerId, returnDate: returnDate, items: items, refundMethod: refundMethod, notes: notes,
    );
    ref.invalidate(returnItemsProvider(returnId));
    ref.invalidate(saleReturnsProvider(saleId));
    await _reload();
    return updated;
  }

  Future<SaleReturn> confirmReturn({required String returnId, required String saleId}) async {
    final SaleReturn confirmed = await ref.read(returnsRepositoryProvider).confirmReturn(returnId);
    ref.invalidate(returnItemsProvider(returnId));
    ref.invalidate(saleReturnsProvider(saleId));
    ref.invalidate(customerStatementProvider);
    ref.invalidate(customersProvider);
    await _reload();
    return confirmed;
  }

  Future<SaleReturn> cancelReturn({required String returnId, required String saleId}) async {
    final SaleReturn cancelled = await ref.read(returnsRepositoryProvider).cancelReturn(returnId);
    ref.invalidate(returnItemsProvider(returnId));
    ref.invalidate(saleReturnsProvider(saleId));
    ref.invalidate(customerStatementProvider);
    ref.invalidate(customersProvider);
    await _reload();
    return cancelled;
  }

  String _requireCurrentCompanyId() {
    final CompanyContextState context = ref.read(companyContextProvider);
    final String? companyId = context.currentCompany?.id;
    if (companyId == null) throw const ReturnException(type: ReturnFailureType.unauthorized, cause: 'No company is currently selected.');
    return companyId;
  }

  Future<void> _reload() async { ref.invalidateSelf(); await future; }
}
final AsyncNotifierProvider<ReturnsNotifier, List<SaleReturn>> returnsProvider = AsyncNotifierProvider<ReturnsNotifier, List<SaleReturn>>(ReturnsNotifier.new);

class ReturnItemsNotifier extends FamilyAsyncNotifier<List<SaleReturnItem>, String> {
  @override
  Future<List<SaleReturnItem>> build(String returnId) async {
    if (returnId.isEmpty) return const <SaleReturnItem>[];
    return ref.read(returnsRepositoryProvider).listReturnItems(returnId);
  }
  Future<void> refresh() async { ref.invalidateSelf(); await future; }
}
final returnItemsProvider = AsyncNotifierProvider.family<ReturnItemsNotifier, List<SaleReturnItem>, String>(ReturnItemsNotifier.new);

class SaleReturnsNotifier extends FamilyAsyncNotifier<List<SaleReturn>, String> {
  @override
  Future<List<SaleReturn>> build(String saleId) async {
    if (saleId.isEmpty) return const <SaleReturn>[];
    return ref.read(returnsRepositoryProvider).listReturnsForSale(saleId);
  }
  Future<void> refresh() async { ref.invalidateSelf(); await future; }
}
final saleReturnsProvider = AsyncNotifierProvider.family<SaleReturnsNotifier, List<SaleReturn>, String>(SaleReturnsNotifier.new);
