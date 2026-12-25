// lib/features/cash/presentation/widgets/auto_shift_notice.dart

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../app/router.dart';
import '../../domain/entities/cash_entities.dart';
import '../providers/cash_providers.dart';

/// تنبيه مرة واحدة لكل وردية اتفتحت **تلقائيًا** برصيد صفر.
///
/// الوردية التلقائية بتفتح مع أول حركة كاش من غير ما الكاشير يكتب رصيد
/// الدرج. النتيجة إن الدرج مسجل صفر وفيه فلوس، والتقفيل بيطلع بفرق وهمي.
/// التنبيه بيقوله بالحرف مرة واحدة، وبيتحفظ إنه اتقال للوردية دي عشان
/// مايزهقش في كل فتحة شاشة.
class AutoShiftNotice extends ConsumerStatefulWidget {
  const AutoShiftNotice({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AutoShiftNotice> createState() => _AutoShiftNoticeState();
}

class _AutoShiftNoticeState extends ConsumerState<AutoShiftNotice> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShow());
  }

  Future<void> _maybeShow() async {
    if (_busy || !mounted) return;
    _busy = true;
    try {
      Shift? shift = ref.read(activeShiftProvider).valueOrNull;
      shift ??= await ref.read(activeShiftProvider.future);
      if (!mounted || shift == null) return;
      if (!shift.isAutoOpened) return;

      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String key = 'auto_shift_notice.${shift.id}';
      if (prefs.getBool(key) ?? false) return;
      if (!mounted) return;

      await prefs.setBool(key, true);
      if (!mounted) return;

      await showDialog<void>(
        context: context,
        builder: (BuildContext ctx) => AlertDialog(
          icon: const Icon(Icons.info_outline),
          title: const Text('وردية اتفتحت تلقائيًا'),
          content: const Text(
            'اتفتحت وردية تلقائيًا والدرج مسجل صفر. لو في الدرج فلوس، '
            'اكتبها من شاشة الخزنة — من غيرها تقفيل الوردية هيطلع بفرق '
            'مش حقيقي.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('تمام'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                context.go(AppRouter.cashRegisterPath);
              },
              child: const Text('اكتب الرصيد'),
            ),
          ],
        ),
      );
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
