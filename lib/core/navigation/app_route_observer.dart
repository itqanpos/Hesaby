// lib/core/navigation/app_route_observer.dart

import 'package:flutter/widgets.dart';

/// مراقب المسارات العام.
///
/// بيسمح لأي شاشة تعرف إنها **رجعت تبان** (`RouteAware.didPopNext`) من غير ما
/// تمسك الراوتر بنفسها. مستخدم في نقطة البيع: الشارة بتحتاج تتحدّث لما
/// الكاشير يرجع للشاشة بعد ما يعمل حاجة في شاشة تانية (شراء مثلًا)، وساعتها
/// مفيش إبطال محلي بيوصل للشاشة لو الحاجة اتعملت من جهاز تاني.
final RouteObserver<ModalRoute<void>> appRouteObserver =
    RouteObserver<ModalRoute<void>>();
