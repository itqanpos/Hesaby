// test/features/targets/rep_target_info_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/targets/domain/entities/rep_target_info.dart';

RepTargetInfo _info({
  double target = 0,
  double commissionRate = 0,
  double netSales = 0,
  int daysInMonth = 30,
  int daysElapsed = 10,
}) {
  return RepTargetInfo(
    target: target,
    commissionRate: commissionRate,
    currentMonth: '2026-12',
    currentGrossSales: netSales,
    currentReturns: 0,
    currentNetSales: netSales,
    currentInvoices: 4,
    daysInMonth: daysInMonth,
    daysElapsed: daysElapsed,
    monthlyHistory: const <RepMonthlyPerformance>[],
  );
}

void main() {
  group('RepTargetInfo progress', () {
    test('progress is the share of the target already sold', () {
      final RepTargetInfo info = _info(target: 10000, netSales: 2500);
      expect(info.progress, 0.25);
      expect(info.progressPercent, 25);
      expect(info.achieved, isFalse);
    });

    test('progress stops at 100% when sales pass the target', () {
      final RepTargetInfo info = _info(target: 10000, netSales: 13000);
      expect(info.progress, 1.0);
      expect(info.progressPercent, 100);
      expect(info.achieved, isTrue);
      expect(info.remaining, 0);
    });

    test('no target means no progress and nothing remaining', () {
      final RepTargetInfo info = _info(netSales: 4000);
      expect(info.hasTarget, isFalse);
      expect(info.progress, 0);
      expect(info.remaining, 0);
      expect(info.dailyTarget, 0);
      expect(info.achieved, isFalse);
    });

    test('remaining and the daily target follow the days left', () {
      final RepTargetInfo info = _info(
        target: 12000,
        netSales: 2000,
        daysInMonth: 30,
        daysElapsed: 10,
      );
      expect(info.remaining, 10000);
      expect(info.daysRemaining, 20);
      expect(info.dailyTarget, 500);
    });

    test('days remaining never goes negative', () {
      final RepTargetInfo info = _info(
        target: 5000,
        netSales: 1000,
        daysInMonth: 30,
        daysElapsed: 31,
      );
      expect(info.daysRemaining, 0);
      expect(info.dailyTarget, 0);
    });
  });

  group('RepTargetInfo commission', () {
    test('commission is the rate applied to net sales, not gross', () {
      final RepTargetInfo info = _info(commissionRate: 2.5, netSales: 8000);
      expect(info.commissionAmount, 200);
    });
  });

  group('RepTargetInfo.fromMap', () {
    test('reads the RPC payload and its monthly history', () {
      final RepTargetInfo info = RepTargetInfo.fromMap(<String, dynamic>{
        'target': 50000,
        'commission_rate': 1.5,
        'current_month': '2026-12',
        'current_gross_sales': 12000,
        'current_returns': 500,
        'current_net_sales': 11500,
        'current_invoices': 7,
        'days_in_month': 31,
        'days_elapsed': 6,
        'monthly_history': <dynamic>[
          <String, dynamic>{
            'month': '2026-11',
            'gross_sales': 40000,
            'returns': 1000,
            'net_sales': 39000,
            'invoices': 21,
          },
        ],
      });

      expect(info.target, 50000);
      expect(info.currentNetSales, 11500);
      expect(info.currentReturns, 500);
      expect(info.monthlyHistory, hasLength(1));
      expect(info.monthlyHistory.first.month, '2026-11');
      expect(info.monthlyHistory.first.netSales, 39000);
      expect(info.commissionAmount, closeTo(172.5, 0.0001));
    });

    test('missing keys fall back to zero instead of throwing', () {
      final RepTargetInfo info = RepTargetInfo.fromMap(<String, dynamic>{});
      expect(info.target, 0);
      expect(info.currentMonth, '');
      expect(info.daysInMonth, 0);
      expect(info.monthlyHistory, isEmpty);
      expect(info.hasTarget, isFalse);
    });
  });
}
