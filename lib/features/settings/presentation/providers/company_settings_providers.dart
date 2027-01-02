import 'dart:async';

// lib/features/settings/presentation/providers/company_settings_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/network/supabase_client_provider.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../../core/cache/json_local_cache.dart';
import '../../../../core/cache/local_cache_provider.dart';
import '../../data/company_settings_cache.dart';
import '../../data/repositories/company_settings_repository_impl.dart';
import '../../data/services/logo_storage_service.dart';
import '../../domain/entities/company_settings.dart';
import '../../domain/repositories/company_settings_repository.dart';

// ============================================================================
// Repository
// ============================================================================

final Provider<CompanySettingsRepository>
    companySettingsRepositoryProvider =
    Provider<CompanySettingsRepository>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  return CompanySettingsRepositoryImpl(client);
});

// ============================================================================
// Settings notifier
// ============================================================================

class CompanySettingsNotifier extends AsyncNotifier<CompanySettings> {
  String? _companyId;
  bool _isDisposed = false;

  @override
  Future<CompanySettings> build() async {
    _isDisposed = false;
    ref.onDispose(() => _isDisposed = true);

    final String? companyId = ref.watch(
      companyContextProvider.select(
        (CompanyContextState s) => s.currentCompany?.id,
      ),
    );

    _companyId = companyId;

    if (companyId == null) {
      return CompanySettings.defaults('');
    }

    try {
      final CompanySettings fresh =
          await ref.read(companySettingsRepositoryProvider).getSettings(companyId);
      final JsonLocalCache? cache =
          ref.read(jsonLocalCacheProvider).valueOrNull;
      if (cache != null) {
        unawaited(saveCachedCompanySettings(cache, fresh));
      }
      return fresh;
    } on Object {
      // أوفلاين: الإعدادات المحفوظة. أهم رقم فيها نسبة الضريبة — من غيرها
      // البيع بيحسب ضريبة صفر والفاتورة تطلع ناقصة.
      final JsonLocalCache? cache =
          ref.read(jsonLocalCacheProvider).valueOrNull;
      final CompanySettings? cached = cache == null
          ? null
          : loadCachedCompanySettings(cache, companyId: companyId);
      if (cached == null) rethrow;
      return cached;
    }
  }

  /// Applies a partial update. Optimistic: publishes the new state
  /// immediately, then persists; on failure restores the previous value.
  Future<void> updateSettings({
    double? defaultTaxRate,
    double? maxDiscountPercent,
    bool? allowSaleWithoutStock,
    bool? allowCreditSale,
    bool? requireShiftClose,
    bool? shiftAutoOpen,
    bool? shiftAutoClose,
    String? workStartTime,
    int? restWeekday,
    bool clearRestWeekday = false,
    String? receiptFooter,
    String? logoUrl,
    bool clearLogo = false,
    double? printFontScale,
    PrintFontWeight? printFontWeight,
    double? printFontScaleA4,
    bool? printDirectEnabled,
    bool? showTaxNumberOnPrint,
    bool? showCommercialRegisterOnPrint,
    bool? showCurrencySymbol,
    bool? showQrOnPrint,
  }) async {
    final String? companyId = _companyId;
    if (companyId == null || companyId.isEmpty) {
      throw const CompanySettingsException(
        type: CompanySettingsFailureType.unauthorized,
        cause: 'No company is currently selected.',
      );
    }

    final CompanySettings? previous = state.valueOrNull;

    if (previous != null && !_isDisposed) {
      state = AsyncData<CompanySettings>(
        previous.copyWith(
          defaultTaxRate: defaultTaxRate,
          maxDiscountPercent: maxDiscountPercent,
          allowSaleWithoutStock: allowSaleWithoutStock,
          allowCreditSale: allowCreditSale,
          requireShiftClose: requireShiftClose,
          shiftAutoOpen: shiftAutoOpen,
          shiftAutoClose: shiftAutoClose,
          restWeekday: restWeekday,
          clearRestWeekday: clearRestWeekday,
          receiptFooter: receiptFooter,
          logoUrl: logoUrl,
          clearLogo: clearLogo,
          printFontScale: printFontScale,
          printFontWeight: printFontWeight,
          printFontScaleA4: printFontScaleA4,
          printDirectEnabled: printDirectEnabled,
          showTaxNumberOnPrint: showTaxNumberOnPrint,
          showCommercialRegisterOnPrint: showCommercialRegisterOnPrint,
          showCurrencySymbol: showCurrencySymbol,
          showQrOnPrint: showQrOnPrint,
          updatedAt: DateTime.now().toUtc(),
        ),
      );
    }

    try {
      final CompanySettings fresh = await ref
          .read(companySettingsRepositoryProvider)
          .updateSettings(
            companyId: companyId,
            defaultTaxRate: defaultTaxRate,
            maxDiscountPercent: maxDiscountPercent,
            allowSaleWithoutStock: allowSaleWithoutStock,
            allowCreditSale: allowCreditSale,
            requireShiftClose: requireShiftClose,
            shiftAutoOpen: shiftAutoOpen,
            shiftAutoClose: shiftAutoClose,
            workStartTime: workStartTime,
            restWeekday: restWeekday,
            clearRestWeekday: clearRestWeekday,
            receiptFooter: receiptFooter,
            logoUrl: logoUrl,
            clearLogo: clearLogo,
            printFontScale: printFontScale,
            printFontWeight: printFontWeight,
            printFontScaleA4: printFontScaleA4,
            printDirectEnabled: printDirectEnabled,
            showTaxNumberOnPrint: showTaxNumberOnPrint,
            showCommercialRegisterOnPrint: showCommercialRegisterOnPrint,
            showCurrencySymbol: showCurrencySymbol,
            showQrOnPrint: showQrOnPrint,
          );

      if (!_isDisposed) {
        state = AsyncData<CompanySettings>(fresh);
      }
    } catch (error, stackTrace) {
      if (!_isDisposed) {
        if (previous != null) {
          state = AsyncData<CompanySettings>(previous);
        } else {
          state = AsyncError<CompanySettings>(error, stackTrace);
        }
      }
      rethrow;
    }
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }
}

final AsyncNotifierProvider<CompanySettingsNotifier, CompanySettings>
    companySettingsProvider =
    AsyncNotifierProvider<CompanySettingsNotifier, CompanySettings>(
  CompanySettingsNotifier.new,
);

// ============================================================================
// Derived providers — business settings
// ============================================================================

final Provider<double> defaultTaxRateProvider = Provider<double>((ref) {
  final CompanySettings settings =
      ref.watch(companySettingsProvider).valueOrNull ??
          CompanySettings.defaults('');
  return settings.defaultTaxRate;
});

final Provider<double> maxDiscountPercentProvider = Provider<double>((ref) {
  final CompanySettings settings =
      ref.watch(companySettingsProvider).valueOrNull ??
          CompanySettings.defaults('');
  return settings.maxDiscountPercent;
});

final Provider<bool> allowSaleWithoutStockProvider =
    Provider<bool>((ref) {
  final CompanySettings settings =
      ref.watch(companySettingsProvider).valueOrNull ??
          CompanySettings.defaults('');
  return settings.allowSaleWithoutStock;
});

final Provider<bool> allowCreditSaleProvider = Provider<bool>((ref) {
  final CompanySettings settings =
      ref.watch(companySettingsProvider).valueOrNull ??
          CompanySettings.defaults('');
  return settings.allowCreditSale;
});

/// «إلزام إغلاق الوردية» — الافتراضي مقفول: البيع مش بيتوقف على وردية.
/// يوم الراحة الأسبوعي للشركة (1 = الاثنين … 7 = الأحد)، أو null = مفيش.
final Provider<int?> restWeekdayProvider = Provider<int?>((ref) {
  final CompanySettings settings =
      ref.watch(companySettingsProvider).valueOrNull ??
          CompanySettings.defaults('');
  return settings.restWeekday;
});

final Provider<bool> requireShiftCloseProvider = Provider<bool>((ref) {
  final CompanySettings settings =
      ref.watch(companySettingsProvider).valueOrNull ??
          CompanySettings.defaults('');
  return settings.requireShiftClose;
});

final Provider<String> receiptFooterProvider = Provider<String>((ref) {
  final CompanySettings settings =
      ref.watch(companySettingsProvider).valueOrNull ??
          CompanySettings.defaults('');
  return settings.receiptFooter;
});

// ============================================================================
// Derived providers — print settings
// ============================================================================

/// Public URL of the company logo, or `null` when none uploaded.
final Provider<String?> companyLogoUrlProvider = Provider<String?>((ref) {
  return ref.watch(companySettingsProvider).valueOrNull?.logoUrl;
});

/// Font scale for thermal receipts (0.8 – 1.6).
final Provider<double> printFontScaleProvider = Provider<double>((ref) {
  final CompanySettings settings =
      ref.watch(companySettingsProvider).valueOrNull ??
          CompanySettings.defaults('');
  return settings.printFontScale;
});

/// Font weight for printed documents.
final Provider<PrintFontWeight> printFontWeightProvider =
    Provider<PrintFontWeight>((ref) {
  final CompanySettings settings =
      ref.watch(companySettingsProvider).valueOrNull ??
          CompanySettings.defaults('');
  return settings.printFontWeight;
});

/// Font scale for A4 / PDF documents (0.8 – 1.6).
final Provider<double> printFontScaleA4Provider = Provider<double>((ref) {
  final CompanySettings settings =
      ref.watch(companySettingsProvider).valueOrNull ??
          CompanySettings.defaults('');
  return settings.printFontScaleA4;
});

/// Whether printing skips the preview dialog.
final Provider<bool> printDirectEnabledProvider = Provider<bool>((ref) {
  final CompanySettings settings =
      ref.watch(companySettingsProvider).valueOrNull ??
          CompanySettings.defaults('');
  return settings.printDirectEnabled;
});

/// Whether the company tax number is printed on receipts.
final Provider<bool> showTaxNumberOnPrintProvider = Provider<bool>((ref) {
  final CompanySettings settings =
      ref.watch(companySettingsProvider).valueOrNull ??
          CompanySettings.defaults('');
  return settings.showTaxNumberOnPrint;
});

/// Whether the company commercial register is printed on receipts.
final Provider<bool> showCommercialRegisterOnPrintProvider =
    Provider<bool>((ref) {
  final CompanySettings settings =
      ref.watch(companySettingsProvider).valueOrNull ??
          CompanySettings.defaults('');
  return settings.showCommercialRegisterOnPrint;
});

/// Whether the currency symbol (ج.م) is printed next to amounts.
final Provider<bool> showCurrencySymbolProvider = Provider<bool>((ref) {
  final CompanySettings settings =
      ref.watch(companySettingsProvider).valueOrNull ??
          CompanySettings.defaults('');
  return settings.showCurrencySymbol;
});

/// هل يطبع QR أسفل الإيصالات؟ (`show_qr_on_print` في إعدادات الشركة)
final Provider<bool> showQrOnPrintProvider = Provider<bool>((ref) {
  final CompanySettings settings =
      ref.watch(companySettingsProvider).valueOrNull ??
          CompanySettings.defaults('');
  return settings.showQrOnPrint;
});

/// Storage access for company logos.
///
/// Replaces the old `logoStorageServiceFromSupabase` global, which read
/// `Supabase.instance` the first time the file was touched.
final Provider<LogoStorageService> logoStorageServiceProvider =
    Provider<LogoStorageService>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  if (client == null) {
    throw StateError('Supabase client is not initialised.');
  }
  return LogoStorageService(client);
});
