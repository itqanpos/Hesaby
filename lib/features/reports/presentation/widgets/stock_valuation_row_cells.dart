// lib/features/reports/presentation/widgets/stock_valuation_row_cells.dart

import 'package:intl/intl.dart';

import '../../../../core/utils/formatters.dart';

/// خلايا صف تقييم المخزون: الكمية ومتوسط التكلفة والقيمة بحيث
/// **الكمية المعروضة × المتوسط المعروض = القيمة المعروضة**.
///
/// المشكلة اللي ده بيقفلها: الكمية بتتخزن بـ4 خانات عشرية (كيلو وجرام)،
/// وكانت بتتعرض بخانتين، فالصف ماكانش بيضرب صح: 1.2345 كجم كانت تظهر
/// «1.23» والقيمة 123.45، فيبقى 1.23 × 100 = 123.00 ≠ 123.45. والمتوسط
/// نفسه لما بييجي متوسط مرجّح بين فرعين بيطلع كسر أطول من 4 خانات.
///
/// القيمة نفسها ماتلمستش: هي اللي جاية من التقرير وبتتعرض زي ما هي
/// (بخانتين). اللي بيتظبط هو دقة الكمية والمتوسط عشان الضرب يطابق.
class StockValuationRowCells {
  const StockValuationRowCells({
    required this.quantityText,
    required this.unitCostText,
  });

  final String quantityText;
  final String unitCostText;

  static final NumberFormat _quantity =
      NumberFormat('#,##0.####', 'en_US');
  static final NumberFormat _costHigh = NumberFormat('#,##0.########', 'en_US');

  static double _round2(double v) => (v * 100).roundToDouble() / 100;

  static double _parse(String text) =>
      double.parse(text.replaceAll(',', ''));

  static String _costAt(double value, int decimals) {
    final NumberFormat f = NumberFormat(
      '#,##0.${'#' * decimals}',
      'en_US',
    );
    return f.format(value);
  }

  static bool _foots(double quantity, String costText, double value) =>
      (_parse(costText) * quantity - value).abs() < 0.005;

  /// [quantityOnHand] و[totalValue] من التقرير، و[averageCost] بيستخدم
  /// كاحتياطي لما الكمية صفر (مفيش قسمة).
  static StockValuationRowCells build({
    required double quantityOnHand,
    required double averageCost,
    required double totalValue,
  }) {
    final String quantityText = _quantity.format(quantityOnHand);
    final double quantity = _parse(quantityText);
    final double value = _round2(totalValue);

    if (quantity <= 0) {
      return StockValuationRowCells(
        quantityText: quantityText,
        unitCostText: AppFormatters.unitCost(averageCost),
      );
    }

    // متوسط التكلفة اللي الحساب بيستخدمه فعلاً = القيمة ÷ الكمية.
    final double unit = totalValue / quantityOnHand;

    final String base = AppFormatters.unitCost(unit);
    if (_foots(quantity, base, value)) {
      return StockValuationRowCells(
        quantityText: quantityText,
        unitCostText: base,
      );
    }
    for (int decimals = 5; decimals <= 8; decimals++) {
      final String text = _costAt(unit, decimals);
      if (_foots(quantity, text, value)) {
        return StockValuationRowCells(
          quantityText: quantityText,
          unitCostText: text,
        );
      }
    }
    return StockValuationRowCells(
      quantityText: quantityText,
      unitCostText: _costHigh.format(unit),
    );
  }
}
