// اختبار مستمع دورة حياة التطبيق: الوردية بتتقفل من تاب تاني أو من جهاز
// تاني، ولما المستخدم يرجع للتطبيق لازم الحالة تُقرأ من جديد بدل ما تفضل
// قديمة لحد reload.
//
// السبب اللي الملف ده موجود عشانه: المستمع كان مركّب جوّه الهيدر، وشاشات
// الديسكتوب بتشيل الهيدر (`hideAppBar: true`) — فكان بيتشال معاه، و«وردية
// مفتوحة 20:30» تفضل على الشاشة بعد ما الوردية اتقفلت. الاختبار بيثبّت
// السلوك نفسه: رجوع التطبيق = قراءة جديدة.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/presentation/providers/cash_providers.dart';
import 'package:hesabi/shared/widgets/shift_status_refresher.dart';

/// نسخة معدودة من مزوّد الوردية: كل قراءة بتزوّد العدّاد.
class _CountingActiveShift extends ActiveShiftNotifier {
  static int reads = 0;

  @override
  Future<Shift?> build() async {
    reads++;
    return null;
  }
}

void main() {
  setUp(() => _CountingActiveShift.reads = 0);

  testWidgets('الرجوع للتطبيق بيعيد قراءة الوردية', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          activeShiftProvider.overrideWith(_CountingActiveShift.new),
        ],
        child: MaterialApp(
          // في التطبيق الهيدر هو اللي بيقرا الوردية. هنا قارئ صغير بيقوم
          // بالمهمة، عشان الإبطال يلاقي مزوّد شغّال يعيد بناءه.
          home: ShiftStatusRefresher(
            child: Consumer(
              builder: (BuildContext context, WidgetRef ref, Widget? _) {
                ref.watch(activeShiftProvider);
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      ),
    );

    // قراءة أولى عند أول بناء.
    expect(_CountingActiveShift.reads, 1);

    // التاب بيتخفي ثم يرجع: inactive ← hidden ← resumed، زي ما بيحصل على الويب.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    expect(_CountingActiveShift.reads, 1, reason: 'وهو مخفي مفيش قراءة');

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(
      _CountingActiveShift.reads,
      2,
      reason: 'الرجوع لازم يقرا الوردية من جديد',
    );
  });
}
