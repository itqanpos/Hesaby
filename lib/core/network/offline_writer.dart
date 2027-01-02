// lib/core/network/offline_writer.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../features/cash/presentation/providers/cash_providers.dart';
import '../../features/companies/presentation/providers/company_context_provider.dart';
import '../../features/sales/domain/sale_return_payload.dart';
import '../utils/logger.dart';
import 'operation_queue.dart';
import 'operation_queue_providers.dart';
import 'pending_operation.dart';

/// Small helper for enqueueing write operations onto the offline queue.
///
/// **Design contract:**
///
/// Each helper takes the same input as the corresponding online write
/// path, generates a client UUID, builds a JSON-safe payload, and pushes
/// it onto the queue. The RPC functions on the server side use that UUID
/// for idempotency, so re-sending after a network timeout cannot create a
/// duplicate.
///
/// Callers are responsible for deciding **when** to queue (typically when
/// the device is offline or when a direct send failed with a network
/// error). These helpers never touch the network.
///
/// **Return value:** the generated client UUID, or `null` if the write
/// could not be queued (e.g. no company selected, queue not ready).
/// العملية ما اتسجلتش على الجهاز، والسبب مفهوم للمستخدم.
///
/// `null` الصامت كان بيخلي الديالوج يقول «تعذّر إتمام البيعة» من غير سبب،
/// والمستخدم يعيد المحاولة بلا فايدة. الحالة الأشهر: مفيش سياق شركة على
/// الجهاز (التطبيق ما اشتغلش أونلاين مرة بعد التحديث).
class OfflineWriteException implements Exception {
  const OfflineWriteException(this.reason);

  final String reason;

  @override
  String toString() => 'OfflineWriteException: $reason';
}

abstract final class OfflineWriter {
  static const Uuid _uuid = Uuid();

  /// Generates a fresh client UUID.
  static String newClientUuid() => _uuid.v4();

  // ---------------------------------------------------------------------------
  // Sale
  // ---------------------------------------------------------------------------

  /// Queues a sale.
  ///
  /// [items] must contain JSON-safe maps with the keys expected by the
  /// `create_offline_sale` RPC:
  ///
  /// ```dart
  /// {
  ///   'product_id':    '<uuid>',
  ///   'unit_id':       '<uuid>',
  ///   'quantity':      2,
  ///   'base_quantity': 24,   // بالوحدة الأساسية (قطعة)
  ///   'unit_price':    100.0,
  ///   'notes':         null,
  /// }
  /// ```
  ///
  /// `base_quantity` هي الكمية بالوحدة الأساسية (كمية السطر × معامل
  /// التحويل). السيرفر بيحسب الإجمالي من `quantity` و`unit_price` زي ما هو؛
  /// الحقل ده بيستخدمه **حارس المتاح** على الجهاز: المتاح = رصيد الجهاز
  /// ناقص الكميات اللي في الطابور، والرصيد بالوحدة الأساسية.
  /// الوردية اللي الفلوس دي بتتحرك فيها، لو الحركة نقدية والوردية معروفة.
  ///
  /// من غيرها الحارس على السيرفر بيختم الحركة بوردية **وقت المزامنة**، أو
  /// بيرفض العملية (`shift_required`) فتفضل عالقة في الطابور. الحركة
  /// بالبطاقة/البنك مش على الدرج، فمش بتبعت وردية.
  static Future<String?> _cashShiftId(
    WidgetRef ref,
    String? method, {
    required DateTime at,
  }) async {
    if (method != 'cash') return null;
    // الوردية الحية، وبعدها اللقطة المحلية لو التطبيق اتفتح وهو أوفلاين.
    return resolveCashShiftId(ref, at: at);
  }

  static Future<String?> enqueueSale({
    required WidgetRef ref,
    required String branchId,
    String? customerId,
    required DateTime saleDate,
    required List<Map<String, Object?>> items,
    double discount = 0,
    double taxAmount = 0,
    double paidAmount = 0,
    String? paymentMethod,
    String? notes,
    String? clientUuid,
    /// أرجل الدفع كاملة: `[{amount, payment_method, shift_id?}]`.
    ///
    /// لما تكون موجودة، الـreplay بيبعت `p_payload->'payments'` للـRPC
    /// (اللي بيلف عليها ويكتب كل رجل لوحدها). لما تكون فاضية، المفتاح
    /// بيتشال خالص والـRPC بيرجع لـ`payment_method` + `paid_amount` — وده
    /// اللي بيخلي العمليات القديمة اللي في الطابور بشكلها القديم تتنفّذ صح.
    List<Map<String, Object?>> payments = const <Map<String, Object?>>[],
  }) async {
    return _enqueue(
      ref: ref,
      type: PendingOperationType.sale,
      clientUuid: clientUuid,
      payload: <String, Object?>{
        'branch_id': branchId,
        'customer_id': customerId,
        'sale_date': saleDate.toUtc().toIso8601String(),
        'items': items,
        'discount': discount,
        'tax_amount': taxAmount,
        'paid_amount': paidAmount,
        'payment_method': paymentMethod,
        'notes': notes,
        if (payments.isNotEmpty) 'payments': payments,
      },
      // البيعة أهم عملية في التطبيق: فشل حفظها لازم يوصل للشاشة.
      failLoudly: true,
    );
  }

  // ---------------------------------------------------------------------------
  // Customer payment
  // ---------------------------------------------------------------------------

  /// Queues a standalone customer payment.
  static Future<String?> enqueueCustomerPayment({
    required WidgetRef ref,
    required String customerId,
    required double amount,
    required String method,
    String? reference,
    String? notes,
    String? clientUuid,
  }) async {
    return _enqueue(
      ref: ref,
      type: PendingOperationType.customerPayment,
      clientUuid: clientUuid,
      payload: <String, Object?>{
        'customer_id': customerId,
        'amount': amount,
        'method': method,
        'reference': reference,
        'notes': notes,
        if (await _cashShiftId(ref, method, at: DateTime.now())
            case final String shiftId)
          'shift_id': shiftId,
      },
    );
  }

  /// مرتجع بيع على الجهاز. الحمولة هي نفس حقول
  /// `create_sale_return_draft` الحيّة + `client_uuid` (من الطابور).
  static Future<String?> enqueueSaleReturnFromRef(
    Ref ref, {
    required String branchId,
    required String? saleId,
    String? customerId,
    required DateTime returnDate,
    required List<Map<String, Object?>> items,
    String refundMethod = 'credit_note',
    String? notes,
    String? clientUuid,
  }) async {
    final String? companyId =
        ref.read(companyContextProvider).currentCompany?.id;
    if (companyId == null) return null;

    final OperationQueue queue;
    try {
      queue = await ref.read(operationQueueProvider.future);
    } on Object catch (error, stackTrace) {
      AppLogger.error(
        'OfflineWriter: failed to resolve the operation queue.',
        error,
        stackTrace,
      );
      return null;
    }

    final String uuid = clientUuid ?? newClientUuid();
    try {
      await queue.enqueue(
        PendingOperation(
          clientUuid: uuid,
          type: PendingOperationType.saleReturn,
          companyId: companyId,
          payload: saleReturnPayload(
            branchId: branchId,
            saleId: saleId,
            customerId: customerId,
            returnDate: returnDate,
            items: items,
            refundMethod: refundMethod,
            notes: notes,
          ),
          createdAt: DateTime.now(),
        ),
      );
      return uuid;
    } on Object catch (error, stackTrace) {
      AppLogger.error(
        'OfflineWriter: enqueue sale return failed.',
        error,
        stackTrace,
      );
      return null;
    }
  }

  /// عميل جديد اتسجل على الجهاز. بيرجع معرّفه (نفس `clientUuid`) اللي
  /// الطابور هيبعته للسيرفر — والبيعة اللي بتتبعه بتشاور عليه على طول.
  static Future<String?> enqueueCustomer({
    required WidgetRef ref,
    required String name,
    String? code,
    String? phone,
    String? email,
    String? address,
    String? notes,
    double? creditLimit,
    String? clientUuid,
  }) async {
    return _enqueue(
      ref: ref,
      type: PendingOperationType.customer,
      clientUuid: clientUuid,
      payload: <String, Object?>{
        'name': name,
        'code': code,
        'phone': phone,
        'email': email,
        'address': address,
        'notes': notes,
        'credit_limit': creditLimit,
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Supplier payment
  // ---------------------------------------------------------------------------

  /// Queues a supplier payment.
  static Future<String?> enqueueSupplierPayment({
    required WidgetRef ref,
    required String supplierId,
    required double amount,
    required String method,
    String? reference,
    String? notes,
    String? clientUuid,
  }) async {
    return _enqueue(
      ref: ref,
      type: PendingOperationType.supplierPayment,
      clientUuid: clientUuid,
      payload: <String, Object?>{
        'supplier_id': supplierId,
        'amount': amount,
        'method': method,
        'reference': reference,
        'notes': notes,
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Expense
  // ---------------------------------------------------------------------------

  /// Queues an expense.
  static Future<String?> enqueueExpense({
    required WidgetRef ref,
    required String branchId,
    required String categoryId,
    required double amount,
    required DateTime expenseDate,
    required String paymentMethod,
    /// وصف المصروف. `expenses.description` عمود NOT NULL في القاعدة، والـRPC
    /// بياخده من هنا ولو مش موجود بيرجع لـ[notes] — من غير الحقل ده كل مصروف
    /// أوفلاين كان بيتزامن ويفشل بـ`null value in column "description"`.
    String? description,
    String? notes,
    String? clientUuid,
  }) async {
    return _enqueue(
      ref: ref,
      type: PendingOperationType.expense,
      clientUuid: clientUuid,
      payload: <String, Object?>{
        'branch_id': branchId,
        'category_id': categoryId,
        'description': description,
        'amount': amount,
        'expense_date': expenseDate.toUtc().toIso8601String(),
        'payment_method': paymentMethod,
        'notes': notes,
        if (await _cashShiftId(ref, paymentMethod, at: expenseDate)
            case final String shiftId)
          'shift_id': shiftId,
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Internal
  // ---------------------------------------------------------------------------

  /// Shared enqueue logic. Resolves the current company, builds the
  /// [PendingOperation], and pushes it onto the queue.
  static Future<String?> _enqueue({
    required WidgetRef ref,
    required PendingOperationType type,
    required Map<String, Object?> payload,
    String? clientUuid,
    /// أي فشل في التسجيل بيطلع كاستثناء بدل `null` صامت.
    ///
    /// `null` معناها «اتسجلت ولا لأ؟ مش عارف». الشاشة لازم تفرّق: مفيش
    /// سياق شركة، الطابور لسه مش جاهز، ولا التخزين رفض الحفظ — كل واحد ليه
    /// رسالة مختلفة للكاشير.
    bool failLoudly = false,
  }) async {
    final String? companyId =
        ref.read(companyContextProvider).currentCompany?.id;
    if (companyId == null) {
      AppLogger.warning(
        'OfflineWriter: no company selected — cannot enqueue '
        '${type.name}.',
      );
      if (failLoudly) {
        throw const OfflineWriteException('no_company_context');
      }
      return null;
    }

    final OperationQueueRef queueRef = await _resolveQueue(ref);
    final OperationQueue? queue = queueRef.queue;
    if (queue == null) {
      AppLogger.warning(
        'OfflineWriter: queue not ready — cannot enqueue ${type.name}.',
      );
      if (failLoudly) {
        throw const OfflineWriteException('queue_not_ready');
      }
      return null;
    }

    final String uuid = clientUuid ?? newClientUuid();
    final PendingOperation operation = PendingOperation(
      clientUuid: uuid,
      type: type,
      companyId: companyId,
      payload: payload,
      createdAt: DateTime.now(),
    );

    try {
      await queue.enqueue(operation);
      AppLogger.info(
        'OfflineWriter: enqueued ${type.name} ($uuid).',
      );
      return uuid;
    } on OperationQueueStorageException {
      if (failLoudly) rethrow;
      AppLogger.error(
        'OfflineWriter: storage refused the ${type.name} — not saved.',
        const OperationQueueStorageException('storage refused'),
        StackTrace.current,
      );
      return null;
    } on Object catch (error, stackTrace) {
      AppLogger.error(
        'OfflineWriter: failed to enqueue ${type.name}.',
        error,
        stackTrace,
      );
      return null;
    }
  }

  /// Waits for the queue to be ready.
  ///
  /// The queue loads once at app start; if it is already available this
  /// returns synchronously without touching disk.
  /// نفس [enqueueCustomer] بس لـ[Ref] (من داخل مزوّد، مش من شاشة).
  ///
  /// `WidgetRef` و`Ref` نوعين مختلفين في Riverpod، ومزوّد العملاء محتاج
  /// يسجّل العميل أوفلاين بنفسه.
  static Future<String?> enqueueCustomerFromRef(
    Ref ref, {
    required String name,
    String? code,
    String? phone,
    String? email,
    String? address,
    String? notes,
    double? creditLimit,
    String? clientUuid,
  }) async {
    final String? companyId =
        ref.read(companyContextProvider).currentCompany?.id;
    if (companyId == null) return null;

    final OperationQueue queue;
    try {
      queue = await ref.read(operationQueueProvider.future);
    } on Object catch (error, stackTrace) {
      AppLogger.error(
        'OfflineWriter: failed to resolve the operation queue.',
        error,
        stackTrace,
      );
      return null;
    }

    final String uuid = clientUuid ?? newClientUuid();
    try {
      await queue.enqueue(
        PendingOperation(
          clientUuid: uuid,
          type: PendingOperationType.customer,
          companyId: companyId,
          payload: <String, Object?>{
            'name': name,
            'code': code,
            'phone': phone,
            'email': email,
            'address': address,
            'notes': notes,
            'credit_limit': creditLimit,
          },
          createdAt: DateTime.now(),
        ),
      );
      return uuid;
    } on Object catch (error, stackTrace) {
      AppLogger.error(
        'OfflineWriter: enqueue customer failed.',
        error,
        stackTrace,
      );
      return null;
    }
  }

  static Future<OperationQueueRef> _resolveQueue(WidgetRef ref) async {
    try {
      final OperationQueue queue =
          await ref.read(operationQueueProvider.future);
      return OperationQueueRef(queue);
    } on Object catch (error, stackTrace) {
      AppLogger.error(
        'OfflineWriter: failed to resolve the operation queue.',
        error,
        stackTrace,
      );
      return const OperationQueueRef(null);
    }
  }
}

/// Small wrapper around a possibly-null [OperationQueue] so that
/// [OfflineWriter._resolveQueue] can signal "queue not ready" without
/// throwing.
///
/// **Type-safe:** `queue` is `OperationQueue?`, not `dynamic` — so any
/// future rename or removal of a member on [OperationQueue] surfaces at
/// compile time.
class OperationQueueRef {
  const OperationQueueRef(this.queue);

  final OperationQueue? queue;
}
