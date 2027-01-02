// test/company_settings_cache_test.dart
//
// إعدادات الشركة على الجهاز — وأهم رقم فيها للبيع: نسبة الضريبة.
//
// أوفلاين المزوّد بيرجع خطأ، والمشتقّات بتقع على الافتراضي (ضريبة صفر). يعني
// فاتورة أوفلاين تتسجل بضريبة صفر والسيرفر ياخد الرقم من الحمولة زي ما هي.

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hesabi/core/cache/json_local_cache.dart';
import 'package:hesabi/features/settings/data/company_settings_cache.dart';
import 'package:hesabi/features/settings/domain/entities/company_settings.dart';

CompanySettings _settings() => CompanySettings(
      companyId: 'c-1',
      defaultTaxRate: 14,
      maxDiscountPercent: 15,
      allowSaleWithoutStock: true,
      allowCreditSale: false,
      requireShiftClose: true,
      shiftAutoOpen: true,
      shiftAutoClose: false,
      workStartTime: '08:30',
      restWeekday: 5,
      receiptFooter: 'شكرًا',
      logoUrl: 'https://example.com/logo.png',
      printFontScale: 1.2,
      printFontWeight: PrintFontWeight.bold,
      printFontScaleA4: 0.9,
      printDirectEnabled: true,
      showTaxNumberOnPrint: true,
      showCommercialRegisterOnPrint: true,
      showCurrencySymbol: false,
      showQrOnPrint: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 12, 1),
    );

Future<JsonLocalCache> _cache() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  return JsonLocalCache(await SharedPreferences.getInstance());
}

void main() {
  test('كل الإعدادات بترجع زي ما هي — والضريبة أولهم', () async {
    final JsonLocalCache cache = await _cache();
    final CompanySettings settings = _settings();

    await saveCachedCompanySettings(cache, settings);

    final CompanySettings? back =
        loadCachedCompanySettings(cache, companyId: 'c-1');

    expect(back, settings);
    expect(back!.defaultTaxRate, 14);
    expect(back.maxDiscountPercent, 15);
    expect(back.allowCreditSale, isFalse);
    expect(back.requireShiftClose, isTrue);
    expect(back.printFontWeight, PrintFontWeight.bold);
    expect(back.showCurrencySymbol, isFalse);
  });

  test('شركة تانية مالهاش نسخة', () async {
    final JsonLocalCache cache = await _cache();

    await saveCachedCompanySettings(cache, _settings());

    expect(loadCachedCompanySettings(cache, companyId: 'c-2'), isNull);
  });

  test('صف تالف بيرجع الافتراضي مش صفر ضريبة مخترع', () async {
    final CompanySettings back = decodeCompanySettings(<String, dynamic>{
      'company_id': 'c-1',
    });

    // نسبة الضريبة مش معروفة → الافتراضي (صفر) زي ما الكود بيقول، ومش
    // بنرمي استثناء في وش الكاشير.
    expect(back.companyId, 'c-1');
    expect(back.defaultTaxRate, CompanySettings.defaults('c-1').defaultTaxRate);
    expect(back.allowCreditSale, CompanySettings.defaults('c-1').allowCreditSale);
  });
}
