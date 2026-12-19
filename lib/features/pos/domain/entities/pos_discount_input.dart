// lib/features/pos/domain/entities/pos_discount_input.dart

import 'package:flutter/foundation.dart';

/// طريقة إدخال الخصم في نقطة البيع: مبلغ ثابت ولا نسبة من الإجمالي.
///
/// **`PosCart.discount` يفضل مبلغ في كل الحالات.** الوضع ده حالة شاشة بس:
/// النسبة بتتحوّل لمبلغ قبل ما توصل للسلة، فالطباعة والفاتورة وشيت الدفع
/// والإيصال ما بيتغيّرش فيهم سطر. والوضع نفسه مش متخزّن في القاعدة.
enum PosDiscountMode { amount, percent }

/// آخر إدخال للخصم: الوضع + النسبة اللي كتبها الكاشير.
///
/// النسبة بتفضل محفوظة حتى لو رجع لوضع المبلغ، عشان لو رجع للنسبة تاني
/// يلاقي رقمه.
@immutable
class PosDiscountInput {
  const PosDiscountInput({
    this.mode = PosDiscountMode.amount,
    this.percent = 0,
    this.overCap = false,
  });

  final PosDiscountMode mode;

  /// النسبة المئوية (0..سقف الشركة) — معناها في وضع [PosDiscountMode.percent].
  final double percent;

  /// آخر إدخال كان فوق سقف الشركة فاتقصّ. الشاشة بتقول الحد بدل ما الرقم
  /// يتغيّر في الخانة من غير سبب ظاهر.
  final bool overCap;

  bool get isPercent => mode == PosDiscountMode.percent;

  PosDiscountInput copyWith({
    PosDiscountMode? mode,
    double? percent,
    bool? overCap,
  }) {
    return PosDiscountInput(
      mode: mode ?? this.mode,
      percent: percent ?? this.percent,
      overCap: overCap ?? this.overCap,
    );
  }

  /// تقريب لقرشين — نفس دقة [Money] في باقي الحسابات.
  static double round2(double value) => (value * 100).roundToDouble() / 100;

  /// المبلغ اللي بيتخصم من إجمالي [subtotal] عند نسبة [percent].
  static double amountForPercent({
    required double subtotal,
    required double percent,
  }) {
    if (subtotal <= 0 || percent <= 0) return 0;
    return round2(subtotal * percent / 100);
  }

  /// النسبة اللي بتمثّلها [amount] من [subtotal] — بتُستخدم لما الكاشير
  /// يبدّل من وضع المبلغ لوضع النسبة وعايزين نوديه لنفس الرقم.
  static double percentForAmount({
    required double subtotal,
    required double amount,
  }) {
    if (subtotal <= 0 || amount <= 0) return 0;
    return round2(amount / subtotal * 100);
  }

  /// سقف المبلغ: الإجمالي × نسبة الحد الأقصى من إعدادات الشركة.
  static double maxAmount({
    required double subtotal,
    required double maxPercent,
  }) {
    if (subtotal <= 0 || maxPercent <= 0) return 0;
    return round2(subtotal * maxPercent / 100);
  }

  /// مبلغ مقصوص بين صفر وسقف الشركة.
  static double clampAmount({
    required double amount,
    required double subtotal,
    required double maxPercent,
  }) {
    final double cap = maxAmount(subtotal: subtotal, maxPercent: maxPercent);
    if (amount <= 0) return 0;
    return amount > cap ? cap : round2(amount);
  }

  /// نسبة مقصوصة بين صفر وسقف الشركة.
  static double clampPercent({
    required double percent,
    required double maxPercent,
  }) {
    if (percent <= 0) return 0;
    if (maxPercent <= 0) return 0;
    return percent > maxPercent ? maxPercent : round2(percent);
  }

  @override
  bool operator ==(Object other) =>
      other is PosDiscountInput &&
      other.mode == mode &&
      other.percent == percent;

  @override
  int get hashCode => Object.hash(mode, percent);

  @override
  String toString() => 'PosDiscountInput(mode: $mode, percent: $percent)';
}
