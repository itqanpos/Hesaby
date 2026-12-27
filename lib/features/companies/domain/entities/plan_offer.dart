// lib/features/companies/domain/entities/plan_offer.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

/// دورة فوترة الباقة، زي ما بترجع من قاعدة البيانات.
enum PlanCycle {
  monthly,
  yearly,
  lifetime;

  String get label => switch (this) {
    PlanCycle.monthly => 'شهري',
    PlanCycle.yearly => 'سنوي',
    PlanCycle.lifetime => 'مدى الحياة',
  };

  /// كلمة صغيرة تحت اسم الدورة في شاشة الاختيار.
  String get hint => switch (this) {
    PlanCycle.monthly => 'فاتورة كل شهر',
    PlanCycle.yearly => 'فاتورة كل سنة',
    PlanCycle.lifetime => 'دفعة واحدة',
  };

  static PlanCycle? fromApi(String? value) {
    switch (value) {
      case 'monthly':
        return PlanCycle.monthly;
      case 'yearly':
        return PlanCycle.yearly;
      case 'lifetime':
        return PlanCycle.lifetime;
    }
    return null;
  }
}

/// باقة واحدة زي ما التطبيق بيقراها من `app_plans_catalog()`.
///
/// **مفيش أي سعر أو حد مكتوب في الكود**: كل حقل هنا جاي من صف الباقة في
/// القاعدة. السعر المخزّن **شامل** ضريبة القيمة المضافة لما [vatIncluded]
/// تكون true، ومفيش أي حساب ضريبة في التطبيق.
@immutable
class PlanOffer extends Equatable {
  const PlanOffer({
    required this.code,
    required this.planRowId,
    required this.label,
    required this.name,
    this.packageKey,
    this.billingCycle,
    this.price,
    this.currency = 'EGP',
    this.vatIncluded = false,
    this.trialDays,
    this.priceLockMonths,
    this.limitsSoft = true,
    this.priceNote,
    this.tier,
    this.durationDays,
    this.maxUsers,
    this.maxBranches,
    this.maxReps,
    this.maxDevices,
    this.maxProducts,
    this.maxInvoicesMonth,
  });

  /// المفتاح الثابت للباقة (shop_monthly، distributor_lifetime…).
  final String code;

  /// معرّف الصف في `subscription_plans` — هو اللي بيتبعت مع الطلب.
  final String planRowId;

  /// الاسم الكامل زي «المحل — شهري».
  final String label;

  final String name;
  final String? packageKey;
  final PlanCycle? billingCycle;
  final double? price;
  final String currency;
  final bool vatIncluded;
  final int? trialDays;
  final int? priceLockMonths;
  final bool limitsSoft;
  final String? priceNote;
  final String? tier;
  final int? durationDays;
  final int? maxUsers;
  final int? maxBranches;
  final int? maxReps;
  final int? maxDevices;
  final int? maxProducts;
  final int? maxInvoicesMonth;

  /// الدورة الفعلية: العمود الجديد، وإلا مشتقة من المدة للصفوف القديمة.
  PlanCycle? get cycle {
    final PlanCycle? declared = billingCycle;
    if (declared != null) return declared;
    final int? days = durationDays;
    if (days == null) return PlanCycle.lifetime;
    if (days <= 31) return PlanCycle.monthly;
    if (days <= 366) return PlanCycle.yearly;
    return null;
  }

  bool get isLifetime => cycle == PlanCycle.lifetime;

  /// اسم الباقة من غير الدورة: «المحل — شهري» ← «المحل».
  String get packageTitle {
    final int dash = label.indexOf('—');
    if (dash <= 0) return label;
    return label.substring(0, dash).trim();
  }

  factory PlanOffer.fromMap(Map<String, dynamic> map) {
    return PlanOffer(
      code: _string(map['code']) ?? _string(map['name']) ?? '',
      planRowId: _string(map['plan_row_id']) ?? '',
      label: _string(map['label']) ?? _string(map['name']) ?? '',
      name: _string(map['name']) ?? '',
      packageKey: _string(map['package_key']),
      billingCycle: PlanCycle.fromApi(_string(map['billing_cycle'])),
      price: _double(map['price']),
      currency: _string(map['currency']) ?? 'EGP',
      vatIncluded: map['vat_included'] == true,
      trialDays: _int(map['trial_days']),
      priceLockMonths: _int(map['price_lock_months']),
      limitsSoft: map['limits_soft'] != false,
      priceNote: _string(map['price_note']),
      tier: _string(map['tier']),
      durationDays: _int(map['duration_days']),
      maxUsers: _int(map['max_users']),
      maxBranches: _int(map['max_branches']),
      maxReps: _int(map['max_reps']),
      maxDevices: _int(map['max_devices']),
      maxProducts: _int(map['max_products']),
      maxInvoicesMonth: _int(map['max_invoices_month']),
    );
  }

  /// اللقطة اللي بتتحفظ مع تذكرة التجديد، عشان المنصة تشوف اللي العميل شافه
  /// وقت الطلب حتى لو السعر اتغير بعدها.
  Map<String, dynamic> toSnapshot() => <String, dynamic>{
    'plan_row_id': planRowId,
    'code': code,
    'label': label,
    'price': price,
    'currency': currency,
    'billing_cycle': cycle?.name,
    'vat_included': vatIncluded,
  };

  static String? _string(Object? value) => value is String ? value : null;

  static int? _int(Object? value) => value is num ? value.toInt() : null;

  static double? _double(Object? value) =>
      value is num ? value.toDouble() : null;

  @override
  List<Object?> get props => <Object?>[code, planRowId, price, cycle];
}

/// باقة واحدة بكل دوراتها (شهري / سنوي / مدى الحياة).
@immutable
class PlanPackage extends Equatable {
  const PlanPackage({
    required this.key,
    required this.title,
    required this.offers,
    this.tagline,
  });

  final String key;
  final String title;
  final String? tagline;
  final List<PlanOffer> offers;

  PlanOffer? offerFor(PlanCycle cycle) {
    for (final PlanOffer offer in offers) {
      if (offer.cycle == cycle) return offer;
    }
    return null;
  }

  PlanOffer? get monthly => offerFor(PlanCycle.monthly);

  PlanOffer? get yearly => offerFor(PlanCycle.yearly);

  Set<PlanCycle> get cycles {
    final Set<PlanCycle> result = <PlanCycle>{};
    for (final PlanOffer offer in offers) {
      final PlanCycle? cycle = offer.cycle;
      if (cycle != null) result.add(cycle);
    }
    return result;
  }

  @override
  List<Object?> get props => <Object?>[key, title, offers];
}

/// وصف قصير لكل مجموعة باقات. ده نص تسويقي مش رقم: أي مجموعة مش موجودة هنا
/// بتظهر من غير وصف بدل ما نخترع واحد.
const Map<String, String> _packageTaglines = <String, String>{
  'shop': 'للمحلات الصغيرة — نقطة بيع واحدة',
  'shop_plus': 'للمحل اللي بيكبر — فرع واحد ومناديب',
  'merchant': 'للتجار وأصحاب المخازن — فروع ومناديب',
  'distributor': 'للموزعين — مناديب وتحصيل وأرصدة عملاء',
  'chains': 'لسلاسل الفروع — سعر مخصص لكل عميل',
};

/// بيجمّع الباقات اللي بترجع من القاعدة في مجموعات، بترتيب وصولها (اللي هو
/// `sort_order` في الاستعلام). المجموعة بتتعرّف من `package_key`، وإلا من اسم
/// الباقة نفسه.
List<PlanPackage> groupPlans(List<PlanOffer> offers) {
  final Map<String, List<PlanOffer>> grouped = <String, List<PlanOffer>>{};
  for (final PlanOffer offer in offers) {
    final String key = offer.packageKey ?? offer.packageTitle;
    grouped.putIfAbsent(key, () => <PlanOffer>[]).add(offer);
  }

  final List<PlanPackage> packages = <PlanPackage>[];
  for (final MapEntry<String, List<PlanOffer>> entry in grouped.entries) {
    final List<PlanOffer> group = entry.value;
    packages.add(
      PlanPackage(
        key: entry.key,
        title: group.first.packageTitle,
        tagline: _packageTaglines[entry.key],
        offers: group,
      ),
    );
  }
  return packages;
}

/// نسبة التوفير في الدورة السنوية محسوبة من السعرين، مش مكتوبة في الكود.
/// بترجع null لما ميكونش فيه فرق فعلي — وساعتها الجملة ما بتظهرش.
int? yearlySavingPercent(PlanPackage package) {
  final PlanOffer? monthly = package.monthly;
  final PlanOffer? yearly = package.yearly;
  if (monthly == null || yearly == null) return null;

  final double? monthPrice = monthly.price;
  final double? yearPrice = yearly.price;
  if (monthPrice == null || yearPrice == null) return null;
  if (monthPrice <= 0 || yearPrice <= 0) return null;

  final double fullYear = monthPrice * 12;
  if (yearPrice >= fullYear) return null;

  final int percent = ((1 - (yearPrice / fullYear)) * 100).round();
  return percent > 0 ? percent : null;
}
