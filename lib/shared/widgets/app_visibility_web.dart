// lib/shared/widgets/app_visibility_web.dart
//
// ignore_for_file: deprecated_member_use, avoid_web_libraries_in_flutter
// (dart:html لسه المسار المدعوم هنا، والملف بيتحوّل لـno-op على غير الويب.)
//
// الويب: التاب المخفي مابيبعتش `resumed` بشكل موثوق لما يرجع (المحرّك بيبعت
// `hidden` عند الخفاء، والرجوع مش مضمون يبان كتحوّل دورة حياة). الإشارة
// الحقيقية هي `visibilitychange` على المستند.

import 'dart:html' as html;

/// بينادي [onVisible] كل مرة التاب يرجع ظاهر.
void listenToVisibilityChange(void Function() onVisible) {
  html.document.addEventListener('visibilitychange', (html.Event _) {
    if (html.document.visibilityState == 'visible') {
      onVisible();
    }
  });
  // التركيز كمان: المتصفحات مش متسقة، وفيه حالات بتبعت واحدة بس.
  html.window.addEventListener('focus', (html.Event _) => onVisible());
}
