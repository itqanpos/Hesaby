// lib/shared/layouts/app_navigation.dart

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/version/app_version_text.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/providers/auth_provider.dart';
import '../../features/companies/domain/entities/company_member.dart';
import '../../features/companies/domain/entities/member_permission.dart';
import '../../features/companies/presentation/providers/company_context_provider.dart';
import '../../features/companies/presentation/providers/company_context_state.dart';
import '../../features/companies/presentation/providers/members_providers.dart';
import '../../features/custody/presentation/providers/custody_providers.dart';
import '../../core/network/network_status_provider.dart';
import '../../app/theme/app_colors.dart';
import 'nav_glyph.dart';
import '../../core/app_config/app_config_provider.dart';
import '../widgets/role_gate.dart';

/// حبر مقروء فوق لون: أبيض لو التباين معاه ≥ 4.5 (WCAG AA للنص العادي)،
/// وإلا الحبر الغامق. ألوان العناصر فيها ألوان فاتحة (برتقالي #EF6C00،
/// أزرق #0288D1) أبيض عليها تباينه 2.74 و3.28 — أقل من AA.
Color _inkOn(Color background, ColorScheme scheme) =>
    _contrastRatio(Colors.white, background) >= 4.5
        ? Colors.white
        : scheme.onSurface;

double _relativeLuminance(Color c) {
  double channel(double v) => v <= 0.03928
      ? v / 12.92
      : ((v + 0.055) / 1.055) * ((v + 0.055) / 1.055) * 1.055;
  return 0.2126 * channel(c.r) +
      0.7152 * channel(c.g) +
      0.0722 * channel(c.b);
}

double _contrastRatio(Color a, Color b) {
  final double la = _relativeLuminance(a);
  final double lb = _relativeLuminance(b);
  final double hi = la > lb ? la : lb;
  final double lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

// ============================================================================
// Destinations
// ============================================================================

@immutable
class _NavDestination {
  const _NavDestination({
    required this.label,
    required this.path,
    required this.icon,
    required this.color,
    this.requiredPermission,
    this.requiredRoles,
    this.featureFlagKey,
    this.countsPendingRequests = false,
  });

  final String label;
  final String path;
  final IconData icon;
  final Color color;
  final String? requiredPermission;

  /// أدوار مسموح لها بالعنصر ده. المالك بيمرّ دايمًا.
  final List<String>? requiredRoles;
  final String? featureFlagKey;

  /// البند ده بيعرض عدد الطلبات المعلّقة كشارة (طلبات توريد البضاعة).
  final bool countsPendingRequests;
}

@immutable
class _NavSection {
  const _NavSection({required this.title, required this.items});
  final String title;
  final List<_NavDestination> items;
}

const List<_NavSection> _sections = <_NavSection>[
  _NavSection(
    title: 'الرئيسية',
    items: <_NavDestination>[
      _NavDestination(
        label: 'لوحة التحكم',
        path: '/',
        icon: Icons.space_dashboard_outlined,
        color: Color(0xFF0288D1),
      ),
      // الإشعارات اتشالت من السايد بار: الصفحة موجودة ووصلها من أيقونة الجرس.
      _NavDestination(
        label: 'نقطة البيع',
        path: '/pos',
        icon: Icons.point_of_sale_outlined,
        color: AppColors.accent,
        requiredPermission: MemberPermission.posUse,
        featureFlagKey: 'pos',
      ),
      // عهدتي اتشالت من السايد بار: نفس الصفحة موجودة كتبويب في صفحة الفريق،
      // والمسار /custody/me لسه شغال لأي حد يوصله بالرابط.
    ],
  ),
  _NavSection(
    title: 'المتجر',
    items: <_NavDestination>[
      _NavDestination(
        label: 'المنتجات',
        path: '/products',
        icon: Icons.inventory_2_outlined,
        color: AppColors.accent,
        requiredPermission: MemberPermission.productsView,
      ),
      _NavDestination(
        label: 'المخزون',
        path: '/inventory',
        icon: Icons.warehouse_outlined,
        color: Color(0xFF5E35B1),
        requiredPermission: MemberPermission.inventoryView,
        featureFlagKey: 'inventory',
      ),
      _NavDestination(
        label: 'الفواتير',
        path: '/sales',
        icon: Icons.receipt_long_outlined,
        color: Color(0xFF6A1B9A),
        requiredPermission: MemberPermission.salesView,
      ),
      _NavDestination(
        label: 'المشتريات',
        path: '/purchases',
        icon: Icons.shopping_bag_outlined,
        color: Color(0xFF0288D1),
        requiredPermission: MemberPermission.purchasesView,
        featureFlagKey: 'purchases',
      ),
      _NavDestination(
        label: 'طلبات توريد البضاعة',
        path: '/custody/requests',
        icon: Icons.request_page_outlined,
        color: Color(0xFF00796B),
        // نفس شرط `admin_list_stock_requests`: مالك/أدمن/مدير.
        requiredRoles: <String>['owner', 'admin', 'manager'],
        countsPendingRequests: true,
      ),
      _NavDestination(
        label: 'المرتجعات',
        path: '/returns',
        icon: Icons.assignment_return_outlined,
        color: Color(0xFF00838F),
        requiredPermission: MemberPermission.returnsView,
      ),
      _NavDestination(
        label: 'الخزنة',
        path: '/cash',
        icon: Icons.account_balance_wallet_outlined,
        color: Color(0xFFEF6C00),
      ),
    ],
  ),
  _NavSection(
    title: 'البيانات',
    items: <_NavDestination>[
      _NavDestination(
        label: 'العملاء',
        path: '/customers',
        icon: Icons.people_outline,
        color: Color(0xFFEF6C00),
        requiredPermission: MemberPermission.customersView,
      ),
      _NavDestination(
        label: 'الموردون',
        path: '/suppliers',
        icon: Icons.local_shipping_outlined,
        color: Color(0xFF00838F),
        requiredPermission: MemberPermission.suppliersView,
      ),
      // الفريق جنب العملاء والموردين: كلهم ناس الشركة بتتعامل معاهم، وصاحب
      // المحل بيدوّر على مناديبه في نفس المكان. الصفحة نفسها مالهاش بوابة
      // صلاحية لحد دلوقتي (كانت بتتفتح من الإعدادات للكل)، فالعنصر ده مش
      // بيوسّع الوصول — بس بيخلّيه يتلاقى.
      _NavDestination(
        label: 'الفريق',
        path: '/employees',
        icon: Icons.groups_outlined,
        color: Color(0xFF6A1B9A),
        requiredPermission: MemberPermission.employeesView,
        requiredRoles: teamPageRoles,
      ),
      _NavDestination(
        label: 'المحاسبة',
        path: '/accounting',
        icon: Icons.calculate_outlined,
        color: Color(0xFF00695C),
        requiredPermission: MemberPermission.accountingView,
      ),
      _NavDestination(
        label: 'التقارير',
        path: '/reports',
        icon: Icons.analytics_outlined,
        color: Color(0xFFB71C1C),
        requiredPermission: MemberPermission.reportsView,
        featureFlagKey: 'reports',
      ),
      // الأهداف والعمولات بقت تبويب في صفحة الفريق (لكل مندوب على حدة).
      // المسار /targets لسه شغال، والمندوب بيشوف أرقامه منه.
    ],
  ),
  _NavSection(
    title: 'النظام',
    items: <_NavDestination>[
      _NavDestination(
        label: 'الإعدادات',
        path: '/settings',
        icon: Icons.settings_outlined,
        color: Color(0xFF455A64),
      ),
    ],
  ),
];

// ============================================================================
// Helpers
// ============================================================================

/// الصفحة الحالية اللي القايمة بتعلّم عليها.
///
/// `GoRouterState.of` بترجّع حالة الراوت اللي فوق الـcontext، ولو الـshell
/// مبني بره سكوب الراوت (زي `MaterialApp.router`)، بترمي وكنّا بنرجع '/'.
/// و'/' هو مسار لوحة التحكم — فكانت هي دايمًا اللي متعلّم عليها، حتى وإنت
/// على التقارير. الراوتر نفسه عنده العنوان الحقيقي دايمًا.
String _currentLocation(BuildContext context) {
  try {
    final Uri uri = GoRouter.of(context).routerDelegate.currentConfiguration.uri;
    if (uri.path.isNotEmpty) {
      return uri.path;
    }
  } on Object {
    // مفيش راوتر (شاشة اختبار أو معاينة) — بنكمل على البديل.
  }
  try {
    return GoRouterState.of(context).matchedLocation;
  } on Object {
    return '/';
  }
}

bool _isActive(String location, String path) {
  if (path == '/') {
    return location == '/';
  }
  return location == path || location.startsWith('$path/');
}

List<_NavSection> _visibleSections(WidgetRef ref) {
  final AsyncValue<CompanyMember?> memberAsync = ref.watch(currentMemberProvider);
  final appConfig = ref.watch(appConfigProvider).valueOrNull;
  final flags = appConfig?.featureFlags ?? <String, dynamic>{};

  bool isFeatureEnabled(String? key) {
    if (key == null) return true;
    return flags[key] as bool? ?? true;
  }

  final List<_NavSection> result = <_NavSection>[];

  if (memberAsync.isLoading && !memberAsync.hasValue) {
    result.addAll(_sections);
  } else {
    final CompanyMember? member = memberAsync.valueOrNull;
    
    for (final _NavSection section in _sections) {
      final List<_NavDestination> visible = section.items.where((d) {
        // المالك بيمرّ دايمًا: صلاحية مسحوبة ما تقدرش تقفل عليه شركته.
        if (d.requiredPermission != null &&
            member != null &&
            !member.isOwner &&
            !member.hasPermission(d.requiredPermission!)) {
          return false;
        }
        if (d.requiredRoles != null &&
            member != null &&
            !member.isOwner &&
            !d.requiredRoles!.contains(member.role)) {
          return false;
        }
        if (!isFeatureEnabled(d.featureFlagKey)) {
          return false;
        }
        return true;
      }).toList(growable: false);

      if (visible.isNotEmpty) {
        result.add(_NavSection(title: section.title, items: visible));
      }
    }
  }

  return result;
}

// ============================================================================
// Sidebar (wide screens)
// ============================================================================

class AppSidebar extends StatelessWidget {
  const AppSidebar({super.key});
  static const double width = 260;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: scheme.surface,
        border: BorderDirectional(
          end: BorderSide(color: scheme.outlineVariant, width: 0.5),
        ),
      ),
      child: const SafeArea(child: _NavigationBody()),
    );
  }
}

// ============================================================================
// Drawer (mobile / tablet)
// ============================================================================

// ============================================================================
// Mobile drawer
// ============================================================================

/// السايد بار على الموبايل بس.
///
/// `app_shell` بيبنيه لما الشاشة مش عريضة. نفس بالِت [AppSidebar] والهيدر:
/// سطح فاتح، حد `outlineVariant`، حبر `onSurface`، والعنصر المفعّل pill
/// `drawerActivePill` بشريط بلون العنصر على حرف السطر. عرضه 78% من الشاشة
/// بحد أقصى 308px.
class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  /// عرض الـdrawer: نسبة من عرض الشاشة، وبحد أقصى بالبكسل.
  static const double widthFactor = 0.78;
  static const double maxWidth = 308;

  @override
  Widget build(BuildContext context) {
    final double width = math.min(
      MediaQuery.sizeOf(context).width * widthFactor,
      maxWidth,
    );

    // الدرج بقى بنفس بالِت الهيدر: سطح فاتح + حد hairline بلون الحدود.
    // الظل اتشال لأن الفصل بقى بالحد زي الهيدر بالظبط.
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Drawer(
      width: width,
      elevation: 0,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      backgroundColor: scheme.surface,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: BorderDirectional(
            end: BorderSide(color: scheme.outlineVariant, width: 0.5),
          ),
        ),
        child: const SafeArea(child: _MobileDrawerBody()),
      ),
    );
  }
}

class _MobileDrawerBody extends ConsumerWidget {
  const _MobileDrawerBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String location = _currentLocation(context);
    final List<_NavSection> visible = _visibleSections(ref);
    final int itemCount = visible.fold<int>(
      0,
      (int sum, _NavSection section) => sum + section.items.length,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const _MobileDrawerHeader(),
        Expanded(
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              // المطلوب: كل العناصر تدخل من غير سكرول على 360×800. لو
              // المساحة ضيقة بنقص ارتفاع العنصر (مش حجم الخط).
              const double sectionHeight = 24;
              // كل عنصر عليه 1px فوق و1px تحت (مسافة بين العناصر).
              const double rowPadding = 1;
              final double available =
                  constraints.maxHeight - sectionHeight * visible.length;
              final double perItem =
                  itemCount == 0 ? 40 : available / itemCount;
              final double itemHeight =
                  (perItem - rowPadding * 2).clamp(28.0, 38.0);

              final Widget list = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (final _NavSection section in visible)
                    ...<Widget>[
                      SizedBox(
                        height: sectionHeight,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(18, 7, 18, 3),
                          child: Text(
                            section.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      for (final _NavDestination destination in section.items)
                        _MobileNavTile(
                          destination: destination,
                          isActive: _isActive(location, destination.path),
                          height: itemHeight,
                        ),
                    ],
                ],
              );

              final double needed = (itemHeight + rowPadding * 2) * itemCount +
                  sectionHeight * visible.length;
              if (needed <= constraints.maxHeight) return list;
              return SingleChildScrollView(child: list);
            },
          ),
        ),
        const _MobileDrawerFooter(),
      ],
    );
  }
}

class _MobileDrawerHeader extends ConsumerWidget {
  const _MobileDrawerHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final CompanyContextState ctx = ref.watch(companyContextProvider);

    final String? branchName = ctx.currentBranch?.name;
    final String? companyName = ctx.currentCompany?.name;
    final String subtitle = <String>[
      if (branchName != null && branchName.isNotEmpty) branchName,
      if (companyName != null && companyName.isNotEmpty) companyName,
    ].join(' · ');

    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: scheme.primary,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: NavGlyph(
                shape: navGlyphLogo,
                color: scheme.onPrimary,
                size: 22,
                strokeWidth: 1.6,
              ),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  'حسابي',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                  ),
                ),
                if (subtitle.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 10,
                        height: 1.3,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          _DrawerCloseButton(),
        ],
      ),
    );
  }
}

class _DrawerCloseButton extends StatelessWidget {
  const _DrawerCloseButton();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'إغلاق القائمة',
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: () => Scaffold.maybeOf(context)?.closeDrawer(),
        child: SizedBox(
          width: 32,
          height: 32,
          child: Center(
            child: NavGlyph(
              shape: navGlyphClose,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              size: 17,
              strokeWidth: 2,
            ),
          ),
        ),
      ),
    );
  }
}

class _MobileNavTile extends StatelessWidget {
  const _MobileNavTile({
    required this.destination,
    required this.isActive,
    required this.height,
  });

  final _NavDestination destination;
  final bool isActive;
  final double height;

  @override
  Widget build(BuildContext context) {
    final Color color = destination.color;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final NavGlyphShape? shape = navGlyphShapes[destination.label];

    // نفس قيم [AppSidebar] بالظبط: chip بلون العنصر، والمفعّل أغمق شوية
    // والأيقونة بلونها الكامل، وغير المفعّل أفتح.
    final Color chipBackground =
        isActive ? color.withValues(alpha: 0.16) : color.withValues(alpha: 0.10);
    final Color glyphColor =
        isActive ? color : color.withValues(alpha: 0.75);

    final Widget glyph = shape == null
        ? Icon(destination.icon, size: 18, color: glyphColor)
        : NavGlyph(shape: shape, color: glyphColor, size: 18);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
      child: Material(
        color: isActive ? AppColors.drawerActivePill : Colors.transparent,
        borderRadius: BorderRadius.circular(11),
        child: InkWell(
          borderRadius: BorderRadius.circular(11),
          onTap: () {
            // الترتيب مهم: بنمسك الراوتر والـScaffold قبل أي حاجة، وبننقّل
            // الأول وبعدين نقفل القايمة. العكس (قفل ثم go على نفس الـcontext)
            // بيستخدم context بيتفكّك مع أنيميشن القفل، والتنقّل بيضيع أو
            // بيرمي — وده اللي بيخلي الضغط على العنصر مايدخّلش أي صفحة.
            final GoRouter router = GoRouter.of(context);
            final ScaffoldState? scaffold = Scaffold.maybeOf(context);
            // نقفل القايمة الأول وبعدين ننقل: go بتفكّ الصفحة اللي فيها
            // القايمة، فلو قفلناها بعدها بنبقى بنقفل قايمة صفحة اتهدّت
            // (FocusScopeNode used after dispose). الراوتر متخزّن في متغيّر
            // قبل القفل، فمش محتاجين الـcontext بعد كده.
            scaffold?.closeDrawer();
            // بنروح لجذر القسم **دايمًا** — حتى لو إحنا جوّاه. الضغط على
            // «المحاسبة» وإنت في «ميزان المراجعة» لازم يرجّعك لجذر المحاسبة،
            // مش يسيبك مكانك. go بتبدّل المكدس كله، فالصفحات الفرعية اللي
            // فوق بتتشال وترجع للجذر.
            router.go(destination.path);
          },
          child: Stack(
            children: <Widget>[
              if (isActive)
                // شريط الحرف: على اليمين في RTL.
                PositionedDirectional(
                  start: 0,
                  top: 9,
                  bottom: 9,
                  child: Container(
                    width: 3.5,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              SizedBox(
                height: height,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    children: <Widget>[
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: chipBackground,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Center(child: glyph),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          destination.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight:
                                isActive ? FontWeight.w800 : FontWeight.w500,
                            color: isActive
                                ? scheme.onSurface
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      if (destination.countsPendingRequests)
                        _MobilePendingBadge(color: color),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MobilePendingBadge extends ConsumerWidget {
  const _MobilePendingBadge({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final int count = ref.watch(pendingStockRequestsCountProvider);
    if (count <= 0) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsetsDirectional.only(start: 6),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '$count',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: _inkOn(color, Theme.of(context).colorScheme),
        ),
      ),
    );
  }
}

class _MobileDrawerFooter extends ConsumerWidget {
  const _MobileDrawerFooter();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool online = ref.watch(isOnlineProvider);

    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: online ? const Color(0xFF4CD08A) : const Color(0xFFF0A23C),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 7),
          Text(
            online ? 'متصل بالخادم' : 'غير متصل',
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 10.5,
            ),
          ),
          const Spacer(),
          // نفس مصدر صفحة الدخول: نسخة البناء الفعلية من المنصة، مش رقم
          // مكتوب بالإيد بيفضل قديم بعد كل إصدار.
          AppVersionText(
            prefix: 'v',
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 10.5),
          ),
        ],
      ),
    );
  }
}
// ============================================================================
// Shared body
// ============================================================================

class _NavigationBody extends ConsumerStatefulWidget {
  const _NavigationBody();

  @override
  ConsumerState<_NavigationBody> createState() => _NavigationBodyState();
}

class _NavigationBodyState extends ConsumerState<_NavigationBody> {
  /// The nav is taller than a short window (720px shows about eleven of the
  /// fourteen destinations), so it has to scroll. On web a list scrolls only
  /// with the wheel and gives no hint that anything is below the fold, so the
  /// scrollbar stays visible.
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  // ارتفاع تقريبي للعنصر ورأس القسم — بيستخدم في تمرير القائمة للعنصر النشط.
  static const double _tileExtent = 52;
  static const double _sectionHeaderExtent = 34;
  String? _revealedFor;

  /// يمرّر القائمة مرة واحدة لكل مسار عشان العنصر النشط يبان.
  void _revealActive(List<_NavSection> visible, String location) {
    double offset = 4;
    bool found = false;
    for (final _NavSection section in visible) {
      offset += _sectionHeaderExtent;
      for (final _NavDestination destination in section.items) {
        if (_isActive(location, destination.path)) {
          found = true;
          break;
        }
        offset += _tileExtent;
      }
      if (found) {
        break;
      }
    }
    if (!found) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_controller.hasClients) {
        return;
      }
      final ScrollPosition position = _controller.position;
      final double target =
          (offset - (position.viewportDimension - _tileExtent) / 2)
              .clamp(0.0, position.maxScrollExtent);
      if ((_controller.offset - target).abs() > 4) {
        _controller.jumpTo(target);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final String location = _currentLocation(context);
    final List<_NavSection> visible = _visibleSections(ref);
    if (_revealedFor != location) {
      _revealedFor = location;
      _revealActive(visible, location);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const _Header(),
        Divider(height: 1, color: scheme.outlineVariant.withValues(alpha: 0.6)),
        Expanded(
          child: Scrollbar(
            controller: _controller,
            thumbVisibility: true,
            child: ListView(
              controller: _controller,
              padding: const EdgeInsets.only(top: 4, bottom: 12),
              children: <Widget>[
                for (final _NavSection section in visible)
                  _SectionGroup(section: section, location: location),
              ],
            ),
          ),
        ),
        Divider(height: 1, color: scheme.outlineVariant.withValues(alpha: 0.6)),
        const _Footer(),
      ],
    );
  }
}

// ============================================================================
// Header
// ============================================================================

class _Header extends ConsumerWidget {
  const _Header();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final CompanyContextState ctx = ref.watch(companyContextProvider);
    final AuthState auth = ref.watch(authProvider);

    final String companyName = ctx.currentCompany?.name ?? 'حسابي';
    final String? branchName = ctx.currentBranch?.name;
    final String? email = auth.session?.email;

    final List<String> meta = <String>[];
    if (branchName != null && branchName.isNotEmpty) meta.add(branchName);
    if (email != null && email.isNotEmpty) meta.add(email);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Row(
        children: <Widget>[
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: scheme.primary,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.point_of_sale_outlined, color: scheme.onPrimary, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  companyName,
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (meta.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    meta.join(' · '),
                    style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// Section & Tile
// ============================================================================

class _SectionGroup extends ConsumerWidget {
  const _SectionGroup({required this.section, required this.location});
  final _NavSection section;
  final String location;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 6),
            child: Text(
              section.title.toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
                fontWeight: FontWeight.w800,
                letterSpacing: 1.4,
                fontSize: 10,
              ),
            ),
          ),
          for (final _NavDestination destination in section.items)
            _NavigationTile(
              destination: destination,
              isActive: _isActive(location, destination.path),
              badgeCount: destination.countsPendingRequests
                  ? ref.watch(pendingStockRequestsCountProvider)
                  : 0,
            ),
        ],
      ),
    );
  }
}

class _NavigationTile extends StatelessWidget {
  const _NavigationTile({
    required this.destination,
    required this.isActive,
    this.badgeCount = 0,
  });
  final _NavDestination destination;
  final bool isActive;
  final int badgeCount;

  void _handleTap(BuildContext context) {
    if (isActive) return;
    context.go(destination.path);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    // نفس pill العنصر المفعّل في الدرج — واضح على السطح الفاتح.
    final Color background = isActive ? AppColors.drawerActivePill : Colors.transparent;
    final Color badgeBackground = isActive ? destination.color.withValues(alpha: 0.16) : destination.color.withValues(alpha: 0.10);
    final Color iconColor = isActive ? destination.color : destination.color.withValues(alpha: 0.75);
    final Color titleColor = isActive ? scheme.onSurface : scheme.onSurfaceVariant;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => _handleTap(context),
          child: Stack(
            children: <Widget>[
              if (isActive)
                PositionedDirectional(
                  start: 0, top: 8, bottom: 8,
                  child: Container(
                    width: 3,
                    decoration: BoxDecoration(
                      color: destination.color,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 32, height: 32,
                      decoration: BoxDecoration(
                        color: badgeBackground,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(destination.icon, size: 18, color: iconColor),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        destination.label,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                          color: titleColor,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (badgeCount > 0) ...<Widget>[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: destination.color,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$badgeCount',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: _inkOn(destination.color, scheme),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// Footer
// ============================================================================

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: <Widget>[
          Container(width: 6, height: 6, decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle)),
          const SizedBox(width: 8),
          Text('حسابي', style: theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w700, color: scheme.onSurfaceVariant)),
          const Spacer(),
          AppVersionText(
            prefix: 'v',
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
            ),
          ),
        ],
      ),
    );
  }
}
