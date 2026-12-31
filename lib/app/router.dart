// lib/app/router.dart

import 'dart:async';

import 'package:flutter/material.dart';
import '../core/navigation/app_route_observer.dart';
import '../core/push/push_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/app_config/app_config_provider.dart';
import '../core/telemetry/telemetry.dart';
import '../features/auth/presentation/pages/create_company_page.dart';
import '../features/notifications/presentation/providers/push_providers.dart';
import '../features/auth/presentation/pages/demo_entry_page.dart';
import '../features/auth/presentation/pages/login_page.dart';
import '../features/auth/presentation/pages/reset_password_page.dart';
import '../features/auth/presentation/pages/signup_page.dart';
import '../features/auth/presentation/providers/auth_provider.dart';
import '../features/auth/presentation/providers/profile_gate.dart';
import '../features/settings/domain/entities/user_profile.dart';
import '../features/cash/presentation/pages/cash_register_page.dart';
import '../features/cash/presentation/pages/shifts_page.dart';
import '../features/accounting/presentation/pages/accounting_hub_page.dart';
import '../features/accounting/presentation/pages/balance_sheet_page.dart';
import '../features/accounting/presentation/pages/income_statement_page.dart';
import '../features/accounting/presentation/pages/vat_report_page.dart';
import '../features/accounting/presentation/pages/chart_of_accounts_page.dart';
import '../features/accounting/presentation/pages/journal_page.dart';
import '../features/accounting/presentation/pages/ledger_page.dart';
import '../features/accounting/presentation/pages/manual_entry_page.dart';
import '../features/accounting/presentation/pages/posting_errors_page.dart';
import '../features/accounting/presentation/pages/opening_balances_page.dart';
import '../features/accounting/presentation/pages/trial_balance_page.dart';
import '../features/cash/presentation/pages/cash_reports_page.dart';
import '../features/cash/presentation/pages/shift_report_page.dart';
import '../features/companies/presentation/pages/branch_form_page.dart';
import '../features/companies/presentation/pages/branches_page.dart';
import '../features/companies/presentation/pages/company_devices_page.dart';
import '../features/companies/presentation/pages/company_profile_page.dart';
import '../features/companies/presentation/pages/member_permissions_page.dart';
import '../features/assistant/presentation/pages/assistant_ask_page.dart';
import '../features/companies/presentation/pages/members_page.dart';
import '../features/companies/presentation/pages/my_account_page.dart';
import '../features/custody/presentation/pages/custody_page.dart';
import '../features/custody/presentation/pages/my_custody_page.dart';
import '../features/custody/presentation/pages/custody_requests_page.dart';
import '../features/employees/presentation/pages/advances_page.dart';
import '../features/employees/presentation/pages/employees_page.dart';
import '../features/companies/domain/entities/company_member.dart';
import '../features/companies/domain/entities/member_permission.dart';
import '../shared/permissions/route_access.dart';
import '../features/companies/presentation/providers/members_providers.dart';
import '../shared/widgets/role_gate.dart';
import '../features/employees/presentation/pages/salaries_page.dart';
import '../features/expenses/presentation/pages/expenses_page.dart';
import '../features/home/presentation/pages/home_page.dart';
import '../features/inventory/presentation/pages/inventory_page.dart';
import '../features/inventory/presentation/pages/price_quote_page.dart';
import '../features/inventory/presentation/pages/stock_count_session_detail_page.dart';
import '../features/inventory/presentation/pages/stock_count_sessions_page.dart';
import '../features/inventory/presentation/pages/stock_movements_page.dart';
import '../features/notifications/presentation/pages/notifications_page.dart';
import '../features/pos/presentation/pages/pos_page.dart';
import '../features/pos/presentation/pages/printer_settings_page.dart';
import '../features/products/presentation/pages/categories_page.dart';
import '../features/products/presentation/pages/products_page.dart';
import '../features/products/presentation/pages/units_page.dart';
import '../features/purchases/presentation/pages/purchase_detail_page.dart';
import '../features/purchases/presentation/pages/purchase_form_page.dart';
import '../features/purchases/presentation/pages/purchase_return_form_page.dart';
import '../features/purchases/presentation/pages/purchases_page.dart';
import '../features/reports/presentation/pages/cashier_report_page.dart';
import '../features/reports/presentation/pages/dead_stock_page.dart';
import '../features/reports/presentation/pages/low_stock_page.dart';
import '../features/reports/presentation/pages/payables_page.dart';
import '../features/reports/presentation/pages/profit_by_product_page.dart';
import '../features/reports/presentation/pages/profit_loss_page.dart';
import '../features/reports/presentation/pages/receivables_page.dart';
import '../features/reports/presentation/pages/reports_hub_page.dart';
import '../features/reports/presentation/pages/sales_summary_page.dart';
import '../features/reports/presentation/pages/stock_valuation_page.dart';
import '../features/reports/presentation/pages/top_customers_page.dart';
import '../features/reports/presentation/pages/top_products_page.dart';
import '../features/sales/presentation/pages/customers_page.dart';
import '../features/sales/presentation/pages/returns_page.dart';
import '../features/sales/presentation/pages/sale_detail_page.dart';
import '../features/sales/presentation/pages/sale_form_page.dart';
import '../features/sales/presentation/pages/sale_return_form_page.dart';
import '../features/sales/presentation/pages/sales_page.dart';
import '../features/settings/presentation/pages/company_settings_page.dart';
import '../features/settings/presentation/pages/profile_page.dart';
import '../features/backup/presentation/pages/backup_page.dart';
import '../features/settings/presentation/pages/settings_page.dart';
import '../features/settings/presentation/providers/user_profile_providers.dart';
import '../features/suppliers/presentation/pages/suppliers_page.dart';
import '../features/targets/presentation/pages/targets_page.dart';
import '../features/visits/presentation/pages/customer_assignment_page.dart';
import '../features/visits/presentation/pages/visits_page.dart';
import '../features/backup/presentation/pages/restore_page.dart';
import '../features/product_import/domain/entities/contact_import.dart';
import '../features/product_import/presentation/pages/contact_import_page.dart';
import '../features/product_import/presentation/pages/product_import_page.dart';
import '../core/network/presentation/pending_operations_page.dart';
import '../l10n/app_localizations.dart';
import '../shared/widgets/app_error.dart';
import '../shared/widgets/app_loader.dart';
import '../features/sales/presentation/pages/customer_statement_route_page.dart';
import '../features/custody/presentation/pages/rep_custody_detail_route_page.dart';
import '../features/suppliers/presentation/pages/supplier_statement_route_page.dart';

/// Route paths and names used across the application.
abstract final class AppRouter {
  /// مفيش شاشة فواتير مستقلة؛ الفواتير هي شاشة المبيعات. الراوت ده بيفضل
  /// موجود عشان أي لينك قديم أو محفوظ مايطلعش «الصفحة غير موجودة».
  static const String invoicesPath = '/invoices';
  static const String invoicesName = 'invoices';

  static const String homePath = '/';
  static const String homeName = 'home';

  static const String loginPath = '/login';
  static const String loginName = 'login';

  static const String signupPath = '/signup';
  static const String signupName = 'signup';

  /// شاشة كلمة المرور الجديدة، بتتفتح من لينك إعادة التعيين في الإيميل.
  static const String resetPasswordPath = '/reset-password';
  static const String resetPasswordName = 'reset-password';

  /// لينك الديمو: بيدخل على محل تجريبي جاهز من غير تسجيل.
  static const String demoPath = '/demo';
  static const String demoName = 'demo';

  static const String loadingPath = '/loading';
  static const String loadingName = 'loading';

  static const String createCompanyPath = '/create-company';
  static const String createCompanyName = 'create-company';

  static const String productsPath = '/products';
  static const String productsName = 'products';

  static const String categoriesPath = '/products/categories';
  static const String categoriesName = 'categories';

  static const String unitsPath = '/products/units';
  static const String unitsName = 'units';

  static const String inventoryPath = '/inventory';
  static const String inventoryName = 'inventory';

  static const String inventoryQuoteName = 'inventory-quote';

  static const String stockMovementsPath = '/inventory/movements';
  static const String stockMovementsName = 'stock-movements';

  static const String stockCountSessionsPath = '/inventory/stock-count';
  static const String stockCountSessionsName = 'stock-count-sessions';

  static const String stockCountDetailPath = '/inventory/stock-count/:id';
  static const String stockCountDetailName = 'stock-count-detail';

  static const String suppliersPath = '/suppliers';
  static const String supplierStatementPath = '/suppliers/:id/statement';
  static const String supplierStatementName = 'supplier-statement';
  static const String suppliersName = 'suppliers';

  static const String purchasesPath = '/purchases';
  static const String purchasesName = 'purchases';

  static const String purchaseNewPath = '/purchases/new';
  static const String purchaseNewName = 'purchase-new';

  static const String purchaseDetailPath = '/purchases/:id';
  static const String purchaseDetailName = 'purchase-detail';

  static const String purchaseEditPath = '/purchases/:id/edit';
  static const String purchaseEditName = 'purchase-edit';

  static const String purchaseReturnPath = '/purchases/:id/return';
  static const String purchaseReturnName = 'purchase-return';

  static const String customersPath = '/customers';
  static const String customerStatementPath = '/customers/:id/statement';
  static const String customerStatementName = 'customer-statement';
  static const String customersName = 'customers';

  static const String salesPath = '/sales';
  static const String salesName = 'sales';

  static const String saleNewPath = '/sales/new';
  static const String saleNewName = 'sale-new';

  static const String saleDetailPath = '/sales/:id';
  static const String saleDetailName = 'sale-detail';

  static const String saleEditPath = '/sales/:id/edit';
  static const String saleEditName = 'sale-edit';

  static const String returnsPath = '/returns';
  static const String returnsName = 'returns';
  static const String returnNewPath = '/returns/new';
  static const String returnNewName = 'return-new';

  static const String settingsPath = '/settings';
  static const String settingsName = 'settings';

  static const String companySettingsPath = '/settings/company';
  static const String companySettingsName = 'company-settings';

  static const String companyProfilePath = '/settings/company-profile';
  static const String companyProfileName = 'company-profile';

  static const String branchesPath = '/settings/branches';
  static const String branchesName = 'branches';

  static const String companyDevicesPath = '/settings/devices';
  static const String companyDevicesName = 'company-devices';

  static const String branchNewPath = '/settings/branches/new';
  static const String branchNewName = 'branch-new';

  static const String branchEditPath = '/settings/branches/:id/edit';
  static const String branchEditName = 'branch-edit';

  static const String membersPath = '/settings/members';
  static const String membersName = 'members';

  static const String memberPermissionsPath =
      '/settings/members/:id/permissions';
  static const String memberPermissionsName = 'member-permissions';

  static const String assistantAskPath = '/assistant';
  static const String assistantAskName = 'assistant-ask';

  static const String profilePath = '/settings/profile';
  static const String profileName = 'profile';

  static const String printerSettingsPath = '/settings/printer';
  static const String printerSettingsName = 'printer-settings';

  static const String backupPath = '/settings/backup';
  static const String backupName = 'backup';

  // Unified account page (subscription + support)
  static const String accountPath = '/account';
  static const String accountName = 'account';

  // Legacy paths (redirected to /account)
  static const String subscriptionPath = '/subscription';
  static const String subscriptionName = 'subscription';

  static const String supportPath = '/support';
  static const String supportName = 'support';

  static const String cashRegisterPath = '/cash';
  static const String cashRegisterName = 'cash-register';

  static const String cashReportsPath = '/cash/reports';
  static const String cashReportsName = 'cash-reports';

  // ✅ مسار تقرير الوردية
  static const String restorePath = '/settings/backup/restore';
  static const String restoreName = 'restore-backup';

  static const String productImportPath = '/settings/backup/import';
  static const String productImportName = 'product-import';

  static const String customerImportPath = '/settings/backup/import/customers';
  static const String customerImportName = 'customer-import';

  static const String supplierImportPath = '/settings/backup/import/suppliers';
  static const String supplierImportName = 'supplier-import';

  static const String attendancePath = '/employees/attendance';
  static const String attendanceName = 'attendance';

  static const String pendingOperationsPath = '/operations/pending';
  static const String pendingOperationsName = 'pending-operations';

  static const String shiftsPath = '/cash/shifts';
  static const String shiftsName = 'shifts';
  static const String shiftReportPath = '/cash/shifts/:id';
  static const String shiftReportName = 'shift-report';

  static const String employeesPath = '/employees';
  static const String employeesName = 'employees';

  // ✅ مسار عهدة المندوب الشخصية (لواجهة المندوب)
  static const String myCustodyPath = '/custody/me';
  static const String myCustodyName = 'my-custody';

  // طلبات توريد البضاعة — يفتحها المالك والمديرين من شاشة الفريق، ومن الإشعارات.
  static const String custodyPath = '/custody';
  static const String custodyName = 'custody';

  static const String repCustodyDetailPath = '/custody/reps/:id';
  static const String repCustodyDetailName = 'rep-custody-detail';

  static const String custodyRequestsPath = '/custody/requests';
  static const String custodyRequestsName = 'custody-requests';

  static const String advancesPath = '/advances';
  static const String advancesName = 'advances';

  static const String salariesPath = '/salaries';
  static const String salariesName = 'salaries';

  static const String expensesPath = '/expenses';
  static const String expensesName = 'expenses';

  static const String accountingPath = '/accounting';
  static const String accountingName = 'accounting';

  static const String accountingChartPath = '/accounting/chart';
  static const String accountingChartName = 'accounting-chart';

  static const String accountingJournalPath = '/accounting/journal';
  static const String accountingJournalName = 'accounting-journal';

  static const String accountingManualEntryPath = '/accounting/journal/new';
  static const String accountingManualEntryName = 'accounting-manual-entry';

  static const String accountingErrorsPath = '/accounting/errors';
  static const String accountingErrorsName = 'accounting-errors';
  static const String accountingOpeningPath = '/accounting/opening';
  static const String accountingOpeningName = 'accounting-opening';

  static const String accountingLedgerPath = '/accounting/ledger';
  static const String accountingLedgerName = 'accounting-ledger';
  static const String accountingTrialBalancePath = '/accounting/trial-balance';
  static const String accountingTrialBalanceName = 'accounting-trial-balance';

  static const String accountingBalanceSheetPath = '/accounting/balance-sheet';
  static const String accountingBalanceSheetName = 'accounting-balance-sheet';

  static const String accountingIncomeStatementPath = '/accounting/income-statement';
  static const String accountingIncomeStatementName = 'accounting-income-statement';
  static const String accountingVatPath = '/accounting/vat';
  static const String accountingVatName = 'accounting-vat';

  static const String reportsPath = '/reports';
  static const String reportsName = 'reports';

  static const String reportSalesSummaryPath = '/reports/sales-summary';
  static const String reportSalesSummaryName = 'report-sales-summary';

  static const String reportCashierPath = '/reports/cashier';
  static const String reportCashierName = 'report-cashier';

  static const String reportTopProductsPath = '/reports/top-products';
  static const String reportTopProductsName = 'report-top-products';

  static const String reportTopCustomersPath = '/reports/top-customers';
  static const String reportTopCustomersName = 'report-top-customers';

  static const String reportStockValuationPath = '/reports/stock-valuation';
  static const String reportStockValuationName = 'report-stock-valuation';

  static const String reportLowStockPath = '/reports/low-stock';
  static const String reportLowStockName = 'report-low-stock';

  static const String reportDeadStockPath = '/reports/dead-stock';
  static const String reportDeadStockName = 'report-dead-stock';

  static const String reportProfitLossPath = '/reports/profit-loss';
  static const String reportProfitLossName = 'report-profit-loss';

  static const String reportProfitByProductPath =
      '/reports/profit-by-product';
  static const String reportProfitByProductName =
      'report-profit-by-product';

  static const String reportReceivablesPath = '/reports/receivables';
  static const String reportReceivablesName = 'report-receivables';

  static const String reportPayablesPath = '/reports/payables';
  static const String reportPayablesName = 'report-payables';

  static const String targetsPath = '/targets';
  static const String targetsName = 'targets';

  /// خطة الزيارات والمتابعة لكل المناديب (نفس جمهور صفحة الفريق).
  static const String visitsPath = '/visits';
  static const String visitsName = 'visits';

  /// توزيع العملاء على المناديب.
  static const String customerAssignmentPath = '/customers/assignment';
  static const String customerAssignmentName = 'customer-assignment';

  static const String posPath = '/pos';
  static const String posName = 'pos';

  static const String notificationsPath = '/notifications';
  static const String notificationsName = 'notifications';

  /// روابط قديمة أو مخمّنة من اسم الشاشة → المسار الحقيقي.
  ///
  /// المصدر: جولة على كل شاشة في القايمة. كل مفتاح هنا مسار **مش** موجود في
  /// الراوتر، وكل قيمة مسار حقيقي. الراوتر بيرفض التشغيل عند البناء لو
  /// اتضاف مسار حقيقي بنفس الاسم، فالتعارض بيظهر فورًا.
  static const Map<String, String> _routeAliases = <String, String>{
    '/home': '/',
    '/settings/team': '/employees',
    '/members': '/settings/members',
    '/treasury': '/cash',
    '/shift': '/cash',
    '/shift/close': '/cash',
    '/cash-report': '/cash/reports',
    '/journal': '/accounting/journal',
    '/trial-balance': '/accounting/trial-balance',
    '/balance-sheet': '/accounting/balance-sheet',
    '/opening-balances': '/accounting/opening',
    '/stock': '/inventory',
    '/stock-count': '/inventory/stock-count',
    '/low-stock': '/reports/low-stock',
  };

  /// الصلاحية اللي بتحمي كل مسار. أول تطابق بيفوز (الأطول الأول)، والمسارات
  /// اللي مش في القايمة مفتوحة لأي عضو نشط (زي الملف الشخصي والإشعارات).
  ///
  /// المصدر الوحيد للحقيقة هو `company_members.denied_permissions`: نفس
  /// الصلاحية اللي بتخفي البند من السايد بار هي اللي بتحجب الراوت، فأول ما
  /// المالك يدّي الصلاحية الصفحة ترجع تظهر وتفتح.
  /// الصلاحية المطلوبة لمسار، أو `null` لو المسار مفتوح لكل عضو نشط.
  ///
  /// الجدول نفسه في `shared/permissions/route_access.dart` عشان السايد بار
  /// والراوتر يقروا منه الاتنين.
  static String? permissionForPath(String path) =>
      routePermissionsFor(path)?.first;

  static String? _featureFlagForPath(String path) {
    if (path.startsWith(posPath)) return 'pos';
    if (path.startsWith(inventoryPath)) return 'inventory';
    if (path.startsWith(purchasesPath)) return 'purchases';
    if (path.startsWith(reportsPath)) return 'reports';
    return null;
  }
}

/// المسار اللي الراوتر بيروحه وهو مستني البروفايل.
///
/// لو تحميل البروفايل فشل، [ProfileGateNotifier] هو اللي بيقرر: خطأ مؤكد في
/// الحساب → صفحة الدخول (بعد تسجيل خروج)، وإلا المستخدم بيفضل على /loading
/// اللي بتعرض شاشة خطأ بعد ما المحاولات تخلص.
String? _profileGateRedirect(ProfileGateAction action, String location) {
  if (action == ProfileGateAction.signOut) return AppRouter.loginPath;
  return location == AppRouter.loadingPath ? null : AppRouter.loadingPath;
}

/// آخر مسار اتطلب قبل ما حالة الدخول تتحمّل (لينك مباشر أو bookmark).
String? _pendingLocation;

final Provider<GoRouter> appRouterProvider = Provider<GoRouter>((ref) {
  // بيسجّل الشاشة الحالية (سياق أي خطأ) وزمن فتحها. بيتربط بالراوتر بعد
  // إنشائه لأنه بيقرا المسار من الراوتر نفسه.
  final TelemetryRouteObserver telemetryObserver = TelemetryRouteObserver();
  final GoRouter router = GoRouter(
    initialLocation: AppRouter.homePath,
    observers: <NavigatorObserver>[telemetryObserver, appRouteObserver],
    redirect: (BuildContext context, GoRouterState state) {
      final AuthState auth = ref.read(authProvider);
      final String location = state.matchedLocation;

      // لينك مباشر أو bookmark بيوصل قبل ما حالة الدخول تتحمّل، فكنا بنرميه
      // على شاشة التحميل وبعدها على الرئيسية — الرابط المطلوب بيضيع.
      // بنحفظه هنا ونرجّع له أول ما الدخول يخلص.
      if (auth.isUnknown) {
        if (location != AppRouter.loadingPath &&
            location != AppRouter.loginPath &&
            location != AppRouter.signupPath &&
            location != AppRouter.demoPath) {
          _pendingLocation = state.uri.toString();
        }
        return location == AppRouter.loadingPath ? null : AppRouter.loadingPath;
      }

      if (_pendingLocation != null &&
          (location == AppRouter.loadingPath ||
              location == AppRouter.homePath) &&
          auth.isAuthenticated) {
        final String target = _pendingLocation!;
        _pendingLocation = null;
        if (target != location) return target;
      }

      if (auth.isUnauthenticated) {
        // ✅ الإصلاح: السماح بالوصول لصفحة الدخول وصفحة التسجيل معاً،
        // ولينك الديمو كمان — الزائر مش داخل بأي حساب أصلًا.
        if (location == AppRouter.loginPath ||
            location == AppRouter.signupPath ||
            location == AppRouter.demoPath) {
          return null;
        }
        return AppRouter.loginPath;
      }

      // لينك إعادة تعيين كلمة المرور بيفتح جلسة استرجاع: بنوديه على شاشة
      // الباسورد الجديد قبل أي شاشة تانية، وإلا كان دخل التطبيق عادي بكلمة
      // مرور قديمة هو أصلًا ناسيها. وبعد ما يحفظها (العلامة بتتقفل) الشاشة
      // بتبقى ممنوعة زي أي شاشة مش من شغله.
      if (location == AppRouter.resetPasswordPath) {
        return auth.requiresPasswordReset ? null : AppRouter.homePath;
      }
      if (auth.requiresPasswordReset) {
        return AppRouter.resetPasswordPath;
      }

      if (location == AppRouter.loginPath ||
          location == AppRouter.signupPath) {
        final AsyncValue<UserProfile?> profileAsync =
            ref.read(userProfileProvider);
        if (profileAsync.hasValue) return AppRouter.homePath;
        return _profileGateRedirect(ref.read(profileGateProvider), location);
      }

      if (location == AppRouter.loadingPath) {
        final AsyncValue<UserProfile?> profileAsync =
            ref.read(userProfileProvider);
        if (profileAsync.hasValue) return AppRouter.homePath;
        return _profileGateRedirect(ref.read(profileGateProvider), location);
      }

      // بوابة الصلاحيات: نفس اللي بيخفي البند من السايد بار بيحجب المسار
      // نفسه، فحد يعرف الرابط مايدخلش. العضو اللي لسه بيتحمّل بيمرّ (مفيش
      // وميض «ممنوع»)، والمالك بيمرّ دايمًا.
      final CompanyMember? member =
          ref.read(currentMemberProvider).valueOrNull;
      if (!memberCanOpenPath(member, location)) {
        return AppRouter.homePath;
      }

      final String? flagKey = AppRouter._featureFlagForPath(location);
      if (flagKey != null) {
        final appConfig = ref.read(appConfigProvider).valueOrNull;
        final bool isEnabled = appConfig?.featureFlags[flagKey] as bool? ?? true;
        if (!isEnabled) return AppRouter.homePath;
      }

      return null;
    },
    routes: <RouteBase>[
      GoRoute(
        path: AppRouter.homePath,
        name: AppRouter.homeName,
        builder: (BuildContext context, GoRouterState state) =>
            const HomePage(),
      ),
      GoRoute(
        path: AppRouter.loginPath,
        name: AppRouter.loginName,
        builder: (BuildContext context, GoRouterState state) =>
            const LoginPage(),
      ),
      GoRoute(
        path: AppRouter.resetPasswordPath,
        name: AppRouter.resetPasswordName,
        builder: (BuildContext context, GoRouterState state) =>
            const ResetPasswordPage(),
      ),
      GoRoute(
        path: AppRouter.signupPath,
        name: AppRouter.signupName,
        builder: (BuildContext context, GoRouterState state) =>
            const SignUpPage(),
      ),
      GoRoute(
        path: AppRouter.demoPath,
        name: AppRouter.demoName,
        builder: (BuildContext context, GoRouterState state) =>
            const DemoEntryPage(),
      ),
      GoRoute(
        path: AppRouter.loadingPath,
        name: AppRouter.loadingName,
        builder: (BuildContext context, GoRouterState state) =>
            const _AuthLoadingPage(),
      ),
      GoRoute(
        path: AppRouter.createCompanyPath,
        name: AppRouter.createCompanyName,
        builder: (BuildContext context, GoRouterState state) =>
            const CreateCompanyPage(),
      ),
      GoRoute(
        path: AppRouter.accountPath,
        name: AppRouter.accountName,
        builder: (BuildContext context, GoRouterState state) =>
            const MyAccountPage(),
      ),
      GoRoute(
        path: AppRouter.subscriptionPath,
        name: AppRouter.subscriptionName,
        redirect: (context, state) => AppRouter.accountPath,
      ),
      GoRoute(
        path: AppRouter.supportPath,
        name: AppRouter.supportName,
        redirect: (context, state) => AppRouter.accountPath,
      ),
      GoRoute(
        path: AppRouter.cashRegisterPath,
        name: AppRouter.cashRegisterName,
        builder: (BuildContext context, GoRouterState state) =>
            const CashRegisterPage(),
      ),
      GoRoute(
        path: AppRouter.cashReportsPath,
        name: AppRouter.cashReportsName,
        builder: (BuildContext context, GoRouterState state) =>
            const CashReportsPage(),
      ),
      GoRoute(
        path: AppRouter.restorePath,
        name: AppRouter.restoreName,
        builder: (BuildContext context, GoRouterState state) =>
            const RestorePage(),
      ),
      GoRoute(
        path: AppRouter.productImportPath,
        name: AppRouter.productImportName,
        builder: (BuildContext context, GoRouterState state) =>
            const ProductImportPage(),
      ),
      GoRoute(
        path: AppRouter.customerImportPath,
        name: AppRouter.customerImportName,
        builder: (BuildContext context, GoRouterState state) =>
            const ContactImportPage(kind: ContactImportKind.customer),
      ),
      GoRoute(
        path: AppRouter.supplierImportPath,
        name: AppRouter.supplierImportName,
        builder: (BuildContext context, GoRouterState state) =>
            const ContactImportPage(kind: ContactImportKind.supplier),
      ),
      GoRoute(
        path: AppRouter.attendancePath,
        name: AppRouter.attendanceName,
        // «سجل الحضور» بقى تاب جوه «الفريق». المسار بيفضل شغال للينكات
        // القديمة والـbookmarks وبيحوّل على التاب على طول.
        redirect: (BuildContext context, GoRouterState state) =>
            '${AppRouter.employeesPath}?tab=attendance',
      ),
      GoRoute(
        path: AppRouter.pendingOperationsPath,
        name: AppRouter.pendingOperationsName,
        builder: (BuildContext context, GoRouterState state) =>
            const PendingOperationsPage(),
      ),
      GoRoute(
        path: AppRouter.shiftsPath,
        name: AppRouter.shiftsName,
        builder: (BuildContext context, GoRouterState state) =>
            const ShiftsPage(),
      ),
      GoRoute(
        path: AppRouter.shiftReportPath,
        name: AppRouter.shiftReportName,
        builder: (BuildContext context, GoRouterState state) {
          final String? id = state.pathParameters['id'];
          return ShiftReportPage(
            key: ValueKey<String>('shift-report-${id ?? ''}'),
            shiftId: id ?? '',
          );
        },
      ),
      // مسارات ودّية: اسم الشاشة في القايمة مش دايمًا هو مسارها، وأي حد
      // بيخمّن الرابط من الاسم أو بيعمل bookmark كان بيطلع له «الصفحة غير
      // موجودة». كل واحد بيحوّل للمسار الحقيقي.
      // الرابطين دول دخلوا في #338 كمسارات صريحة، وبيفضلوا زي ما هم.
      GoRoute(
        path: '/team',
        redirect: (BuildContext context, GoRouterState state) =>
            AppRouter.employeesPath,
      ),
      GoRoute(
        path: '/dashboard',
        redirect: (BuildContext context, GoRouterState state) =>
            AppRouter.homePath,
      ),
      for (final MapEntry<String, String> alias in AppRouter._routeAliases.entries)
        GoRoute(
          path: alias.key,
          redirect: (BuildContext context, GoRouterState state) => alias.value,
        ),
      GoRoute(
        path: AppRouter.employeesPath,
        name: AppRouter.employeesName,
        // صفحة الفريق للمالك والمديرين بس — نفس القاعدة في السايدبار.
        builder: (BuildContext context, GoRouterState state) => RoleGate(
          roles: teamPageRoles,
          child: EmployeesPage(
            initialTab: state.uri.queryParameters['tab'] == 'attendance'
                ? 3
                : 0,
          ),
        ),
      ),
      GoRoute(
        path: AppRouter.myCustodyPath,
        name: AppRouter.myCustodyName,
        builder: (BuildContext context, GoRouterState state) =>
            const MyCustodyPage(),
      ),
      GoRoute(
        path: AppRouter.custodyPath,
        name: AppRouter.custodyName,
        builder: (BuildContext context, GoRouterState state) => const RoleGate(
          roles: teamPageRoles,
          // بند مستقل في الدرج: الصفحة بترسم شلها (عنوان + سطر الفرع).
          child: CustodyPage(embedded: false),
        ),
      ),
      GoRoute(
        path: AppRouter.repCustodyDetailPath,
        name: AppRouter.repCustodyDetailName,
        builder: (BuildContext context, GoRouterState state) =>
            RepCustodyDetailRoutePage(
          salesRepId: state.pathParameters['id'] ?? '',
        ),
      ),
      GoRoute(
        path: AppRouter.custodyRequestsPath,
        name: AppRouter.custodyRequestsName,
        builder: (BuildContext context, GoRouterState state) => const RoleGate(
          roles: teamPageRoles,
          child: CustodyRequestsPage(),
        ),
      ),
      GoRoute(
        path: AppRouter.targetsPath,
        name: AppRouter.targetsName,
        builder: (BuildContext context, GoRouterState state) =>
            const TargetsPage(),
      ),
      GoRoute(
        path: AppRouter.visitsPath,
        name: AppRouter.visitsName,
        // نفس بوابة صفحة الفريق: مالك/أدمن/مدير.
        builder: (BuildContext context, GoRouterState state) => const RoleGate(
          roles: teamPageRoles,
          child: VisitsPage(),
        ),
      ),
      GoRoute(
        path: AppRouter.customerAssignmentPath,
        name: AppRouter.customerAssignmentName,
        builder: (BuildContext context, GoRouterState state) => const RoleGate(
          roles: teamPageRoles,
          child: CustomerAssignmentPage(),
        ),
      ),
      // السلف والرواتب بيتقفلوا بالصلاحية مش بالدور: الكارت في الإعدادات
      // بيختفي، والصفحة نفسها لازم ترفض كمان لو حد فتحها بالرابط.
      GoRoute(
        path: AppRouter.advancesPath,
        name: AppRouter.advancesName,
        builder: (BuildContext context, GoRouterState state) => const PermissionGate(
          permission: MemberPermission.payrollView,
          title: 'السلف',
          child: AdvancesPage(),
        ),
      ),
      GoRoute(
        path: AppRouter.salariesPath,
        name: AppRouter.salariesName,
        builder: (BuildContext context, GoRouterState state) => const PermissionGate(
          permission: MemberPermission.payrollView,
          title: 'الرواتب',
          child: SalariesPage(),
        ),
      ),
      GoRoute(
        path: AppRouter.expensesPath,
        name: AppRouter.expensesName,
        builder: (BuildContext context, GoRouterState state) =>
            const ExpensesPage(),
      ),
      GoRoute(
        path: AppRouter.productsPath,
        name: AppRouter.productsName,
        builder: (BuildContext context, GoRouterState state) =>
            const ProductsPage(),
      ),
      GoRoute(
        path: AppRouter.categoriesPath,
        name: AppRouter.categoriesName,
        builder: (BuildContext context, GoRouterState state) =>
            const CategoriesPage(),
      ),
      GoRoute(
        path: AppRouter.unitsPath,
        name: AppRouter.unitsName,
        builder: (BuildContext context, GoRouterState state) =>
            const UnitsPage(),
      ),
      GoRoute(
        path: AppRouter.inventoryPath,
        name: AppRouter.inventoryName,
        builder: (BuildContext context, GoRouterState state) =>
            const InventoryPage(),
        routes: <RouteBase>[
          GoRoute(
            path: 'quote',
            name: AppRouter.inventoryQuoteName,
            builder: (BuildContext context, GoRouterState state) =>
                const PriceQuotePage(),
          ),
        ],
      ),
      GoRoute(
        path: AppRouter.stockMovementsPath,
        name: AppRouter.stockMovementsName,
        builder: (BuildContext context, GoRouterState state) =>
            const StockMovementsPage(),
      ),
      GoRoute(
        path: AppRouter.notificationsPath,
        name: AppRouter.notificationsName,
        builder: (BuildContext context, GoRouterState state) =>
            const NotificationsPage(),
      ),
      GoRoute(
        path: AppRouter.stockCountSessionsPath,
        name: AppRouter.stockCountSessionsName,
        builder: (BuildContext context, GoRouterState state) =>
            const StockCountSessionsPage(),
        routes: <RouteBase>[
          GoRoute(
            path: ':id',
            name: AppRouter.stockCountDetailName,
            builder: (BuildContext context, GoRouterState state) {
              final String? id = state.pathParameters['id'];
              return StockCountSessionDetailPage(
                key: ValueKey<String>(id ?? ''),
                sessionId: id ?? '',
              );
            },
          ),
        ],
      ),
      GoRoute(
        path: AppRouter.suppliersPath,
        name: AppRouter.suppliersName,
        builder: (BuildContext context, GoRouterState state) =>
            const SuppliersPage(),
      ),
      GoRoute(
        path: AppRouter.supplierStatementPath,
        name: AppRouter.supplierStatementName,
        builder: (BuildContext context, GoRouterState state) =>
            SupplierStatementRoutePage(
          key: ValueKey<String>(
            'supplier-statement-${state.pathParameters['id'] ?? ''}',
          ),
          supplierId: state.pathParameters['id'] ?? '',
        ),
      ),
      GoRoute(
        path: AppRouter.purchasesPath,
        name: AppRouter.purchasesName,
        builder: (BuildContext context, GoRouterState state) =>
            const PurchasesPage(),
        routes: <RouteBase>[
          GoRoute(
            path: 'new',
            name: AppRouter.purchaseNewName,
            builder: (BuildContext context, GoRouterState state) =>
                const PurchaseFormPage(),
          ),
          GoRoute(
            path: ':id',
            name: AppRouter.purchaseDetailName,
            builder: (BuildContext context, GoRouterState state) {
              final String? id = state.pathParameters['id'];
              return PurchaseDetailPage(key: ValueKey<String>(id ?? ''));
            },
            routes: <RouteBase>[
              GoRoute(
                path: 'return',
                name: AppRouter.purchaseReturnName,
                builder: (BuildContext context, GoRouterState state) {
                  final String? id = state.pathParameters['id'];
                  return PurchaseReturnFormPage(
                    key: ValueKey<String>('return-${id ?? ''}'),
                    purchaseId: id ?? '',
                  );
                },
              ),
              GoRoute(
                path: 'edit',
                name: AppRouter.purchaseEditName,
                builder: (BuildContext context, GoRouterState state) {
                  final String? id = state.pathParameters['id'];
                  return PurchaseFormPage(
                    key: ValueKey<String>('edit-${id ?? ''}'),
                    purchaseId: id,
                  );
                },
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: AppRouter.customersPath,
        name: AppRouter.customersName,
        builder: (BuildContext context, GoRouterState state) =>
            const CustomersPage(),
      ),
      GoRoute(
        path: AppRouter.customerStatementPath,
        name: AppRouter.customerStatementName,
        builder: (BuildContext context, GoRouterState state) =>
            CustomerStatementRoutePage(
          key: ValueKey<String>(
            'customer-statement-${state.pathParameters['id'] ?? ''}',
          ),
          customerId: state.pathParameters['id'] ?? '',
        ),
      ),
      GoRoute(
        path: AppRouter.invoicesPath,
        name: AppRouter.invoicesName,
        redirect: (BuildContext context, GoRouterState state) =>
            AppRouter.salesPath,
      ),
      GoRoute(
        path: AppRouter.salesPath,
        name: AppRouter.salesName,
        builder: (BuildContext context, GoRouterState state) =>
            const SalesPage(),
        routes: <RouteBase>[
          GoRoute(
            path: 'new',
            name: AppRouter.saleNewName,
            builder: (BuildContext context, GoRouterState state) =>
                const SaleFormPage(),
          ),
          GoRoute(
            path: ':id',
            name: AppRouter.saleDetailName,
            builder: (BuildContext context, GoRouterState state) {
              final String? id = state.pathParameters['id'];
              return SaleDetailPage(
                key: ValueKey<String>('sale-detail-${id ?? ''}'),
                saleId: id ?? '',
              );
            },
            routes: <RouteBase>[
              GoRoute(
                path: 'edit',
                name: AppRouter.saleEditName,
                builder: (BuildContext context, GoRouterState state) {
                  final String? id = state.pathParameters['id'];
                  return SaleFormPage(
                    key: ValueKey<String>('sale-edit-${id ?? ''}'),
                    saleId: id,
                  );
                },
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: AppRouter.returnsPath,
        name: AppRouter.returnsName,
        builder: (BuildContext context, GoRouterState state) =>
            const ReturnsPage(),
        routes: <RouteBase>[
          GoRoute(
            path: 'new',
            name: AppRouter.returnNewName,
            builder: (BuildContext context, GoRouterState state) =>
                const SaleReturnFormPage(),
          ),
        ],
      ),
      GoRoute(
        path: AppRouter.settingsPath,
        name: AppRouter.settingsName,
        builder: (BuildContext context, GoRouterState state) =>
            const SettingsPage(),
        routes: <RouteBase>[
          GoRoute(
            path: 'company',
            name: AppRouter.companySettingsName,
            builder: (BuildContext context, GoRouterState state) =>
                const CompanySettingsPage(),
          ),
          GoRoute(
            path: 'backup',
            name: AppRouter.backupName,
            builder: (BuildContext context, GoRouterState state) =>
                const BackupPage(),
          ),
          GoRoute(
            path: 'company-profile',
            name: AppRouter.companyProfileName,
            builder: (BuildContext context, GoRouterState state) =>
                const CompanyProfilePage(),
          ),
          GoRoute(
            path: 'branches',
            name: AppRouter.branchesName,
            builder: (BuildContext context, GoRouterState state) =>
                const BranchesPage(),
            routes: <RouteBase>[
              GoRoute(
                path: 'new',
                name: AppRouter.branchNewName,
                builder: (BuildContext context, GoRouterState state) =>
                    const BranchFormPage(),
              ),
              GoRoute(
                path: ':id/edit',
                name: AppRouter.branchEditName,
                builder: (BuildContext context, GoRouterState state) {
                  final String? id = state.pathParameters['id'];
                  return BranchFormPage(
                    key: ValueKey<String>('branch-edit-${id ?? ''}'),
                    branchId: id,
                  );
                },
              ),
            ],
          ),
          GoRoute(
            path: 'devices',
            name: AppRouter.companyDevicesName,
            builder: (BuildContext context, GoRouterState state) =>
                const CompanyDevicesPage(),
          ),
          GoRoute(
              path: 'assistant',
              name: AppRouter.assistantAskName,
              builder: (BuildContext context, GoRouterState state) =>
                  const AssistantAskPage(),
            ),
            GoRoute(
            path: 'members',
            name: AppRouter.membersName,
            builder: (BuildContext context, GoRouterState state) =>
                const MembersPage(),
            routes: <RouteBase>[
              GoRoute(
                path: ':id/permissions',
                name: AppRouter.memberPermissionsName,
                builder: (BuildContext context, GoRouterState state) {
                  final String? id = state.pathParameters['id'];
                  return MemberPermissionsPage(
                    key: ValueKey<String>('member-perm-${id ?? ''}'),
                    memberId: id ?? '',
                  );
                },
              ),
            ],
          ),
          GoRoute(
            path: 'profile',
            name: AppRouter.profileName,
            builder: (BuildContext context, GoRouterState state) =>
                const ProfilePage(),
          ),
          GoRoute(
            path: 'printer',
            name: AppRouter.printerSettingsName,
            builder: (BuildContext context, GoRouterState state) =>
                const PrinterSettingsPage(),
          ),
        ],
      ),
      GoRoute(
        path: AppRouter.accountingPath,
        name: AppRouter.accountingName,
        builder: (BuildContext context, GoRouterState state) =>
            const AccountingHubPage(),
      ),
      GoRoute(
        path: AppRouter.accountingChartPath,
        name: AppRouter.accountingChartName,
        builder: (BuildContext context, GoRouterState state) =>
            const ChartOfAccountsPage(),
      ),
      GoRoute(
        path: AppRouter.accountingJournalPath,
        name: AppRouter.accountingJournalName,
        builder: (BuildContext context, GoRouterState state) =>
            const JournalPage(),
      ),
      // القيد اليدوي شاشة كتابة في اليومية: بتتقفل بالصلاحية مش بالزرار بس،
      // لأن الراوت مفتوح لأي حد عنده اللينك على الويب.
      GoRoute(
        path: AppRouter.accountingManualEntryPath,
        name: AppRouter.accountingManualEntryName,
        builder: (BuildContext context, GoRouterState state) =>
            const PermissionGate(
          permission: MemberPermission.accountingManage,
          title: 'المحاسبة',
          child: ManualEntryPage(),
        ),
      ),
      GoRoute(
        path: AppRouter.accountingErrorsPath,
        name: AppRouter.accountingErrorsName,
        builder: (BuildContext context, GoRouterState state) =>
            const PostingErrorsPage(),
      ),
      GoRoute(
        path: AppRouter.accountingOpeningPath,
        name: AppRouter.accountingOpeningName,
        builder: (BuildContext context, GoRouterState state) =>
            const OpeningBalancesPage(),
      ),
      GoRoute(
        path: AppRouter.accountingLedgerPath,
        name: AppRouter.accountingLedgerName,
        builder: (BuildContext context, GoRouterState state) =>
            const LedgerPage(),
      ),
      GoRoute(
        path: AppRouter.accountingTrialBalancePath,
        name: AppRouter.accountingTrialBalanceName,
        builder: (BuildContext context, GoRouterState state) =>
            const TrialBalancePage(),
      ),
      GoRoute(
        path: AppRouter.accountingBalanceSheetPath,
        name: AppRouter.accountingBalanceSheetName,
        builder: (BuildContext context, GoRouterState state) =>
            const BalanceSheetPage(),
      ),
      GoRoute(
        path: AppRouter.accountingIncomeStatementPath,
        name: AppRouter.accountingIncomeStatementName,
        builder: (BuildContext context, GoRouterState state) =>
            const IncomeStatementPage(),
      ),
      GoRoute(
        path: AppRouter.accountingVatPath,
        name: AppRouter.accountingVatName,
        builder: (BuildContext context, GoRouterState state) =>
            const VatReportPage(),
      ),
      GoRoute(
        path: AppRouter.reportsPath,
        name: AppRouter.reportsName,
        builder: (BuildContext context, GoRouterState state) =>
            const ReportsHubPage(),
      ),
      GoRoute(
        path: AppRouter.reportSalesSummaryPath,
        name: AppRouter.reportSalesSummaryName,
        builder: (BuildContext context, GoRouterState state) =>
            const SalesSummaryPage(),
      ),
      GoRoute(
        path: AppRouter.reportCashierPath,
        name: AppRouter.reportCashierName,
        builder: (BuildContext context, GoRouterState state) =>
            const CashierReportPage(),
      ),
      GoRoute(
        path: AppRouter.reportTopProductsPath,
        name: AppRouter.reportTopProductsName,
        builder: (BuildContext context, GoRouterState state) =>
            const TopProductsPage(),
      ),
      GoRoute(
        path: AppRouter.reportTopCustomersPath,
        name: AppRouter.reportTopCustomersName,
        builder: (BuildContext context, GoRouterState state) =>
            const TopCustomersPage(),
      ),
      GoRoute(
        path: AppRouter.reportStockValuationPath,
        name: AppRouter.reportStockValuationName,
        builder: (BuildContext context, GoRouterState state) =>
            const StockValuationPage(),
      ),
      GoRoute(
        path: AppRouter.reportLowStockPath,
        name: AppRouter.reportLowStockName,
        builder: (BuildContext context, GoRouterState state) =>
            const LowStockPage(),
      ),
      GoRoute(
        path: AppRouter.reportDeadStockPath,
        name: AppRouter.reportDeadStockName,
        builder: (BuildContext context, GoRouterState state) =>
            const DeadStockPage(),
      ),
      GoRoute(
        path: AppRouter.reportProfitLossPath,
        name: AppRouter.reportProfitLossName,
        builder: (BuildContext context, GoRouterState state) =>
            const ProfitLossPage(),
      ),
      GoRoute(
        path: AppRouter.reportProfitByProductPath,
        name: AppRouter.reportProfitByProductName,
        builder: (BuildContext context, GoRouterState state) =>
            const ProfitByProductPage(),
      ),
      GoRoute(
        path: AppRouter.reportReceivablesPath,
        name: AppRouter.reportReceivablesName,
        builder: (BuildContext context, GoRouterState state) =>
            const ReceivablesPage(),
      ),
      GoRoute(
        path: AppRouter.reportPayablesPath,
        name: AppRouter.reportPayablesName,
        builder: (BuildContext context, GoRouterState state) =>
            const PayablesPage(),
      ),
      GoRoute(
        path: AppRouter.posPath,
        name: AppRouter.posName,
        builder: (BuildContext context, GoRouterState state) =>
            const PosPage(),
      ),
    ],
    errorBuilder: (BuildContext context, GoRouterState state) {
      final AppLocalizations l10n = AppLocalizations.of(context);
      return Scaffold(
        body: AppErrorView(
          title: l10n.errorTitle,
          message: l10n.errorRouteNotFound,
          retryLabel: l10n.actionGoHome,
          onRetry: () => context.goNamed(AppRouter.homeName),
        ),
      );
    },
  );

  // الربط بعد الإنشاء: المراقب بيقرا المسار الحالي من الراوتر وقت التنقّل.
  telemetryObserver.attachRouter(router);

  // دوسة الإشعار (من البلجن المحلي أو من إشعار فايربيز) بتفتح صفحة الإشعارات.
  PushService.onNotificationTap = (String? payload) {
    if (!router.canPop()) {
      router.goNamed(AppRouter.notificationsName);
      return;
    }
    router.pushNamed(AppRouter.notificationsName);
  };

  ref.listen<AuthState>(authProvider, (AuthState? previous, AuthState next) {
    if (previous?.status != next.status) {
      router.refresh();
    }
    // بعد الدخول: تسجيل توكن الإشعارات بيبدأ من هنا، مش من دوسة على الكارت.
    // الأندرويد بيطلب الإذن أول مرة بنفسه جوه autoRegister.
    if (next.status == AuthStatus.authenticated &&
        previous?.status != AuthStatus.authenticated) {
      unawaited(ref.read(pushStatusProvider.notifier).autoRegister());
    }
  });

  // الصلاحيات بتتغيّر من غير تنقّل (المدير يشيل صلاحية والكاشير واقف على
  // شاشة)، فالراوتر بيعيد حساب قراره أول ما العضو أو صلاحياته تتغيّر —
  // البند يختفي من السايد بار والشاشة المفتوحة تترمي على الرئيسية فورًا.
  ref.listen(currentMemberProvider, (_, __) => router.refresh());

  ref.listen(userProfileProvider, (prev, next) {
    final bool wasLoaded = prev?.hasValue ?? false;
    final bool isLoaded = next.hasValue;
    if (!wasLoaded && isLoaded) {
      router.refresh();
    }
  });

  // بوابة البروفايل: بتتابع فشل تحميله (فيها ref.listen على البروفايل)،
  // والراوتر بيقرا قرارها في الـredirect. الاستماع هنا كمان بيخليها عايشة
  // وبينعاد الرسم لما قرارها يتغير.
  ref.listen<ProfileGateAction>(profileGateProvider, (
    ProfileGateAction? previous,
    ProfileGateAction next,
  ) {
    if (previous != next) {
      router.refresh();
    }
  });

  ref.listen<AsyncValue<AdminAppConfig>>(appConfigProvider, (prev, next) {
    if (prev?.valueOrNull?.featureFlags != next.valueOrNull?.featureFlags) {
      router.refresh();
    }
  });

  ref.onDispose(router.dispose);

  return router;
});

class _AuthLoadingPage extends ConsumerWidget {
  const _AuthLoadingPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ProfileGateAction action = ref.watch(profileGateProvider);

    // تحميل البروفايل فشل أكتر من السقف: بنقول للمستخدم ونخليه يحاول، بدل
    // ما يفضل قاعد على شاشة بتلف للأبد.
    if (action == ProfileGateAction.showRetry) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: AppErrorView(
                  title: 'تعذر تحميل بيانات الحساب',
                  message: 'البيانات ما وصلتش. جرّب تاني، ولو المشكلة كملت كلّم الدعم.',
                  retryLabel: 'حاول تاني',
                  onRetry: () =>
                      ref.read(profileGateProvider.notifier).retryNow(),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return const Scaffold(body: AppLoader());
  }
}
