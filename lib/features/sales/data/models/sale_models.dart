// lib/features/sales/data/models/sale_models.dart

import 'package:equatable/equatable.dart';

import '../../domain/entities/sale_entities.dart';
import 'package:hesabi/core/utils/optional_string.dart';

// ============================================================================
// CustomerModel
// ============================================================================

/// Data-layer representation of a row in `public.customers`.
class CustomerModel extends Equatable {
  const CustomerModel({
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

  factory CustomerModel.fromMap(Map<String, dynamic> map) {
    return CustomerModel(
      id: _requireString(map, 'id'),
      companyId: _requireString(map, 'company_id'),
      name: _requireString(map, 'name'),
      code: optionalString(map, 'code'),
      phone: optionalString(map, 'phone'),
      email: optionalString(map, 'email'),
      address: optionalString(map, 'address'),
      notes: optionalString(map, 'notes'),
      latitude: _optionalDouble(map, 'latitude'),
      longitude: _optionalDouble(map, 'longitude'),
      creditLimit: _optionalDouble(map, 'credit_limit'),
      balance: _optionalDouble(map, 'balance') ?? 0,
      isActive: _optionalBool(map, 'is_active') ?? true,
      createdAt: _requireTimestamp(map, 'created_at'),
      updatedAt: _requireTimestamp(map, 'updated_at'),
    );
  }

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
  final double? creditLimit;
  final double balance;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  Customer toEntity() => Customer(
        id: id,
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
        balance: balance,
        isActive: isActive,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );

  static String _requireString(Map<String, dynamic> map, String key) {
    final Object? value = map[key];
    if (value is String && value.isNotEmpty) {
      return value;
    }
    throw FormatException(
      'CustomerModel: missing or invalid required column "$key".',
    );
  }

  static double? _optionalDouble(Map<String, dynamic> map, String key) {
    final Object? value = map[key];
    if (value == null) {
      return null;
    }
    if (value is double) {
      return value;
    }
    if (value is int) {
      return value.toDouble();
    }
    if (value is num) {
      return value.toDouble();
    }
    if (value is String) {
      final String trimmed = value.trim();
      if (trimmed.isEmpty) {
        return null;
      }
      return double.tryParse(trimmed);
    }
    return null;
  }

  static bool? _optionalBool(Map<String, dynamic> map, String key) {
    final Object? value = map[key];
    if (value == null) {
      return null;
    }
    if (value is bool) {
      return value;
    }
    if (value is num) {
      return value != 0;
    }
    if (value is String) {
      final String lower = value.toLowerCase();
      if (lower == 'true' || lower == 't' || lower == '1') {
        return true;
      }
      if (lower == 'false' || lower == 'f' || lower == '0') {
        return false;
      }
    }
    return null;
  }

  static DateTime _requireTimestamp(Map<String, dynamic> map, String key) {
    final Object? value = map[key];
    if (value is DateTime) {
      return value.toUtc();
    }
    if (value is String && value.isNotEmpty) {
      final DateTime? parsed = DateTime.tryParse(value);
      if (parsed != null) {
        return parsed.toUtc();
      }
    }
    throw FormatException(
      'CustomerModel: missing or invalid timestamp column "$key".',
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
        balance,
        isActive,
        createdAt,
        updatedAt,
      ];

  @override
  String toString() =>
      'CustomerModel(id: $id, companyId: $companyId, name: $name, '
      'code: $code, balance: $balance)';
}

// ============================================================================
// SaleModel
// ============================================================================

/// Data-layer representation of a row in `public.sales`.
///
/// `sale_date` is a `timestamptz`; it is handled by the timestamp helper.
/// `customer_id` is optional: cash sales without a registered customer
/// leave it `null`.
class SaleModel extends Equatable {
  const SaleModel({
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

  factory SaleModel.fromMap(Map<String, dynamic> map) {
    return SaleModel(
      id: _requireString(map, 'id'),
      companyId: _requireString(map, 'company_id'),
      branchId: _requireString(map, 'branch_id'),
      customerId: optionalString(map, 'customer_id'),
      invoiceNumber: optionalString(map, 'invoice_number'),
      saleDate: _requireTimestamp(map, 'sale_date'),
      status: _requireString(map, 'status'),
      subtotal: _requireDouble(map, 'subtotal'),
      discount: _requireDouble(map, 'discount'),
      taxAmount: _requireDouble(map, 'tax_amount'),
      total: _requireDouble(map, 'total'),
      paidAmount: _requireDouble(map, 'paid_amount'),
      paymentStatus: _requireString(map, 'payment_status'),
      notes: optionalString(map, 'notes'),
      createdBy: optionalString(map, 'created_by'),
      confirmedAt: _optionalTimestamp(map, 'confirmed_at'),
      cancelledAt: _optionalTimestamp(map, 'cancelled_at'),
      cancelledBy: optionalString(map, 'cancelled_by'),
      createdAt: _requireTimestamp(map, 'created_at'),
      updatedAt: _requireTimestamp(map, 'updated_at'),
      previousBalance: _optionalDouble(map, 'previous_balance'),
      totalRequired: _optionalDouble(map, 'total_required'),
      paidAtSale: _optionalDouble(map, 'paid_at_sale'),
      newBalance: _optionalDouble(map, 'new_balance'),
      balanceSnapshotAt: _optionalTimestamp(map, 'balance_snapshot_at'),
    );
  }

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
  final String? cancelledBy;
  final DateTime createdAt;
  final DateTime updatedAt;
  final double? previousBalance;
  final double? totalRequired;
  final double? paidAtSale;
  final double? newBalance;
  final DateTime? balanceSnapshotAt;

  Sale toEntity() => Sale(
        id: id,
        companyId: companyId,
        branchId: branchId,
        customerId: customerId,
        invoiceNumber: invoiceNumber,
        saleDate: saleDate,
        status: status,
        subtotal: subtotal,
        discount: discount,
        taxAmount: taxAmount,
        total: total,
        paidAmount: paidAmount,
        paymentStatus: paymentStatus,
        notes: notes,
        createdBy: createdBy,
        confirmedAt: confirmedAt,
        cancelledAt: cancelledAt,
        cancelledBy: cancelledBy,
        createdAt: createdAt,
        updatedAt: updatedAt,
        previousBalance: previousBalance,
        totalRequired: totalRequired,
        paidAtSale: paidAtSale,
        newBalance: newBalance,
        balanceSnapshotAt: balanceSnapshotAt,
      );

  static String _requireString(Map<String, dynamic> map, String key) {
    final Object? value = map[key];
    if (value is String && value.isNotEmpty) {
      return value;
    }
    throw FormatException(
      'SaleModel: missing or invalid required column "$key".',
    );
  }

  /// Null when the column is absent (an invoice saved before the balance
  /// snapshot existed) or holds null, which is the signal that this invoice has
  /// no frozen balance.
  static double? _optionalDouble(Map<String, dynamic> map, String key) {
    final Object? value = map[key];
    if (value == null) {
      return null;
    }
    if (value is num) {
      return value.toDouble();
    }
    if (value is String) {
      final String trimmed = value.trim();
      if (trimmed.isEmpty) {
        return null;
      }
      return double.tryParse(trimmed);
    }
    return null;
  }

  static String? optionalString(Map<String, dynamic> map, String key) {
    final Object? value = map[key];
    if (value == null) {
      return null;
    }
    if (value is String) {
      final String trimmed = value.trim();
      return trimmed.isEmpty ? null : trimmed;
    }
    return value.toString();
  }

  static double _requireDouble(Map<String, dynamic> map, String key) {
    final Object? value = map[key];
    if (value is double) {
      return value;
    }
    if (value is int) {
      return value.toDouble();
    }
    if (value is num) {
      return value.toDouble();
    }
    if (value is String) {
      final String trimmed = value.trim();
      if (trimmed.isNotEmpty) {
        final double? parsed = double.tryParse(trimmed);
        if (parsed != null) {
          return parsed;
        }
      }
    }
    throw FormatException(
      'SaleModel: missing or invalid required column "$key".',
    );
  }

  static DateTime _requireTimestamp(Map<String, dynamic> map, String key) {
    final Object? value = map[key];
    if (value is DateTime) {
      return value.toUtc();
    }
    if (value is String && value.isNotEmpty) {
      final DateTime? parsed = DateTime.tryParse(value);
      if (parsed != null) {
        return parsed.toUtc();
      }
    }
    throw FormatException(
      'SaleModel: missing or invalid timestamp column "$key".',
    );
  }

  static DateTime? _optionalTimestamp(
    Map<String, dynamic> map,
    String key,
  ) {
    final Object? value = map[key];
    if (value == null) {
      return null;
    }
    if (value is DateTime) {
      return value.toUtc();
    }
    if (value is String && value.isNotEmpty) {
      final DateTime? parsed = DateTime.tryParse(value);
      if (parsed != null) {
        return parsed.toUtc();
      }
    }
    return null;
  }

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
      'SaleModel(id: $id, customerId: $customerId, status: $status, '
      'total: $total, paidAmount: $paidAmount)';
}

// ============================================================================
// SaleItemModel
// ============================================================================

/// Data-layer representation of a row in `public.sale_items`.
class SaleItemModel extends Equatable {
  const SaleItemModel({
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

  factory SaleItemModel.fromMap(Map<String, dynamic> map) {
    return SaleItemModel(
      id: _requireString(map, 'id'),
      companyId: _requireString(map, 'company_id'),
      saleId: _requireString(map, 'sale_id'),
      productId: _requireString(map, 'product_id'),
      unitId: _requireString(map, 'unit_id'),
      quantity: _requireDouble(map, 'quantity'),
      unitPrice: _requireDouble(map, 'unit_price'),
      lineTotal: _requireDouble(map, 'line_total'),
      notes: optionalString(map, 'notes'),
      productName: optionalString(map, 'product_name'),
      components: _componentsFromMap(map),
      createdAt: _requireTimestamp(map, 'created_at'),
      updatedAt: _requireTimestamp(map, 'updated_at'),
    );
  }

  final String id;
  final String companyId;
  final String saleId;
  final String productId;
  final String unitId;
  final double quantity;
  final double unitPrice;
  final double lineTotal;
  final String? notes;

  /// اسم الصنف المخزّن وقت البيع (`sale_items.product_name`).
  final String? productName;

  /// مكوّنات الكرتونة المشكّلة على السطر (فاضية لأي صنف عادي).
  final List<SaleItemComponent> components;
  final DateTime createdAt;
  final DateTime updatedAt;

  SaleItem toEntity() => SaleItem(
        id: id,
        companyId: companyId,
        saleId: saleId,
        productId: productId,
        unitId: unitId,
        quantity: quantity,
        unitPrice: unitPrice,
        lineTotal: lineTotal,
        notes: notes,
        productName: productName,
        components: components,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );

  /// مكوّنات الكرتونة لو الاستعلام جابها مع البند (`sale_item_components`).
  /// غيابها مش خطأ: قاعدة قديمة أو استعلام مش طالبها = بند عادي.
  static List<SaleItemComponent> _componentsFromMap(Map<String, dynamic> map) {
    final Object? raw = map['sale_item_components'];
    if (raw is! List) return const <SaleItemComponent>[];
    return <SaleItemComponent>[
      for (final Object? row in raw)
        if (row is Map)
          SaleItemComponent(
            productId: (row['component_product_id'] ?? '') as String,
            unitId: (row['unit_id'] ?? '') as String,
            quantity: _toDouble(row['quantity']),
            unitPrice: _toDouble(row['unit_price']),
            unitCost: _toDouble(row['unit_cost']),
          ),
    ];
  }

  static double _toDouble(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.trim()) ?? 0;
    return 0;
  }

  static String _requireString(Map<String, dynamic> map, String key) {
    final Object? value = map[key];
    if (value is String && value.isNotEmpty) {
      return value;
    }
    throw FormatException(
      'SaleItemModel: missing or invalid required column "$key".',
    );
  }

  static String? optionalString(Map<String, dynamic> map, String key) {
    final Object? value = map[key];
    if (value == null) {
      return null;
    }
    if (value is String) {
      final String trimmed = value.trim();
      return trimmed.isEmpty ? null : trimmed;
    }
    return value.toString();
  }

  static double _requireDouble(Map<String, dynamic> map, String key) {
    final Object? value = map[key];
    if (value is double) {
      return value;
    }
    if (value is int) {
      return value.toDouble();
    }
    if (value is num) {
      return value.toDouble();
    }
    if (value is String) {
      final String trimmed = value.trim();
      if (trimmed.isNotEmpty) {
        final double? parsed = double.tryParse(trimmed);
        if (parsed != null) {
          return parsed;
        }
      }
    }
    throw FormatException(
      'SaleItemModel: missing or invalid required column "$key".',
    );
  }

  static DateTime _requireTimestamp(Map<String, dynamic> map, String key) {
    final Object? value = map[key];
    if (value is DateTime) {
      return value.toUtc();
    }
    if (value is String && value.isNotEmpty) {
      final DateTime? parsed = DateTime.tryParse(value);
      if (parsed != null) {
        return parsed.toUtc();
      }
    }
    throw FormatException(
      'SaleItemModel: missing or invalid timestamp column "$key".',
    );
  }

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
        createdAt,
        updatedAt,
      ];

  @override
  String toString() =>
      'SaleItemModel(id: $id, saleId: $saleId, productId: $productId, '
      'lineTotal: $lineTotal)';
}
