// lib/features/sales/data/repositories/customer_repository_impl.dart

import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../../../../core/money/money.dart';
import '../../../../core/utils/logger.dart';
import '../../domain/entities/customer_adjustment.dart';
import '../../domain/entities/customer_payment.dart';
import '../../domain/entities/customer_statement.dart';
import '../../domain/entities/sale_entities.dart';
import '../../domain/entities/sale_return.dart';
import '../../domain/repositories/sales_repository.dart';
import '../datasources/sales_remote_datasource.dart';
import '../models/customer_adjustment_model.dart';
import '../models/customer_payment_model.dart';
import '../models/sale_models.dart';
import '../models/sale_return_model.dart';
import 'sales_failure_helpers.dart';

// ============================================================================
// CustomerRepositoryImpl
// ============================================================================

/// Concrete implementation of [CustomerRepository] backed by Supabase.
class CustomerRepositoryImpl implements CustomerRepository {
  const CustomerRepositoryImpl(this._remoteDataSource);

  final SalesRemoteDataSource _remoteDataSource;

  @override
  Future<List<Customer>> listCustomers(
    String companyId, {
    bool includeInactive = false,
  }) async {
    try {
      final List<CustomerModel> models =
          await _remoteDataSource.listCustomers(
        companyId,
        includeInactive: includeInactive,
      );
      return models
          .map((CustomerModel model) => model.toEntity())
          .toList(growable: false);
    } on FormatException catch (error, stackTrace) {
      throw _mapCustomerInvalidResponse(
        error,
        stackTrace,
        operation: 'listCustomers',
      );
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapCustomerPostgrest(
        error,
        stackTrace,
        operation: 'listCustomers',
      );
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapCustomerAuth(error, stackTrace, operation: 'listCustomers');
    } on CustomerException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapCustomerUnknown(error, stackTrace, operation: 'listCustomers');
    }
  }

  @override
  Future<Customer> getCustomer(String customerId) async {
    try {
      final CustomerModel model =
          await _remoteDataSource.getCustomer(customerId);
      return model.toEntity();
    } on FormatException catch (error, stackTrace) {
      throw _mapCustomerInvalidResponse(
        error,
        stackTrace,
        operation: 'getCustomer',
      );
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapCustomerPostgrest(
        error,
        stackTrace,
        operation: 'getCustomer',
      );
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapCustomerAuth(error, stackTrace, operation: 'getCustomer');
    } on CustomerException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapCustomerUnknown(error, stackTrace, operation: 'getCustomer');
    }
  }

  @override
  Future<Customer> createCustomer({
    required String companyId,
    required String name,
    String? code,
    String? phone,
    String? email,
    String? address,
    String? notes,
    double? latitude,
    double? longitude,
    double? creditLimit,
  }) async {
    try {
      final CustomerModel model = await _remoteDataSource.createCustomer(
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
      return model.toEntity();
    } on FormatException catch (error, stackTrace) {
      throw _mapCustomerInvalidResponse(
        error,
        stackTrace,
        operation: 'createCustomer',
      );
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapCustomerPostgrest(
        error,
        stackTrace,
        operation: 'createCustomer',
      );
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapCustomerAuth(error, stackTrace, operation: 'createCustomer');
    } on CustomerException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapCustomerUnknown(
        error,
        stackTrace,
        operation: 'createCustomer',
      );
    }
  }

  @override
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
    try {
      final CustomerModel model = await _remoteDataSource.updateCustomer(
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
      return model.toEntity();
    } on FormatException catch (error, stackTrace) {
      throw _mapCustomerInvalidResponse(
        error,
        stackTrace,
        operation: 'updateCustomer',
      );
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapCustomerPostgrest(
        error,
        stackTrace,
        operation: 'updateCustomer',
      );
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapCustomerAuth(error, stackTrace, operation: 'updateCustomer');
    } on CustomerException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapCustomerUnknown(
        error,
        stackTrace,
        operation: 'updateCustomer',
      );
    }
  }

  @override
  Future<void> deleteCustomer(String customerId) async {
    try {
      await _remoteDataSource.deleteCustomer(customerId);
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapCustomerPostgrest(
        error,
        stackTrace,
        operation: 'deleteCustomer',
      );
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapCustomerAuth(error, stackTrace, operation: 'deleteCustomer');
    } on CustomerException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapCustomerUnknown(
        error,
        stackTrace,
        operation: 'deleteCustomer',
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Payments
  // ---------------------------------------------------------------------------

  @override
  Future<List<CustomerPayment>> listPayments(
    String customerId, {
    int? limit,
  }) async {
    try {
      final List<CustomerPaymentModel> models =
          await _remoteDataSource.listCustomerPayments(
        customerId,
        limit: limit,
      );
      return models
          .map((CustomerPaymentModel model) => model.toEntity())
          .toList(growable: false);
    } on FormatException catch (error, stackTrace) {
      throw _mapCustomerInvalidResponse(
        error,
        stackTrace,
        operation: 'listPayments',
      );
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapCustomerPostgrest(
        error,
        stackTrace,
        operation: 'listPayments',
      );
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapCustomerAuth(error, stackTrace, operation: 'listPayments');
    } on CustomerException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapCustomerUnknown(error, stackTrace, operation: 'listPayments');
    }
  }

  @override
  Future<CustomerPayment> recordPayment({
    required String companyId,
    required String customerId,
    required double amount,
    required String method,
    String? reference,
    String? notes,
    String? shiftId,
    String? clientUuid,
  }) async {
    try {
      final CustomerPaymentModel model =
          await _remoteDataSource.recordCustomerPayment(
        companyId: companyId,
        customerId: customerId,
        amount: amount,
        method: method,
        reference: reference,
        notes: notes,
        shiftId: shiftId,
        clientUuid: clientUuid,
      );
      return model.toEntity();
    } on FormatException catch (error, stackTrace) {
      throw _mapCustomerInvalidResponse(
        error,
        stackTrace,
        operation: 'recordPayment',
      );
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapCustomerPostgrest(
        error,
        stackTrace,
        operation: 'recordPayment',
      );
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapCustomerAuth(error, stackTrace, operation: 'recordPayment');
    } on CustomerException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapCustomerUnknown(error, stackTrace, operation: 'recordPayment');
    }
  }

  // ---------------------------------------------------------------------------
  // Adjustments
  // ---------------------------------------------------------------------------

  @override
  Future<List<CustomerAdjustment>> listAdjustments(
    String customerId, {
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    try {
      final List<CustomerAdjustmentModel> models =
          await _remoteDataSource.listCustomerAdjustments(
        customerId,
        fromDate: fromDate,
        toDate: toDate,
      );
      return models
          .map((CustomerAdjustmentModel model) => model.toEntity())
          .toList(growable: false);
    } on FormatException catch (error, stackTrace) {
      throw _mapCustomerInvalidResponse(
        error,
        stackTrace,
        operation: 'listAdjustments',
      );
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapCustomerPostgrest(
        error,
        stackTrace,
        operation: 'listAdjustments',
      );
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapCustomerAuth(error, stackTrace, operation: 'listAdjustments');
    } on CustomerException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapCustomerUnknown(
        error,
        stackTrace,
        operation: 'listAdjustments',
      );
    }
  }

  @override
  Future<CustomerAdjustment> addAdjustment({
    required String companyId,
    required String customerId,
    required double amount,
    required String reason,
    String? notes,
  }) async {
    try {
      final CustomerAdjustmentModel model =
          await _remoteDataSource.addCustomerAdjustment(
        companyId: companyId,
        customerId: customerId,
        amount: amount,
        reason: reason,
        notes: notes,
      );
      return model.toEntity();
    } on FormatException catch (error, stackTrace) {
      throw _mapCustomerInvalidResponse(
        error,
        stackTrace,
        operation: 'addAdjustment',
      );
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapCustomerPostgrest(
        error,
        stackTrace,
        operation: 'addAdjustment',
      );
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapCustomerAuth(error, stackTrace, operation: 'addAdjustment');
    } on CustomerException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapCustomerUnknown(
        error,
        stackTrace,
        operation: 'addAdjustment',
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Statement
  // ---------------------------------------------------------------------------

  @override
  Future<double> customerBalanceBefore({
    required String customerId,
    required DateTime before,
  }) async {
    final CustomerStatement statement =
        await buildStatement(customerId: customerId);
    double balance = 0;
    for (final CustomerStatementEntry entry in statement.entries) {
      if (entry.date.isBefore(before)) {
        balance += entry.debit - entry.credit;
      }
    }
    return balance;
  }

  @override
  Future<CustomerStatement> buildStatement({
    required String customerId,
    DateTime? fromDate,
    DateTime? toDate,
  }) {
    // The statement is six round trips. One of them losing a connection or
    // hitting the database's statement timeout used to end the whole screen,
    // and pressing «إعادة المحاولة» a moment later looked like it did nothing
    // because the failure had already surfaced. One automatic second attempt
    // absorbs that blip; a real failure still reaches the caller.
    return _withTransientRetry<CustomerStatement>(
      operation: 'buildStatement',
      attempt: () => _buildStatementOnce(
        customerId: customerId,
        fromDate: fromDate,
        toDate: toDate,
      ),
    );
  }

  Future<CustomerStatement> _buildStatementOnce({
    required String customerId,
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    try {
      final List<Object> results = await Future.wait<Object>(<Future<Object>>[
        _remoteDataSource.getCustomer(customerId),
        _remoteDataSource.listCustomerSales(customerId, fromDate: fromDate),
        _remoteDataSource.listCustomerPayments(
          customerId,
          limit: 5000,
          fromDate: fromDate,
        ),
        _remoteDataSource.listCustomerAdjustments(customerId),
        _remoteDataSource.listCustomerReturns(
          customerId,
          fromDate: fromDate,
        ),
      ]);

      final CustomerModel customer = results[0] as CustomerModel;
      final List<SaleModel> sales = (results[1] as List<SaleModel>);
      final List<CustomerPaymentModel> payments =
          (results[2] as List<CustomerPaymentModel>);
      final List<CustomerAdjustmentModel> adjustments =
          (results[3] as List<CustomerAdjustmentModel>);
      final List<SaleReturnModel> returns =
          (results[4] as List<SaleReturnModel>);

      // Every payment row of these invoices is a movement of its own.
      final List<String> saleIds = <String>[
        for (final SaleModel sale in sales) sale.id,
      ];
      // A cancelled invoice is already reversed by its own pair of rows; its
      // payments were refunded, so they must not credit the balance again.
      final Set<String> cancelledSaleIds = <String>{
        for (final SaleModel sale in sales)
          if (sale.status == SaleStatus.cancelled) sale.id,
      };
      // Filtered into a new list instead of mutating the datasource's answer:
      // with no invoices at all the datasource returns a `const []`, and
      // `removeWhere` on it threw `UnsupportedError`. That surfaced as an
      // unknown failure, so a period with no movements showed
      // «تعذّر تحميل كشف الحساب» instead of an empty statement.
      final List<Map<String, dynamic>> salePaymentRows =
          <Map<String, dynamic>>[
        for (final Map<String, dynamic> row
            in await _remoteDataSource.listSalePaymentsForSales(saleIds))
          if (!cancelledSaleIds.contains('${row['sale_id'] ?? ''}')) row,
      ];

      final List<CustomerStatementEntry> allEntries =
          <CustomerStatementEntry>[
        ..._buildSaleEntries(sales),
        ..._buildReturnEntries(returns),
        ..._buildSalePaymentEntries(
          salePaymentRows,
          <String, SaleModel>{
            for (final SaleModel sale in sales) sale.id: sale,
          },
        ),
        ..._buildPaymentEntries(payments),
        ..._buildAdjustmentEntries(adjustments),
      ]..sort(_newestFirst);

      final List<CustomerStatementEntry> visible =
          _filterEntriesByWindow(allEntries, fromDate, toDate);

      final Money visibleDeltaMoney = visible.fold<Money>(
        Money.zero,
        (Money sum, CustomerStatementEntry e) =>
            sum + Money.fromDouble(e.debit) - Money.fromDouble(e.credit),
      );
      final double openingBalance =
          (Money.fromDouble(customer.balance) - visibleDeltaMoney).toDouble();

      return CustomerStatement.build(
        customer: customer.toEntity(),
        entries: visible,
        openingBalance: openingBalance,
        fromDate: fromDate,
        toDate: toDate,
      );
    } on FormatException catch (error, stackTrace) {
      throw _mapCustomerInvalidResponse(
        error,
        stackTrace,
        operation: 'buildStatement',
      );
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapCustomerPostgrest(
        error,
        stackTrace,
        operation: 'buildStatement',
      );
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapCustomerAuth(error, stackTrace, operation: 'buildStatement');
    } on CustomerException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapCustomerUnknown(
        error,
        stackTrace,
        operation: 'buildStatement',
      );
    }
  }
}


// ============================================================================
// Statement entry builders
// ============================================================================

/// Converts confirmed / cancelled sales into statement entries.
///
/// A confirmed invoice is a debit for its **full** total, never net of what
/// was collected: the money that came in is its own credit row (see
/// [_buildSalePaymentEntries]). Netting the payment into the invoice hid the
/// payment completely and dropped fully paid invoices from the statement.
List<CustomerStatementEntry> _buildSaleEntries(List<SaleModel> sales) {
  final List<CustomerStatementEntry> entries = <CustomerStatementEntry>[];

  for (final SaleModel sale in sales) {
    final double total = sale.total;
    if (total <= 0) {
      continue;
    }

    if (sale.status == SaleStatus.confirmed) {
      entries.add(
        CustomerStatementEntry(
          id: '${sale.id}::confirm',
          type: StatementEntryType.sale,
          date: sale.confirmedAt ?? sale.saleDate,
          debit: total,
          credit: 0,
          reference: sale.invoiceNumber,
          description: 'فاتورة بيع',
        ),
      );
    } else if (sale.status == SaleStatus.cancelled &&
        sale.confirmedAt != null &&
        sale.cancelledAt != null) {
      entries.add(
        CustomerStatementEntry(
          id: '${sale.id}::confirm',
          type: StatementEntryType.sale,
          date: sale.confirmedAt!,
          debit: total,
          credit: 0,
          reference: sale.invoiceNumber,
          description: 'فاتورة بيع',
        ),
      );
      entries.add(
        CustomerStatementEntry(
          id: '${sale.id}::cancel',
          type: StatementEntryType.saleReversal,
          date: sale.cancelledAt!,
          debit: 0,
          credit: total,
          reference: sale.invoiceNumber,
          description: 'إلغاء فاتورة بيع',
        ),
      );
    }
  }

  return entries;
}

/// The instant a return happened.
///
/// `returnDate` is stored date-only (midnight), so every return on the same day
/// collapses onto the same timestamp and the statement cannot order them. The
/// confirm / create timestamps carry the real time.
DateTime _returnInstant(SaleReturnModel r) => r.confirmedAt ?? r.createdAt;

/// Parses a PostgREST timestamp without throwing.
DateTime? _instant(Object? value) {
  if (value is DateTime) return value;
  if (value is String && value.isNotEmpty) return DateTime.tryParse(value);
  return null;
}

/// Converts a sale's payment rows into their own credit entries, so the
/// statement shows the money that came in instead of folding it into the
/// invoice debit.
List<CustomerStatementEntry> _buildSalePaymentEntries(
  List<Map<String, dynamic>> rows,
  Map<String, SaleModel> saleById,
) {
  final List<CustomerStatementEntry> entries = <CustomerStatementEntry>[];
  for (final Map<String, dynamic> row in rows) {
    final Object? rawAmount = row['amount'];
    final double amount =
        rawAmount is num ? rawAmount.toDouble() : 0;
    if (amount <= 0) {
      continue;
    }
    final String saleId = '${row['sale_id'] ?? ''}';
    final SaleModel? sale = saleById[saleId];
    final String method = _methodLabel('${row['payment_method'] ?? ''}');
    final DateTime at = _instant(row['created_at']) ??
        sale?.confirmedAt ??
        sale?.saleDate ??
        DateTime.now();
    final String? invoice = sale?.invoiceNumber;
    entries.add(
      CustomerStatementEntry(
        id: '${row['id'] ?? '$saleId::pay'}',
        type: StatementEntryType.payment,
        date: at,
        debit: 0,
        credit: amount,
        reference: invoice,
        description: invoice == null
            ? 'دفعة — $method'
            : 'دفعة — سداد فاتورة $invoice · $method',
      ),
    );
  }
  return entries;
}

/// Converts sale returns into statement entries.
List<CustomerStatementEntry> _buildReturnEntries(
  List<SaleReturnModel> returns,
) {
  final List<CustomerStatementEntry> entries = <CustomerStatementEntry>[];

  for (final SaleReturnModel r in returns) {
    // الجزء الدائن هو اللي بيلمس رصيد العميل: كامل المبلغ في «خصم من الرصيد»،
    // والزيادة عن المدفوع في مرتجع الكاش. الجزء النقدي خرج من الخزنة فعلًا
    // فمش بيقلّل اللي على العميل. ده نفس اللي التريجر بيكتبه في الرصيد.
    final double credited = r.creditAmount;
    if (credited <= 0) {
      continue;
    }

    if (r.status == ReturnStatus.confirmed) {
      entries.add(
        CustomerStatementEntry(
          id: '${r.id}::confirm',
          type: StatementEntryType.saleReversal,
          date: _returnInstant(r),
          debit: 0,
          credit: credited,
          reference: r.returnNumber,
          description: 'مرتجع مبيعات — رصيد',
        ),
      );
    } else if (r.status == ReturnStatus.cancelled) {
      entries.add(
        CustomerStatementEntry(
          id: '${r.id}::confirm',
          type: StatementEntryType.saleReversal,
          date: _returnInstant(r),
          debit: 0,
          credit: credited,
          reference: r.returnNumber,
          description: 'مرتجع مبيعات — رصيد',
        ),
      );
      entries.add(
        CustomerStatementEntry(
          id: '${r.id}::cancel',
          type: StatementEntryType.sale,
          date: r.cancelledAt ?? _returnInstant(r),
          debit: credited,
          credit: 0,
          reference: r.returnNumber,
          description: 'إلغاء مرتجع مبيعات',
        ),
      );
    }
  }

  return entries;
}

/// Converts payments into statement entries.
List<CustomerStatementEntry> _buildPaymentEntries(
  List<CustomerPaymentModel> payments,
) {
  return payments
      .map(
        (CustomerPaymentModel payment) => CustomerStatementEntry(
          id: payment.id,
          type: StatementEntryType.payment,
          date: payment.createdAt,
          debit: 0,
          credit: payment.amount,
          reference: payment.reference,
          description: 'دفعة — ${_methodLabel(payment.method)}',
        ),
      )
      .toList(growable: false);
}

/// Converts manual adjustments into statement entries.
List<CustomerStatementEntry> _buildAdjustmentEntries(
  List<CustomerAdjustmentModel> adjustments,
) {
  return adjustments.map((CustomerAdjustmentModel adjustment) {
    final bool isIncrease = adjustment.amount > 0;
    final double magnitude =
        isIncrease ? adjustment.amount : -adjustment.amount;

    return CustomerStatementEntry(
      id: adjustment.id,
      type: StatementEntryType.adjustment,
      date: adjustment.createdAt,
      debit: isIncrease ? magnitude : 0,
      credit: isIncrease ? 0 : magnitude,
      reference: null,
      description: _reasonLabel(adjustment.reason),
      notes: adjustment.notes,
    );
  }).toList(growable: false);
}

/// Newest first, with a deterministic tie-break so two movements that share a
/// timestamp never swap places between rebuilds (List.sort is not stable).
int _newestFirst(CustomerStatementEntry a, CustomerStatementEntry b) {
  final int byDate = b.date.compareTo(a.date);
  if (byDate != 0) return byDate;
  return b.id.compareTo(a.id);
}

/// Keeps only entries inside the `[fromDate, toDate]` window (inclusive).
List<CustomerStatementEntry> _filterEntriesByWindow(
  List<CustomerStatementEntry> entries,
  DateTime? fromDate,
  DateTime? toDate,
) {
  if (fromDate == null && toDate == null) {
    return entries;
  }
  final DateTime? fromUtc = fromDate?.toUtc();
  final DateTime? toUtc = toDate?.toUtc();
  return entries.where((CustomerStatementEntry entry) {
    if (fromUtc != null && entry.date.isBefore(fromUtc)) {
      return false;
    }
    if (toUtc != null && entry.date.isAfter(toUtc)) {
      return false;
    }
    return true;
  }).toList(growable: false);
}

/// Localised label for [CustomerPayment.method].
String _methodLabel(String method) {
  switch (method) {
    case PaymentMethod.cash:
      return 'نقدي';
    case PaymentMethod.card:
      return 'بطاقة';
    case PaymentMethod.transfer:
      return 'تحويل';
    default:
      return method;
  }
}

/// Localised label for [CustomerAdjustment.reason].
String _reasonLabel(String reason) {
  switch (reason) {
    case AdjustmentReason.openingBalance:
      return 'رصيد افتتاحي';
    case AdjustmentReason.correction:
      return 'تصحيح رصيد';
    case AdjustmentReason.discount:
      return 'خصم على العميل';
    case AdjustmentReason.penalty:
      return 'غرامة';
    case AdjustmentReason.other:
      return 'تعديل يدوي';
    default:
      return 'تعديل يدوي';
  }
}

// ============================================================================
// Customer error mapping
// ============================================================================

CustomerException _mapCustomerInvalidResponse(
  FormatException error,
  StackTrace stackTrace, {
  required String operation,
}) {
  AppLogger.error(
    'Customer invalid response during "$operation" (FormatException).',
    error,
    stackTrace,
  );
  return CustomerException(
    type: CustomerFailureType.invalidResponse,
    cause: error,
    stackTrace: stackTrace,
  );
}

CustomerException _mapCustomerPostgrest(
  supabase.PostgrestException error,
  StackTrace stackTrace, {
  required String operation,
}) {
  final CustomerFailureType type = _classifyCustomerPostgrest(error);

  AppLogger.warning(
    'Customer PostgREST error during "$operation" mapped to ${type.name} '
    '(code: ${error.code ?? 'n/a'}).',
  );

  return CustomerException(
    type: type,
    cause: error,
    stackTrace: stackTrace,
  );
}

CustomerException _mapCustomerAuth(
  supabase.AuthException error,
  StackTrace stackTrace, {
  required String operation,
}) {
  AppLogger.warning(
    'Customer auth error during "$operation" mapped to unauthorized '
    '(code: ${error.code ?? 'n/a'}).',
  );
  return CustomerException(
    type: CustomerFailureType.unauthorized,
    cause: error,
    stackTrace: stackTrace,
  );
}

CustomerException _mapCustomerUnknown(
  Object error,
  StackTrace stackTrace, {
  required String operation,
}) {
  final CustomerFailureType type = looksLikeNetworkFailure(error)
      ? CustomerFailureType.network
      : CustomerFailureType.unknown;

  AppLogger.error(
    'Unhandled customer error during "$operation" '
    '(runtimeType: ${error.runtimeType}, mapped: ${type.name}).',
    error,
    stackTrace,
  );

  return CustomerException(
    type: type,
    cause: error,
    stackTrace: stackTrace,
  );
}

CustomerFailureType _classifyCustomerPostgrest(
  supabase.PostgrestException error,
) {
  final String code = (error.code ?? '').toUpperCase();
  final String message = error.message.toLowerCase();
  final String full = error.toString().toLowerCase();

  if (message.contains('shift_required') || full.contains('shift_required')) {
    return CustomerFailureType.shiftRequired;
  }

  if (code == '23505') {
    if (full.contains('uniq_customers_company_code')) {
      return CustomerFailureType.codeConflict;
    }
    if (full.contains('uniq_customers_company_phone')) {
      return CustomerFailureType.phoneConflict;
    }
    return CustomerFailureType.nameConflict;
  }

  if (code == '23503') {
    if (message.contains('not found') ||
        (full.contains('customer') && message.contains('not found'))) {
      return CustomerFailureType.notFound;
    }
    return CustomerFailureType.inUse;
  }

  if (code == '23514') {
    if (full.contains('customer_payments_amount_positive') ||
        full.contains('customer_balance_adjustments_amount_non_zero')) {
      return CustomerFailureType.invalidAmount;
    }
    if (message.contains('negative') ||
        full.contains('make customer balance negative')) {
      return CustomerFailureType.insufficientBalance;
    }
    return CustomerFailureType.invalidResponse;
  }

  if (code == 'PGRST116') {
    return CustomerFailureType.notFound;
  }

  if (code.startsWith('42501') || code.startsWith('28')) {
    return CustomerFailureType.unauthorized;
  }

  if (code.startsWith('42')) {
    return CustomerFailureType.invalidResponse;
  }

  if (message.contains('permission denied') ||
      message.contains('row level security') ||
      message.contains('jwt')) {
    return CustomerFailureType.unauthorized;
  }

  if (full.contains('uniq_customers_company_code')) {
    return CustomerFailureType.codeConflict;
  }
  if (full.contains('uniq_customers_company_phone')) {
    return CustomerFailureType.phoneConflict;
  }
  if (full.contains('customers_company_name_unique')) {
    return CustomerFailureType.nameConflict;
  }

  if (message.contains('duplicate key') ||
      message.contains('unique constraint')) {
    return CustomerFailureType.nameConflict;
  }

  if (message.contains('foreign key') ||
      message.contains('violates foreign key')) {
    return CustomerFailureType.inUse;
  }

  // The database answered but could not finish: a statement timeout (57014), a
  // connection-pool timeout (PGRST003), a dropped connection (08xxx), or a
  // proxy returning 502/503/504. Retryable, and not the shop's internet.
  if (code == '57014' ||
      code == 'PGRST003' ||
      code.startsWith('08') ||
      code.startsWith('53300') ||
      code.startsWith('53400') ||
      code == '502' ||
      code == '503' ||
      code == '504') {
    return CustomerFailureType.serverBusy;
  }

  if (message.contains('statement timeout') ||
      message.contains('canceling statement') ||
      message.contains('connection pool') ||
      message.contains('timed out') ||
      message.contains('timeout')) {
    return CustomerFailureType.serverBusy;
  }

  if (messageLooksLikeNetwork(message)) {
    return CustomerFailureType.network;
  }

  return CustomerFailureType.unknown;
}

/// Runs [attempt], and once more after a short pause when the failure is one a
/// second attempt can survive: the database was busy, or the socket dropped.
Future<T> _withTransientRetry<T>({
  required String operation,
  required Future<T> Function() attempt,
}) async {
  try {
    return await attempt();
  } on CustomerException catch (error) {
    if (!_isTransientCustomerFailure(error.type)) rethrow;
    AppLogger.warning(
      'Transient customer failure during "$operation" '
      '(${error.type.name}); trying once more.',
    );
    await Future<void>.delayed(const Duration(milliseconds: 600));
    return attempt();
  }
}

bool _isTransientCustomerFailure(CustomerFailureType type) =>
    type == CustomerFailureType.serverBusy ||
    type == CustomerFailureType.network;
