// حالة الوردية في الهيدر: الرجوع للتطبيق بيعيد قراءة الوردية الفعّالة،
// فالشريط مايفضلش يقول «وردية مفتوحة» بعد ما الوردية تتقفل من مكان تاني.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/presentation/providers/cash_providers.dart';
import 'package:hesabi/shared/widgets/shift_status_refresher.dart';

class _CountingShift extends ActiveShiftNotifier {
  static int builds = 0;

  @override
  Future<Shift?> build() async {
    builds++;
    return null;
  }
}

void main() {
  setUp(() => _CountingShift.builds = 0);

  testWidgets('resumed بيعيد قراءة الوردية', (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          activeShiftProvider.overrideWith(_CountingShift.new),
        ],
        child: MaterialApp(
          home: ShiftStatusRefresher(
            child: Consumer(
              builder: (BuildContext context, WidgetRef ref, _) {
                ref.watch(activeShiftProvider);
                return const SizedBox();
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final int afterFirstLoad = _CountingShift.builds;
    expect(afterFirstLoad, greaterThan(0));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(_CountingShift.builds, greaterThan(afterFirstLoad),
        reason: 'الرجوع للتطبيق ما جدّدش حالة الوردية');
  });

  testWidgets('حالة تانية غير resumed ماتعملش إعادة قراءة',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          activeShiftProvider.overrideWith(_CountingShift.new),
        ],
        child: MaterialApp(
          home: ShiftStatusRefresher(
            child: Consumer(
              builder: (BuildContext context, WidgetRef ref, _) {
                ref.watch(activeShiftProvider);
                return const SizedBox();
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final int before = _CountingShift.builds;

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pumpAndSettle();

    expect(_CountingShift.builds, before);
  });
}
