// lib/shared/widgets/shift_status_refresher.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/cash/domain/entities/cash_entities.dart';
import '../../features/cash/presentation/providers/cash_providers.dart';
import 'app_visibility_stub.dart'
    if (dart.library.html) 'app_visibility_web.dart';
import 'shift_refresh_debug.dart';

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
    // على الويب التاب المخفي مابيرجعش `resumed` بشكل موثوق، فبنسمع
    // `visibilitychange` كمان. على الموبايل ده no-op.
    listenToVisibilityChange(_onVisibility);
  }

  void _refreshShift() {
    if (!mounted) return;
    ShiftRefreshDebug.instance.noteRefresh();
    ref.invalidate(activeShiftProvider);
  }

  /// مسار الويب: `visibilitychange` على المستند.
  void _onVisibility() {
    ShiftRefreshDebug.instance.noteVisibility();
    _refreshShift();
  }

  /// مسار دورة الحياة: `resumed`.
  void _onResumed() {
    ShiftRefreshDebug.instance.noteResumed();
    _refreshShift();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _onResumed();
    }
  }

  /// الحالة اللي الشاشة شايفاها دلوقتي، للعداد التشخيصي.
  String _shiftLabel() {
    final AsyncValue<Shift?> value = ref.watch(activeShiftProvider);
    if (value.isLoading) return 'loading';
    if (value.hasError) return 'error';
    final Shift? shift = value.valueOrNull;
    if (shift == null) return 'closed';
    final String id = shift.id;
    final String tail = id.length > 4 ? id.substring(id.length - 4) : id;
    return 'open#$tail';
  }

  @override
  Widget build(BuildContext context) {
    if (!ShiftRefreshDebug.enabled) return widget.child;
    // مؤقت: شريط تشخيص رفيع فوق الشاشة، بيظهر بس مع `?shiftdebug=1`.
    return Stack(
      children: <Widget>[
        widget.child,
        PositionedDirectional(
          bottom: 0,
          start: 0,
          child: SafeArea(
            child: ShiftRefreshDebugBadge(shiftState: _shiftLabel()),
          ),
        ),
      ],
    );
  }
}
