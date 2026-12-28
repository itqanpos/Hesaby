// lib/shared/navigation/app_back.dart
//
// زرار الرجوع في التطبيق كله.
//
// التطبيق بيستخدم GoRouter، ومعظم الشاشات بتتفتح بـ`go`/`goNamed` — و`go`
// بيستبدل الستاك: مفيش صفحة تحت الشاشة. `BackButton` العادي بينده
// `Navigator.maybePop` اللي بيرجع false في الحالة دي، فالضغطة بتتبلّع في صمت
// والزرار بيبان ميت.
//
// القاعدة هنا واحدة لكل الشاشات: لو فيه ستاك فعلي `pop`، وإلا `go` للأب
// المنطقي للشاشة (أو اللي الشاشة بتحدده بنفسها).

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// الأب المنطقي لمسار، لو الشاشة ماحددتش واحد بنفسها.
///
/// الشاشة اللي بتحدد أبوها (`parent:`) بتغلب على الجدول ده.
String parentLocationFor(String location) {
  final String path = location.isEmpty ? '/' : location;

  // تفاصيل المندوب تحت قايمة العهد.
  if (path.startsWith('/custody/reps/')) return '/custody';
  if (path.startsWith('/custody/')) return '/custody';
  // كل شاشات الإعدادات تحت الإعدادات.
  if (path.startsWith('/settings/')) return '/settings';
  // التقارير التفصيلية تحت مركز التقارير.
  if (path.startsWith('/reports/')) return '/reports';
  // المحاسبة: الشاشات الفرعية تحت المحاسبة.
  if (path.startsWith('/accounting/')) return '/accounting';
  // المخزون الفرعي (حركات، تسويات…) تحت المخزون.
  if (path.startsWith('/inventory/')) return '/inventory';
  // المبيعات الفرعية (تفاصيل فاتورة، مرتجع…) تحت الفواتير.
  if (path.startsWith('/sales/')) return '/sales';
  if (path.startsWith('/purchases/')) return '/purchases';
  // «الفريق» و«العهدة» بندين في الدرج تحت الرئيسية.
  if (path == '/employees' || path == '/custody') return '/';
  return '/';
}

/// رجوع آمن: `pop` لو فيه ستاك، وإلا `go` للأب.
void appBack(BuildContext context, {String? parent}) {
  final GoRouter router = GoRouter.of(context);
  if (router.canPop()) {
    router.pop();
    return;
  }
  final String location = router.state.uri.path;
  router.go(parent ?? parentLocationFor(location));
}

/// نفس شكل `BackButton` بالظبط، بس بالرجوع الآمن.
class AppBackButton extends StatelessWidget {
  const AppBackButton({super.key, this.parent, this.color});

  /// الأب اللي بنروح له لما مفيش ستاك. لو null، بيتحدد من المسار.
  final String? parent;

  final Color? color;

  @override
  Widget build(BuildContext context) {
    return BackButton(
      color: color,
      onPressed: () => appBack(context, parent: parent),
    );
  }
}
