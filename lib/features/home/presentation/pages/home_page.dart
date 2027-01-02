// lib/features/home/presentation/pages/home_page.dart

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../../app/theme/app_colors.dart';
import '../../../../app/config/app_config.dart';
import '../../../../app/config/app_constants.dart';
import '../../../../shared/layouts/app_navigation.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../core/network/network_status_provider.dart';
import '../../../../core/responsive/responsive_helper.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../companies/domain/repositories/company_repository.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../dashboard/presentation/pages/dashboard_view.dart';
import '../../../notifications/presentation/widgets/notifications_bell.dart';
import '../../../reports/presentation/providers/reports_providers.dart';
import '../../../sales/presentation/providers/sales_providers.dart';
import '../widgets/home_cards.dart';
import '../widgets/home_common_widgets.dart';
import '../widgets/home_dashboard_sections.dart';

/// Dashboard Home — the primary navigation hub.
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    await Future.wait(<Future<void>>[
      ref.refresh(salesProvider.future),
      ref.refresh(lowStockProvider.future),
      ref.refresh(receivablesProvider.future),
    ]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppConfig config = ref.watch(appConfigProvider);
    final CompanyContextState ctx = ref.watch(companyContextProvider);
    // القرار بعرض النافذة نفسه، مش بعرض المحتوى بعد السايد بار: عرض
    // المحتوى على نافذة 1280 بيبقى ~968 فيقلب على شكل الموبايل.
    final bool desktopDashboard = ctx.currentCompany != null &&
        HomeDashboardContent.shouldShowDesktop(
          MediaQuery.sizeOf(context).width,
        );

    return AppShell(
      hideAppBar: desktopDashboard,
      // اللوحة الكثيفة بتاخد العرض المتاح كله على الشاشات الكبيرة (بعد
      // القائمة الجانبية) بدل ما تتقفل على 1200 وتسيّب فراغ على الجناب.
      constrainContentWidth: !desktopDashboard,
      appBar: AppBar(
        title: const Text('الرئيسية'),
        actions: <Widget>[
          // الإعدادات اتشالت من هنا: موجودة في القايمة الجانبية، والموك أب
          // المعتمد بيخلي الشريط هامبرجر + جرس + أفاتار.
          const NotificationsBell(),
        ],
      ),
      // لوحة التحكم على سطح المكتب شبكة ثابتة بارتفاع الشاشة، فمبتتحطش جوه
      // ListView (اللي بيدي ارتفاع مفتوح). الموبايل بيفضل على الـListView القديم.
      body: desktopDashboard
          ? HomeContextArea(state: ctx)
          : RefreshIndicator(
              onRefresh: () => _refresh(ref),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(top: 8, bottom: 32),
                children: <Widget>[
                  const HomeGreetingCard(),
                  const SizedBox(height: AppSpacing.s16),
                  HomeContextArea(state: ctx),
                  const SizedBox(height: AppSpacing.s32),
                  HomeInfrastructureFooter(config: config),
                ],
              ),
            ),
    );
  }
}
// ============================================================================
// Context area
// ============================================================================

class HomeContextArea extends ConsumerWidget {
  const HomeContextArea({required this.state});

  final CompanyContextState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (state.isLoadingCompanies && state.companies.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: AppLoader(),
      );
    }

    if (state.companiesFailure != null && state.companies.isEmpty) {
      // أوفلاين ومن غير نسخة محفوظة: دي مش مشكلة شبكة عابرة، دي «التطبيق
      // عمره ما جهّز بياناته على الجهاز». الرسالة لازم تقول الخطوة اللي
      // بتفتح الوضع الأوفلاين، مش «تعذّر تحميل» اللي بتخلّي المستخدم يعيد
      // المحاولة بلا فايدة.
      final bool offline = ref.watch(isOnlineProvider) == false ||
          ref.watch(authProvider.select((AuthState s) => s.isOffline));
      final bool noCacheYet = state.companiesFailure == CompanyFailureType.network;

      if (offline && noCacheYet) {
        return AppErrorView(
          title: 'محتاج نت مرة واحدة عشان تجهّز البيانات',
          message: 'التطبيق بيشتغل أوفلاين بعد أول فتحة والنت شغال. '
              'افتح التطبيق مرة والنت شغال عشان يجهّز بيانات الشركة والفروع، '
              'وبعدها هيشتغل من غير نت.',
          retryLabel: 'إعادة المحاولة',
          onRetry: () => ref.read(companyContextProvider.notifier).refresh(),
        );
      }

      return AppErrorView(
        title: 'تعذّر تحميل بيانات الشركات',
        message: _failureMessage(state.companiesFailure!),
        retryLabel: 'إعادة المحاولة',
        onRetry: () => ref.read(companyContextProvider.notifier).refresh(),
      );
    }

    if (state.companies.isEmpty) {
      return const HomeOnboardingCard();
    }

    if (state.currentCompany == null) {
      return const HomeChooseCompanyCard();
    }

    return const HomeDashboardContent();
  }

  static String _failureMessage(CompanyFailureType type) => switch (type) {
        CompanyFailureType.network =>
          'تعذّر الاتصال بالخادم. تحقق من اتصالك بالإنترنت.',
        CompanyFailureType.unauthorized =>
          'انتهت الجلسة. يرجى تسجيل الدخول من جديد.',
        CompanyFailureType.noCompanies => 'لا توجد شركات.',
        CompanyFailureType.companyNotAccessible =>
          'لا يمكن الوصول إلى هذه الشركة.',
        CompanyFailureType.noBranches => 'لا توجد فروع.',
        CompanyFailureType.invalidResponse =>
          'تعذّر قراءة البيانات من الخادم.',
        CompanyFailureType.unknown =>
          'حدث خطأ غير متوقع. حاول مرة أخرى.',
      };
}
// ============================================================================
// Dashboard content
// ============================================================================

class HomeDashboardContent extends StatelessWidget {
  const HomeDashboardContent();

  /// أقل من كده (موبايل/تابلت) = الشاشة الرئيسية القديمة زي ما كانت بالحرف.
  /// لوحة التحكم v3 للويندوز بس. بعرض النافذة نفسه: 1280 وأكبر.
  static const double desktopBreakpoint = AppConstants.deskMinWindowWidth;

  /// سطح المكتب بس: ويندوز/لينكس/ماك (أصلية أو في المتصفح).
  /// أي أندرويد أو iOS بياخد الشاشة القديمة مهما كان العرض.
  static bool get _isDesktopPlatform {
    switch (defaultTargetPlatform) {
      case TargetPlatform.windows:
      case TargetPlatform.linux:
      case TargetPlatform.macOS:
        return true;
      default:
        return false;
    }
  }

  /// هل اللوحة الجديدة تنفع على العرض والمنصة دي؟
  static bool shouldShowDesktop(double width) =>
      width >= desktopBreakpoint && _isDesktopPlatform;

  /// عرض المحتوى الفعلي جوه الـshell (بعد القائمة الجانبية والحواف والحد الأقصى).
  /// بيستخدم عشان قرار إخفاء شريط التطبيق يطابق قرار عرض اللوحة بالظبط.
  static double contentWidthFor(BuildContext context) {
    final double windowWidth = MediaQuery.sizeOf(context).width;
    final DeviceType type = ResponsiveHelper.deviceTypeOf(windowWidth);
    final bool isWide = type == DeviceType.desktop || type == DeviceType.wideDesktop;
    final double padding = ResponsiveHelper.horizontalPadding(type);
    final double available =
        windowWidth - (isWide ? AppSidebar.width : 0) - padding * 2;
    if (available <= 0) return 0;
    return available > ResponsiveHelper.contentMaxWidth
        ? ResponsiveHelper.contentMaxWidth
        : available;
  }

  @override
  Widget build(BuildContext context) {
    if (!shouldShowDesktop(MediaQuery.sizeOf(context).width)) {
      return const _LegacyHomeContent();
    }
    return const DashboardView();
  }
}

/// محتوى الرئيسية القديم — نفس الترتيب ونفس الكروت اللي كانت قبل الفرع.
class _LegacyHomeContent extends StatelessWidget {
  const _LegacyHomeContent();

  @override
  Widget build(BuildContext context) {
    // الترتيب المعتمد: كارت بيع جديد → المؤشرات ٢×٢ → أحدث الفواتير →
    // مخزون منخفض. «إجراءات سريعة» اتشالت من الترتيب لأن الموك أب المعتمد
    // مش فيه، و«مبيعات ٧ أيام» اتشال بطلب محمد (٢٦ ديسمبر).
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        HomePosHeroCard(),
        SizedBox(height: AppSpacing.s16),
        HomeKpiGridV2(),
        SizedBox(height: AppSpacing.s20),
        HomeRecentInvoicesCard(),
        SizedBox(height: AppSpacing.s20),
        HomeLowStockSection(),
        SizedBox(height: AppSpacing.s16),
        HomeReceivablesSection(),
        SizedBox(height: AppSpacing.s24),
        HomeReportsBanner(),
      ],
    );
  }
}
