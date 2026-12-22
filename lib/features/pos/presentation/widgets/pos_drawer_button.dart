// lib/features/pos/presentation/widgets/pos_drawer_button.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../data/services/cash_drawer_service.dart';
import '../../data/services/pos_preferences.dart';

/// زر «فتح الدرج» في نقطة البيع.
///
/// * **مخفي افتراضيًا**: بيظهر بس لما «زر فتح الدرج» يتفعّل من الإعدادات.
///   الشيك على الإعداد جوه الزر نفسه، فالشاشات اللي بتحطه مش محتاجة تعرف حاجة.
/// * **كل الأدوار**: كاشير ومدير ومالك يقدروا يفتحوا الدرج (قرار محمد) —
///   مفيش فحص صلاحية هنا خالص.
/// * الدرج بيتفتح من الطابعة، فلو مفيش طابعة متصلة أو محفوظة بنقول للمستخدم
///   يوصّل الطابعة الأول بدل ما نسيب الزرار يعمل حاجة من غير ما يقول.
class PosDrawerButton extends ConsumerStatefulWidget {
  const PosDrawerButton({
    super.key,
    this.compact = false,
    this.compactSize = 56,
    this.trailingGap = AppSpacing.s8,
  });

  /// نسخة مربعة بأيقونة بس — للصفوف اللي فيها أزرار تانية (شريط السفلية
  /// في الموبايل، وجنب زر الدفع على التابلت والديسكتوب).
  final bool compact;

  /// مقاس النسخة المربعة (أيقونة بس). الشريط السفلي في الموبايل بيستخدم 40،
  /// والتابلت والديسكتوب بيفضلوا 56.
  final double compactSize;

  /// المسافة اللي الزر بيسيبها بعده. صفر لما يكون جوه صف بيتحكم في المسافات.
  final double trailingGap;

  @override
  ConsumerState<PosDrawerButton> createState() => _PosDrawerButtonState();
}

class _PosDrawerButtonState extends ConsumerState<PosDrawerButton> {
  bool _busy = false;

  Future<void> _open() async {
    if (_busy) return;
    setState(() => _busy = true);
    final CashDrawerOpenResult result = await CashDrawerService.open(ref);
    if (!mounted) return;
    setState(() => _busy = false);

    switch (result) {
      case CashDrawerOpenResult.opened:
        showAppMessage(context, 'تم إرسال أمر فتح الدرج.');
      case CashDrawerOpenResult.noPrinter:
      case CashDrawerOpenResult.connectFailed:
        showAppError(
          context,
          'وصّل الطابعة الأول — درج النقود بيتفتح من الطابعة.',
        );
      case CashDrawerOpenResult.sendFailed:
        showAppError(
          context,
          'تعذّر فتح الدرج. اتأكد إن كابل الدرج واصل بالطابعة.',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool enabled = ref.watch(drawerButtonProvider).valueOrNull ?? false;
    // مخفي من غير ما ياخد مساحة ولا سطر في الشاشة.
    if (!enabled) return const SizedBox.shrink();

    final Widget button = widget.compact
        ? SizedBox(
            width: widget.compactSize,
            height: widget.compactSize,
            child: Tooltip(
              message: 'فتح الدرج',
              child: OutlinedButton(
                onPressed: _busy ? null : _open,
                style: OutlinedButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: Size(widget.compactSize, widget.compactSize),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.point_of_sale_outlined, size: 22),
              ),
            ),
          )
        : AppButton(
            label: 'فتح الدرج',
            icon: Icons.point_of_sale_outlined,
            variant: AppButtonVariant.outline,
            isLoading: _busy,
            onPressed: _open,
          );

    // المسافة بعد الزر بتطلع معاه بس، فمفيش فراغ لما يكون مخفي.
    if (widget.trailingGap <= 0) return button;
    return Padding(
      padding: EdgeInsetsDirectional.only(end: widget.trailingGap),
      child: button,
    );
  }
}
