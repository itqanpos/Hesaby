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

/// One row of the chart of accounts (`public.gl_accounts`).
@immutable
class GlAccount extends Equatable {
  const GlAccount({
    required this.code,
    required this.name,
    required this.kind,
    required this.normalSide,
    this.isPostable = true,
    this.isActive = true,
  });

  /// The account number the journal refers to («1101»).
  final String code;

  final String name;
  final GlAccountKind kind;
  final GlNormalSide normalSide;

  /// A grouping account takes no journal lines; only leaves are postable.
  final bool isPostable;

  final bool isActive;

  @override
  List<Object?> get props =>
      <Object?>[code, name, kind, normalSide, isPostable, isActive];
}
