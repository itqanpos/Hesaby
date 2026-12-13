// lib/app/app.dart

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/preferences/app_preferences_providers.dart';
import '../core/telemetry/telemetry.dart';
import '../core/utils/formatters.dart';
import '../features/companies/presentation/providers/company_context_provider.dart';
import '../features/companies/presentation/providers/company_context_state.dart';
import '../l10n/app_localizations.dart';
import '../l10n/app_localizations_ar.dart';
import 'config/app_constants.dart';
import 'router.dart';
import 'theme/app_theme.dart';

/// Root widget of the HESABI application.
///
/// The theme mode and the preferred locale are read from local
/// preferences; both fall back to sensible defaults while the async
/// providers are still loading.
class HesabiApp extends ConsumerWidget {
  const HesabiApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final GoRouter router = ref.watch(appRouterProvider);

    final ThemeMode themeMode =
        ref.watch(themeModeProvider).valueOrNull ?? ThemeMode.system;

    // العملة: رمز العرض مصدره الشركة الحالية، وكل الشاشات والطباعة بتقراه من
    // AppFormatters.
    final CompanyContextState companyContext =
        ref.watch(companyContextProvider);
    // الشركة الحالية بتبعت مع أي خطأ أو قياس عشان اللوحة تجمّعهم.
    Telemetry.setCompanyId(companyContext.currentCompany?.id);
    AppFormatters.setCurrencyCode(companyContext.currentCompany?.currency);

    // الإنجليزي لسه مش موجود: نصوص التطبيق عربي، فاختيار en بيقلب الاتجاه
    // لـLTR والنص يفضل عربي. القيمة المحفوظة بتتساب زي ما هي، بس مش بتتطبق
    // لحد ما كتالوج النصوص يبقى جاهز.
    final Locale? storedLocale = ref.watch(localeProvider).valueOrNull;
    final Locale? locale =
        storedLocale?.languageCode == 'en' ? null : storedLocale;

    return MaterialApp.router(
      title: AppConstants.appName,
      onGenerateTitle: (BuildContext context) =>
          AppLocalizations.of(context).appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      locale: locale,
      routerConfig: router,
      supportedLocales: AppLocalizations.supportedLocales,
      // الخدمات (باني الإيصال الحراري وPDF) مش عندها BuildContext، فبتقرا
      // نصوص اللغة الحالية من هنا.
      builder: (BuildContext context, Widget? child) {
        L10n.current =
            Localizations.of<AppLocalizations>(context, AppLocalizations) ??
                const AppLocalizationsAr();
        return child ?? const SizedBox.shrink();
      },
      localizationsDelegates: const <LocalizationsDelegate<Object>>[
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    );
  }
}
