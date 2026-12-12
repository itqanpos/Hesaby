// lib/shared/layouts/app_shell.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/operation_trigger.dart';
import '../../core/responsive/responsive_helper.dart';
import '../../features/admin/presentation/providers/admin_app_config_provider.dart';
import '../../features/admin/presentation/providers/platform_admin_provider.dart';
import '../../features/notifications/presentation/providers/notifications_live_provider.dart';
import '../../features/sales/presentation/providers/customers_live_provider.dart';
import '../widgets/company_status_banner.dart';
import '../widgets/sync_status_indicator.dart';
import '../widgets/update_available_prompt.dart';
import 'app_navigation.dart';

class AppShell extends ConsumerWidget {
  const AppShell({
    super.key,
    required this.body,
    this.appBar,
    this.bottomNavigationBar,
    this.floatingActionButton,
    this.backgroundColor,
    this.applyHorizontalPadding = true,
    this.constrainContentWidth = true,
    this.resizeToAvoidBottomInset = true,
    this.includeNavigation = true,
    this.hideAppBar = false,
  });

  final Widget body;
  final PreferredSizeWidget? appBar;
  final Widget? bottomNavigationBar;
  final Widget? floatingActionButton;
  final Color? backgroundColor;
  final bool applyHorizontalPadding;
  final bool constrainContentWidth;
  final bool resizeToAvoidBottomInset;
  final bool includeNavigation;

  /// يخفي شريط التطبيق ويسيب التنقّل الجانبي شغّال — بتستخدمه شاشة اللوحة
  /// على الويندوز عشان تكسب ارتفاع.
  final bool hideAppBar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // فتح قناة Realtime للإشعارات مع بداية أي شاشة جوه الـshell،
    // فجرس الإشعارات يتحدث لوحده بدل ما يحتاج فتح الصندوق.
    ref.watch(notificationsLiveProvider);

    // ونفس الشيء لأرصدة العملاء: أي حركة على الرصيد (فاتورة، مرتجع، دفعة،
    // تسوية) بتوصل للشاشات المفتوحة على طول بدل ما تحتاج إعادة تحميل.
    ref.watch(customersLiveProvider);

    final DeviceType deviceType = context.deviceType;
    final double horizontalPadding = applyHorizontalPadding
        ? ResponsiveHelper.horizontalPadding(deviceType)
        : 0;

    final bool isWide = deviceType == DeviceType.desktop ||
        deviceType == DeviceType.wideDesktop;

    final bool hasAppBar = appBar != null || hideAppBar;
    final bool showSidebar = includeNavigation && hasAppBar && isWide;
    final bool showDrawer = includeNavigation && hasAppBar && !isWide;

    // Material shows a drawer button instead of a back arrow on any Scaffold
    // that has a drawer, so on phones every pushed page lost its back
    // affordance. When the current route can pop we rebuild the bar with an
    // explicit back button and keep the drawer reachable from a menu action.
    final bool routeCanPop = ModalRoute.of(context)?.canPop ?? false;
    PreferredSizeWidget? effectiveAppBar = appBar;
    if (showDrawer && routeCanPop && appBar is AppBar) {
      final AppBar bar = appBar! as AppBar;
      if (bar.leading == null && bar.automaticallyImplyLeading) {
        effectiveAppBar = _appBarWithBack(bar);
      }
    }

    final AdminAppConfig? appConfig = ref.watch(adminAppConfigProvider).valueOrNull;
    final bool isAdmin = ref.watch(isPlatformAdminProvider);
    final bool underMaintenance = (appConfig?.maintenanceMode ?? false) && !isAdmin;

    if (underMaintenance) {
      return _MaintenanceView(message: appConfig?.maintenanceMessage ?? 'التطبيق تحت الصيانة.');
    }

    final Widget? announcementBanner =
        (appConfig?.announcementVisible ?? false) && (appConfig?.announcementText.isNotEmpty ?? false)
            ? _AnnouncementBanner(text: appConfig!.announcementText, severity: appConfig.announcementSeverity)
            : null;

    final Widget content = SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (announcementBanner != null) announcementBanner,
          const CompanyStatusBanner(),
          const SyncStatusIndicator(),
          const UpdateAvailablePrompt(),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: constrainContentWidth ? ResponsiveHelper.contentMaxWidth : double.infinity,
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
                  child: body,
                ),
              ),
            ),
          ),
        ],
      ),
    );

    final Widget scaffold = Scaffold(
      backgroundColor: backgroundColor,
      appBar: hideAppBar ? null : effectiveAppBar,
      drawer: showDrawer ? const AppDrawer() : null,
      bottomNavigationBar: bottomNavigationBar,
      floatingActionButton: floatingActionButton,
      resizeToAvoidBottomInset: resizeToAvoidBottomInset,
      body: showSidebar
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const AppSidebar(),
                Expanded(child: content),
              ],
            )
          : content,
    );

    return OperationTriggerScope(child: scaffold);
  }
}

/// Copy of [bar] with a back button as leading and the drawer moved to an
/// action, so a pushed page has both "go back" and the navigation menu.
AppBar _appBarWithBack(AppBar bar) {
  return AppBar(
    title: bar.title,
    leading: BackButton(color: bar.foregroundColor),
    automaticallyImplyLeading: bar.automaticallyImplyLeading,
    actions: <Widget>[
      ...?bar.actions,
      Builder(
        builder: (BuildContext context) => IconButton(
          tooltip: 'القائمة',
          icon: const Icon(Icons.menu),
          onPressed: () => Scaffold.of(context).openDrawer(),
        ),
      ),
    ],
    bottom: bar.bottom,
    backgroundColor: bar.backgroundColor,
    foregroundColor: bar.foregroundColor,
    elevation: bar.elevation,
    shadowColor: bar.shadowColor,
    surfaceTintColor: bar.surfaceTintColor,
    shape: bar.shape,
    centerTitle: bar.centerTitle,
    titleSpacing: bar.titleSpacing,
    titleTextStyle: bar.titleTextStyle,
    toolbarHeight: bar.toolbarHeight,
    leadingWidth: bar.leadingWidth,
    flexibleSpace: bar.flexibleSpace,
    systemOverlayStyle: bar.systemOverlayStyle,
    scrolledUnderElevation: bar.scrolledUnderElevation,
  );
}

class _MaintenanceView extends StatelessWidget {
  const _MaintenanceView({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Scaffold(
      backgroundColor: scheme.surface,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    width: 96, height: 96,
                    decoration: BoxDecoration(color: scheme.primaryContainer, borderRadius: BorderRadius.circular(28)),
                    child: Icon(Icons.engineering_outlined, size: 56, color: scheme.onPrimaryContainer),
                  ),
                  const SizedBox(height: 24),
                  Text('التطبيق تحت الصيانة', style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800), textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  Text(message, style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant), textAlign: TextAlign.center),
                  const SizedBox(height: 24),
                  Text('سنعود قريباً — شكراً لصبركم.', style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant, fontStyle: FontStyle.italic), textAlign: TextAlign.center),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AnnouncementBanner extends StatelessWidget {
  const _AnnouncementBanner({required this.text, required this.severity});
  final String text;
  final String severity;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color bg; final Color fg; final IconData icon;

    switch (severity) {
      case 'critical': bg = const Color(0xFFC62828); fg = Colors.white; icon = Icons.dangerous_outlined; break;
      case 'warning': bg = const Color(0xFFF9A825); fg = Colors.black87; icon = Icons.warning_amber_outlined; break;
      case 'info':
      default: bg = const Color(0xFF0288D1); fg = Colors.white; icon = Icons.info_outline; break;
    }

    return Material(
      color: bg,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: <Widget>[
            Icon(icon, color: fg, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(text, style: theme.textTheme.bodyMedium?.copyWith(color: fg, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ),
    );
  }
}
