// lib/shared/layouts/app_shell.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../core/network/operation_trigger.dart';
import '../../core/responsive/responsive_helper.dart';
import '../../core/app_config/app_config_provider.dart';
import '../../features/app_update/presentation/widgets/update_available_banner.dart';
import '../../features/companies/domain/entities/company_device.dart';
import '../../features/companies/presentation/providers/company_devices_providers.dart';
import '../../features/notifications/presentation/providers/notifications_live_provider.dart';
import '../../features/sales/presentation/providers/customers_live_provider.dart';
import '../widgets/company_status_banner.dart';
import '../widgets/device_limit_gate.dart';
import '../widgets/sync_status_indicator.dart';
import '../widgets/offline_mode_banner.dart';
import 'app_navigation.dart';
import 'app_top_bar.dart';
import 'page_action.dart';
import '../navigation/app_back.dart';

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
    this.pageActions = const <PageAction>[],
    this.appBarSubtitle,
    this.enforceDeviceLimit = true,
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

  /// إجراءات الصفحة في الهيدر. بتوصل للشريط الموحّد [AppTopBar] اللي بيحوّلها
  /// لزرار واحد أو قايمة «إجراءات» — الشاشة مش بتحط أيقونات بنفسها.
  ///
  /// الشاشة اللي بتستخدم `AppShell` بتاخد الشريط الموحّد على الموبايل دايمًا،
  /// وبتاخده على الديسكتوب كمان لما تبعت `pageActions` — عشان الإجراءات
  /// تتحوّل لنفس الزرار على كل المقاسات.
  final List<PageAction> pageActions;

  /// سطر فرعي تحت العنوان في الشريط الموحّد (مثال: «مندوب · الفرع»).
  final String? appBarSubtitle;

  /// حجب التطبيق لو السيرفر رفض الجهاز (حد أجهزة الباقة).
  ///
  /// `false` لشاشة «إدارة الأجهزة» بس: هي الشاشة الوحيدة اللي لازم تتفتح
  /// والحجب شغال، عشان المستخدم يقدر يشيل جهاز قديم ويفضّي مكان.
  final bool enforceDeviceLimit;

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

    // حد أجهزة الباقة: السيرفر هو اللي بيقرر لو فيه مكان للجهاز ده.
    //
    // الحجب بيحصل **قبل** أي حاجة تانية، فالصفحة اللي وراه ما بتتبنيش
    // وبيانات الشركة ما بتتحمّلش.
    //
    // الحجب مشروط برد واضح من السيرفر `allowed: false` وبس:
    //   • لسه بيحمّل → المحتوى بيظهر عادي
    //   • استثناء/تايم أوت/شبكة مقطوعة → المحتوى بيظهر عادي (fail-open)
    //   • مفيش شركة أو مفيش مستخدم → الدالة بترجّع null، مفيش فحص
    // يعني مستحيل حد يتقفل بره التطبيق بسبب مشكلة شبكة.
    if (enforceDeviceLimit) {
      final DeviceRegistrationResult? registration =
          ref.watch(deviceRegistrationProvider).valueOrNull;
      if (registration != null && !registration.allowed) {
        return DeviceLimitGate(result: registration);
      }
    }


    // شل جوه شل: الصفحة المدمجة (زي تاب «الحضور» جوه «الفريق») بتبني
    // AppShell بتاعها جوه AppShell الأب، فالأشرطة العامة كانت بتترسم مرتين
    // (بانر التجربة كان بيطلع مرتين فوق بعض). الشل الخارجي بس هو اللي
    // بيرسمها.
    final bool insideAnotherShell =
        context.dependOnInheritedWidgetOfExactType<AppShellScope>() != null;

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
    // explicit back button instead.
    // مش بنستخدم canPop: القايمة نفسها بتضيف LocalHistoryEntry على الراوت،
    // فبمجرد ما تتفتح canPop بيبقى true والصفحة تتعامل كإنها متدفّعة —
    // الـdrawer بيتشال من الشجرة وهو مفتوح (والفريمورك بيرمي
    // FocusScopeNode used after dispose). «فوقها صفحة تانية» =
    // الراوت مش أول راوت في الستاك.
    final ModalRoute<Object?>? currentRoute = ModalRoute.of(context);
    final bool routeCanPop = currentRoute != null && !currentRoute.isFirst;
    // قاعدة محمد: الصفحة اللي ليها زرار رجوع مالهاش زرار قايمة. وبنشيل
    // `Scaffold.drawer` نفسه، فالسحب من الجنب بيتقفل كمان مش بس الأيقونة.
    final bool allowDrawer = showDrawer && !routeCanPop;
    PreferredSizeWidget? effectiveAppBar = appBar;
    // على الموبايل كل الشاشات بتاخد الشريط الموحّد [AppTopBar]. الشاشات اللي
    // عندها شريط مخصص (بحث/فلاتر) بترجع زي ما هي من غير تغيير.
    if (appBar is AppBar && (showDrawer || pageActions.isNotEmpty)) {
      final AppBar bar = appBar! as AppBar;
      // صفحة متدفّعة: زرار رجوع في الأول، والقايمة تتنقل لأيقونة في الآخر —
      // نفس السلوك القديم.
      final bool showBack = routeCanPop &&
          bar.leading == null &&
          bar.automaticallyImplyLeading;
      // قاعدة محمد: أي شاشة فيها زرار رجوع مش بتحتاج ☰ — المستخدم راجع مش
      // فاتح السايد بار. الشاشات اللي بتبعت `leading` بنفسها (زي صفحات
      // المحاسبة اللي بتحدد وجهة الرجوع) كانت بتاخد ☰ جنب الرجوع لأن
      // `showBack` بيبقى false وقتها. دلوقتي وجود `leading` من الشاشة
      // كافي عشان القايمة تختفي، والشاشات الجذرية (مالهاش رجوع) بتفضل
      // فيها ☰ عشان دي الطريق الوحيدة للسايد بار.
      effectiveAppBar = AppTopBar.fromAppBar(
        bar,
        subtitle: appBarSubtitle,
        leading: showBack ? AppBackButton(color: bar.foregroundColor) : bar.leading,
        showMenuButton: allowDrawer && !showBack && bar.leading == null,
        pageActions: pageActions,
      );
    }

    final AdminAppConfig? appConfig = ref.watch(appConfigProvider).valueOrNull;
    final bool underMaintenance = appConfig?.maintenanceMode ?? false;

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
          if (!insideAnotherShell) ...<Widget>[
            if (announcementBanner != null) announcementBanner,
            const AppUpdateBanner(),
            const CompanyStatusBanner(),
            const SyncStatusIndicator(),
            // وضع أوفلاين (هوية محفوظة، من غير جلسة سيرفر): لازم يبان فوق كل
            // الشاشات، مش في شاشة واحدة.
            const OfflineModeBanner(),
          ],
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
      drawer: allowDrawer ? const AppDrawer() : null,
      // نفس سكريم الموك أب: rgba(4,22,19,.52)
      drawerScrimColor: allowDrawer ? const Color(0x85041613) : null,
      bottomNavigationBar: bottomNavigationBar,
      floatingActionButton: floatingActionButton,
      resizeToAvoidBottomInset: resizeToAvoidBottomInset,
      body: showSidebar
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // تحت ١٢٠٠ السايدبار بيتطوى لسكة أيقونات ٦٨ بكسل، والمحتوى
                // بياخد المساحة اللي كانت مهدورة. فوق ١٢٠٠ زي ما هو.
                AppSidebar(
                  collapsed: MediaQuery.sizeOf(context).width < 1200,
                ),
                Expanded(child: content),
              ],
            )
          : content,
    );

    return AppShellScope(child: OperationTriggerScope(child: scaffold));
  }
}

/// علامة على إن [AppShell] شغّال فوق الشجرة. الشل المتداخل بيقراها
/// وبيسكت عن الأشرطة العامة، فأي شاشة بتتضمّن جوّه صفحة تانية (تابات
/// «الفريق» مثلًا) مابتحتاجش أي فلاج خاص بيها.
class AppShellScope extends InheritedWidget {
  const AppShellScope({super.key, required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppShellScope>() != null;

  @override
  bool updateShouldNotify(AppShellScope oldWidget) => false;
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
                  const SizedBox(height: AppSpacing.s24),
                  Text('التطبيق تحت الصيانة', style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800), textAlign: TextAlign.center),
                  const SizedBox(height: AppSpacing.s12),
                  Text(message, style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant), textAlign: TextAlign.center),
                  const SizedBox(height: AppSpacing.s24),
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
      case 'critical': bg = AppColors.dangerRich; fg = AppColors.onBrand; icon = Icons.dangerous_outlined; break;
      case 'warning': bg = const Color(0xFFF9A825); fg = Colors.black87; icon = Icons.warning_amber_outlined; break;
      case 'info':
      default: bg = AppColors.info; fg = AppColors.onBrand; icon = Icons.info_outline; break;
    }

    return Material(
      color: bg,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: <Widget>[
            Icon(icon, color: fg, size: 20),
            const SizedBox(width: AppSpacing.s10),
            Expanded(
              child: Text(text, style: theme.textTheme.bodyMedium?.copyWith(color: fg, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ),
    );
  }
}
