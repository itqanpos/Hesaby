// lib/shared/layouts/app_navigation.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/providers/auth_provider.dart';
import '../../features/companies/domain/entities/company_member.dart';
import '../../features/companies/domain/entities/member_permission.dart';
import '../../features/companies/presentation/providers/company_context_provider.dart';
import '../../features/companies/presentation/providers/company_context_state.dart';
import '../../features/companies/presentation/providers/members_providers.dart';
import '../../features/custody/presentation/providers/custody_providers.dart';
import '../../core/app_config/app_config_provider.dart';
import '../widgets/role_gate.dart';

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
        color: Color(0xFF0F7B6C),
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
        color: Color(0xFF0F7B6C),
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

String _currentLocation(BuildContext context) {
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

class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Drawer(
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      backgroundColor: scheme.surface,
      child: const SafeArea(child: _NavigationBody()),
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

    final Color background = isActive ? scheme.onSurface.withValues(alpha: 0.06) : Colors.transparent;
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
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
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
          Text(
            'v1.1.0',
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
            ),
          ),
        ],
      ),
    );
  }
}
