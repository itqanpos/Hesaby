// lib/features/accounting/domain/entities/gl_account.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

/// What an account represents in the balance sheet or the income statement.
enum GlAccountKind { asset, liability, equity, revenue, expense }

/// The side that increases the account.
///
/// Stored rather than derived: a contra account («خصم مسموح به») is an income
/// statement account that increases on the debit side, so `kind` alone cannot
/// answer the question.
enum GlNormalSide { debit, credit }

/// Arabic label for an account kind.
String glKindLabel(GlAccountKind kind) {
  switch (kind) {
    case GlAccountKind.asset:
      return 'أصول';
    case GlAccountKind.liability:
      return 'خصوم';
    case GlAccountKind.equity:
      return 'حقوق ملكية';
    case GlAccountKind.revenue:
      return 'إيرادات';
    case GlAccountKind.expense:
      return 'مصروفات';
  }
}

/// A PostgREST embedded row, whether it came back as an object or as a
/// one-element array. Returns null when there is nothing embedded.
Map<String, dynamic>? asJsonMap(Object? value) {
  if (value is Map<String, dynamic>) {
    return value;
  }
  if (value is Map) {
    return value.map((Object? key, Object? item) =>
        MapEntry<String, dynamic>('$key', item));
  }
  if (value is List && value.isNotEmpty) {
    return asJsonMap(value.first);
  }
  return null;
}

/// One row of the chart of accounts (`public.gl_accounts`).
@immutable
class GlAccount extends Equatable {
  const GlAccount({
    required this.code,
    required this.name,
    required this.kind,
    required this.normalSide,
    this.id,
    this.parentCode,
    this.isPostable = true,
    this.isActive = true,
  });

  /// Reads a row the way PostgREST returns it. The parent account is joined as
  /// `parent:gl_accounts!parent_id(code)`.
  factory GlAccount.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic>? parent = asJsonMap(json['parent']);
    return GlAccount(
      id: json['id'] as String?,
      code: json['code'] as String? ?? '',
      name: json['name'] as String? ?? '',
      kind: kindFromDb(json['kind'] as String?),
      normalSide: (json['normal_side'] as String?) == 'credit'
          ? GlNormalSide.credit
          : GlNormalSide.debit,
      parentCode: parent == null ? null : parent['code'] as String?,
      isPostable: json['is_postable'] as bool? ?? true,
      isActive: json['is_active'] as bool? ?? true,
    );
  }

  static GlAccountKind kindFromDb(String? raw) {
    switch (raw) {
      case 'liability':
        return GlAccountKind.liability;
      case 'equity':
        return GlAccountKind.equity;
      case 'revenue':
        return GlAccountKind.revenue;
      case 'expense':
        return GlAccountKind.expense;
      default:
        return GlAccountKind.asset;
    }
  }

  /// The database id. Null on a row that has not been created yet.
  final String? id;

  /// The account number the journal refers to («1101»).
  final String code;

  final String name;
  final GlAccountKind kind;
  final GlNormalSide normalSide;

  /// Code of the grouping account this one hangs under, if any.
  final String? parentCode;

  /// A grouping account takes no journal lines; only leaves are postable.
  final bool isPostable;

  final bool isActive;

  @override
  List<Object?> get props => <Object?>[
        id,
        code,
        name,
        kind,
        normalSide,
        parentCode,
        isPostable,
        isActive,
      ];
}
