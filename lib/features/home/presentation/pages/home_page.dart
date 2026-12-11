// lib/features/home/presentation/pages/home_page.dart

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/config/app_config.dart';
import '../../../../app/router.dart';
import '../../../../shared/layouts/app_navigation.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../core/responsive/responsive_helper.dart';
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
    final bool desktopDashboard = ctx.currentCompany != null &&
        HomeDashboardContent.shouldShowDesktop(
          HomeDashboardContent.contentWidthFor(context),
        );

    return AppShell(
      hideAppBar: desktopDashboard,
      // اللوحة الكثيفة بتاخد العرض المتاح كله على الشاشات الكبيرة (بعد
      // القائمة الجانبية) بدل ما تتقفل على 1200 وتسيّب فراغ على الجناب.
      constrainContentWidth: !desktopDashboard,
      appBar: AppBar(
        title: const Text('الرئيسية'),
        actions: <Widget>[
          // ✅ تم إزالة زر التحديث من هنا
          const NotificationsBell(),
          IconButton(
            tooltip: 'الإعدادات',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.pushNamed(AppRouter.settingsName),
          ),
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
                  const SizedBox(height: 16),
                  HomeContextArea(state: ctx),
                  const SizedBox(height: 32),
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
  /// لوحة التحكم v3 للويندوز بس.
  static const double desktopBreakpoint = 1024;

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
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        if (!shouldShowDesktop(constraints.maxWidth)) {
          return const _LegacyHomeContent();
        }
        return const DashboardView();
      },
    );
  }
}

/// محتوى الرئيسية القديم — نفس الترتيب ونفس الكروت اللي كانت قبل الفرع.
class _LegacyHomeContent extends StatelessWidget {
  const _LegacyHomeContent();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        HomePosHeroBanner(),
        SizedBox(height: 20),
        HomeKpiGrid(),
        SizedBox(height: 24),
        HomeSectionHeader(
          title: 'إجراءات سريعة',
          icon: Icons.flash_on_outlined,
        ),
        SizedBox(height: 10),
        HomeQuickActionsGrid(),
        SizedBox(height: 24),
        HomeLowStockSection(),
        SizedBox(height: 16),
        HomeReceivablesSection(),
        SizedBox(height: 24),
        HomeReportsBanner(),
      ],
    );
  }
}
