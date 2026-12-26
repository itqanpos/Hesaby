// ضغطة على أي مكان فاضي في الشاشة بتقفل لوحة المفاتيح.
//
// محمد (٢٦ ديسمبر): «وعند الضغط على أي مكان في الشاشة يختفي لوحة المفاتيح».
// الضغطة على عنصر بيتفاعل معاه (نتيجة بحث، زرار، خانة) بتفضل له هو — إحنا
// بناخد الضغطات اللي مالقيتش حد بس، عشان ما نقفلش الكيبورد والكاشير بيضيف
// صنف.

import 'package:flutter/widgets.dart';

/// بيلف الشاشة ويقفل الكيبورد على الضغطات الفاضية.
class PosKeyboardDismissOnTap extends StatelessWidget {
  const PosKeyboardDismissOnTap({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      // translucent: الضغطات بتوصل للعناصر اللي تحتها، وإحنا بناخد بس اللي
      // محدش خدها.
      behavior: HitTestBehavior.translucent,
      onTap: () {
        final FocusNode? focus = FocusManager.instance.primaryFocus;
        if (focus == null || !focus.hasFocus) return;
        focus.unfocus();
      },
      child: child,
    );
  }
}
