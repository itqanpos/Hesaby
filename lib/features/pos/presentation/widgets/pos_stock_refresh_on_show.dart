// lib/features/pos/presentation/widgets/pos_stock_refresh_on_show.dart

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/navigation/app_route_observer.dart';
import '../providers/pos_stock_live_provider.dart';

/// بيخلّي شارة كمية نقطة البيع محدّثة طول ما الشاشة مفتوحة.
///
/// تلات طبقات، كل واحدة بتغطي حالة مختلفة:
///   1. **اشتراك لحظي** (`posStockLiveProvider`) على حركات مخزون الفرع — بيغطي
///      الفاتورة اللي بتتعمل من **تاب تاني أو جهاز تاني** والشاشة سايبها
///      مفتوحة. بيفتح مع الشاشة ويتقفل معاها.
///   2. **تحديث عند الظهور** — أول فتح بعد زيارة سابقة، والرجوع من شاشة كانت
///      فوقها، ورجوع التطبيق من الخلفية.
///   3. **نبضة كل دقيقة** طول ما الشاشة ظاهرة — شبكة أمان لو الجدول مش في
///      publication بتاع Realtime أو القناة وقعت.
///
/// مفيش polling في الخلفية ولا والشاشة متغطية بشاشة تانية: النبضة بتقف.
class PosStockRefreshOnShow extends ConsumerStatefulWidget {
  const PosStockRefreshOnShow({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<PosStockRefreshOnShow> createState() =>
      _PosStockRefreshOnShowState();
}

class _PosStockRefreshOnShowState extends ConsumerState<PosStockRefreshOnShow>
    with WidgetsBindingObserver, RouteAware {
  bool _refreshedOnMount = false;
  bool _routeVisible = true;
  bool _appVisible = true;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ModalRoute<void>? route = ModalRoute.of<void>(context);
    if (route != null) appRouteObserver.subscribe(this, route);

    // قبل أول بناء: لو المزوّد موجود من زيارة سابقة بيتنفّض، ولو دي أول مرة
    // بيتعمل فيها فهو لسه مش موجود فالإبطال مش بيعمل نداء زيادة.
    // (مش في initState: الـConsumerState مابيقدرش يوصل للـcontainer قبل
    // didChangeDependencies.)
    if (!_refreshedOnMount) {
      _refreshedOnMount = true;
      _refreshStock();
      _poll = Timer.periodic(kPosStockPollInterval, (_) {
        if (_routeVisible && _appVisible) _refreshStock();
      });
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    appRouteObserver.unsubscribe(this);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// شاشة تانية اتفتحت فوقه — النبضة بتقف لحد ما نرجع.
  @override
  void didPushNext() => _routeVisible = false;

  /// رجع من شاشة كانت مفتوحة فوقه.
  @override
  void didPopNext() {
    _routeVisible = true;
    _refreshStock();
  }

  /// التطبيق رجع من الخلفية (موبايل/PWA).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final bool visible = state == AppLifecycleState.resumed;
    final bool wasVisible = _appVisible;
    _appVisible = visible;
    if (visible && !wasVisible) _refreshStock();
  }

  void _refreshStock() {
    if (!mounted) return;
    invalidatePosStockProviders(ref.invalidate);
  }

  @override
  Widget build(BuildContext context) {
    // بيمسك الاشتراك اللحظي طول ما الشاشة مفتوحة (autoDispose بيتقفل معاها).
    ref.watch(posStockLiveProvider);
    return widget.child;
  }
}
