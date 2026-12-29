// lib/features/cash/domain/entities/cash_entities.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

enum CashAccountType {
  cash, card, bank, instapay, other;
  static CashAccountType fromString(String? raw) {
    switch (raw) {
      case 'cash': return CashAccountType.cash;
      case 'card': return CashAccountType.card;
      case 'bank': return CashAccountType.bank;
      case 'instapay': return CashAccountType.instapay;
      default: return CashAccountType.other;
    }
  }
  String get label => switch (this) {
        CashAccountType.cash => 'خزنة نقدية',
        CashAccountType.card => 'حساب بطاقة',
        CashAccountType.bank => 'حساب بنكي',
        CashAccountType.instapay => 'InstaPay',
        CashAccountType.other => 'أخرى',
      };
}

enum CashDirection {
  inFlow, outFlow;
  static CashDirection fromString(String? raw) => raw == 'out' ? CashDirection.outFlow : CashDirection.inFlow;
  String get value => this == CashDirection.inFlow ? 'in' : 'out';
  String get label => this == CashDirection.inFlow ? 'وارد' : 'صادر';
}

enum CashCategoryKind {
  income, expense, transfer;
  static CashCategoryKind fromString(String? raw) {
    switch (raw) {
      case 'income': return CashCategoryKind.income;
      case 'transfer': return CashCategoryKind.transfer;
      default: return CashCategoryKind.expense;
    }
  }
  String get label => switch (this) {
        CashCategoryKind.income => 'إيراد',
        CashCategoryKind.expense => 'مصروف',
        CashCategoryKind.transfer => 'تحويل',
      };
}

@immutable
class CashAccount extends Equatable {
  const CashAccount({required this.id, required this.companyId, required this.name, required this.type, required this.isActive, required this.createdAt});
  final String id;
  final String companyId;
  final String name;
  final CashAccountType type;
  final bool isActive;
  final DateTime createdAt;
  @override
  List<Object?> get props => <Object?>[id, companyId, name, type, isActive];
}

@immutable
class CashCategory extends Equatable {
  const CashCategory({required this.id, required this.companyId, required this.name, required this.kind, required this.isSystem, required this.isActive});
  final String id;
  final String companyId;
  final String name;
  final CashCategoryKind kind;
  final bool isSystem;
  final bool isActive;
  @override
  List<Object?> get props => <Object?>[id, name, kind, isSystem, isActive];
}

@immutable
class CashTransaction extends Equatable {
  const CashTransaction({
    required this.id,
    required this.companyId,
    required this.accountId,
    required this.accountName,
    required this.accountType, // ✅ نوع الحساب
    required this.direction,
    required this.amount,
    required this.sourceType,
    required this.transactionDate,
    this.shiftId,
    this.branchId,
    this.categoryId,
    this.categoryName,
    this.sourceId,
    this.reference,
    this.notes,
    this.createdAt,
  });

  final String id;
  final String companyId;
  final String accountId;
  final String accountName;
  final CashAccountType accountType; // ✅ نوع الحساب
  final String? shiftId;
  final String? branchId;
  final String? categoryId;
  final String? categoryName;
  final CashDirection direction;
  final double amount;
  final String sourceType;
  final String? sourceId;
  final String? reference;
  final String? notes;

  /// وقت ما الصف اتكتب في القاعدة. مختلف عن [transactionDate] (تاريخ
  /// الحركة اللي المستخدم بيشوفه): حركة أوفلاين بتتزامن بعدها بساعات،
  /// و[createdAt] هو اللي بيقول إنها وصلت بعد قفل الوردية.
  final DateTime? createdAt;
  final DateTime transactionDate;

  double get signedAmount => direction == CashDirection.inFlow ? amount : -amount;
  @override
  List<Object?> get props => <Object?>[id];
}

@immutable
class CashAccountBalance extends Equatable {
  const CashAccountBalance({required this.account, required this.balance});
  final CashAccount account;
  final double balance;
  @override
  List<Object?> get props => <Object?>[account.id, balance];
}

@immutable
class CashOverview extends Equatable {
  const CashOverview({required this.balances, required this.totalBalance});
  const CashOverview.empty() : balances = const <CashAccountBalance>[], totalBalance = 0;
  final List<CashAccountBalance> balances;
  final double totalBalance;
  @override
  List<Object?> get props => <Object?>[balances, totalBalance];
}

/// خزنة الشركة كما هي في جدول `treasuries`.
///
/// «حسابات الخزنة» في الشاشة كانت بتعرض `cash_accounts` (حسابات نقدية/بنك)،
/// والشركة عندها خزائن فعليًا: خزنة الفرع + عهدة المندوب. العهدة كانت مش
/// ظاهرة خالص لأنها مش cash account بحت في القايمة.
@immutable
class TreasuryBalance extends Equatable {
  const TreasuryBalance({
    required this.treasuryId,
    required this.name,
    required this.kind,
    required this.cashAccountId,
    required this.balance,
    this.salesRepName,
    this.branchId,
  });

  final String? treasuryId;
  final String name;

  /// `main` أو `rep_custody`. لو الخزنة مش موجودة (حساب نقدي من غير خزنة)
  /// بنحط `account` عشان الرقم ما يختفيش من الإجمالي.
  final String kind;
  final String? cashAccountId;

  /// الرصيد = مجموع الحركات (وارد − منصرف) لكل حركة على حساب الخزنة،
  /// والرصيد الافتتاحي داخل فيها لأنه حركة `source_type='opening'`.
  final double balance;

  /// اسم المندوب لو الخزنة عهدة مندوب.
  final String? salesRepName;

  /// فرع الخزنة — بيتحدد منه حساب الوردية الافتراضي في شاشة الحركة.
  final String? branchId;

  bool get isRepCustody => kind == 'rep_custody';

  @override
  List<Object?> get props => <Object?>[
        treasuryId,
        name,
        kind,
        cashAccountId,
        balance,
        salesRepName,
        branchId,
      ];
}

@immutable
class SalePaymentDraft extends Equatable {
  const SalePaymentDraft({required this.amount, required this.method});
  final double amount;
  final String method;
  @override
  List<Object?> get props => <Object?>[amount, method];
}

@immutable
class Shift extends Equatable {
  const Shift({
    required this.id,
    required this.companyId,
    required this.cashierId,
    required this.openedAt,
    required this.openingBalance,
    required this.status,
    this.branchId,
    this.userId,
    this.businessDate,
    this.openingFloat,
    this.countedCash,
    this.variance,
    this.closedAt,
    this.expectedClosingBalance,
    this.actualClosingBalance,
    this.difference,
    this.notes,
    this.closeReason = 'manual',
    this.countedLate = false,
  });

  final String id;
  final String companyId;
  final String? branchId;
  final String cashierId;
  final DateTime openedAt;
  final DateTime? closedAt;
  final double openingBalance;
  final double? expectedClosingBalance;
  final double? actualClosingBalance;
  final double? difference;
  final String status;
  final String? notes;

  /// The person whose drawer this shift is. One open shift per person.
  final String? userId;

  /// The working day the shift belongs to (Africa/Cairo).
  final DateTime? businessDate;

  /// Cash in the drawer when the shift opened.
  final double? openingFloat;

  /// Cash the person counted at closing, typed by hand.
  final double? countedCash;

  /// counted - expected at closing. Positive means more cash than expected.
  final double? variance;

  /// `manual` = اتقفلت بإيد، `auto` = اتقفلت إجباريًا قبل اليوم الجديد.
  final String closeReason;

  /// المعدود اتسجل بعد القفل الإجباري (تصحيح).
  final bool countedLate;

  /// اتقفلت إجباريًا من غير ما حد يعدّ الفلوس: التقرير بيقول كده،
  /// والفرق بيفضل «لسه ما اتسجلش» لحد ما حد يسجّل المعدود.
  bool get isAutoClosed => closeReason == 'auto';

  /// اتقفلت إجباريًا والمعدود لسه فاضي — يعني الفرق مفتوح.
  bool get awaitsCount => isAutoClosed && countedCash == null;

  bool get isOpen => status == 'open';

  /// وردية فتحتها القاعدة لوحدها مع أول حركة كاش، برصيد افتتاحي صفر.
  ///
  /// مفيش عمود مخصص لده؛ العلامة هي نص الملاحظة اللي حارس الحركة النقدية
  /// بيكتبه وقت الفتح التلقائي. الدرج بعدها مسجل صفر وفيه فلوس، والتقفيل
  /// بيطلع بفرق وهمي — عشان كده [AutoShiftNotice] بينبّه مرة واحدة.
  bool get isAutoOpened =>
      isOpen && (notes ?? '').contains('اتفتحت تلقائيًا');

  /// True when this shift belongs to a day before [today], which means it must
  /// be closed before any cash moves today.
  bool isFromPreviousDay(DateTime today) {
    final DateTime? day = businessDate;
    if (day == null || !isOpen) {
      return false;
    }
    return DateTime(day.year, day.month, day.day)
        .isBefore(DateTime(today.year, today.month, today.day));
  }

  /// The drawer this shift started with.
  double get float => openingFloat ?? openingBalance;

  @override
  List<Object?> get props => <Object?>[id, status];
}
