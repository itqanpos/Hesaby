// lib/features/purchases/domain/entities/purchase_return.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

/// كيفاش رجعت قيمة المرتجع للمورد.
abstract final class PurchaseRefundMethod {
  const PurchaseRefundMethod._();

  /// خصم من المبلغ المستحق للمورد. مفيش أي حركة كاش.
  static const String credit = 'credit';

  /// فلوس رجعت لنا نقدًا. محتاجة وردية مفتوحة.
  static const String cash = 'cash';

  /// فلوس رجعت لنا على البطاقة. محتاجة وردية مفتوحة.
  static const String card = 'card';

  static const List<String> values = <String>[credit, cash, card];

  static String label(String method) => switch (method) {
        cash => 'استرداد نقدي',
        card => 'استرداد على البطاقة',
        _ => 'خصم من مستحق المورد',
      };

  /// الطريقتين اللي بتحرّكوا الخزنة، واللي محتاجين وردية مفتوحة.
  static bool movesCash(String method) =>
      method == cash || method == card;
}

/// رأس مرتجع شراء.
@immutable
class PurchaseReturn extends Equatable {
  const PurchaseReturn({
    required this.id,
    required this.companyId,
    required this.branchId,
    required this.supplierId,
    required this.returnNumber,
    required this.returnDate,
    required this.refundMethod,
    required this.subtotal,
    required this.total,
    required this.status,
    required this.createdAt,
    this.purchaseId,
    this.notes,
  });

  final String id;
  final String companyId;
  final String branchId;
  final String supplierId;

  /// الفاتورة الأصلية. المرتجع بيتسجّل عليها، وممكن يكون مستقل.
  final String? purchaseId;

  /// رقم المرتجع (`PRET-2026-0001`).
  final String returnNumber;

  final DateTime returnDate;

  /// واحد من [PurchaseRefundMethod].
  final String refundMethod;

  final double subtotal;
  final double total;

  /// `confirmed` أو `cancelled`.
  final String status;

  final String? notes;
  final DateTime createdAt;

  bool get isConfirmed => status == 'confirmed';

  bool get movesCash => PurchaseRefundMethod.movesCash(refundMethod);

  String get refundLabel => PurchaseRefundMethod.label(refundMethod);

  @override
  List<Object?> get props => <Object?>[
        id,
        companyId,
        branchId,
        supplierId,
        purchaseId,
        returnNumber,
        returnDate,
        refundMethod,
        subtotal,
        total,
        status,
        notes,
        createdAt,
      ];
}

/// بند مرتجع جاهز للإرسال إلى `create_purchase_return`.
@immutable
class PurchaseReturnDraft extends Equatable {
  const PurchaseReturnDraft({
    required this.purchaseItemId,
    required this.productId,
    required this.unitId,
    required this.quantity,
    this.notes,
  });

  /// بند الفاتورة الأصلية. التكلفة والتحقق من الكمية بييجوا منه.
  final String purchaseItemId;

  final String productId;
  final String unitId;
  final double quantity;
  final String? notes;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'purchase_item_id': purchaseItemId,
        'product_id': productId,
        'unit_id': unitId,
        'quantity': quantity,
        if (notes != null && notes!.trim().isNotEmpty) 'notes': notes!.trim(),
      };

  @override
  List<Object?> get props =>
      <Object?>[purchaseItemId, productId, unitId, quantity, notes];
}
