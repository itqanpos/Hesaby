// lib/features/dashboard/presentation/widgets/dashboard_charts.dart

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/entities/dashboard_models.dart';
import 'dashboard_widgets.dart';

/// مخطط مبيعات آخر ٧ أيام: خط + منطقة، وخط متوسط متقطع.
class DashSalesChart extends StatelessWidget {
  const DashSalesChart({super.key, required this.points});

  final List<DailySalesPoint> points;

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) {
      return const SizedBox(
        height: 220,
        child: Center(
          child: Text('لا توجد مبيعات لعرضها',
              style: TextStyle(fontSize: 12, color: DashColors.muted)),
        ),
      );
    }

    final double maxValue = points
        .map((DailySalesPoint p) => p.total)
        .fold<double>(0, (double a, double b) => a > b ? a : b);
    final double average =
        points.fold<double>(0, (double sum, DailySalesPoint p) => sum + p.total) / points.length;
    final double top = maxValue <= 0 ? 100 : maxValue * 1.2;
    final double interval = top <= 5000 ? 1000 : (top / 4).ceilToDouble();

    return SizedBox(
      height: 230,
      child: LineChart(
        LineChartData(
          minX: 0,
          maxX: (points.length - 1).toDouble(),
          minY: 0,
          maxY: top,
          lineTouchData: const LineTouchData(enabled: false),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: interval,
            getDrawingHorizontalLine: (double value) =>
                const FlLine(color: Color(0xFFEDF1F0), strokeWidth: 1),
          ),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 52,
                interval: interval,
                getTitlesWidget: (double value, TitleMeta meta) => Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Text(
                    AppFormatters.integer(value.round()),
                    style: const TextStyle(fontSize: 10, color: DashColors.muted),
                  ),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 30,
                interval: 1,
                getTitlesWidget: (double value, TitleMeta meta) {
                  final int index = value.round();
                  if (index < 0 || index >= points.length) {
                    return const SizedBox.shrink();
                  }
                  final DateTime day = points[index].day;
                  return Padding(
                    padding: const EdgeInsets.only(top: 7),
                    child: Text(
                      '${AppFormatters.dayName(day)} ${DateFormat('d/M', 'en_US').format(day)}',
                      maxLines: 1,
                      style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF44514F),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          extraLinesData: ExtraLinesData(
            horizontalLines: <HorizontalLine>[
              HorizontalLine(
                y: average,
                color: const Color(0xFF9AA8A5),
                strokeWidth: 1,
                dashArray: <int>[6, 4],
              ),
            ],
          ),
          lineBarsData: <LineChartBarData>[
            LineChartBarData(
              spots: <FlSpot>[
                for (int i = 0; i < points.length; i++) FlSpot(i.toDouble(), points[i].total),
              ],
              isCurved: true,
              curveSmoothness: 0.28,
              color: AppColors.brandPrimary,
              barWidth: 2.2,
              dotData: FlDotData(
                show: true,
                getDotPainter: (FlSpot spot, double percent, LineChartBarData bar, int index) =>
                    FlDotCirclePainter(
                  radius: index == points.length - 1 ? 4.5 : 3,
                  color: Colors.white,
                  strokeWidth: 2,
                  strokeColor: AppColors.brandPrimary,
                ),
              ),
              belowBarData: BarAreaData(
                show: true,
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[Color(0x330F7B6C), Color(0x050F7B6C)],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// دونات طرق الدفع مع الإجمالي في النص.
class DashPaymentDonut extends StatelessWidget {
  const DashPaymentDonut({super.key, required this.slices, required this.total});

  final List<PaymentSlice> slices;
  final double total;

  static const Map<String, Color> _colors = <String, Color>{
    'cash': AppColors.brandPrimary,
    'card': AppColors.info,
    'instapay': DashColors.instapay,
    'bank_transfer': DashColors.purple,
    'other': Color(0xFF9AA8A5),
  };

  @override
  Widget build(BuildContext context) {
    if (slices.isEmpty || total <= 0) {
      return const SizedBox(
        height: 150,
        child: Center(
          child: Text('لا توجد مدفوعات في الفترة',
              style: TextStyle(fontSize: 12, color: DashColors.muted)),
        ),
      );
    }

    final Widget donut = SizedBox(
      width: 132,
      height: 132,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          PieChart(
            PieChartData(
              sectionsSpace: 2,
              centerSpaceRadius: 40,
              startDegreeOffset: -90,
              sections: <PieChartSectionData>[
                for (final PaymentSlice slice in slices)
                  PieChartSectionData(
                    value: slice.amount,
                    color: _colors[slice.method] ?? _colors['other'],
                    radius: 16,
                    showTitle: false,
                  ),
              ],
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                AppFormatters.integer(total.round()),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF12201E),
                ),
              ),
              const Text(
                'إجمالي اليوم',
                style: TextStyle(fontSize: 9.5, color: DashColors.muted),
              ),
            ],
          ),
        ],
      ),
    );

    final Widget legend = Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (final PaymentSlice slice in slices) ...<Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: _colors[slice.method] ?? _colors['other'],
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  slice.label,
                  style: const TextStyle(fontSize: 11.5, color: Color(0xFF44514F)),
                ),
              ),
              Text(
                '${(slice.amount / total * 100).round()}%',
                style: const TextStyle(fontSize: 10.5, color: DashColors.muted),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 56,
                child: Text(
                  AppFormatters.integer(slice.amount.round()),
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF12201E),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
        ],
      ],
    );

    // على عرض ضيق (موبايل) الدونات فوق والمفتاح تحته، عشان الأسماء والأرقام
    // متتزحمش في عمود صغير جنب الرسم.
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        if (constraints.maxWidth < 320) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              donut,
              const SizedBox(height: 10),
              legend,
            ],
          );
        }
        return Row(
          children: <Widget>[
            donut,
            const SizedBox(width: 12),
            Expanded(child: legend),
          ],
        );
      },
    );
  }
}

/// أفضل ٥ أصناف بالإيراد: بار أفقي بسيط.
class DashTopProducts extends StatelessWidget {
  const DashTopProducts({super.key, required this.products});

  final List<TopProductRow> products;

  @override
  Widget build(BuildContext context) {
    if (products.isEmpty) {
      return const SizedBox(
        height: 120,
        child: Center(
          child: Text('لا توجد أصناف مبيعة في الفترة',
              style: TextStyle(fontSize: 12, color: DashColors.muted)),
        ),
      );
    }
    final double maxRevenue = products.first.revenue <= 0 ? 1 : products.first.revenue;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (int i = 0; i < products.length; i++) ...<Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  products[i].name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, color: Color(0xFF44514F)),
                ),
              ),
              Text(
                AppFormatters.integer(products[i].revenue.round()),
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF12201E),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: products[i].revenue / maxRevenue,
              minHeight: 6,
              backgroundColor: const Color(0xFFEDF1F0),
              valueColor: AlwaysStoppedAnimation<Color>(
                AppColors.brandPrimary.withValues(alpha: i == 0 ? 1 : 0.55 - i * 0.08),
              ),
            ),
          ),
          const SizedBox(height: 9),
        ],
      ],
    );
  }
}
