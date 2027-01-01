// lib/features/sales/domain/pending_sale_row.dart
//
// البيعة اللي لسه على الجهاز، زي ما المبيعات بتعرضها.
//
// البيعة الأوفلاين بتتحفظ في طابور العمليات (client_uuid) وبتتزامن لوحدها.
// بس قايمة المبيعات بتقرا من السيرفر + كاش منه، فمفيش حاجة بتجيب صفوف
// الطابور: الكاشير يبيع والتطبيق أوفلاين، ومايلاقيش الفاتورة في «فواتير
// البيع» لحد ما النت يرجع. ده بيخليه يفتكر إن البيعة ضاعت ويعيدها.
//
// الملف ده بيحوّل عملية الطابور لصف عرض صغير (تاريخ، إجمالي، مدفوع، حالة).
// الرقم مش موجود: بيتولد على السيرفر وقت المزامنة، فالصف بيقول «لسه ما
// اتزامنتش» بدل ما يخترع رقم.

import 'package:flutter/foundation.dart';

import '../../../core/network/pending_operation.dart';

/// صف بيعة لسه على الجهاز.
@immutable
class PendingSaleRow {
  const PendingSaleRow({
    required this.clientUuid,
    required this.saleDate,
    required this.total,
    required this.paidAmount,
    required this.paymentStatus,
    required this.itemCount,
    required this.failed,
    this.customerId,
    this.lastError,
  });

  /// نفس المفتاح اللي السيرفر بيستخدمه ضد التكرار.
  final String clientUuid;

  final DateTime saleDate;
  final double total;
  final double paidAmount;

  /// unpaid / partial / paid — نفس قيم `sales.payment_status`.
  final String paymentStatus;

  /// عدد السطور (مش الكميات) — للعرض المختصر.
  final int itemCount;

  /// خلصت محاولاته وفشلت فشل حقيقي (مش شبكة): محتاج تدخل من «عمليات معلّقة».
  final bool failed;

  final String? customerId;
  final String? lastError;

  @override
  bool operator ==(Object other) =>
      other is PendingSaleRow &&
      other.clientUuid == clientUuid &&
      other.saleDate == saleDate &&
      other.total == total &&
      other.paidAmount == paidAmount &&
      other.paymentStatus == paymentStatus &&
      other.itemCount == itemCount &&
      other.failed == failed &&
      other.customerId == customerId &&
      other.lastError == lastError;

  @override
  int get hashCode => Object.hash(clientUuid, saleDate, total, paidAmount,
      paymentStatus, itemCount, failed, customerId, lastError);

  @override
  String toString() =>
      'PendingSaleRow($clientUuid, ${saleDate.toIso8601String()}, '
      'total: $total, paid: $paidAmount)';
}

/// صفوف البيع اللي لسه في الطابور للشركة دي، الأحدث الأول.
///
/// بتقرا نفس حقول الحمولة اللي `create_offline_sale` بيقراها، فالإجمالي هنا
/// هو اللي هيتسجل على السيرفر بالحرف: مجموع (كمية × سعر) − الخصم + الضريبة.
List<PendingSaleRow> pendingSaleRows(
  List<PendingOperation> operations, {
  required String companyId,
}) {
  final List<PendingSaleRow> rows = <PendingSaleRow>[];
  for (final PendingOperation op in operations) {
    if (op.type != PendingOperationType.sale) continue;
    if (op.companyId != companyId) continue;
    final PendingSaleRow? row = pendingSaleRowFrom(op);
    if (row != null) rows.add(row);
  }
  rows.sort((PendingSaleRow a, PendingSaleRow b) =>
      b.saleDate.compareTo(a.saleDate));
  return List<PendingSaleRow>.unmodifiable(rows);
}

/// عملية واحدة → صف. `null` لو الحمولة مش مفهومة (نسخة أقدم من الطابور).
PendingSaleRow? pendingSaleRowFrom(PendingOperation op) {
  if (op.type != PendingOperationType.sale) return null;

  final Map<String, Object?> payload = op.payload;
  final DateTime saleDate = _date(payload['sale_date']) ?? op.createdAt;
  final double discount = _num(payload['discount']);
  final double tax = _num(payload['tax_amount']);
  final double paid = _num(payload['paid_amount']);

  final Object? rawItems = payload['items'];
  double subtotal = 0;
  int itemCount = 0;
  if (rawItems is List) {
    for (final Object? raw in rawItems) {
      if (raw is! Map) continue;
      final double qty = _num(raw['quantity']);
      final double price = _num(raw['unit_price']);
      subtotal += qty * price;
      itemCount++;
    }
  }

  final double total = subtotal - discount + tax;
  final String paymentStatus = paid <= 0
      ? 'unpaid'
      : (paid >= total && total > 0 ? 'paid' : 'partial');

  final Object? customerId = payload['customer_id'];

  return PendingSaleRow(
    clientUuid: op.clientUuid,
    saleDate: saleDate,
    total: total,
    paidAmount: paid,
    paymentStatus: paymentStatus,
    itemCount: itemCount,
    failed: op.isFailed,
    customerId: (customerId is String && customerId.trim().isNotEmpty)
        ? customerId
        : null,
    lastError: op.lastError,
  );
}

double _num(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? 0;
  return 0;
}

DateTime? _date(Object? value) {
  if (value is String) return DateTime.tryParse(value)?.toLocal();
  return null;
}
