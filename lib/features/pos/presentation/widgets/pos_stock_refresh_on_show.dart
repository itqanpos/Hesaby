// lib/features/pos/presentation/widgets/pos_stock_refresh_on_show.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/navigation/app_route_observer.dart';
import '../../../warehouses/presentation/providers/pos_warehouse_provider.dart';

/// بيجدّد شارة كمية نقطة البيع كل مرة الشاشة تظهر.
///
/// الشارة بتقرا من مزوّدين مش autoDispose (`posStockMapProvider` و
/// `warehouseStockProvider`)، فأرقامهم بتفضل في الذاكرة طول عمر التطبيق. أي
/// كتابة مخزون من نفس الجلسة بتعمل invalidate وبس، لكن:
///   * شراء أو تحويل بيتعمل من **جهاز تاني** — مفيش إبطال بيوصل هنا؛
///   * أو الشاشة اتقفلت واتفتحت تاني (`go` مش `push`) — المزوّد لسه شايل رقمه
///     القديم.
/// في الحالتين الكاشير كان بيشوف كمية قديمة لحد reload كامل. الودجت ده بيجدّد
/// مرة واحدة عند كل ظهور: أول بناء، والرجوع من شاشة كانت فوقه، ورجوع التطبيق
/// من الخلفية. مش realtime ومفيش polling — نداء واحد لكل ظهور.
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
    }
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// رجع من شاشة كانت مفتوحة فوقه.
  @override
  void didPopNext() => _refreshStock();

  /// التطبيق رجع من الخلفية (موبايل/PWA).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshStock();
  }

  void _refreshStock() {
    if (!mounted) return;
    ref.invalidate(posStockMapProvider);
    ref.invalidate(warehouseStockProvider);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
