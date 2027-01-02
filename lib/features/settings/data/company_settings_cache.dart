// lib/features/settings/data/company_settings_cache.dart
//
// إعدادات الشركة على الجهاز.
//
// أهم رقم فيها للبيع: **نسبة الضريبة**. `companySettingsProvider` كانت قراءة
// شبكة صافية، فأوفلاين المزوّد بيرجع خطأ وكل المشتقّات بتقع على
// `CompanySettings.defaults('')` — ونسبة الضريبة الافتراضية **صفر**. يعني
// فاتورة أوفلاين بتتسجل بضريبة صفر، والسيرفر بياخد `tax_amount` من الحمولة
// زي ما هي، فالمبلغ على الفاتورة أقل من الصح.
//
// ومعاها: أقصى خصم، البيع من غير رصيد، البيع الآجل، وإعدادات الطباعة.
//
// نفس القاعدة: قراءة ناجحة بتتحفظ، وفشل شبكة بيرجّع آخر نسخة. مفيش نسخة =
// الخطأ زي الأول (والسلوك الافتراضي زي ما هو).

import '../../../core/cache/json_local_cache.dart';
import '../domain/entities/company_settings.dart';

/// بادئة كاش إعدادات الشركة في [JsonLocalCache].
const String companySettingsCachePrefix = 'company_settings';

Future<void> saveCachedCompanySettings(
  JsonLocalCache cache,
  CompanySettings settings,
) =>
    cache.saveList(
      prefix: companySettingsCachePrefix,
      companyId: settings.companyId,
      items: <Map<String, Object?>>[encodeCompanySettings(settings)],
    );

CompanySettings? loadCachedCompanySettings(
  JsonLocalCache cache, {
  required String companyId,
}) {
  final List<Map<String, dynamic>>? rows = cache.loadList(
    prefix: companySettingsCachePrefix,
    companyId: companyId,
  );
  if (rows == null || rows.isEmpty) return null;
  return decodeCompanySettings(rows.first);
}

Map<String, Object?> encodeCompanySettings(CompanySettings s) =>
    <String, Object?>{
      'company_id': s.companyId,
      'default_tax_rate': s.defaultTaxRate,
      'max_discount_percent': s.maxDiscountPercent,
      'allow_sale_without_stock': s.allowSaleWithoutStock,
      'allow_credit_sale': s.allowCreditSale,
      'require_shift_close': s.requireShiftClose,
      'shift_auto_open': s.shiftAutoOpen,
      'shift_auto_close': s.shiftAutoClose,
      'work_start_time': s.workStartTime,
      'rest_weekday': s.restWeekday,
      'receipt_footer': s.receiptFooter,
      'logo_url': s.logoUrl,
      'print_font_scale': s.printFontScale,
      'print_font_weight': s.printFontWeight.value,
      'print_font_scale_a4': s.printFontScaleA4,
      'print_direct_enabled': s.printDirectEnabled,
      'show_tax_number_on_print': s.showTaxNumberOnPrint,
      'show_commercial_register_on_print': s.showCommercialRegisterOnPrint,
      'show_currency_symbol': s.showCurrencySymbol,
      'show_qr_on_print': s.showQrOnPrint,
      'created_at': s.createdAt.toIso8601String(),
      'updated_at': s.updatedAt.toIso8601String(),
    };

CompanySettings decodeCompanySettings(Map<String, dynamic> row) {
  final CompanySettings defaults = CompanySettings.defaults(
    (row['company_id'] as String?) ?? '',
  );
  return CompanySettings(
    companyId: (row['company_id'] as String?) ?? '',
    // النسبة والحدود: `null` في الصف التالف معناها «مش معروف»، وساعتها
    // الافتراضي أصدق من صفر مخترع.
    defaultTaxRate:
        (row['default_tax_rate'] as num?)?.toDouble() ?? defaults.defaultTaxRate,
    maxDiscountPercent: (row['max_discount_percent'] as num?)?.toDouble() ??
        defaults.maxDiscountPercent,
    allowSaleWithoutStock: row['allow_sale_without_stock'] == true,
    allowCreditSale:
        row['allow_credit_sale'] == null ? defaults.allowCreditSale : row['allow_credit_sale'] == true,
    requireShiftClose: row['require_shift_close'] == true,
    shiftAutoOpen: row['shift_auto_open'] == true,
    shiftAutoClose: row['shift_auto_close'] == true,
    workStartTime:
        (row['work_start_time'] as String?) ?? defaults.workStartTime,
    restWeekday: (row['rest_weekday'] as num?)?.toInt(),
    receiptFooter:
        (row['receipt_footer'] as String?) ?? defaults.receiptFooter,
    logoUrl: row['logo_url'] as String?,
    printFontScale:
        (row['print_font_scale'] as num?)?.toDouble() ?? defaults.printFontScale,
    printFontWeight:
        PrintFontWeight.fromString(row['print_font_weight'] as String?),
    printFontScaleA4: (row['print_font_scale_a4'] as num?)?.toDouble() ??
        defaults.printFontScaleA4,
    printDirectEnabled: row['print_direct_enabled'] == true,
    showTaxNumberOnPrint: row['show_tax_number_on_print'] == true,
    showCommercialRegisterOnPrint:
        row['show_commercial_register_on_print'] == true,
    showCurrencySymbol: row['show_currency_symbol'] == null
        ? defaults.showCurrencySymbol
        : row['show_currency_symbol'] == true,
    showQrOnPrint: row['show_qr_on_print'] == true,
    createdAt: _date(row['created_at'], defaults.createdAt),
    updatedAt: _date(row['updated_at'], defaults.updatedAt),
  );
}

DateTime _date(Object? value, DateTime fallback) {
  final DateTime? parsed = DateTime.tryParse((value as String?) ?? '');
  return parsed ?? fallback;
}
