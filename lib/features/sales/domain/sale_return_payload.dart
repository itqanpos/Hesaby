// lib/features/sales/domain/sale_return_payload.dart
//
// حمولة مرتجع البيع اللي بتدخل الطابور وتتبعت لـ`create_offline_sale_return`.
//
// الحقول هي نفس حقول `create_sale_return_draft` الحيّة بالحرف (اتقريت من
// `pg_get_functiondef` على القاعدة)، و`client_uuid` بيتضاف من الطابور نفسه —
// مش هنا.
//
// `line_total` بيتحسب هنا (كمية × سعر) بدل ما يتساب للسيرفر: الدالة الحيّة
// بتقرا `line_total` من البند زي ما هو، فلو وصل فاضي أو ناقص يبقى المرتجع
// اتسجل بمبلغ غلط.

/// بند مرتجع في الحمولة.
Map<String, Object?> saleReturnItemPayload({
  String? saleItemId,
  required String productId,
  required String unitId,
  required double quantity,
  required double unitPrice,
  String? notes,
}) {
  final String? cleanSaleItem = _text(saleItemId);
  final String? cleanNotes = _text(notes);
  return <String, Object?>{
    if (cleanSaleItem != null) 'sale_item_id': cleanSaleItem,
    'product_id': productId,
    'unit_id': unitId,
    'quantity': quantity,
    'unit_price': unitPrice,
    'line_total': quantity * unitPrice,
    if (cleanNotes != null) 'notes': cleanNotes,
  };
}

/// حمولة المرتجع كاملة.
Map<String, Object?> saleReturnPayload({
  required String branchId,
  required String? saleId,
  String? customerId,
  required DateTime returnDate,
  required List<Map<String, Object?>> items,
  String refundMethod = 'credit_note',
  String? notes,
}) {
  final String? cleanSale = _text(saleId);
  final String? cleanCustomer = _text(customerId);
  final String? cleanNotes = _text(notes);
  return <String, Object?>{
    'branch_id': branchId,
    if (cleanSale != null) 'sale_id': cleanSale,
    if (cleanCustomer != null) 'customer_id': cleanCustomer,
    // تاريخ بس: عمود `sale_returns.return_date` نوعه date.
    'return_date': _dateOnly(returnDate),
    'refund_method':
        refundMethod.trim().isEmpty ? 'credit_note' : refundMethod.trim(),
    if (cleanNotes != null) 'notes': cleanNotes,
    'items': items,
  };
}

String _dateOnly(DateTime value) {
  final DateTime local = value.toLocal();
  final String month = local.month.toString().padLeft(2, '0');
  final String day = local.day.toString().padLeft(2, '0');
  return '${local.year}-$month-$day';
}

String? _text(String? value) {
  final String? clean = value?.trim();
  return (clean == null || clean.isEmpty) ? null : clean;
}
