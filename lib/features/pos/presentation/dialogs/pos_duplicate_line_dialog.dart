// lib/features/pos/presentation/dialogs/pos_duplicate_line_dialog.dart

import 'package:flutter/material.dart';

import '../../../../shared/widgets/app_feedback.dart';

import '../../domain/entities/pos_cart.dart';
import '../../domain/entities/pos_cart_line.dart';

/// Returns the cart line that already holds [productId] in [unitId], if any.
///
/// Lines are unique per (product, unit): adding the same product in the same
/// unit merges into the existing line, so the cashier is told that it happened
/// (`posShowDuplicateNotice`) instead of being asked to confirm it.
PosCartLine? findExistingCartLine(
  PosCart cart,
  String productId,
  String unitId,
) {
  for (final PosCartLine line in cart.lines) {
    if (line.productId == productId && line.unitId == unitId) {
      return line;
    }
  }
  return null;
}

/// تنبيه غير حاجب بعد ما صنف موجود في السلة أصلًا تتزوّد كميته.
///
/// الكاشير بيمسح نفس الباركود عشر مرات في الدقيقة، فسؤال «تزوّد الكمية؟» كل
/// مرة بيوقف الطابور. التنبيه بيقول اللي حصل (الصنف كان موجود والكمية بقت
/// كام) وبيسيبه يكمّل.
String posDuplicateNoticeTitle() => 'الصنف موجود في السلة';

/// نص التنبيه بدون تكرار العنوان: العنوان بيقول «موجود في السلة»، والنص بيقول
/// إيه اللي حصل للكمية.
String posDuplicateNoticeMessage({
  required String productName,
  required double newQuantity,
  required String unitName,
}) {
  return '«$productName» — الكمية بقت '
      '${_formatQuantity(newQuantity)} $unitName';
}

void posShowDuplicateNotice(
  BuildContext context, {
  required String productName,
  required double newQuantity,
  required String unitName,
}) {
  if (!context.mounted) return;
  showAppMessage(
    context,
    posDuplicateNoticeMessage(
      productName: productName,
      newQuantity: newQuantity,
      unitName: unitName,
    ),
    title: posDuplicateNoticeTitle(),
  );
}

String _formatQuantity(double value) {
  return value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toStringAsFixed(2);
}
