// lib/features/dashboard/presentation/widgets/dashboard_charts.dart

import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/entities/dashboard_models.dart';
import 'dashboard_widgets.dart';

/// مخطط مبيعات آخر 7 أيام: منطقة + خط متوسط + نقطة اليوم + فقاعة الرقم.
class DashSalesChart extends StatelessWidget {
  const DashSalesChart({super.key, required this.snapshot});

  final DashboardSnapshot snapshot;

  static const List<String> _weekdays = <String>[
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  @override
  Widget build(BuildContext context) {
    final List<DailySalesPoint> daily = snapshot.daily;
    if (daily.isEmpty) {
      return DashCard(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            DashCardHeader(
              title: 'مبيعات آخر 7 أيام',
              sub: AppFormatters.showCurrencySymbol
                  ? 'إجمالي · ${AppFormatters.currencySymbol}'
                  : 'إجمالي',
            ),
            Expanded(
              child: Center(
                child: Text('مفيش بيانات', style: TextStyle(fontSize: AppFontSize.f11_5, color: DashColors.muted)),
              ),
            ),
          ],
        ),
      );
    }

    final double maxValue = daily
        .map((DailySalesPoint p) => p.total)
        .fold<double>(0, (double a, double b) => math.max(a, b));
    final double top = maxValue <= 0 ? 100 : maxValue * 1.15;
    final double average = snapshot.weekAverage;
    final double? change = snapshot.weekChangeRatio;

    return DashCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DashCardHeader(
            title: 'مبيعات آخر 7 أيام',
            sub: AppFormatters.showCurrencySymbol
                  ? 'إجمالي · ${AppFormatters.currencySymbol}'
                  : 'إجمالي',
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: <Widget>[
                      Text(
                        AppFormatters.moneyPlain(snapshot.weekTotal),
                        style: const TextStyle(
                          fontSize: AppFontSize.f16,
                          fontWeight: FontWeight.w800,
                          color: DashColors.text,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.s4),
                      Text(
                        AppFormatters.showCurrencySymbol
                            ? '${AppFormatters.currencySymbol} / 7 أيام'
                            : 'آخر 7 أيام',
                        style: const TextStyle(fontSize: AppFontSize.f10, fontWeight: FontWeight.w600, color: DashColors.mutedSoft),
                      ),
                      const SizedBox(width: AppSpacing.s8),
                      if (change != null)
                        DashDelta(
                          text: '${change >= 0 ? '+' : '-'}${AppFormatters.percent(change.abs() * 100)}',
                          tone: change >= 0 ? 'up' : 'down',
                        ),
                      const SizedBox(width: AppSpacing.s6),
                      const Flexible(
                        child: Text(
                          'مقابل الأسبوع الماضي',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: AppFontSize.f10, color: DashColors.mutedSoft),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.s4),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        SizedBox(
                          width: 34,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              for (int i = 3; i >= 0; i--)
                                Text(
                                  AppFormatters.integer((top / 3 * i).round()),
                                  style: const TextStyle(fontSize: AppFontSize.f9_5, color: DashColors.mutedSoft),
                                ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: LayoutBuilder(
                            builder: (BuildContext context, BoxConstraints c) {
                              return CustomPaint(
                                painter: _AreaChartPainter(
                                  values: daily.map((DailySalesPoint p) => p.total).toList(growable: false),
                                  maxValue: top,
                                  average: average,
                                ),
                                child: const SizedBox.expand(),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s3),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 34),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        for (int i = 0; i < daily.length; i++)
                          Text(
                            _weekdays[(daily[i].day.weekday - 1) % 7],
                            style: TextStyle(
                              fontSize: AppFontSize.f9_5,
                              color: i == daily.length - 1
                                  ? const Color(0xFF0B5D52)
                                  : DashColors.mutedSoft,
                              fontWeight: i == daily.length - 1 ? FontWeight.w700 : FontWeight.w400,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AreaChartPainter extends CustomPainter {
  _AreaChartPainter({required this.values, required this.maxValue, required this.average});

  final List<double> values;
  final double maxValue;
  final double average;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty || size.width <= 0 || size.height <= 0) return;

    // خطوط الشبكة الأفقية
    final Paint grid = Paint()
      ..color = DashColors.lineSoft
      ..strokeWidth = 1;
    for (int i = 0; i <= 3; i++) {
      final double y = size.height * (i / 3);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    // خط المتوسط
    if (average > 0) {
      final double y = size.height - (average / maxValue) * size.height;
      final Paint dash = Paint()
        ..color = const Color(0xFFA9B8B5)
        ..strokeWidth = 1.2;
      double x = 0;
      while (x < size.width) {
        canvas.drawLine(Offset(x, y), Offset(math.min(x + 5, size.width), y), dash);
        x += 9;
      }
    }

    final List<Offset> points = <Offset>[];
    for (int i = 0; i < values.length; i++) {
      final double x = values.length == 1 ? size.width / 2 : size.width * (i / (values.length - 1));
      final double y = size.height - (values[i] / maxValue) * size.height;
      points.add(Offset(x, y));
    }

    // المساحة
    final Path area = Path()..moveTo(points.first.dx, size.height);
    for (final Offset p in points) {
      area.lineTo(p.dx, p.dy);
    }
    area.lineTo(points.last.dx, size.height);
    area.close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0x330F7B6C), Color(0x050F7B6C)],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );

    // الخط
    final Path line = Path()..moveTo(points.first.dx, points.first.dy);
    for (final Offset p in points.skip(1)) {
      line.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      line,
      Paint()
        ..color = AppColors.brandPrimary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeJoin = StrokeJoin.round,
    );

    // النقط
    for (int i = 0; i < points.length; i++) {
      final bool last = i == points.length - 1;
      canvas.drawCircle(
        points[i],
        last ? 4 : 3,
        Paint()..color = last ? const Color(0xFF0B5D52) : AppColors.brandPrimary,
      );
      canvas.drawCircle(
        points[i],
        last ? 4 : 3,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _AreaChartPainter oldDelegate) =>
      oldDelegate.values != values ||
      oldDelegate.maxValue != maxValue ||
      oldDelegate.average != average;
}

/// دونات طرق الدفع + مفتاحها.
class DashPaymentDonut extends StatelessWidget {
  const DashPaymentDonut({super.key, required this.snapshot});

  final DashboardSnapshot snapshot;

  static const Map<String, Color> _colors = <String, Color>{
    'cash': AppColors.brandPrimary,
    'card': Color(0xFF63B3A6),
    'instapay': Color(0xFFE0B65C),
    'bank_transfer': DashColors.purple,
    'credit': Color(0xFFE0B65C),
    'other': Color(0xFF9AA8A5),
  };

  @override
  Widget build(BuildContext context) {
    final List<PaymentSlice> slices = snapshot.paymentSlices;
    final double total = slices.fold<double>(0, (double s, PaymentSlice p) => s + p.amount);

    return DashCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const DashCardHeader(title: 'طرق الدفع'),
          Expanded(
            child: slices.isEmpty || total <= 0
                ? const Center(
                    child: Text(
                      'لا توجد مدفوعات في الفترة',
                      style: TextStyle(fontSize: AppFontSize.f11_5, color: DashColors.muted),
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                    child: Row(
                      children: <Widget>[
                        SizedBox(
                          width: 104,
                          height: 104,
                          child: Stack(
                            alignment: Alignment.center,
                            children: <Widget>[
                              PieChart(
                                PieChartData(
                                  sectionsSpace: 2,
                                  centerSpaceRadius: 32,
                                  startDegreeOffset: -90,
                                  sections: <PieChartSectionData>[
                                    for (final PaymentSlice s in slices)
                                      PieChartSectionData(
                                        value: s.amount,
                                        color: _colors[s.method] ?? _colors['other'],
                                        radius: 13,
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
                                      fontSize: AppFontSize.f13,
                                      fontWeight: FontWeight.w800,
                                      color: DashColors.text,
                                    ),
                                  ),
                                  const Text(
                                    'إجمالي المبيعات',
                                    style: TextStyle(fontSize: AppFontSize.f9, color: DashColors.mutedSoft),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.s10),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              for (final PaymentSlice s in slices)
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 2.5),
                                  child: Row(
                                    children: <Widget>[
                                      Container(
                                        width: 8,
                                        height: 8,
                                        decoration: BoxDecoration(
                                          color: _colors[s.method] ?? _colors['other'],
                                          borderRadius: BorderRadius.circular(2),
                                        ),
                                      ),
                                      const SizedBox(width: AppSpacing.s6),
                                      Expanded(
                                        child: Text(
                                          s.label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: AppFontSize.f11, color: Color(0xFF2A3A37)),
                                        ),
                                      ),
                                      Text(
                                        AppFormatters.integer(s.amount.round()),
                                        style: const TextStyle(
                                          fontSize: AppFontSize.f11,
                                          fontWeight: FontWeight.w700,
                                          color: DashColors.text,
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        '${(s.amount / total * 100).round()}%',
                                        style: const TextStyle(fontSize: AppFontSize.f9_5, color: DashColors.mutedSoft),
                                      ),
                                    ],
                                  ),
                                ),
                              Container(
                                margin: const EdgeInsets.only(top: 2),
                                padding: const EdgeInsets.only(top: 3),
                                decoration: const BoxDecoration(
                                  border: Border(top: BorderSide(color: DashColors.lineSoft)),
                                ),
                                child: Row(
                                  children: <Widget>[
                                    const Expanded(
                                      child: Text(
                                        'المحصّل فعليًا',
                                        style: TextStyle(fontSize: AppFontSize.f11, color: DashColors.mutedSoft),
                                      ),
                                    ),
                                    Text(
                                      AppFormatters.integer(snapshot.collectedTotal.round()),
                                      style: const TextStyle(
                                        fontSize: AppFontSize.f11,
                                        fontWeight: FontWeight.w700,
                                        color: DashColors.text,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      total <= 0
                                          ? ''
                                          : '${(snapshot.collectedTotal / total * 100).round()}%',
                                      style: const TextStyle(fontSize: AppFontSize.f9_5, color: DashColors.mutedSoft),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
