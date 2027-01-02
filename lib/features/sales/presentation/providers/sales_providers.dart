import 'dart:async';

// lib/features/sales/presentation/providers/sales_providers.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/telemetry/telemetry.dart';
import '../../../../core/invalidation/data_invalidation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/network/operation_queue.dart';
import '../../../../core/network/operation_queue_providers.dart';
import '../../../../core/network/supabase_client_provider.dart';
import '../../../../core/network/network_status_provider.dart';
import '../../../../core/network/offline_writer.dart';
import '../../domain/sale_return_payload.dart';
import '../../../../core/time/app_clock.dart';
import '../../../../core/utils/logger.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../../core/cache/json_local_cache.dart';
import '../../../../core/cache/local_cache_provider.dart';
import '../../data/customer_cache.dart';
import '../../data/datasources/sales_remote_datasource.dart';
import '../../data/repositories/cached_customer_repository.dart';
import '../../data/repositories/customer_repository_impl.dart';
import '../../data/repositories/returns_repository_impl.dart';
import '../../data/repositories/sales_repository_impl.dart';
import '../../data/services/sales_cache_service.dart';
import '../../domain/sales_kpi_error.dart';

import '../../domain/entities/customer_adjustment.dart';
import '../../domain/entities/customer_payment.dart';
import '../../domain/entities/customer_statement.dart';
import '../../domain/entities/sale_entities.dart';
import '../../domain/pending_sale_row.dart';
import '../../domain/sale_paid_totals.dart';
import '../../domain/entities/sale_payment.dart';
import '../../domain/entities/sale_return.dart';
import '../../domain/repositories/sales_repository.dart';
import '../../../../core/utils/post_commit.dart';

/// عدد مرات فشل كروت شاشة الفواتير من آخر تحميل ناجح. بيتطبع في اللوج مع
/// السبب، عشان «حصل تاني» يبقى معروف من غير مراقبة أخطاء.
int _salesKpiFailureAttempt = 0;

final Provider<CustomerRepository> customerRepositoryProvider =
    Provider<CustomerRepository>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  final CustomerRepository remote =
      CustomerRepositoryImpl(SalesRemoteDataSource(client));
  return CachedCustomerRepositoryImpl(remote: remote, ref: ref);
});

final Provider<SalesRepository> salesRepositoryProvider =
    Provider<SalesRepository>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  return SalesRepositoryImpl(SalesRemoteDataSource(client));
});

final Provider<ReturnsRepository> returnsRepositoryProvider =
    Provider<ReturnsRepository>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  return ReturnsRepositoryImpl(SalesRemoteDataSource(client));
});

/// Payment rows recorded against one sale, read through the sales repository.
///
/// Receipts need these to print the real payment method; without them the
/// printed receipt falls back to "آجل" for every sale. A failure is logged and
/// reported as "no payment rows", which keeps the receipt printable.
/// The payment legs of one invoice.
///
/// Errors are **not** swallowed into an empty list. An empty list means "this
/// invoice has no payment legs" and the screen says «آجل»; a failed read is a
/// different fact and has to say so, otherwise a network hiccup looks like a
/// customer who paid nothing.
final salePaymentsProvider = FutureProvider.family<List<SalePayment>, String>(
  (ref, saleId) async {
    try {
      return await ref.watch(salesRepositoryProvider).listSalePayments(saleId);
    } on SaleException catch (error, stackTrace) {
      AppLogger.error('Failed to load sale payments', error, stackTrace);
      rethrow;
    }
  },
);

/// One invoice, read from the server every time the details screen opens.
///
/// The list on the previous screen can be served from the device cache when the
/// network is down, and a cached row may predate the invoice's confirmation —
/// it then carries no balance snapshot even though the server has one. Opening
/// the details must re-read the row, not relabel the stale copy.
final saleByIdProvider = FutureProvider.autoDispose.family<Sale, String>(
  (ref, saleId) async {
    return ref.watch(salesRepositoryProvider).getSale(saleId);
  },
);

/// Whether the invoice list on screen came from the device cache because the
/// server could not be reached.
///
/// A cached row can be older than the invoice it describes: an invoice
/// confirmed elsewhere carries its balance snapshot on the server, while this
/// device still holds the draft. The detail screen must not read that as
/// "the figures were never saved".
final salesServedFromCacheProvider = StateProvider<bool>((ref) => false);

final FutureProvider<SalesCacheService?> salesCacheServiceProvider =
    FutureProvider<SalesCacheService?>((Ref ref) async {
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return SalesCacheService(prefs);
  } on Object catch (error, stackTrace) {
    AppLogger.error(
        'salesCacheServiceProvider: init failed.', error, stackTrace);
    return null;
  }
});

class CustomersNotifier extends AsyncNotifier<List<Customer>> {
  @override
  Future<List<Customer>> build() async {
    final String? companyId = ref.watch(companyContextProvider
        .select((CompanyContextState state) => state.currentCompany?.id));
    if (companyId == null) return const <Customer>[];

    try {
      // ✅ التعديل: جلب جميع العملاء (النشطين والمعطلين)
      final List<Customer> fresh =
          await ref.read(customerRepositoryProvider).listCustomers(
                companyId,
                includeInactive: true,
              );
      // نسخة على الجهاز: من غيرها البيع الآجل أوفلاين مابيلاقيش عميل
      // يختاره.
      final JsonLocalCache? cache =
          ref.read(jsonLocalCacheProvider).valueOrNull;
      if (cache != null) {
        unawaited(
          saveCachedCustomers(cache, companyId: companyId, customers: fresh),
        );
      }
      return fresh;
    } on Object {
      final JsonLocalCache? cache =
          ref.read(jsonLocalCacheProvider).valueOrNull;
      final List<Customer>? cached = cache == null
          ? null
          : loadCachedCustomers(cache, companyId: companyId);
      if (cached == null) rethrow;
      return cached;
    }
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    ref.invalidate(salesMoneyMapsProvider);
    await future;
  }

  Future<Customer> createCustomer(
      {required String name,
      String? code,
      String? phone,
      String? email,
      String? address,
      String? notes,
      double? latitude,
      double? longitude,
      double? creditLimit}) async {
    final String companyId = _requireCurrentCompanyId();

    // أوفلاين: العميل بيتسجل على الجهاز بمعرّف التطبيق نفسه، والبيعة اللي
    // بتشاور عليه بتتزامن بعده. من غير ده، الكاشير في الشارع ما يقدرش يبيع
    // لعميل جديد خالص.
    if (!ref.read(isOnlineProvider)) {
      return _createCustomerOffline(
        companyId: companyId,
        name: name,
        code: code,
        phone: phone,
        email: email,
        address: address,
        notes: notes,
        creditLimit: creditLimit,
      );
    }

    try {
      final Customer created =
          await ref.read(customerRepositoryProvider).createCustomer(
                companyId: companyId,
                name: name,
                code: code,
                phone: phone,
                email: email,
                address: address,
                notes: notes,
                latitude: latitude,
                longitude: longitude,
                creditLimit: creditLimit,
              );
      await PostCommit.run('تحديث قايمة العملاء', _reload);
      return created;
    } on CustomerException catch (error) {
      // الشبكة قطعت في نص الإدخال: نفس مسار الأوفلاين بدل ما نضيّع الاسم
      // اللي الكاشير كتبه.
      if (error.type == CustomerFailureType.network ||
          error.type == CustomerFailureType.serverBusy) {
        return _createCustomerOffline(
          companyId: companyId,
          name: name,
          code: code,
          phone: phone,
          email: email,
          address: address,
          notes: notes,
          creditLimit: creditLimit,
        );
      }
      rethrow;
    }
  }

  /// عميل جديد على الجهاز: الطابور بياخد الصف بمعرّف التطبيق، وبيرجّع
  /// العميل فورًا عشان البيعة تشاور عليه.
  Future<Customer> _createCustomerOffline({
    required String companyId,
    required String name,
    String? code,
    String? phone,
    String? email,
    String? address,
    String? notes,
    double? creditLimit,
  }) async {
    final String? id = await OfflineWriter.enqueueCustomerFromRef(
      ref,
      name: name,
      code: code,
      phone: phone,
      email: email,
      address: address,
      notes: notes,
      creditLimit: creditLimit,
    );
    if (id == null) {
      throw const CustomerException(type: CustomerFailureType.unknown);
    }
    final DateTime now = AppClock.now();
    return Customer(
      id: id,
      companyId: companyId,
      name: name,
      balance: 0,
      isActive: true,
      createdAt: now,
      updatedAt: now,
      code: code,
      phone: phone,
      email: email,
      address: address,
      notes: notes,
      creditLimit: creditLimit,
    );
  }

  Future<Customer> updateCustomer({
    required String customerId,
    String? name,
    String? code,
    bool clearCode = false,
    String? phone,
    bool clearPhone = false,
    String? email,
    bool clearEmail = false,
    String? address,
    bool clearAddress = false,
    String? notes,
    bool clearNotes = false,
    double? latitude,
    double? longitude,
    bool clearLocation = false,
    bool? isActive,
    double? creditLimit,
    bool clearCreditLimit = false,
  }) async {
    final Customer updated =
        await ref.read(customerRepositoryProvider).updateCustomer(
              customerId: customerId,
              name: name,
              code: code,
              clearCode: clearCode,
              phone: phone,
              clearPhone: clearPhone,
              email: email,
              clearEmail: clearEmail,
              address: address,
              clearAddress: clearAddress,
              notes: notes,
              clearNotes: clearNotes,
              latitude: latitude,
              longitude: longitude,
              clearLocation: clearLocation,
              isActive: isActive,
              creditLimit: creditLimit,
              clearCreditLimit: clearCreditLimit,
            );
    await PostCommit.run('تحديث قايمة العملاء', _reload);
    return updated;
  }

  Future<void> deleteCustomer(String customerId) async {
    await ref.read(customerRepositoryProvider).deleteCustomer(customerId);
    await PostCommit.run('تحديث قايمة العملاء', _reload);
  }

  Future<CustomerPayment> recordPayment(
      {required String customerId,
      required double amount,
      required String method,
      String? reference,
      String? notes,
      String? shiftId,
      String? clientUuid}) async {
    final String companyId = _requireCurrentCompanyId();
    final CustomerPayment payment =
        await ref.read(customerRepositoryProvider).recordPayment(
              companyId: companyId,
              customerId: customerId,
              amount: amount,
              method: method,
              reference: reference,
              notes: notes,
              shiftId: shiftId,
              clientUuid: clientUuid,
            );
    ref.invalidate(customerPaymentsProvider(customerId));
    _invalidateStatements();
    // الدفعة الكاش بتدخل الدرج كحركة في `cash_transactions`، فكارت رصيد
    // الخزنة و«آخر الحركات» لازم يتقرأوا من جديد — قبل كده كان التحصيل
    // بيسيب الشاشة على رقمها القديم لحد تحميل كامل.
    DataInvalidation.afterCashMovementFromNotifier(ref);
    await PostCommit.run('تحديث أرصدة العملاء', _reload);
    return payment;
  }

  Future<CustomerAdjustment> addAdjustment(
      {required String customerId,
      required double amount,
      required String reason,
      String? notes}) async {
    final String companyId = _requireCurrentCompanyId();
    final CustomerAdjustment adjustment =
        await ref.read(customerRepositoryProvider).addAdjustment(
              companyId: companyId,
              customerId: customerId,
              amount: amount,
              reason: reason,
              notes: notes,
            );
    _invalidateStatements();
    await PostCommit.run('تحديث أرصدة العملاء', _reload);
    return adjustment;
  }

  String _requireCurrentCompanyId() {
    final CompanyContextState context = ref.read(companyContextProvider);
    final String? companyId = context.currentCompany?.id;
    if (companyId == null) {
      throw const CustomerException(
          type: CustomerFailureType.unauthorized,
          cause: 'No company is currently selected.');
    }
    return companyId;
  }

  void _invalidateStatements() {
    ref.invalidate(customerStatementProvider);
  }

  Future<void> _reload() async {
    ref.invalidateSelf();
    ref.invalidate(salesMoneyMapsProvider);
    await future;
  }
}

final AsyncNotifierProvider<CustomersNotifier, List<Customer>>
    customersProvider =
    AsyncNotifierProvider<CustomersNotifier, List<Customer>>(
        CustomersNotifier.new);

/// عميل واحد بالـid.
///
/// شاشة تفاصيل الفاتورة كانت بتدور على العميل في [customersProvider]، والقايمة
/// دي صفحة مش كل العملاء؛ فلو العميل برّه الصفحة، الشاشة ما كانتش تلاقيه
/// وترجع تحسب رصيده بالطرح من `paid_amount`. ده اللي كان بيطلّع «312» لعميل
/// رصيده صفر.
final customerByIdProvider =
    FutureProvider.autoDispose.family<Customer?, String>((ref, String id) async {
  if (id.isEmpty) return null;
  try {
    return await ref.watch(customerRepositoryProvider).getCustomer(id);
  } on Object {
    return null;
  }
});

class CustomerPaymentsNotifier
    extends FamilyAsyncNotifier<List<CustomerPayment>, String> {
  @override
  Future<List<CustomerPayment>> build(String customerId) async {
    if (customerId.isEmpty) return const <CustomerPayment>[];
    return ref.read(customerRepositoryProvider).listPayments(customerId);
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    ref.invalidate(salesMoneyMapsProvider);
    await future;
  }
}

final customerPaymentsProvider = AsyncNotifierProvider.family<
    CustomerPaymentsNotifier,
    List<CustomerPayment>,
    String>(CustomerPaymentsNotifier.new);

@immutable
class CustomerStatementArgs extends Equatable {
  const CustomerStatementArgs(
      {required this.customerId, this.fromDate, this.toDate});
  final String customerId;
  final DateTime? fromDate;
  final DateTime? toDate;
  @override
  List<Object?> get props => <Object?>[customerId, fromDate, toDate];
}

class CustomerStatementNotifier
    extends FamilyAsyncNotifier<CustomerStatement, CustomerStatementArgs> {
  @override
  Future<CustomerStatement> build(CustomerStatementArgs args) async {
    if (args.customerId.isEmpty)
      throw const CustomerException(
          type: CustomerFailureType.notFound,
          cause: 'Cannot build a statement without a customer id.');
    return ref.read(customerRepositoryProvider).buildStatement(
        customerId: args.customerId,
        fromDate: args.fromDate,
        toDate: args.toDate);
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    ref.invalidate(salesMoneyMapsProvider);
    await future;
  }
}

final customerStatementProvider = AsyncNotifierProvider.family<
    CustomerStatementNotifier,
    CustomerStatement,
    CustomerStatementArgs>(CustomerStatementNotifier.new);

/// عدد الفواتير في الصفحة الواحدة من قايمة الفواتير.
///
/// القايمة بتتقري صفحة صفحة بـ`range`، مش بـ`limit` متزايد: السيرفر بيرجع
/// 1000 صف كحد أقصى للطلب الواحد، فالطريقة القديمة كانت بتوقف عند 1000
/// فاتورة و«تحميل المزيد» يرجع نفس الصفحة كل مرة.
const int salesListPageSize = 100;

/// القايمة بعد ما نضيف عليها صفحة، وهل فيه صفحة تانية على السيرفر.
class SalesPageAppend {
  const SalesPageAppend({required this.items, required this.hasMore});

  final List<Sale> items;
  final bool hasMore;
}

/// بتضيف [page] على [current] وبتقول هل فيه صفحة تانية.
///
/// صفحة أقصر من [pageSize] معناها إنها الأخيرة. الإضافة بتحافظ على ترتيب
/// السيرفر وبتمنع تكرار فاتورة محمّلة بالفعل، عشان إعادة المحاولة بعد فشل
/// جزئي ما تكررش نفس الصفوف في القايمة.
SalesPageAppend appendSalesPage({
  required List<Sale> current,
  required List<Sale> page,
  required int pageSize,
}) {
  final Set<String> seen = <String>{for (final Sale s in current) s.id};
  final List<Sale> merged = <Sale>[
    ...current,
    for (final Sale s in page)
      if (seen.add(s.id)) s,
  ];
  return SalesPageAppend(
    items: merged,
    hasMore: page.length >= pageSize,
  );
}

/// الفلاتر اللي القايمة بتتقرا بيها **من السيرفر**.
///
/// قبل كده البحث والفلترة كانوا بيتنفذوا في الدارت على الصفحة المحمّلة، ومع
/// الترقيم (100 صف في الصفحة) ده معناه إن فاتورة برقمها مش في أول صفحة
/// «مش موجودة» — والمستخدم يفتكرها اتمسحت. دلوقتي نفس الشروط بتروح للاستعلام.
@immutable
class SalesListQuery extends Equatable {
  const SalesListQuery({
    this.search = '',
    this.status,
    this.paymentStatus,
    this.fromDate,
    this.toDate,
    this.excludeDrafts = false,
  });

  final String search;
  final String? status;
  final String? paymentStatus;
  final DateTime? fromDate;
  final DateTime? toDate;

  /// «إخفاء المسودات» — بيتنفّذ في الاستعلام نفسه، مش على الصفحة المحمّلة.
  final bool excludeDrafts;

  bool get isEmpty =>
      search.trim().isEmpty &&
      status == null &&
      paymentStatus == null &&
      fromDate == null &&
      toDate == null &&
      !excludeDrafts;

  SalesListQuery copyWith({
    String? search,
    String? status,
    String? paymentStatus,
    DateTime? fromDate,
    DateTime? toDate,
    bool? excludeDrafts,
    bool clearStatus = false,
    bool clearPaymentStatus = false,
    bool clearDates = false,
  }) {
    return SalesListQuery(
      search: search ?? this.search,
      status: clearStatus ? null : (status ?? this.status),
      paymentStatus:
          clearPaymentStatus ? null : (paymentStatus ?? this.paymentStatus),
      fromDate: clearDates ? null : (fromDate ?? this.fromDate),
      toDate: clearDates ? null : (toDate ?? this.toDate),
      excludeDrafts: excludeDrafts ?? this.excludeDrafts,
    );
  }

  @override
  List<Object?> get props =>
      <Object?>[
        search,
        status,
        paymentStatus,
        fromDate,
        toDate,
        excludeDrafts,
      ];
}

/// الفلتر الحالي للقايمة. أي تغيير فيه بيعيد بناء القايمة من الصفحة الأولى.
final StateProvider<SalesListQuery> salesListQueryProvider =
    StateProvider<SalesListQuery>((Ref ref) => const SalesListQuery());

class SalesNotifier extends AsyncNotifier<List<Sale>> {
  /// هل فيه صفحة تانية على السيرفر؟
  ///
  /// آخر صفحة بترجع أقل من [salesListPageSize]، وساعتها الزر بيختفي بدل ما
  /// يفضل يعيد تحميل نفس الصفحة.
  bool _hasMore = false;

  bool get hasMore => _hasMore;

  /// رقم البناء الحالي. كل `build` بياخد رقم جديد، و`onDispose` بيحرّكه —
  /// فأي قراءة في الخلفية اتبعتت من بناء قديم بتعرف إنها بقت قديمة ومش
  /// بتكتب على الحالة.
  int _buildToken = 0;

  @override
  Future<List<Sale>> build() async {
    final int token = ++_buildToken;
    ref.onDispose(() {
      _buildToken++;
    });
    final String? companyId = ref.watch(companyContextProvider
        .select((CompanyContextState state) => state.currentCompany?.id));
    final SalesListQuery query = ref.watch(salesListQueryProvider);
    if (companyId == null) {
      _hasMore = false;
      return const <Sale>[];
    }
    final SalesCacheService? cache =
        await ref.watch(salesCacheServiceProvider.future);

    // القايمة اللي على الشاشة بتتفتح من آخر نسخة محفوظة على طول، والطلب
    // بيمشي في الخلفية ويحدّثها لما يرجع.
    //
    // الشاشة كانت بتستنى القايمة من الشبكة (متوسط 760ms على أندرويد،
    // p95 1330ms) قبل ما ترسم أي صف، وده اللي المستخدم بيحسه «بيكسر».
    // الكاش كان مستخدم على فشل الشبكة بس؛ دلوقتي بيستخدم كمان كأول رسم.
    //
    // بنسيب `salesServedFromCache` زي ما هو: ده معناه «الشبكة فشلت»، مش
    // «عرضنا نسخة محفوظة» — وشارة الأوفلاين في شاشة الفاتورة بتقرا منه.
    if (cache != null && query.isEmpty) {
      final List<Sale>? cached = await cache.load(companyId);
      if (cached != null && cached.isNotEmpty && token == _buildToken) {
        unawaited(_revalidateInBackground(companyId, query, cache, token));
        return cached;
      }
    }
    try {
      final List<Sale> sales = await ref
          .read(salesRepositoryProvider)
          .listSalesPage(
            companyId: companyId,
            offset: 0,
            pageSize: salesListPageSize,
            status: query.status,
            paymentStatus: query.paymentStatus,
            search: query.search.trim().isEmpty ? null : query.search.trim(),
            fromDate: query.fromDate,
            toDate: query.toDate,
            excludeDrafts: query.excludeDrafts,
          );
      _hasMore = sales.length >= salesListPageSize;
      // الكاش للنظرة الأولى بس (بلا فلاتر)، عشان مايتخزّنش نتيجة بحث
      // ويبان مكان القايمة الكاملة.
      if (cache != null && query.isEmpty) {
        await cache.save(companyId, sales);
      }
      ref.read(salesServedFromCacheProvider.notifier).state = false;
      return sales;
    } on SaleException catch (error) {
      if (error.type == SalesFailureType.network) {
        final List<Sale>? cached = await cache?.load(companyId);
        _hasMore = false;
        if (cached != null) {
          ref.read(salesServedFromCacheProvider.notifier).state = true;
          return cached;
        }
        return const <Sale>[];
      }
      _hasMore = false;
      rethrow;
    }
  }

  /// نفس طلب الصفحة الأولى، بس في الخلفية بعد ما الكاش اتعرض.
  ///
  /// أي فشل هنا بيتساب: اللي على الشاشة بيانات صحيحة من آخر مرة، وأحسن من
  /// شاشة فاضية أو رسالة خطأ على قايمة شغالة.
  Future<void> _revalidateInBackground(
    String companyId,
    SalesListQuery query,
    SalesCacheService cache,
    int token,
  ) async {
    try {
      final List<Sale> sales =
          await ref.read(salesRepositoryProvider).listSalesPage(
                companyId: companyId,
                offset: 0,
                pageSize: salesListPageSize,
                status: query.status,
                paymentStatus: query.paymentStatus,
                search: query.search.trim().isEmpty
                    ? null
                    : query.search.trim(),
                fromDate: query.fromDate,
                toDate: query.toDate,
                excludeDrafts: query.excludeDrafts,
              );
      if (token != _buildToken) return;
      _hasMore = sales.length >= salesListPageSize;
      await cache.save(companyId, sales);
      if (token != _buildToken) return;
      state = AsyncData<List<Sale>>(sales);
    } on Object catch (error) {
      AppLogger.warning('sales list background refresh failed: $error');
    }
  }

  /// توسيع القايمة بالصفحة اللي بعدها.
  ///
  /// بتضيف الصفحة الجديدة على المحمّل؛ مش بتنزّل القايمة كلها تاني.
  Future<void> loadMore() async {
    if (!_hasMore || state.isLoading) return;
    final String? companyId = ref.read(companyContextProvider
        .select((CompanyContextState state) => state.currentCompany?.id));
    if (companyId == null) return;
    final SalesListQuery query = ref.read(salesListQueryProvider);
    final List<Sale> current = state.valueOrNull ?? const <Sale>[];
    try {
      final List<Sale> next = await ref
          .read(salesRepositoryProvider)
          .listSalesPage(
            companyId: companyId,
            offset: current.length,
            pageSize: salesListPageSize,
            status: query.status,
            paymentStatus: query.paymentStatus,
            search: query.search.trim().isEmpty ? null : query.search.trim(),
            fromDate: query.fromDate,
            toDate: query.toDate,
            excludeDrafts: query.excludeDrafts,
          );
      final SalesPageAppend appended = appendSalesPage(
        current: current,
        page: next,
        pageSize: salesListPageSize,
      );
      _hasMore = appended.hasMore;
      state = AsyncData<List<Sale>>(appended.items);
    } on SaleException {
      _hasMore = false;
      rethrow;
    }
  }

  Future<Sale> createSale(
      {required String branchId,
      String? customerId,
      required DateTime saleDate,
      List<SaleItemDraft> items = const <SaleItemDraft>[],
      String? invoiceNumber,
      double discount = 0,
      double taxAmount = 0,
      double paidAmount = 0,
      String? notes,
      List<SalePayment> payments = const <SalePayment>[],
      String? clientUuid}) async {
    final String companyId = _requireCurrentCompanyId();
    final Sale created = await ref.read(salesRepositoryProvider).createSale(
          companyId: companyId,
          branchId: branchId,
          customerId: customerId,
          saleDate: saleDate,
          items: items,
          invoiceNumber: invoiceNumber,
          discount: discount,
          taxAmount: taxAmount,
          paidAmount: paidAmount,
          notes: notes,
          payments: payments,
          clientUuid: clientUuid,
        );
    // The database write has succeeded. Don't turn a later list refresh into a
    // failed create, which can make callers queue or retry the same sale.
    ref.invalidateSelf();
    ref.invalidate(salesMoneyMapsProvider);
    return created;
  }

  Future<Sale> updateDraft(
      {required String saleId,
      required String branchId,
      String? customerId,
      required DateTime saleDate,
      required List<SaleItemDraft> items,
      String? invoiceNumber,
      double discount = 0,
      double taxAmount = 0,
      double paidAmount = 0,
      String? notes,
      List<SalePayment> payments = const <SalePayment>[]}) async {
    final String companyId = _requireCurrentCompanyId();
    final Sale updated = await ref.read(salesRepositoryProvider).updateDraft(
          saleId: saleId,
          companyId: companyId,
          branchId: branchId,
          customerId: customerId,
          saleDate: saleDate,
          items: items,
          invoiceNumber: invoiceNumber,
          discount: discount,
          taxAmount: taxAmount,
          paidAmount: paidAmount,
          notes: notes,
          payments: payments,
        );
    ref.invalidate(saleItemsProvider(saleId));
    await PostCommit.run('تحديث قايمة الفواتير', _reload);
    return updated;
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    ref.invalidate(salesMoneyMapsProvider);
    await future;
  }

  Future<Sale> confirmSale(String saleId) async {
    final Sale confirmed =
        await ref.read(salesRepositoryProvider).confirmSale(saleId);
    ref.invalidate(saleItemsProvider(saleId));
    ref.invalidate(saleByIdProvider(saleId));
    _invalidateSaleReturns(saleId);
    // Confirming takes the stock out and moves the money; refresh both.
    DataInvalidation.afterSaleFromNotifier(ref);
    try {
      await _reload();
    } on Object catch (error, stackTrace) {
      AppLogger.error('Sale confirmed, but refreshing the sales list failed.',
          error, stackTrace);
      throw SaleException(
        type: SalesFailureType.refreshFailed,
        cause: confirmed,
        stackTrace: stackTrace,
      );
    }
    return confirmed;
  }

  /// أول مسودة بنفس رقم الفاتورة — لمنع تكرار نفس الفاتورة كمسودتين.
  Future<Sale?> findDraftByInvoiceNumber(String invoiceNumber) async {
    final String? companyId =
        ref.read(companyContextProvider).currentCompany?.id;
    if (companyId == null) return null;
    return ref.read(salesRepositoryProvider).findDraftByInvoiceNumber(
          companyId: companyId,
          invoiceNumber: invoiceNumber,
        );
  }

  /// حذف مسودة فاتورة نهائيًا. المؤكدة بتتلغي مش بتتحذف (الحذف بيقع على
  /// `status = draft` بس، فحتى لو الكود نداه على مؤكدة القاعدة بترفض).
  Future<void> deleteDraft(String saleId) async {
    await ref.read(salesRepositoryProvider).deleteDraft(saleId);
    ref.invalidate(saleItemsProvider(saleId));
    ref.invalidate(saleByIdProvider(saleId));
    await PostCommit.run('تحديث قايمة الفواتير', _reload);
  }

  Future<Sale> cancelSale(String saleId) async {
    final Sale cancelled =
        await ref.read(salesRepositoryProvider).cancelSale(saleId);
    ref.invalidate(saleItemsProvider(saleId));
    // بانل التفاصيل بيقرا نسخته من `saleByIdProvider`، ولو مااتنفضّتش بيفضل
    // عارض «مؤكدة» وزرار الإلغاء بعد ما الفاتورة تبقى ملغاة في القايمة.
    ref.invalidate(saleByIdProvider(saleId));
    _invalidateSaleReturns(saleId);
    // Cancelling a confirmed invoice puts the stock back and reverses the cash,
    // so everything that shows either has to refetch.
    DataInvalidation.afterSaleFromNotifier(ref);
    await PostCommit.run('تحديث الفواتير والخزنة', _reload);
    return cancelled;
  }

  String _requireCurrentCompanyId() {
    final CompanyContextState context = ref.read(companyContextProvider);
    final String? companyId = context.currentCompany?.id;
    if (companyId == null)
      throw const SaleException(
          type: SalesFailureType.unauthorized,
          cause: 'No company is currently selected.');
    return companyId;
  }

  void _invalidateSaleReturns(String saleId) {
    ref.invalidate(saleReturnsProvider(saleId));
  }

  Future<void> _reload() async {
    ref.invalidateSelf();
    ref.invalidate(salesMoneyMapsProvider);
    await future;
  }
}

final AsyncNotifierProvider<SalesNotifier, List<Sale>> salesProvider =
    AsyncNotifierProvider<SalesNotifier, List<Sale>>(SalesNotifier.new);

class SaleItemsNotifier extends FamilyAsyncNotifier<List<SaleItem>, String> {
  @override
  Future<List<SaleItem>> build(String saleId) async {
    if (saleId.isEmpty) return const <SaleItem>[];
    return ref.read(salesRepositoryProvider).listSaleItems(saleId);
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    ref.invalidate(salesMoneyMapsProvider);
    await future;
  }
}

final saleItemsProvider =
    AsyncNotifierProvider.family<SaleItemsNotifier, List<SaleItem>, String>(
        SaleItemsNotifier.new);

class ReturnsNotifier extends AsyncNotifier<List<SaleReturn>> {
  @override
  Future<List<SaleReturn>> build() async {
    final String? companyId = ref.watch(companyContextProvider
        .select((CompanyContextState state) => state.currentCompany?.id));
    if (companyId == null) return const <SaleReturn>[];
    return ref.read(returnsRepositoryProvider).listReturns(companyId);
  }

  Future<SaleReturn> createReturn(
      {required String branchId,
      required String saleId,
      String? customerId,
      required DateTime returnDate,
      required List<SaleReturnItemDraft> items,
      String refundMethod = 'credit_note',
      String? notes}) async {
    final String companyId = _requireCurrentCompanyId();

    // أوفلاين: المرتجع بيتحفظ على الجهاز بمفتاحه، والدالة على السيرفر
    // بتنشئ المسودة وتأكدها في معاملة واحدة عند المزامنة.
    if (!ref.read(isOnlineProvider)) {
      return _createReturnOffline(
        companyId: companyId,
        branchId: branchId,
        saleId: saleId,
        customerId: customerId,
        returnDate: returnDate,
        items: items,
        refundMethod: refundMethod,
        notes: notes,
      );
    }

    try {
      final SaleReturn created =
          await ref.read(returnsRepositoryProvider).createReturn(
                companyId: companyId,
                branchId: branchId,
                saleId: saleId,
                customerId: customerId,
                returnDate: returnDate,
                items: items,
                refundMethod: refundMethod,
                notes: notes,
              );
      ref.invalidate(saleReturnsProvider(saleId));
      await PostCommit.run('تحديث قايمة المرتجعات', _reload);
      return created;
    } on ReturnException catch (error) {
      // الشبكة قطعت في نص المرتجع: بنكمّل على الطابور بدل ما نضيّع المرتجع.
      if (error.type == ReturnFailureType.network) {
        return _createReturnOffline(
          companyId: companyId,
          branchId: branchId,
          saleId: saleId,
          customerId: customerId,
          returnDate: returnDate,
          items: items,
          refundMethod: refundMethod,
          notes: notes,
        );
      }
      rethrow;
    }
  }

  /// المرتجعات اللي اتعملت على الجهاز في الجلسة دي، عشان التأكيد اللي بعدها
  /// ما يروحش للسيرفر (الدالة على السيرفر بتنشئ المسودة وتأكدها مع بعض).
  /// في الذاكرة مش في الطابور: القراءة من الطابور بتحتاج SharedPreferences
  /// وبتعلّق الشاشة لو لسه ما اتحمّلش.
  final Map<String, SaleReturn> _offlineReturns = <String, SaleReturn>{};

  /// مرتجع على الجهاز: بيتحفظ في الطابور ويرجّع كائن محلي عشان الشاشة تكمّل.
  Future<SaleReturn> _createReturnOffline({
    required String companyId,
    required String branchId,
    required String saleId,
    String? customerId,
    required DateTime returnDate,
    required List<SaleReturnItemDraft> items,
    required String refundMethod,
    String? notes,
  }) async {
    final String? id = await OfflineWriter.enqueueSaleReturnFromRef(
      ref,
      branchId: branchId,
      saleId: saleId,
      customerId: customerId,
      returnDate: returnDate,
      refundMethod: refundMethod,
      notes: notes,
      items: <Map<String, Object?>>[
        for (final SaleReturnItemDraft item in items)
          saleReturnItemPayload(
            saleItemId: item.saleItemId,
            productId: item.productId,
            unitId: item.unitId,
            quantity: item.quantity,
            unitPrice: item.unitPrice,
            notes: item.notes,
          ),
      ],
    );
    if (id == null) {
      throw const ReturnException(type: ReturnFailureType.unknown);
    }

    final double subtotal = items.fold<double>(
      0,
      (double sum, SaleReturnItemDraft item) =>
          sum + item.quantity * item.unitPrice,
    );
    final DateTime now = AppClock.now();
    final SaleReturn local = SaleReturn(
      id: id,
      companyId: companyId,
      branchId: branchId,
      saleId: saleId,
      customerId: customerId,
      returnDate: returnDate,
      status: 'pending_sync',
      subtotal: subtotal,
      discount: 0,
      taxAmount: 0,
      total: subtotal,
      refundMethod: refundMethod,
      notes: notes,
      createdAt: now,
      updatedAt: now,
    );
    _offlineReturns[id] = local;
    return local;
  }

  Future<SaleReturn> updateDraft(
      {required String returnId,
      required String branchId,
      required String saleId,
      String? customerId,
      required DateTime returnDate,
      required List<SaleReturnItemDraft> items,
      String refundMethod = 'credit_note',
      String? notes}) async {
    final String companyId = _requireCurrentCompanyId();
    final SaleReturn updated =
        await ref.read(returnsRepositoryProvider).updateDraft(
              returnId: returnId,
              companyId: companyId,
              branchId: branchId,
              saleId: saleId,
              customerId: customerId,
              returnDate: returnDate,
              items: items,
              refundMethod: refundMethod,
              notes: notes,
            );
    ref.invalidate(returnItemsProvider(returnId));
    ref.invalidate(saleReturnsProvider(saleId));
    await PostCommit.run('تحديث قايمة المرتجعات', _reload);
    return updated;
  }

  Future<SaleReturn> confirmReturn(
      {required String returnId, required String saleId}) async {
    // مرتجع على الجهاز: التأكيد جزء من مسار المزامنة (دالة واحدة بتنشئ
    // المسودة وتأكدها)، فمفيش نداء سيرفر هنا.
    final SaleReturn? local = _offlineReturns.remove(returnId);
    if (local != null) {
      ref.invalidate(saleReturnsProvider(saleId));
      return local;
    }

    final SaleReturn confirmed =
        await ref.read(returnsRepositoryProvider).confirmReturn(returnId);
    ref.invalidate(returnItemsProvider(returnId));
    ref.invalidate(saleReturnsProvider(saleId));
    ref.invalidate(customerStatementProvider);
    ref.invalidate(customersProvider);
    // المرتجع بيكتب حركة مخزون عكسية، فرصيد الأصناف وحركات المخزون وشارة
    // المخزن في نقطة البيع بيبقوا قدام المستخدم بأرقام قديمة لحد ما يتنفضّوا.
    DataInvalidation.afterStockMovementFromNotifier(ref);
    // والمرتجع النقدي بيكتب حركة `out` في `cash_transactions` على طول (تريجر
    // `trg_cash_from_sale_return`)، فكارت رصيد الخزنة و«آخر الحركات» كانوا
    // بيفضلوا بأرقام ما قبل المرتجع طول ما الوردية مفتوحة — 3,148.00 والدرج
    // 3,018.00 بعد مرتجع 30.00 — وبيتصلّحوا بس عند تقفيل الوردية.
    //
    // `afterCashMovementFromNotifier` مش `afterSaleFromNotifier`: التاني
    // بينضّف `_saleProviders` وده بيشمل مزوّدات الـReturnsNotifier نفسه
    // بيعتمد عليها، وRiverpod بيرمي «A provider cannot depend on itself».
    DataInvalidation.afterCashMovementFromNotifier(ref);
    ref.invalidate(saleByIdProvider(saleId));
    await PostCommit.run('تحديث المرتجعات والخزنة', _reload);
    return confirmed;
  }

  /// [saleId] بيبقى null للمرتجع المستقل (اللي مالوش فاتورة) — ساعتها
  /// مفيش فاتورة تتحدث، والباقي زي ما هو.
  Future<SaleReturn> cancelReturn(
      {required String returnId, String? saleId}) async {
    final SaleReturn cancelled =
        await ref.read(returnsRepositoryProvider).cancelReturn(returnId);
    ref.invalidate(returnItemsProvider(returnId));
    if (saleId != null) ref.invalidate(saleReturnsProvider(saleId));
    ref.invalidate(customerStatementProvider);
    ref.invalidate(customersProvider);
    DataInvalidation.afterStockMovementFromNotifier(ref);
    // إلغاء مرتجع نقدي بيشيل حركة الخزنة، فالرصيد لازم يترجع زي ما كان.
    DataInvalidation.afterCashMovementFromNotifier(ref);
    if (saleId != null) ref.invalidate(saleByIdProvider(saleId));
    await PostCommit.run('تحديث المرتجعات والخزنة', _reload);
    return cancelled;
  }

  /// حذف مسودة مرتجع نهائيًا.
  Future<void> deleteDraftReturn(String returnId) async {
    await ref.read(returnsRepositoryProvider).deleteDraftReturn(returnId);
    ref.invalidate(returnItemsProvider(returnId));
    ref.invalidate(saleReturnsProvider);
    await PostCommit.run('تحديث قايمة المرتجعات', _reload);
  }

  String _requireCurrentCompanyId() {
    final CompanyContextState context = ref.read(companyContextProvider);
    final String? companyId = context.currentCompany?.id;
    if (companyId == null)
      throw const ReturnException(
          type: ReturnFailureType.unauthorized,
          cause: 'No company is currently selected.');
    return companyId;
  }

  Future<void> _reload() async {
    ref.invalidateSelf();
    ref.invalidate(salesMoneyMapsProvider);
    await future;
  }
}

final AsyncNotifierProvider<ReturnsNotifier, List<SaleReturn>> returnsProvider =
    AsyncNotifierProvider<ReturnsNotifier, List<SaleReturn>>(
        ReturnsNotifier.new);

class ReturnItemsNotifier
    extends FamilyAsyncNotifier<List<SaleReturnItem>, String> {
  @override
  Future<List<SaleReturnItem>> build(String returnId) async {
    if (returnId.isEmpty) return const <SaleReturnItem>[];
    return ref.read(returnsRepositoryProvider).listReturnItems(returnId);
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    ref.invalidate(salesMoneyMapsProvider);
    await future;
  }
}

final returnItemsProvider = AsyncNotifierProvider.family<ReturnItemsNotifier,
    List<SaleReturnItem>, String>(ReturnItemsNotifier.new);

class SaleReturnsNotifier
    extends FamilyAsyncNotifier<List<SaleReturn>, String> {
  @override
  Future<List<SaleReturn>> build(String saleId) async {
    if (saleId.isEmpty) return const <SaleReturn>[];
    return ref.read(returnsRepositoryProvider).listReturnsForSale(saleId);
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    ref.invalidate(salesMoneyMapsProvider);
    await future;
  }
}

final saleReturnsProvider =
    AsyncNotifierProvider.family<SaleReturnsNotifier, List<SaleReturn>, String>(
        SaleReturnsNotifier.new);

// ============================================================================
// «غير محصل» — إجمالي المتبقي على كل الفواتير المؤكدة (aggregate على السيرفر)
// ============================================================================

/// نافذة الشهر الحالي بتوقيت الجهاز — نفس النافذة اللي `dashboard_totals`
/// بيحسب عليها «مبيعات الشهر» و«مدفوع الشهر».
///
/// كارت «متبقي» كان بياخد فلتر قايمة الفواتير، والافتراضي «كل الفترات»، فبقى
/// في صف واحد كارتين على الشهر وكارت على كل التاريخ: 1,184.80 جنب 11,125.00.
/// أي كارت بيتعرض جنب كارتَي الشهر لازم يبقى بنفس النافذة دي.
({DateTime from, DateTime to}) salesMonthWindow() {
  final DateTime now = DateTime.now();
  // `to` لازم يكون **ثابت خلال اليوم**: `now` بالثانية والميلي ثانية بيتغيّر
  // مع كل build، والـprovider مفتاحه `SalesUncollectedArgs` — فكل build كان
  // بيعمل مفتاح جديد وطلب جديد، والكارت يفضل «جارٍ التحميل…» للأبد
  // (نفس سبب لوب دفتر الأستاذ). نهاية اليوم قيمة ثابتة طول اليوم.
  return (
    from: DateTime(now.year, now.month, 1),
    to: DateTime(now.year, now.month, now.day, 23, 59, 59, 999),
  );
}

/// Parameters that scope the server-side «غير محصل» aggregate.
class SalesUncollectedArgs extends Equatable {
  const SalesUncollectedArgs({
    required this.companyId,
    this.branchId,
    this.from,
    this.to,
    this.search,
  });

  final String companyId;
  final String? branchId;
  final DateTime? from;
  final DateTime? to;
  final String? search;

  @override
  List<Object?> get props => <Object?>[companyId, branchId, from, to, search];
}

/// Today's and this month's totals, as the server counts them.
class SalesDayMonthTotals {
  const SalesDayMonthTotals({
    required this.todayTotal,
    required this.todayCount,
    required this.monthTotal,
    required this.monthCount,
    this.monthPaid,
    this.cancelledThisMonthCount,
  });

  final double todayTotal;
  final int todayCount;
  final double monthTotal;
  final int monthCount;

  /// مجموع `paid_amount` على فواتير الشهر المؤكدة، من `dashboard_totals`
  /// (`month.paid_total`). Null لو الـRPC ما رجّعش الحقل، والكارت بيعرض «—»
  /// بدل رقم مشتق بالطرح.
  final double? monthPaid;

  /// Cancelled invoices this month, from `dashboard_totals` →
  /// `month.cancelled` (migration 202612120052). Null when the RPC predates it,
  /// in which case the «ملغاة» card shows a gap instead of counting the rows
  /// the list happens to have loaded.
  final int? cancelledThisMonthCount;
}

/// Server aggregate behind the «اليوم» and «هذا الشهر» KPI cards.
///
/// Those two cards used to sum the sales list loaded in memory, which is capped
/// (100 rows by default): a busy day, or any company past the cap, showed a
/// smaller total than it had. `dashboard_totals` counts the whole company and
/// uses the company's own timezone for "today" and "this month", so the sales
/// screen and the dashboard agree.
///
/// Returns null when the function is unavailable, and the cards fall back to
/// the loaded list.
final AutoDisposeFutureProviderFamily<SalesDayMonthTotals?, SalesDayMonthArgs>
    salesDayMonthTotalsProvider =
    FutureProvider.autoDispose.family<SalesDayMonthTotals?, SalesDayMonthArgs>(
  (Ref ref, SalesDayMonthArgs args) async {
    final SupabaseClient? client = ref.watch(supabaseClientProvider);
    if (client == null || args.companyId.isEmpty) {
      return null;
    }
    try {
      final dynamic res = await client.rpc(
        'dashboard_totals',
        params: <String, dynamic>{
          'p_company_id': args.companyId,
          'p_branch_id': args.branchId,
        },
      );
      if (res is! Map) return null;
      final Map<String, dynamic> map = Map<String, dynamic>.from(res);
      final Map<String, dynamic>? today = map['today'] is Map
          ? Map<String, dynamic>.from(map['today'] as Map)
          : null;
      final Map<String, dynamic>? month = map['month'] is Map
          ? Map<String, dynamic>.from(map['month'] as Map)
          : null;
      if (today == null || month == null) return null;
      double asDouble(Object? v) =>
          v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
      int asInt(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
      return SalesDayMonthTotals(
        todayTotal: asDouble(today['sales_total']),
        todayCount: asInt(today['invoices']),
        monthTotal: asDouble(month['sales_total']),
        monthPaid: month['paid_total'] == null
            ? null
            : asDouble(month['paid_total']),
        monthCount: asInt(month['invoices']),
        cancelledThisMonthCount: month['cancelled'] == null
            ? null
            : asInt(month['cancelled']),
      );
    } on Object catch (error) {
      // Not swallowed: the KPI cards show an explicit gap and a retry instead
      // of a number summed from the loaded page. والسبب بقى معروف بالاسم:
      // الكارت بيقول «انتهت المدة / مش مسموح / الشبكة / خطأ»، والسطر الكامل
      // بيتكتب في اللوج عشان يتقري بعدين.
      _salesKpiFailureAttempt += 1;
      final SalesKpiError wrapped = classifySalesKpiError(
        error,
        attempt: _salesKpiFailureAttempt,
      );
      AppLogger.warning('dashboard_totals فشل — ${wrapped.logLine}');
      throw wrapped;
    }
  },
);

/// Company and branch the day/month aggregate is asked for.
class SalesDayMonthArgs extends Equatable {
  const SalesDayMonthArgs({required this.companyId, this.branchId});

  final String companyId;
  final String? branchId;

  @override
  List<Object?> get props => <Object?>[companyId, branchId];
}

/// Total still owed and the number of invoices that carry a balance.
class SalesUncollectedTotals {
  const SalesUncollectedTotals({
    required this.total,
    required this.count,
    this.creditNotesTotal = 0,
    this.grossTotal,
  });

  /// الصافي: مستحق كل فاتورة على حدة ناقص الإشعارات الدائنة على فواتيرها
  /// (ميجريشن 202612250001).
  final double total;
  final int count;

  /// الجزء الدائن اللي اتخصم من [total]. صفر لو الدالة القديمة لسه منشورة
  /// (مش بترجّع المفتاح) أو مفيش إشعارات على الفواتير دي.
  final double creditNotesTotal;

  /// مستحق الفواتير قبل خصم الإشعارات الدائنة. Null لو الدالة القديمة.
  final double? grossTotal;
}

/// Server aggregate behind the «غير محصل» KPI card.
///
/// The card used to sum `amountDue` over the sales list loaded in memory, which
/// is capped (100 rows by default) and therefore understated the company total.
/// The RPC `sales_uncollected_total` sums every confirmed invoice instead, with
/// the same expression as [Sale.amountDue] (max(total - paid, 0)).
///
/// Errors are **not** swallowed. The card used to fall back to summing the
/// loaded list when this failed, and that fallback is wrong by construction:
/// it grows with «تحميل المزيد», ignores the date range and ignores the status
/// filter, so a cashier read 4,219.25 that became 10,439.00 on one more page.
/// A total that depends on how many rows are loaded is not a total. The card
/// now shows an explicit unavailable state instead.
final AutoDisposeFutureProviderFamily<SalesUncollectedTotals?,
        SalesUncollectedArgs> salesUncollectedTotalsProvider =
    FutureProvider.autoDispose
        .family<SalesUncollectedTotals?, SalesUncollectedArgs>(
  (Ref ref, SalesUncollectedArgs args) async {
    final SupabaseClient? client = ref.watch(supabaseClientProvider);
    if (client == null || args.companyId.isEmpty) {
      return null;
    }

    final Map<String, dynamic> params = <String, dynamic>{
      'p_company_id': args.companyId,
      'p_status': 'confirmed',
      if (args.branchId != null) 'p_branch_id': args.branchId,
      // toUtc(): a local DateTime serialises without an offset, and Postgres
      // reads that as UTC. The shop's window then shifted by the local offset,
      // so the first hours of the period were dropped and the last hours of
      // the next day were counted.
      if (args.from != null) 'p_from': args.from!.toUtc().toIso8601String(),
      if (args.to != null) 'p_to': args.to!.toUtc().toIso8601String(),
      if (args.search != null && args.search!.trim().isNotEmpty)
        'p_invoice_search': args.search!.trim(),
    };

    final Stopwatch watch = Stopwatch()..start();
    try {
      final dynamic res =
          await client.rpc('sales_uncollected_total', params: params);
      watch.stop();
      // قياس واحد للاستعلام المالي التقيل: مش تليمتري على كل حاجة.
      Telemetry.reportPerf('rpc_sales_uncollected_total', watch.elapsed);

      Map<String, dynamic>? row;
      if (res is Map) {
        row = Map<String, dynamic>.from(res);
      } else if (res is List && res.isNotEmpty && res.first is Map) {
        row = Map<String, dynamic>.from(res.first as Map);
      }
      if (row == null) {
        return null;
      }

      final double total = (row['uncollected_total'] as num?)?.toDouble() ?? 0;
      final int count = (row['invoices_with_due'] as num?)?.toInt() ?? 0;
      // 058 بترجّع الاتنين دول؛ الدالة القديمة لأ، وساعتها الإشعارات = 0
      // والخام = الصافي، فالكارت بيعرض نفس الرقم اللي كان بيعرضه.
      final double creditNotes =
          (row['credit_notes_total'] as num?)?.toDouble() ?? 0;
      final double? gross = (row['uncollected_gross'] as num?)?.toDouble();
      return SalesUncollectedTotals(
        total: total,
        count: count,
        creditNotesTotal: creditNotes,
        grossTotal: gross,
      );
    } on Object catch (error, stackTrace) {
      // Surface it: a wrong money figure is worse than a visible gap.
      _salesKpiFailureAttempt += 1;
      final SalesKpiError wrapped = classifySalesKpiError(
        error,
        attempt: _salesKpiFailureAttempt,
      );
      AppLogger.warning('sales_uncollected_total فشل — ${wrapped.logLine}');
      AppLogger.debug('$stackTrace');
      throw wrapped;
    }
  },
);

/// المدفوع والمرتجعات المؤكدة لكل فاتورة، مفتاحه `sale_id`.
///
/// شاشة الفواتير كانت بتحسب «المدفوع» من `sales.paid_amount` بس، وشاشة
/// تفاصيل الفاتورة من `sale_payments` بس. الاتنين بقوا بيقروا نفس الخريطة
/// اللي بتتحسب بالتعريف المشترك في `domain/sale_paid_totals.dart`.
@immutable
class SalesMoneyMaps {
  const SalesMoneyMaps({required this.paid, required this.returns});

  /// المدفوع على كل فاتورة (التعريف الموحّد: `paid_amount` + `sale_payments`).
  final Map<String, double> paid;

  /// مرتجعات البيع المؤكدة على كل فاتورة.
  final Map<String, double> returns;

  static const SalesMoneyMaps empty = SalesMoneyMaps(
    paid: <String, double>{},
    returns: <String, double>{},
  );

  /// لو الخريطة لسه ما وصلتش بنرجع للمبلغ المسجل على الفاتورة نفسها،
  /// مش صفر، عشان ما نعرضش «متبقي = الإجمالي» قبل ما الأرقام توصل.
  double paidFor(Sale sale) => paid[sale.id] ?? sale.paidAmount;

  double returnsFor(String saleId) => returns[saleId] ?? 0;

  /// الرصيد الدائن للعميل على الفاتورة: المرتجعات المؤكدة اللي عدّت المدفوع.
  /// بيظهر لما الإشعار الدائن أكبر من المتبقي — يعني إحنا اللي علينا فلوس.
  double creditFor(Sale sale) {
    final double remaining = remainingFor(sale);
    return remaining < 0 ? -remaining : 0;
  }

  /// المتبقي على الفاتورة = الإجمالي − المدفوع − المرتجعات المؤكدة.
  double remainingFor(Sale sale) => remainingForSale(
        total: sale.total,
        paidAmount: paidFor(sale),
        payments: 0,
        returns: returnsFor(sale.id),
      );
}

/// نفس قاعدة `cashBalancesPending`: أي `isLoading` أو `isRefreshing` معناها
/// «الأرقام لسه مش حقيقة». الشاشة بتعرض «—» في «صافي المستحق» وشارة الدفع
/// بدل ما تحسبهم من الفاتورة نفسها — الحساب المحلي بيدي «غير مدفوعة» و«متبقي
/// الإجمالي» على فاتورة اتغطت بمرتجع.
bool salesMoneyMapsPending(AsyncValue<SalesMoneyMaps> value) =>
    !value.hasValue || value.isLoading || value.isRefreshing;

final FutureProvider<SalesMoneyMaps> salesMoneyMapsProvider =
    FutureProvider<SalesMoneyMaps>((Ref ref) async {
  final String? companyId = ref.watch(
    companyContextProvider.select(
      (CompanyContextState state) => state.currentCompany?.id,
    ),
  );
  // «لسه معلّق» مش خريطة فاضية: الفاضية معناها «مفيش مدفوعات ولا مرتجعات»،
  // وده بيطلّع 0.00 على صفوف الفواتير قبل ما الأرقام توصل.
  if (companyId == null) return Completer<SalesMoneyMaps>().future;

  final SalesRepository repository = ref.watch(salesRepositoryProvider);
  final List<Map<String, double>> results =
      await Future.wait(<Future<Map<String, double>>>[
    repository.paidTotalsBySale(companyId),
    repository.confirmedReturnsBySale(companyId),
  ]);

  return SalesMoneyMaps(paid: results[0], returns: results[1]);
});

/// صفوف البيع اللي لسه على الجهاز (في طابور العمليات) للشركة الحالية.
///
/// قايمة «فواتير البيع» بتقرا من السيرفر وكاشه، فمن غير ده البيعة الأوفلاين
/// مالهاش أي أثر ظاهر لحد ما تتزامن — والكاشير يفتكرها ضاعت ويعيدها.
/// الصفوف دي للعرض بس: السجل الحقيقي هو عملية الطابور نفسها.
final Provider<List<PendingSaleRow>> pendingSalesProvider =
    Provider<List<PendingSaleRow>>((Ref ref) {
  final String? companyId = ref.watch(
    companyContextProvider.select(
      (CompanyContextState state) => state.currentCompany?.id,
    ),
  );
  if (companyId == null) return const <PendingSaleRow>[];

  // الطابور نفسه كائن ثابت، فالتغيّر بيوصل من رقم النسخة.
  ref.watch(operationQueueRevisionProvider);
  final OperationQueue? queue = ref.watch(operationQueueProvider).valueOrNull;
  if (queue == null) return const <PendingSaleRow>[];

  return pendingSaleRows(queue.forCompany(companyId), companyId: companyId);
});
