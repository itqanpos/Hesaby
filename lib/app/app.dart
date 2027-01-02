// lib/app/app.dart

import 'dart:async';

import 'package:flutter/material.dart';
// ignore: implementation_imports
import 'package:flutter_localizations/src/widgets_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/input/digit_key_tracker.dart';
import '../core/preferences/app_preferences_providers.dart';
import '../core/telemetry/telemetry.dart';
import '../core/utils/formatters.dart';
import '../features/companies/presentation/providers/company_context_provider.dart';
import '../features/companies/presentation/providers/company_context_state.dart';
import '../features/settings/domain/entities/company_settings.dart';
import '../features/settings/presentation/providers/company_settings_providers.dart';
import '../l10n/app_localizations.dart';
import '../l10n/arabic_localizations.dart';
import '../l10n/app_localizations_ar.dart';
import '../shared/widgets/offline_cache_warmer.dart';
import '../shared/widgets/shift_status_refresher.dart';
import '../features/cash/presentation/widgets/shift_auto_policy.dart';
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

    // إظهار رمز العملة: إعداد الشركة بيحكم كل الشاشات والطباعة. قبل ما
    // الإعدادات توصل بنقرأ آخر قيمة محفوظة محليًا، عشان أول فريم ما يظهرش
    // الرمز ثم يختفي.
    final CompanySettings? companySettings =
        ref.watch(companySettingsProvider).valueOrNull;
    final bool cachedShowCurrency =
        ref.watch(cachedShowCurrencySymbolProvider).valueOrNull ?? true;
    AppFormatters.setShowCurrencySymbol(
      companySettings?.showCurrencySymbol ?? cachedShowCurrency,
    );
    ref.listen<AsyncValue<CompanySettings>>(companySettingsProvider,
        (AsyncValue<CompanySettings>? previous,
            AsyncValue<CompanySettings> next) {
      final CompanySettings? fresh = next.valueOrNull;
      if (fresh == null) return;
      if (previous?.valueOrNull?.showCurrencySymbol ==
          fresh.showCurrencySymbol) {
        return;
      }
      unawaited(cacheShowCurrencySymbol(ref, fresh.showCurrencySymbol));
    });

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
        // مستمع دورة حياة التطبيق فوق الراوتر مش جوّه الهيدر: شاشات الديسكتوب
        // بتشيل الهيدر خالص (`hideAppBar: true`)، فكان المستمع بيتشال معاه
        // وحالة الوردية بتفضل قديمة لحد reload — نفس مشكلة تاب الويب.
        return DigitKeyTracker(
          child: ShiftStatusRefresher(
          // سياسة الوردية اليومية (فتح تلقائي / قفل إجباري) فوق الراوتر
          // زي مستمع الحالة: بتشتغل أول ما الإعدادات والشركة يبقوا جاهزين،
          // مش جوّه شاشة معيّنة.
            child: ShiftAutoPolicy(
              // تسخين كاش الأوفلاين بعد الإقلاع: من غيره أول فتحة أونلاين
              // على جهاز ما فتحش شاشة البيع بتسيب لقطة المخزون فاضية،
              // والبيع كله يتقفل أوفلاين.
              child: OfflineCacheWarmer(
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          ),
        );
      },
      localizationsDelegates: const <LocalizationsDelegate<Object>>[
        AppLocalizations.delegate,
        // عربي بس: بدل GlobalMaterialLocalizations/GlobalCupertinoLocalizations
        // اللي بيشيلوا ترجمات ~80 لغة (727+68 كيلو في الباندل).
        ArabicMaterialLocalizationsDelegate(),
        GlobalWidgetsLocalizations.delegate,
        ArabicCupertinoLocalizationsDelegate(),
      ],
    );
  }
}
