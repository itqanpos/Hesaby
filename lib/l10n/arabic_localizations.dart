// lib/l10n/arabic_localizations.dart
//
// ترجمات Material وCupertino للعربي **بس**.
//
// ليه؟ `GlobalMaterialLocalizations` بتشيل ترجمات ~80 لغة في ملف واحد
// (`generated_material_localizations.dart`)، ومحدش بيقدر يشيلها لأن الاختيار
// بيحصل بالـlocale وقت التشغيل. القياس على الباندل: الملف ده **727 كيلو**
// (7.9% من الباندل) + 68 كيلو Cupertino + 32 كيلو Widgets + 30 كيلو تواريخ.
// التطبيق بيعرض عربي بس (`supportedLocales = [ar_EG]`)، فالتلاتة دول بيتمّوا
// على الفاضي.
//
// الحل: الكلاس العربي متاخد من نفس ملف الـSDK زي ما هو (مش كتابة من عندنا)،
// والـdelegate بيبنيه للعربي بس. الاستيراد من `src/` مقصود: الاستيراد العام
// `package:flutter_localizations/flutter_localizations.dart` بيسحب الملف
// الكبير تاني، وده اللي بنحاول نشيله.
//
// عند ترقية Flutter: انسخ الكلاس العربي من
// packages/flutter_localizations/lib/src/l10n/generated_material_localizations.dart
// وgenerated_cupertino_localizations.dart تاني (بيتغير مع ترجمات الـSDK).

// ignore_for_file: implementation_imports

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/material.dart'
    show MaterialLocalizations, ScriptCategory, TimeOfDayFormat;
import 'package:flutter/cupertino.dart' show CupertinoLocalizations;
import 'package:flutter/widgets.dart' show Locale, LocalizationsDelegate;
import 'package:flutter_localizations/src/cupertino_localizations.dart';
import 'package:flutter_localizations/src/material_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart' as intl;

class _MaterialLocalizationAr extends GlobalMaterialLocalizations {
  /// Create an instance of the translation bundle for Arabic.
  ///
  /// For details on the meaning of the arguments, see [GlobalMaterialLocalizations].
  const _MaterialLocalizationAr({
    super.localeName = 'ar',
    required super.fullYearFormat,
    required super.compactDateFormat,
    required super.shortDateFormat,
    required super.mediumDateFormat,
    required super.longDateFormat,
    required super.yearMonthFormat,
    required super.shortMonthDayFormat,
    required super.decimalFormat,
    required super.twoDigitZeroPaddedFormat,
  });

  @override
  String get aboutListTileTitleRaw => r'لمحة عن "$applicationName"';

  @override
  String get alertDialogLabel => 'تنبيه';

  @override
  String get anteMeridiemAbbreviation => 'ص';

  @override
  String get backButtonTooltip => 'رجوع';

  @override
  String get bottomSheetLabel => 'بطاقة سفلية';

  @override
  String get calendarModeButtonLabel => 'التبديل إلى التقويم';

  @override
  String get cancelButtonLabel => 'الإلغاء';

  @override
  String get clearButtonTooltip => 'محو النص';

  @override
  String get closeButtonLabel => 'الإغلاق';

  @override
  String get closeButtonTooltip => 'إغلاق';

  @override
  String get collapsedHint => 'موسَّع';

  @override
  String get collapsedIconTapHint => 'توسيع';

  @override
  String get continueButtonLabel => 'المتابعة';

  @override
  String get copyButtonLabel => 'نسخ';

  @override
  String get currentDateLabel => 'تاريخ اليوم';

  @override
  String get cutButtonLabel => 'قص';

  @override
  String get dateHelpText => 'yyyy/mm/dd';

  @override
  String get dateInputLabel => 'إدخال التاريخ';

  @override
  String get dateOutOfRangeLabel => 'التاريخ خارج النطاق.';

  @override
  String get datePickerHelpText => 'اختيار التاريخ';

  @override
  String get dateRangeEndDateSemanticLabelRaw => r'تاريخ الانتهاء $fullDate';

  @override
  String get dateRangeEndLabel => 'تاريخ الانتهاء';

  @override
  String get dateRangePickerHelpText => 'اختيار النطاق';

  @override
  String get dateRangeStartDateSemanticLabelRaw => r'تاريخ البدء $fullDate';

  @override
  String get dateRangeStartLabel => 'تاريخ البدء';

  @override
  String get dateSeparator => '/';

  @override
  String get deleteButtonTooltip => 'حذف';

  @override
  String get dialModeButtonLabel => 'التبديل إلى وضع "منتقي قُرص الساعة"';

  @override
  String get dialogLabel => 'مربع حوار';

  @override
  String get drawerLabel => 'قائمة تنقل';

  @override
  String get expandedHint => 'مصغَّر';

  @override
  String get expandedIconTapHint => 'تصغير';

  @override
  String get expansionTileCollapsedHint => 'انقر مرّتين للتوسيع';

  @override
  String get expansionTileCollapsedTapHint => 'وسِّع المربّع لعرض مزيد من التفاصيل.';

  @override
  String get expansionTileExpandedHint => 'يُرجى النقر مرّتين للتصغير.';

  @override
  String get expansionTileExpandedTapHint => 'تصغير';

  @override
  String get firstPageTooltip => 'الصفحة الأولى';

  @override
  String get hideAccountsLabel => 'إخفاء الحسابات';

  @override
  String get inputDateModeButtonLabel => 'التبديل إلى الإدخال';

  @override
  String get inputTimeModeButtonLabel => 'التبديل إلى وضع "إدخال النص"';

  @override
  String get invalidDateFormatLabel => 'التنسيق غير صالح.';

  @override
  String get invalidDateRangeLabel => 'النطاق غير صالح.';

  @override
  String get invalidTimeLabel => 'يُرجى إدخال وقت صالح.';

  @override
  String get keyboardKeyAlt => 'Alt';

  @override
  String get keyboardKeyAltGraph => 'AltGr';

  @override
  String get keyboardKeyBackspace => 'Backspace';

  @override
  String get keyboardKeyCapsLock => 'Caps Lock';

  @override
  String get keyboardKeyChannelDown => 'القناة التالية';

  @override
  String get keyboardKeyChannelUp => 'القناة السابقة';

  @override
  String get keyboardKeyControl => 'Ctrl';

  @override
  String get keyboardKeyDelete => 'Del';

  @override
  String get keyboardKeyEject => 'Eject';

  @override
  String get keyboardKeyEnd => 'End';

  @override
  String get keyboardKeyEscape => 'Esc';

  @override
  String get keyboardKeyFn => 'Fn';

  @override
  String get keyboardKeyHome => 'Home';

  @override
  String get keyboardKeyInsert => 'Insert';

  @override
  String get keyboardKeyMeta => 'Meta';

  @override
  String get keyboardKeyMetaMacOs => 'Command';

  @override
  String get keyboardKeyMetaWindows => 'Win';

  @override
  String get keyboardKeyNumLock => 'Num Lock';

  @override
  String get keyboardKeyNumpad0 => 'الرقم 0';

  @override
  String get keyboardKeyNumpad1 => 'الرقم 1';

  @override
  String get keyboardKeyNumpad2 => 'الرقم 2';

  @override
  String get keyboardKeyNumpad3 => 'الرقم 3';

  @override
  String get keyboardKeyNumpad4 => 'الرقم 4';

  @override
  String get keyboardKeyNumpad5 => 'الرقم 5';

  @override
  String get keyboardKeyNumpad6 => 'الرقم 6';

  @override
  String get keyboardKeyNumpad7 => 'الرقم 7';

  @override
  String get keyboardKeyNumpad8 => 'الرقم 8';

  @override
  String get keyboardKeyNumpad9 => 'الرقم 9';

  @override
  String get keyboardKeyNumpadAdd => 'علامة الجمع +';

  @override
  String get keyboardKeyNumpadComma => 'الفاصلة ,';

  @override
  String get keyboardKeyNumpadDecimal => 'النقطة .';

  @override
  String get keyboardKeyNumpadDivide => 'علامة القسمة /';

  @override
  String get keyboardKeyNumpadEnter => 'المفتاح Enter';

  @override
  String get keyboardKeyNumpadEqual => 'علامة التساوي =';

  @override
  String get keyboardKeyNumpadMultiply => 'علامة الضرب *';

  @override
  String get keyboardKeyNumpadParenLeft => 'القوس الأيسر )';

  @override
  String get keyboardKeyNumpadParenRight => 'القوس الأيمن (';

  @override
  String get keyboardKeyNumpadSubtract => 'علامة الطرح -';

  @override
  String get keyboardKeyPageDown => 'PgDown';

  @override
  String get keyboardKeyPageUp => 'PgUp';

  @override
  String get keyboardKeyPower => 'زر التشغيل';

  @override
  String get keyboardKeyPowerOff => 'زر الإطفاء';

  @override
  String get keyboardKeyPrintScreen => 'Print Screen';

  @override
  String get keyboardKeyScrollLock => 'Scroll Lock';

  @override
  String get keyboardKeySelect => 'مفتاح الاختيار';

  @override
  String get keyboardKeyShift => 'Shift';

  @override
  String get keyboardKeySpace => 'مفتاح المسافة';

  @override
  String get lastPageTooltip => 'الصفحة الأخيرة';

  @override
  String? get licensesPackageDetailTextFew => r'$licenseCount تراخيص';

  @override
  String? get licensesPackageDetailTextMany => r'$licenseCount ترخيصًا';

  @override
  String? get licensesPackageDetailTextOne => 'ترخيص واحد';

  @override
  String get licensesPackageDetailTextOther => r'$licenseCount ترخيص';

  @override
  String? get licensesPackageDetailTextTwo => r'ترخيصان ($licenseCount)';

  @override
  String? get licensesPackageDetailTextZero => 'ما مِن تراخيص';

  @override
  String get licensesPageTitle => 'التراخيص';

  @override
  String get lookUpButtonLabel => 'بحث عام';

  @override
  String get menuBarMenuLabel => 'قائمة شريط القوائم';

  @override
  String get menuDismissLabel => 'إغلاق القائمة';

  @override
  String get modalBarrierDismissLabel => 'رفض';

  @override
  String get moreButtonTooltip => 'المزيد';

  @override
  String get nextMonthTooltip => 'الشهر التالي';

  @override
  String get nextPageTooltip => 'الصفحة التالية';

  @override
  String get okButtonLabel => 'حسنًا';

  @override
  String get openAppDrawerTooltip => 'فتح قائمة التنقل';

  @override
  String get pageRowsInfoTitleRaw => r'من $firstRow إلى $lastRow من إجمالي $rowCount';

  @override
  String get pageRowsInfoTitleApproximateRaw => r'من $firstRow إلى $lastRow من إجمالي $rowCount تقريبًا';

  @override
  String get pasteButtonLabel => 'لصق';

  @override
  String get popupMenuLabel => 'قائمة منبثقة';

  @override
  String get postMeridiemAbbreviation => 'م';

  @override
  String get previousMonthTooltip => 'الشهر السابق';

  @override
  String get previousPageTooltip => 'الصفحة السابقة';

  @override
  String get refreshIndicatorSemanticLabel => 'إعادة تحميل';

  @override
  String? get remainingTextFieldCharacterCountFew => r'$remainingCount أحرف متبقية';

  @override
  String? get remainingTextFieldCharacterCountMany => r'$remainingCount حرفًا متبقيًا';

  @override
  String? get remainingTextFieldCharacterCountOne => 'حرف واحد متبقٍ';

  @override
  String get remainingTextFieldCharacterCountOther => r'$remainingCount حرف متبقٍ';

  @override
  String? get remainingTextFieldCharacterCountTwo => r'حرفان ($remainingCount) متبقيان';

  @override
  String? get remainingTextFieldCharacterCountZero => 'لا أحرف متبقية';

  @override
  String get reorderItemDown => 'نقل لأسفل';

  @override
  String get reorderItemLeft => 'نقل لليمين';

  @override
  String get reorderItemRight => 'نقل لليسار';

  @override
  String get reorderItemToEnd => 'نقل إلى نهاية القائمة';

  @override
  String get reorderItemToStart => 'نقل إلى بداية القائمة';

  @override
  String get reorderItemUp => 'نقل لأعلى';

  @override
  String get rowsPerPageTitle => 'عدد الصفوف في الصفحة:';

  @override
  String get saveButtonLabel => 'الحفظ';

  @override
  String get scanTextButtonLabel => 'مسح النص ضوئيًا';

  @override
  String get scrimLabel => 'تمويه';

  @override
  String get scrimOnTapHintRaw => r'إغلاق "$modalRouteContentName"';

  @override
  ScriptCategory get scriptCategory => ScriptCategory.tall;

  @override
  String get searchFieldLabel => 'بحث';

  @override
  String get searchWebButtonLabel => 'البحث على الويب';

  @override
  String get selectAllButtonLabel => 'اختيار الكل';

  @override
  String get selectYearSemanticsLabel => 'اختيار العام';

  @override
  String get selectedDateLabel => 'التاريخ المحدّد';

  @override
  String? get selectedRowCountTitleFew => r'تم اختيار $selectedRowCount عنصر';

  @override
  String? get selectedRowCountTitleMany => r'تم اختيار $selectedRowCount عنصرًا';

  @override
  String? get selectedRowCountTitleOne => 'تم اختيار عنصر واحد';

  @override
  String get selectedRowCountTitleOther => r'تم اختيار $selectedRowCount عنصر';

  @override
  String? get selectedRowCountTitleTwo => r'تم اختيار عنصرين ($selectedRowCount)';

  @override
  String? get selectedRowCountTitleZero => 'لم يتم اختيار أي عنصر';

  @override
  String get shareButtonLabel => 'مشاركة';

  @override
  String get showAccountsLabel => 'إظهار الحسابات';

  @override
  String get showMenuTooltip => 'عرض القائمة';

  @override
  String get signedInLabel => 'تم تسجيل الدخول';

  @override
  String get tabLabelRaw => r'علامة التبويب $tabIndex من $tabCount';

  @override
  TimeOfDayFormat get timeOfDayFormatRaw => TimeOfDayFormat.h_colon_mm_space_a;

  @override
  String get timePickerDialHelpText => 'اختيار الوقت';

  @override
  String get timePickerHourLabel => 'ساعة';

  @override
  String get timePickerHourModeAnnouncement => 'اختيار الساعات';

  @override
  String get timePickerInputHelpText => 'إدخال الوقت';

  @override
  String get timePickerMinuteLabel => 'دقيقة';

  @override
  String get timePickerMinuteModeAnnouncement => 'اختيار الدقائق';

  @override
  String get unspecifiedDate => 'التاريخ';

  @override
  String get unspecifiedDateRange => 'النطاق الزمني';

  @override
  String get viewLicensesButtonLabel => 'الاطّلاع على التراخيص';
}

/// The translations for Assamese (`as`).

class _CupertinoLocalizationAr extends GlobalCupertinoLocalizations {
  /// Create an instance of the translation bundle for Arabic.
  ///
  /// For details on the meaning of the arguments, see [GlobalCupertinoLocalizations].
  const _CupertinoLocalizationAr({
    super.localeName = 'ar',
    required super.fullYearFormat,
    required super.dayFormat,
    required super.weekdayFormat,
    required super.mediumDateFormat,
    required super.singleDigitHourFormat,
    required super.singleDigitMinuteFormat,
    required super.doubleDigitMinuteFormat,
    required super.singleDigitSecondFormat,
    required super.decimalFormat,
  });

  @override
  String get alertDialogLabel => 'تنبيه';

  @override
  String get anteMeridiemAbbreviation => 'ص';

  @override
  String get backButtonLabel => 'رجوع';

  @override
  String get cancelButtonLabel => 'الإلغاء';

  @override
  String get clearButtonLabel => 'محو';

  @override
  String get collapsedHint => 'موسَّع';

  @override
  String get copyButtonLabel => 'نسخ';

  @override
  String get cutButtonLabel => 'قص';

  @override
  String get datePickerDateOrderString => 'dmy';

  @override
  String get datePickerDateTimeOrderString => 'date_time_dayPeriod';

  @override
  String? get datePickerHourSemanticsLabelFew => r'$hour بالضبط';

  @override
  String? get datePickerHourSemanticsLabelMany => r'$hour بالضبط';

  @override
  String? get datePickerHourSemanticsLabelOne => r'$hour بالضبط';

  @override
  String get datePickerHourSemanticsLabelOther => r'$hour بالضبط';

  @override
  String? get datePickerHourSemanticsLabelTwo => r'$hour بالضبط';

  @override
  String? get datePickerHourSemanticsLabelZero => r'$hour بالضبط';

  @override
  String? get datePickerMinuteSemanticsLabelFew => r'$minute دقائق';

  @override
  String? get datePickerMinuteSemanticsLabelMany => r'$minute دقيقة​';

  @override
  String? get datePickerMinuteSemanticsLabelOne => 'دقيقة واحدة';

  @override
  String get datePickerMinuteSemanticsLabelOther => r'$minute دقيقة​';

  @override
  String? get datePickerMinuteSemanticsLabelTwo => r'دقيقتان ($minute)';

  @override
  String? get datePickerMinuteSemanticsLabelZero => r'$minute دقيقة​';

  @override
  String get expandedHint => 'مصغَّر';

  @override
  String get expansionTileCollapsedHint => 'انقر مرّتين للتوسيع';

  @override
  String get expansionTileCollapsedTapHint => 'وسِّع المربّع لعرض مزيد من التفاصيل.';

  @override
  String get expansionTileExpandedHint => 'يُرجى النقر مرّتين للتصغير.';

  @override
  String get expansionTileExpandedTapHint => 'تصغير';

  @override
  String get lookUpButtonLabel => 'بحث عام';

  @override
  String get menuDismissLabel => 'إغلاق القائمة';

  @override
  String get modalBarrierDismissLabel => 'رفض';

  @override
  String get noSpellCheckReplacementsLabel => 'لم يتم العثور على بدائل';

  @override
  String get pasteButtonLabel => 'لصق';

  @override
  String get postMeridiemAbbreviation => 'م';

  @override
  String get searchTextFieldPlaceholderLabel => 'بحث';

  @override
  String get searchWebButtonLabel => 'البحث على الويب';

  @override
  String get selectAllButtonLabel => 'اختيار الكل';

  @override
  String get shareButtonLabel => 'مشاركة…';

  @override
  String get tabSemanticsLabelRaw => r'علامة التبويب $tabIndex من $tabCount';

  @override
  String? get timerPickerHourLabelFew => 'ساعات';

  @override
  String? get timerPickerHourLabelMany => 'ساعة';

  @override
  String? get timerPickerHourLabelOne => 'ساعة';

  @override
  String get timerPickerHourLabelOther => 'ساعة';

  @override
  String? get timerPickerHourLabelTwo => 'ساعتان';

  @override
  String? get timerPickerHourLabelZero => 'ساعة';

  @override
  String? get timerPickerMinuteLabelFew => 'دقائق';

  @override
  String? get timerPickerMinuteLabelMany => 'دقيقة';

  @override
  String? get timerPickerMinuteLabelOne => 'دقيقة واحدة';

  @override
  String get timerPickerMinuteLabelOther => 'دقيقة';

  @override
  String? get timerPickerMinuteLabelTwo => 'دقيقتان';

  @override
  String? get timerPickerMinuteLabelZero => 'دقيقة';

  @override
  String? get timerPickerSecondLabelFew => 'ثوانٍ';

  @override
  String? get timerPickerSecondLabelMany => 'ثانية';

  @override
  String? get timerPickerSecondLabelOne => 'ثانية واحدة';

  @override
  String get timerPickerSecondLabelOther => 'ثانية';

  @override
  String? get timerPickerSecondLabelTwo => 'ثانيتان';

  @override
  String? get timerPickerSecondLabelZero => 'ثانية';

  @override
  String get todayLabel => 'اليوم';
}

/// The translations for Assamese (`as`).

/// ترجمات Material للعربي — بديل `GlobalMaterialLocalizations.delegate`.
class ArabicMaterialLocalizationsDelegate
    extends LocalizationsDelegate<MaterialLocalizations> {
  const ArabicMaterialLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'ar';

  @override
  Future<MaterialLocalizations> load(Locale locale) async {
    final String name = locale.toString();
    // بيانات تواريخ intl لازم تكون محمّلة قبل بناء DateFormat — الـdelegate
    // بتاع Flutter بيعملها بنفسه، ولازم إحنا كمان نعملها: الاعتماد على إن
    // حد تاني في التطبيق حمّلها بيخلي الشاشة تنكسر لو الإقلاع اتغيّر.
    await initializeDateFormatting(name);
    return SynchronousFuture<MaterialLocalizations>(
      _MaterialLocalizationAr(
        localeName: name,
        fullYearFormat: intl.DateFormat.y(name),
        compactDateFormat: intl.DateFormat.yMd(name),
        shortDateFormat: intl.DateFormat.yMMMd(name),
        mediumDateFormat: intl.DateFormat.MMMEd(name),
        longDateFormat: intl.DateFormat.yMMMMEEEEd(name),
        yearMonthFormat: intl.DateFormat.yMMMM(name),
        shortMonthDayFormat: intl.DateFormat.MMMd(name),
        decimalFormat: intl.NumberFormat.decimalPattern(name),
        twoDigitZeroPaddedFormat: intl.NumberFormat('00', name),
      ),
    );
  }

  @override
  bool shouldReload(ArabicMaterialLocalizationsDelegate old) => false;
}

/// ترجمات Cupertino للعربي — بديل `GlobalCupertinoLocalizations.delegate`.
class ArabicCupertinoLocalizationsDelegate
    extends LocalizationsDelegate<CupertinoLocalizations> {
  const ArabicCupertinoLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'ar';

  @override
  Future<CupertinoLocalizations> load(Locale locale) async {
    final String name = locale.toString();
    await initializeDateFormatting(name);
    return SynchronousFuture<CupertinoLocalizations>(
      _CupertinoLocalizationAr(
        localeName: name,
        fullYearFormat: intl.DateFormat.y(name),
        dayFormat: intl.DateFormat.d(name),
        weekdayFormat: intl.DateFormat.E(name),
        mediumDateFormat: intl.DateFormat.MMMEd(name),
        singleDigitHourFormat: intl.DateFormat('H', name),
        singleDigitMinuteFormat: intl.DateFormat('mm', name),
        doubleDigitMinuteFormat: intl.DateFormat('mm', name),
        singleDigitSecondFormat: intl.DateFormat('ss', name),
        decimalFormat: intl.NumberFormat.decimalPattern(name),
      ),
    );
  }

  @override
  bool shouldReload(ArabicCupertinoLocalizationsDelegate old) => false;
}
