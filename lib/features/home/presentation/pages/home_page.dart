// lib/features/home/presentation/pages/home_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/config/app_config.dart';
import '../../../../app/router.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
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

    return AppShell(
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
      body: RefreshIndicator(
        onRefresh: () => _refresh(ref),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(top: 8, bottom: 32),
          children: <Widget>[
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

  @override
  Widget build(BuildContext context) {
    // لوحة التحكم v3: شريط فلترة ومؤشرات ومخططات. المؤشرات القديمة
    // (مخزون منخفض / مستحقات) بقت جوه صف المؤشرات الجديد.
    return const DashboardView();
  }
}
