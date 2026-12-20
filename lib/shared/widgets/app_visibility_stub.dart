// lib/shared/widgets/app_visibility_stub.dart
//
// غير الويب: مفيش تبويبات، فمفيش حاجة تتسمع. دورة حياة التطبيق (resumed)
// هي الإشارة الصح على الموبايل، ودي متغطية في ShiftStatusRefresher.

/// بيسمع رجوع التطبيق للظهور. no-op على الموبايل.
void listenToVisibilityChange(void Function() onVisible) {}
