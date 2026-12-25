// lib/app/theme/app_colors.dart
import 'package:flutter/material.dart';

/// Brand and semantic colour tokens for HESABI.
abstract final class AppColors {
  /// Primary brand colour of the HESABI identity.
  static const Color brandPrimary = Color(0xFF1E3A8A);

  /// خلفية السايد بار على الموبايل (من الموك أب المعتمد).
  static const Color drawerBackground = Color(0xFF1E3A8A);

  /// خلفية الـpill بتاع العنصر المفعّل في السايد بار.
  static const Color drawerActivePill = Color(0xFFE8EBF3);

  static const Color success = Color(0xFF0E7440);
  static const Color warning = Color(0xFF9C560A);
  static const Color danger = Color(0xFFC0392B);
  static const Color info = Color(0xFF0288D1);

  static const Color lightBackground = Color(0xFFFFFFFF);
  static const Color lightSurface = Color(0xFFFFFFFF);

  static const Color darkBackground = Color(0xFF0F1413);
  static const Color darkSurface = Color(0xFF171D1C);

  // ---------------------------------------------------------------------------
  // نظام التصميم v2 — التوكنز زي ما هي في ملف المواصفات (بلوك JSON).
  // مفيش لون هنا محسوب أو مُشتق: كل قيمة منقولة حرفيًا من `hesaby-design-system-v2`.
  // ---------------------------------------------------------------------------

  /// خلفية الهيدر · إطار البحث · أيقونات الإجراءات · الشريحة النشطة.
  static const Color navy = Color(0xFF1E3A8A);

  /// جراديانت شاشات الدخول: البراند ثم درجة أغمق منه بنفس العائلة.
  static const Color brandGradientStart = Color(0xFF1E3A8A);
  static const Color brandGradientEnd = Color(0xFF152C6B);

  /// لون الأكسنت: الأزرار الأساسية والروابط والأيقونات الملوّنة.
  /// أزرق ملكي أفتح من الهيدر عشان يبان فوق الأبيض ويعدّي AA (6.70 على الأبيض).
  /// لون الأكشن الأساسي (الأزرار والروابط) — تركواز معتمد من محمد.
  ///
  /// قبل كده كان أزرق #1D4ED8. الأخضر الحالي للحالة ([success]) **مش** هو
  /// ده: ده أكشن، وده معنى «مدفوع/ناجح».
  static const Color accent = Color(0xFF0F7B6C);

  /// اسم صريح لنفس لون الأكشن، عشان الشاشات الجديدة تستخدمه بالاسم اللي
  /// محمد سمّاه بدل ما تلمس `accent` القديم.
  static const Color tealAction = Color(0xFF0F7B6C);

  /// خلفية الخانات المحايدة في شاشة الدفع. `surfaceContainerHighest` في
  /// Material 3 بيطلع بلمسة لافندر، ومحمد رفضها («الألوان مش شبه التطبيق»).
  static const Color posFieldFill = Color(0xFFF4F6F8);
  static const Color posFieldBorder = Color(0xFFE2E6EA);

  /// شيت الدفع المعتمد من محمد (٢٣/١٢): التركواز في مربع الإجماليات بس،
  /// وخانة «المتبقي» ذهبي، وباقي الشيت رمادي محايد.
  static const Color payTotalsStart = Color(0xFF11A597);
  static const Color payTotalsEnd = Color(0xFF0B7A71);
  static const Color payTotalsBar = Color(0xFF36A59B);
  static const Color payOnGradientLabel = Color(0xE6FFFFFF);
  static const Color payRemaining = Color(0xFFEFC15F);

  /// كارت «الصافي» في شريط نقطة البيع: خلفية خضرا فاتحة وحد أخضر أغمق.
  static const Color posNetFill = Color(0xFFEDF7F4);
  static const Color posNetBorder = Color(0xFFCFE8E1);

  /// خلفية العنصر المحدد بلون الأكشن (شيبس/خلية مختارة).
  static const Color tealActionSurface = Color(0xFFEDF7F4);

  /// أبيض على الزرار التيل، ومسار السبينر اللي جوّاه.
  static const Color onAction = Color(0xFFFFFFFF);
  static const Color actionSpinnerTrack = Color(0x55FFFFFF);

  /// السطر الفرعي في الهيدر.
  static const Color navySub = Color(0xFFA9B8DE);

  /// خلفية كل الشاشات (لافندر).
  static const Color page = Color(0xFFFFFFFF);

  /// الكروت · خانة البحث · القائمة المنسدلة.
  static const Color surface = Color(0xFFFFFFFF);

  /// كارت «متبقي» / «نواقص».
  static const Color cream = Color(0xFFFDF5EA);

  /// رقم «متبقي» و«نواقص».
  static const Color orange = Color(0xFF9C560A);

  /// رقم «مدفوع».
  static const Color green = Color(0xFF0E7440);

  /// أرقام الملخص (مبيعات، قيمة، منتجات).
  static const Color blue = Color(0xFF1A2C86);

  /// مبلغ/قيمة العنصر داخل الكارت.
  static const Color amount = Color(0xFF2C3F86);

  /// اسم العنصر والعناوين داخل الكروت.
  static const Color ink = Color(0xFF1A1E2B);

  /// سطر التفاصيل ونص البحث.
  static const Color meta = Color(0xFF6B7280);

  /// تسمية كارت الملخص.
  static const Color label = Color(0xFF646B7A);

  /// «هذا الشهر» والتفاصيل الصغيرة.
  static const Color faint = Color(0xFF6E7482);

  static const Color chipOkBg = Color(0xFFDBFEE6);
  static const Color chipOkFg = Color(0xFF0B6B3A);
  static const Color chipBadBg = Color(0xFFFFE2DE);
  static const Color chipBadFg = Color(0xFFA3241C);
  static const Color chipInfoBg = Color(0xFFE2E6FF);
  static const Color chipInfoFg = Color(0xFF2C3477);

  /// «إلغاء الفاتورة» ورقم «نفد».
  static const Color dangerStrong = Color(0xFFC0392B);
  static const Color dangerBg = Color(0xFFFDECEA);

  /// مربع الـ⋮ ومربع الـ+ داخل الكارت.
  static const Color softBtn = Color(0xFFF1F3FF);
  static const Color border = Color(0xFFDDE2F0);
  /// اللون اللي بيتكتب فوق خلفية البراند (نص/أيقونة).
  static const Color onBrand = Color(0xFFFFFFFF);

  /// شفاف — للخلفيات اللي عايزة تختفي من غير ما تغيّر التخطيط.
  static const Color transparent = Color(0x00000000);

  /// حد السطح على خلفية بيضا — الكروت بيضا برضه فلازم خط يفصلها.
  static const Color cardBorder = Color(0xFFE6E9F2);
  static const Color line = Color(0xFFEDEFF6);

  /// فاصل أفتح من [line] — بين صفوف قايمة المراجعة.
  static const Color lineSoft = Color(0xFFF2F4F9);

  /// سكريم أسود شفاف فوق كاميرا الماسح.
  static const Color scrim = Color(0x99000000);

  /// شعاع الليزر في شاشة مسح الباركود.
  static const Color laser = Color(0xFFFF3D00);

  /// أبيض 70% — نص/أيقونات فوق كاميرا أو ميديا متغيرة.
  static const Color onBrandMuted = Color(0xB3FFFFFF);

  /// أبيض 54% — حدود وعناصر ثانوية فوق نفس الخلفية.
  static const Color onBrandSubtle = Color(0x8AFFFFFF);

  // --- قيم الطبقة المشتركة (lib/shared) — منقولة بالحرف، صفر تغيير بصري. ---

  /// خلفية تنبيه على الوضع الداكن.
  static const Color warningBgDark = Color(0xFF4A3B00);

  /// خلفية تنبيه فاتحة.
  static const Color warningBg = Color(0xFFFFF3CD);

  /// نص تنبيه على الوضع الداكن.
  static const Color warningFgOnDark = Color(0xFFFFE082);

  /// نص تنبيه غامق.
  static const Color warningFgDeep = Color(0xFF7A5C00);

  /// ظل الأزرار العائمة.
  static const Color shadowOverlay = Color(0x33172B66);

  /// لون «قيد الانتظار».
  static const Color pending = Color(0xFFEF6C00);

  /// نص إرشادي رمادي.
  static const Color placeholderGrey = Color(0xFF9AA5AE);

  /// خلفية خطر فاتحة.
  static const Color dangerBgSoft = Color(0xFFFFEBEE);

  /// حد بطاقة الخطر (أحمر فاتح) — بطاقة التحذير في شاشة الاسترجاع.
  static const Color dangerBorder = Color(0xFFF5C9C4);

  /// نص خطر غامق.
  static const Color dangerDeep = Color(0xFFB71C1C);

  /// خلفية «قرب ينتهي».
  static const Color warningBgWarm = Color(0xFFFFE0B2);

  /// خلفية «قرب الانتهاء».
  static const Color warningBgCream = Color(0xFFFFF8E1);

  /// نص تحذير بارز.
  static const Color warningFgStrong = Color(0xFFE65100);

  /// نص تحذير هادي.
  static const Color warningFgMuted = Color(0xFF8D6E00);

  /// أزرق سماوي للمعلومات.
  static const Color infoSky = Color(0xFF0369A1);

  /// أخضر غامق.
  static const Color successDeep = Color(0xFF1B5E20);

  /// حد تحذير.
  static const Color warningBorder = Color(0xFFFFCC80);

  /// نص بني.
  static const Color textBrown = Color(0xFF5D4037);

  /// تركواز غامق.
  static const Color tealDeep = Color(0xFF016B5D);

  /// أخضر «دائن» في كشف الحساب.
  static const Color creditGreen = Color(0xFF1E8E63);

  /// برتقالي «مدين» في كشف الحساب.
  static const Color debitAmber = Color(0xFFB26A00);

  /// أزرق هادي.
  static const Color mutedBlue = Color(0xFF4A6FA5);

  /// رمادي مائل للأخضر.
  static const Color mutedSlate = Color(0xFF6B7B78);

  /// خلفية زر معطّل (رمادي مزرق) — زرار «استرجاع» قبل التأكيد.
  static const Color disabledFill = Color(0xFFC9CDD8);

  /// رمادي محايد.
  static const Color neutralGrey = Color(0xFF9E9E9E);


  // ---------------------------------------------------------------------------
  // ألوان متكررة (3 مرات أو أكتر) في شاشات التطبيق — نفس القيم بالحرف.
  // ---------------------------------------------------------------------------
  static const Color tealInk = Color(0xFF0B5D52);
  static const Color dangerSurface = Color(0xFFFBEAEA);
  static const Color dangerVivid = Color(0xFFF44336);
  static const Color infoDeep = Color(0xFF00838F);
  static const Color tealStrong = Color(0xFF00695C);
  static const Color mutedDeep = Color(0xFF5F716E);
  static const Color warningVivid = Color(0xFFFF9800);
  static const Color brownSoft = Color(0xFF7B5E3A);
  static const Color surfaceMuted = Color(0xFFF3F6F5);
  static const Color successVivid = Color(0xFF4CAF50);
  static const Color inkDeep = Color(0xFF263633);

  /// أخضر الأرقام الموجبة في التقارير (ربح، إجمالي مبيعات، صافي موجب).
  /// نفس قيمة اللون الثابت اللي كان inline — توكن بنفس القيمة، صفر تغيير بصري.
  static const Color moneyPositive = Color(0xFF2E7D32);

  /// رمادي النص الثانوي في جداول التقارير (وصف تحت رقم).
  /// نفس قيمة اللون الثابت اللي كان inline — توكن بنفس القيمة، صفر تغيير بصري.
  static const Color metaMuted = Color(0xFF6B7783);

  static const Color dangerRich = Color(0xFFC62828);
  static const Color tealSurface = Color(0xFFE3F2EF);
  static const Color invoiceDeep = Color(0xFF6A1B9A);

  /// التوكنز الرقمية (نصف القطر · المقاسات · المسافات · الخطوط) — نفس المصدر.

  static const double radiusHeader = 26;
  static const double radiusSummary = 18;
  static const double radiusCard = 20;
  static const double radiusSearch = 23;
  static const double radiusActionButton = 14;
  static const double radiusIconBox = 11;
  static const double radiusChip = 16;
  static const double radiusFilterButton = 15;

  static const double sizeHeader = 74;
  static const double sizeSummaryCard = 66;
  static const double sizeSearchField = 46;
  static const double sizeFilterButton = 46;
  static const double sizeChip = 32;
  static const double sizeItemCard = 90;
  static const double sizeListRow = 56;
  static const double sizeActionButton = 40;
  static const double sizeNavButton = 44;
  static const double sizeAvatar = 36;
  static const double sizeActionMenuWidth = 210;
  static const double sizeActionMenuRow = 38;

  static const double spacePagePadding = 14;
  static const double spaceSectionGap = 14;
  static const double spaceHeaderToSummary = 15;
  static const double spaceCardGap = 14;
  static const double spaceSummaryGap = 9;
  static const double spaceChipGap = 8;

  static const double typeHeaderTitle = 21;
  static const double typeHeaderSub = 12;
  static const double typeSummaryLabel = 10.5;
  static const double typeSummaryValue = 15;
  static const double typeSummaryHint = 9.5;
  static const double typeItemName = 14;
  static const double typeItemAmount = 16.5;
  static const double typeItemCurrency = 10.5;
  static const double typeItemMeta = 11;
  static const double typeChip = 10.5;
  static const double typeSearchText = 12;
  static const double typeFilterChip = 12;
  static const double typeListRow = 13.5;
  static const double typeMenuRow = 13;

  /// ظل كارت العنصر.
  static const List<BoxShadow> shadowItemCard = <BoxShadow>[
    BoxShadow(
      color: Color(0x0F172B66), // rgba(23,43,102,.06)
      offset: Offset(0, 2),
      blurRadius: 9,
    ),
  ];

  /// ظل كارت الملخص.
  static const List<BoxShadow> shadowSummaryCard = <BoxShadow>[
    BoxShadow(
      color: Color(0x0D172B66), // rgba(23,43,102,.05)
      offset: Offset(0, 2),
      blurRadius: 7,
    ),
  ];

  /// ظل الهيدر.
  static const List<BoxShadow> shadowHeader = <BoxShadow>[
    BoxShadow(
      color: Color(0x2E172B66), // rgba(23,43,102,.18)
      offset: Offset(0, 3),
      blurRadius: 10,
    ),
  ];

  /// ظل منيو الإجراءات.
  static const List<BoxShadow> shadowActionMenu = <BoxShadow>[
    BoxShadow(
      color: Color(0x33172B66), // rgba(23,43,102,.20)
      offset: Offset(0, 10),
      blurRadius: 26,
    ),
    BoxShadow(
      color: Color(0x1A172B66), // rgba(23,43,102,.10)
      offset: Offset(0, 2),
      blurRadius: 6,
    ),
  ];
}

/// مقياس المسافات الموحّد.
///
/// كل رقم هنا = الرقم اللي كان مكتوب بالإيد في الشاشات، فاستخدامه **مش
/// تغيير تصميم**: نفس القيمة بالظبط، بس بقت من مكان واحد. بوابة التصميم
/// في الـCI بتمنع `EdgeInsets`/`SizedBox` برقم صريح، فأي شاشة جديدة بتاخد
/// من هنا.
abstract final class AppSpacing {
  static const double s0 = 0;
  static const double s2 = 2;
  static const double s3 = 3;
  static const double s4 = 4;
  static const double s5 = 5;
  static const double s6 = 6;
  static const double s8 = 8;
  static const double s10 = 10;
  static const double s12 = 12;
  static const double s14 = 14;
  static const double s16 = 16;
  static const double s18 = 18;
  static const double s20 = 20;
  static const double s24 = 24;
  static const double s28 = 28;
  static const double s32 = 32;
}

/// مقياس أحجام الخطوط الموحّد — نفس أرقام الشاشات الحالية بالظبط.
///
/// الشاشات اللي بتستخدم `TextTheme` بتفضل عليه؛ ده للنصوص اللي محتاجة
/// مقاس محدد صريح بدل ستايل الثيم.
/// أنصاف أقطار الزوايا المستخدمة في الشريط والكروت.
abstract final class AppRadius {
  static const double r8 = 8;
  static const double r12 = 12;
}

/// مقاسات شريط نقطة البيع السفلي في الموبايل (الشكل المعتمد من محمد ٢٢/١٢).
///
/// الأرقام دي مقاسة من التصميم المعتمد على ٣٩٠ بكسل، ومش تقديرات: الكروت
/// ٦٢ و٦٢ و١٤٢، بينهم ٦، والدرج ٤٠×٤٠، وصف الأزرار ٥٦.
abstract final class AppPosBar {
  static const double statCardWidth = 62;
  static const double discountCardWidth = 142;
  static const double drawerSize = 40;
  static const double rowHeight = 44;
  static const double actionHeight = 56;
  static const double cancelWidth = 60;
  static const double payWidth = 164;
  static const double netValueSize = 21;
  static const double barTopPadding = 9;
  static const double fieldWidth = 40;
  static const double fieldHeight = 28;
  static const double toggleCellWidth = 26;

  /// ارتفاع صورة الإيصال جوه كارت النجاح — الإيصال نفسه أطول، والصورة
  /// بتتقص من غير ما تاخد الشاشة كلها.
  static const double receiptPreviewHeight = 260;
}

abstract final class AppFontSize {
  static const double f9 = 9;
  static const double f9_5 = 9.5;
  static const double f10 = 10;
  static const double f10_5 = 10.5;
  static const double f11 = 11;
  static const double f11_5 = 11.5;
  static const double f12 = 12;
  static const double f12_5 = 12.5;
  static const double f13 = 13;
  static const double f13_5 = 13.5;
  static const double f14 = 14;
  static const double f15 = 15;
  static const double f16 = 16;
  static const double f18 = 18;
  static const double f20 = 20;
  static const double f21 = 21;
  static const double f24 = 24;
  static const double f8_5 = 8.5;
  static const double f14_5 = 14.5;
  static const double f19 = 19;
  static const double f26 = 26;

}
