// lib/shared/widgets/shift_status_refresher.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/cash/presentation/providers/cash_providers.dart';

/// بيجدّد حالة الوردية لما التطبيق يرجع من الخلفية.
///
/// الوردية بتتقفل (أو بتتفتح) من جهاز تاني أو من تاب تاني، والقيمة اللي في
/// الذاكرة بتفضل قديمة لحد ما الصفحة تتعاد — فالشريط العلوي كان بيفضل يقول
/// «وردية مفتوحة» والورديات كلها مقفولة. الرجوع للتطبيق (resumed) بيعيد
/// قراءة الوردية الفعّالة، فالرقم بيتظبط من غير reload.
class ShiftStatusRefresher extends ConsumerStatefulWidget {
  const ShiftStatusRefresher({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ShiftStatusRefresher> createState() =>
      _ShiftStatusRefresherState();
}

class _ShiftStatusRefresherState extends ConsumerState<ShiftStatusRefresher>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(activeShiftProvider);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
