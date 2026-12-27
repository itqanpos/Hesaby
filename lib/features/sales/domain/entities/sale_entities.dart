// lib/features/sales/domain/entities/sale_entities.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/money/money.dart';

// ============================================================================
// Status constants
// ============================================================================

abstract final class SaleStatus {
  static const String draft = 'draft';
  static const String confirmed = 'confirmed';
  static const String cancelled = 'cancelled';

  static const List<String> all = <String>[draft, confirmed, cancelled];
}

abstract final class PaymentStatus {
  static const String unpaid = 'unpaid';
  static const String partial = 'partial';
  static const String paid = 'paid';

  static const List<String> all = <String>[unpaid, partial, paid];
}

// ============================================================================
// Customer
// ============================================================================

@immutable
class Customer extends Equatable {
  const Customer({
    required this.id,
    required this.companyId,
    required this.name,
    required this.balance,
    required this.isActive,
    required this.createdAt,
    required this.updatedAt,
    this.code,
    this.phone,
    this.email,
    this.address,
    this.notes,
    this.latitude,
    this.longitude,
    this.creditLimit,
  });

  final String id;
  final String companyId;
  final String name;
  final String? code;
  final String? phone;
  final String? email;
  final String? address;
  final String? notes;
  final double? latitude;
  final double? longitude;
  final double balance;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// حد الائتمان بالجنيه. `null` = مفيش حد — مش صفر.
  final double? creditLimit;

  /// العميل عنده حد ائتمان محدد.
  bool get hasCreditLimit => creditLimit != null && creditLimit! > 0;

  /// الرصيد عدّى الحد فعلًا.
  bool get isOverCreditLimit => hasCreditLimit && balance > creditLimit!;

  /// قرّب من الحد (٨٠٪ أو أكتر) ولسه ما عدّاهوش.
  bool get isNearCreditLimit =>
      hasCreditLimit && !isOverCreditLimit && balance >= creditLimit! * 0.8;

  /// المتبقي من الحد — بيبقى سالب لو عدّاه.
  double? get creditRemaining =>
      hasCreditLimit ? creditLimit! - balance : null;

  bool get hasCode => code != null && code!.trim().isNotEmpty;
  bool get hasPhone => phone != null && phone!.trim().isNotEmpty;
  bool get hasEmail => email != null && email!.trim().isNotEmpty;
  bool get hasAddress => address != null && address!.trim().isNotEmpty;
  bool get hasNotes => notes != null && notes!.trim().isNotEmpty;

  /// العميل متسجل له موقع فعلاً. مهم نفرّق بين «مفيش موقع» و«(0,0)»:
  /// عميل من غير موقع لازم يفضل null، مايتحولش لصفر.
  bool get hasLocation => latitude != null && longitude != null;
  bool get hasContactInfo => hasPhone || hasEmail;
  bool get hasOutstandingBalance => balance > 0;
  bool get isDebtor => balance > 0;
  bool get isSettled => balance <= 0;

  Customer copyWith({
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
    double? balance,
    bool? isActive,
    DateTime? updatedAt,
    double? latitude,
    double? longitude,
    bool clearLocation = false,
  }) {
    return Customer(
      id: id,
      companyId: companyId,
      name: name ?? this.name,
      code: clearCode ? null : (code ?? this.code),
      phone: clearPhone ? null : (phone ?? this.phone),
      email: clearEmail ? null : (email ?? this.email),
      address: clearAddress ? null : (address ?? this.address),
      notes: clearNotes ? null : (notes ?? this.notes),
      latitude: clearLocation ? null : (latitude ?? this.latitude),
      longitude: clearLocation ? null : (longitude ?? this.longitude),
      balance: balance ?? this.balance,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  List<Object?> get props => <Object?>[
        id,
        companyId,
        name,
        code,
        phone,
        email,
        address,
        notes,
        latitude,
        longitude,
        balance,
        isActive,
        createdAt,
        updatedAt,
      ];

  @override
  String toString() =>
      'Customer(id: $id, companyId: $companyId, name: $name, code: $code, '
      'balance: $balance, isActive: $isActive)';
}

// ============================================================================
// Sale
// ============================================================================

@immutable
class Sale extends Equatable {
  const Sale({
    required this.id,
    required this.companyId,
    required this.branchId,
    required this.saleDate,
    required this.status,
    required this.subtotal,
    required this.discount,
    required this.taxAmount,
    required this.total,
    required this.paidAmount,
    required this.paymentStatus,
    required this.createdAt,
    required this.updatedAt,
    this.customerId,
    this.invoiceNumber,
    this.notes,
    this.createdBy,
    this.confirmedAt,
    this.cancelledAt,
    this.cancelledBy,
    this.previousBalance,
    this.totalRequired,
    this.paidAtSale,
    this.newBalance,
    this.balanceSnapshotAt,
  });

  /// The balance figures frozen on the invoice when it was confirmed. Null when
  /// the invoice has no snapshot; the screen and the receipt then say the
  /// figures are unavailable instead of computing them again, because a printed
  /// invoice must keep showing the same numbers months later.
  final double? previousBalance;
  final double? totalRequired;
  final double? paidAtSale;
  final double? newBalance;
  final DateTime? balanceSnapshotAt;

  bool get hasBalanceSnapshot => balanceSnapshotAt != null;

  final String id;
  final String companyId;
  final String branchId;
  final String? customerId;
  final String? invoiceNumber;
  final DateTime saleDate;
  final String status;
  final double subtotal;
  final double discount;
  final double taxAmount;
  final double total;
  final double paidAmount;
  final String paymentStatus;
  final String? notes;
  final String? createdBy;
  final DateTime? confirmedAt;
  final DateTime? cancelledAt;

  /// The auth user who cancelled the invoice, stamped by the database from
  /// `auth.uid()` when the status moved to cancelled. Null on an invoice
  /// cancelled from SQL or by a session that was not signed in.
  final String? cancelledBy;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isDraft => status == SaleStatus.draft;
  bool get isConfirmed => status == SaleStatus.confirmed;
  bool get isCancelled => status == SaleStatus.cancelled;
  bool get canEdit => isDraft;
  bool get canTransition => isDraft || isConfirmed;

  bool get hasCustomer => customerId != null;
  bool get hasInvoiceNumber =>
      invoiceNumber != null && invoiceNumber!.trim().isNotEmpty;
  bool get hasNotes => notes != null && notes!.trim().isNotEmpty;
  bool get wasConfirmed => confirmedAt != null;
  bool get wasCancelled => cancelledAt != null;

  bool get isUnpaid => paymentStatus == PaymentStatus.unpaid;
  bool get isPartiallyPaid => paymentStatus == PaymentStatus.partial;
  bool get isFullyPaid => paymentStatus == PaymentStatus.paid;

  /// Amount still owed, computed exactly and never negative.
  double get amountDue =>
      (Money.fromDouble(total) - Money.fromDouble(paidAmount))
          .nonNegative
          .toDouble();

  double get netAfterDiscount =>
      (Money.fromDouble(subtotal) - Money.fromDouble(discount)).toDouble();

  @override
  List<Object?> get props => <Object?>[
        id,
        companyId,
        branchId,
        customerId,
        invoiceNumber,
        saleDate,
        status,
        subtotal,
        discount,
        taxAmount,
        total,
        paidAmount,
        paymentStatus,
        notes,
        createdBy,
        confirmedAt,
        cancelledAt,
        cancelledBy,
        createdAt,
        updatedAt,
      ];

  @override
  String toString() =>
      'Sale(id: $id, customerId: $customerId, status: $status, '
      'total: $total, paidAmount: $paidAmount)';
}

// ============================================================================
// Sale item
// ============================================================================

@immutable
class SaleItem extends Equatable {
  const SaleItem({
    required this.id,
    required this.companyId,
    required this.saleId,
    required this.productId,
    required this.unitId,
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
    required this.createdAt,
    required this.updatedAt,
    this.notes,
    this.productName,
    this.components = const <SaleItemComponent>[],
  });

  final String id;
  final String companyId;
  final String saleId;
  final String productId;

  /// اسم الصنف وقت البيع (snapshot من `sale_items.product_name`).
  ///
  /// الإيصالات والتقارير بتقرا الاسم من هنا مش من قائمة المنتجات الحالية:
  /// منتج اتغيّر اسمه أو اتحذف بعد كده مش المفروض يغيّر مستند اتعمل خلاص.
  final String? productName;
  final String unitId;
  final double quantity;
  final double unitPrice;
  final double lineTotal;
  final String? notes;

  /// مكوّنات الكرتونة المشكّلة المتجمّدة على السطر — فاضية لأي صنف عادي.
  final List<SaleItemComponent> components;

  bool get isMixedCarton => components.isNotEmpty;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get hasNotes => notes != null && notes!.trim().isNotEmpty;
  double get value => lineTotal;

  @override
  List<Object?> get props => <Object?>[
        id,
        companyId,
        saleId,
        productId,
        unitId,
        quantity,
        unitPrice,
        lineTotal,
        notes,
        productName,
        createdAt,
        updatedAt,
      ];

  @override
  String toString() =>
      'SaleItem(id: $id, saleId: $saleId, productId: $productId, '
      'quantity: $quantity, unitPrice: $unitPrice, lineTotal: $lineTotal)';
}

// ============================================================================
// Sale item draft
// ============================================================================

/// مكوّن متجمّد على سطر فاتورة «كرتونة مشكّلة» — مقروء من `sale_item_components`.
@immutable
class SaleItemComponent extends Equatable {
  const SaleItemComponent({
    required this.productId,
    required this.unitId,
    required this.quantity,
    this.unitPrice = 0,
    this.unitCost = 0,
  });

  final String productId;
  final String unitId;
  final double quantity;
  final double unitPrice;
  final double unitCost;

  @override
  List<Object?> get props => <Object?>[productId, unitId, quantity, unitPrice, unitCost];
}

/// مكوّن واحد داخل «كرتونة مشكّلة» على سطر الفاتورة.
@immutable
class SaleItemComponentDraft extends Equatable {
  const SaleItemComponentDraft({
    required this.productId,
    required this.unitId,
    required this.quantity,
    this.unitPrice = 0,
  });

  final String productId;
  final String unitId;
  final double quantity;

  /// سعر الوحدة وقت البيع — للتقارير بس، الحساب بيتجمّد في القاعدة.
  final double unitPrice;

  @override
  List<Object?> get props => <Object?>[productId, unitId, quantity, unitPrice];
}

@immutable
class SaleItemDraft extends Equatable {
  const SaleItemDraft({
    required this.productId,
    required this.unitId,
    required this.quantity,
    required this.unitPrice,
    this.notes,
    this.components = const <SaleItemComponentDraft>[],
  });

  final String productId;
  final String unitId;
  final double quantity;
  final double unitPrice;
  final String? notes;

  /// مكوّنات الكرتونة المشكّلة — فاضية لأي صنف عادي.
  final List<SaleItemComponentDraft> components;

  bool get isMixedCarton => components.isNotEmpty;

  @override
  List<Object?> get props =>
      <Object?>[productId, unitId, quantity, unitPrice, notes, components];

  @override
  String toString() =>
      'SaleItemDraft(productId: $productId, unitId: $unitId, '
      'quantity: $quantity, unitPrice: $unitPrice)';
}
