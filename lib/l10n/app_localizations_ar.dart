// lib/l10n/app_localizations_ar.dart
import 'package:flutter/widgets.dart';

import 'app_localizations.dart';

/// Arabic strings — the primary language of HESABI.
class AppLocalizationsAr extends AppLocalizations {
  const AppLocalizationsAr();

  @override
  TextDirection get direction => TextDirection.rtl;

  @override
  String get appName => 'حسابي';

  @override
  String get appTagline =>
      'نظام متكامل لإدارة نقاط البيع والمخزون والمبيعات والمحاسبة';

  @override
  String get homeTitle => 'مرحبًا بك في حسابي';

  @override
  String get homeSubtitle =>
      'هذه نسخة الأساس (المرحلة صفر) للتحقق من عمل البنية التحتية للمشروع.';

  @override
  String get homePhaseLabel => 'المرحلة 0 — الأساس';

  @override
  String get homeFoundationStatusTitle => 'حالة البنية التحتية';

  @override
  String get homeStatusFlutter => 'إطار Flutter';

  @override
  String get homeStatusRouting => 'نظام التوجيه';

  @override
  String get homeStatusTheme => 'السمة والتنسيق';

  @override
  String get homeStatusLocalization => 'التعريب والترجمة';

  @override
  String get homeStatusResponsive => 'التصميم المتجاوب';

  @override
  String get homeStatusSupabase => 'الاتصال بـ Supabase';

  @override
  String get homeStatusReady => 'جاهز';

  @override
  String get homeStatusPending => 'غير مهيأ';

  @override
  String get homeEnvironmentLabel => 'بيئة التشغيل';

  @override
  String get homeEnvironmentDevelopment => 'تطوير';

  @override
  String get homeEnvironmentStaging => 'اختبار';

  @override
  String get homeEnvironmentProduction => 'إنتاج';

  @override
  String get errorTitle => 'حدث خطأ';

  @override
  String get errorRouteNotFound => 'الصفحة المطلوبة غير موجودة.';

  @override
  String get actionGoHome => 'العودة للرئيسية';
  // ---- POS, invoices and printing (phase 1 catalog) ----
  @override
  String get aConfirmedReturnCannotBeEdited =>
      'المرتجع المؤكد غير قابل للتعديل.';
  @override
  String get aCreditSaleNeedsASavedCustomer =>
      'البيع الآجل يتطلب اختيار عميل مسجل.';

  @override
  String get creditSaleDisabled => 'البيع الآجل مقفول من إعدادات الشركة.';
  @override
  String get aPartialPaymentNeedsASavedCustomer =>
      'الدفع الجزئي يتطلب اختيار عميل مسجل.';
  @override
  String get aSaleNeedsAtLeastOneLine => 'لا يمكن إتمام بيع بدون بنود.';
  @override
  String get aShiftFromAnEarlierDayIsStillOpenCloseItFirstCou =>
      'فيه وردية مفتوحة من يوم سابق. اقفلها الأول (المعدود والفرق).';
  @override
  String get thisInvoiceHasNoPaymentsRecordedEnterThePaymentsFirst =>
      'الفاتورة دي مفيهاش دفعات مسجلة — أدخل الدفعات الأول.';
  @override
  String get enterPayments => 'إدخال الدفعات';
  @override
  String get actions => 'الإجراءات';
  @override
  String get addAPaymentMethod => 'إضافة طريقة دفع';
  @override
  String get addAtLeastOnePaymentMethod => 'أضف طريقة دفع واحدة على الأقل.';
  @override
  String get addToCart => 'إضافة إلى السلة';
  @override
  String get addToTheCustomerBalance => 'أضف لرصيد العميل';
  @override
  String get all => 'الكل';
  @override
  String get allowedRange => 'النطاق المسموح: ';
  @override
  String allowedRange2(Object p1) => 'النطاق المسموح: $p1';
  @override
  String get am => 'ص';
  @override
  String get anInvoiceNeedsAtLeastOneLineToBeConfirmed =>
      'لا يمكن تأكيد فاتورة بدون بنود. أضف منتجًا واحدًا على الأقل.';
  @override
  String get andAnyBalanceAppliedToTheCustomerWillBeReversed =>
      'وسيُعاد أي رصيد مُخصَّص للعميل.';
  @override
  String get anotherInvoiceInThisCompanyAlreadyHasThatNumber =>
      'يوجد فاتورة أخرى بنفس الرقم في هذه الشركة.';
  @override
  String available(Object p1) => 'المتاح $p1';
  @override
  String available2(Object p1) => 'متاح: $p1';
  @override
  String available3(Object p1) => '$p1 متاح';
  @override
  String get back => 'تراجع';
  @override
  String get back2 => 'رجوع';
  @override
  String get balance => 'رصيد';
  @override
  String get balanceFiguresWereNotSavedForThisInvoice =>
      'أرقام الرصيد مش محفوظة للفاتورة دي';
  @override
  String get bankTransfer => 'تحويل بنكي';
  @override
  String barcodeIsNotInTheCatalog(Object p1) =>
      'الباركود $p1 غير موجود في الكتالوج.';
  @override
  String get bluetoothPrinter => 'طابعة بلوتوث';
  @override
  String get cameraScanningIsNotSupportedOnThisDevice =>
      'المسح بالكاميرا غير مدعوم على هذا الجهاز. ';
  @override
  String get cameraScanningIsNotSupportedOnThisDeviceUseAnExt =>
      'المسح بالكاميرا غير مدعوم على هذا الجهاز. استخدم قارئ باركود خارجي أو اكتب الرقم يدويًا.';
  @override
  String get cancel => 'إلغاء';
  @override
  String get cancelInvoice => 'إلغاء الفاتورة';
  @override
  String get cancelReturn => 'إلغاء المرتجع';
  @override
  String get cancelTheCurrentInvoiceAndRemoveEveryLine =>
      'هل أنت متأكد من إلغاء الفاتورة الحالية وحذف جميع الأصناف؟';
  @override
  String get cancelled => 'ملغاة';
  @override
  String get cancelled2 => 'ملغى';
  @override
  String get card => 'بطاقة';
  @override
  String get cart => 'السلة';
  @override
  String get cash => 'نقدي';
  @override
  String get cashCannotBeRecordedWithoutAnOpenShiftOpenAShift =>
      'لا يمكن تسجيل حركة كاش بدون وردية مفتوحة. افتح وردية وكمّل.';
  @override
  String get posSellingFrom => 'البيع من';
  @override
  String get posChooseWarehouse => 'المخزن اللي بتبيع منه';
  @override
  String get posWarehouseDefault => 'الافتراضي للفرع';

  @override
  String get cashCustomer => 'عميل نقدي';
  @override
  String get cashier => 'الكاشير';
  @override
  String get change => 'تغيير';
  @override
  String get changeBranch => 'تغيير الفرع';
  @override
  String changeForTheCustomer(Object p1) => 'الباقي للعميل: $p1';
  @override
  String get changeForTheCustomer2 => 'الباقي للعميل';
  @override
  String get checkThatBluetoothIsOnAndThePrinterIsPaired =>
      'تأكد من تشغيل البلوتوث وإقران الطابعة.';
  @override
  String get checkThatThePrinterIsConnectedByUsbAndInstalledO =>
      'تأكد من توصيل الطابعة بكابل USB وتعريفها في النظام.';
  @override
  String get chooseACustomer => 'اختيار العميل';
  @override
  String get chooseAPrinter => 'اختيار طابعة';
  @override
  String get chooseTheBranch => 'اختر الفرع';
  @override
  String get chooseTheBranchBeforeAddingProducts =>
      'اختر الفرع أولاً قبل إضافة المنتجات.';
  @override
  String get clearSearch => 'مسح البحث';
  @override
  String get close => 'إغلاق';
  @override
  String get collectFromCustomer => 'تحصيل من العميل';
  @override
  String commercialRegister(Object p1) => 'السجل التجاري: $p1';
  @override
  String get completeSale => 'إتمام البيع';
  @override
  String get completeSaleAndPrint => 'إتمام البيع والطباعة';
  @override
  String get confirm => 'تأكيد';
  @override
  String get confirmInvoice => 'تأكيد الفاتورة';
  @override
  String get confirmed => 'مؤكدة';
  @override
  String get confirmed2 => 'مؤكد';
  @override
  String couldNotAdd(Object p1) => 'تعذّرت إضافة «$p1». ';
  @override
  String couldNotAddTheQuantityMayNotBeEnoughOrThePriceIs(Object p1) =>
      'تعذّرت إضافة «$p1». قد تكون الكمية غير كافية أو السعر خارج النطاق المسموح.';
  @override
  String couldNotAddToTheCart(Object p1) => 'تعذّرت إضافة «$p1» إلى السلة.';
  @override
  String get couldNotCancelTheReturnTryAgain =>
      'تعذّر إلغاء المرتجع. حاول مرة أخرى.';
  @override
  String get couldNotLoadTheCustomersTryAgain =>
      'تعذّر تحميل العملاء. حاول مرة أخرى.';
  @override
  String get couldNotLoadTheInvoice => 'تعذّر تحميل الفاتورة';
  @override
  String get couldNotLoadThePreview => 'تعذّر تحميل المعاينة.';
  @override
  String get couldNotLoadTheProducts => 'تعذّر تحميل المنتجات';
  @override
  String get couldNotLoadTheStock => 'تعذّر تحميل المخزون';
  @override
  String get couldNotPrepareTheInvoiceForPrinting =>
      'تعذّر تحضير الفاتورة للطباعة.';
  @override
  String get couldNotReachTheServer => 'تعذّر الاتصال بالخادم.';
  @override
  String get couldNotReachTheServerCheckYourInternetConnectio =>
      'تعذّر الاتصال بالخادم. يرجى التحقق من اتصالك بالإنترنت.';
  @override
  String get couldNotReadTheData => 'تعذّر قراءة البيانات.';
  @override
  String get couldNotReadTheDataTryAgain =>
      'تعذّر قراءة البيانات. يرجى المحاولة مجددًا.';
  @override
  String get couldNotReadTheInvoiceDataTryAgainLater =>
      'تعذّر قراءة بيانات الفواتير. يرجى المحاولة لاحقًا.';
  @override
  String get couldNotSearchForPrintersCheckThatBluetoothIsOnO =>
      'تعذّر البحث عن الطابعات. تأكد من تشغيل البلوتوث أو توصيل كابل USB.';
  @override
  String get couldNotShareTheInvoice => 'تعذّرت مشاركة الفاتورة.';
  @override
  String get couldNotShareTheReceipt => 'تعذّرت مشاركة الإيصال.';
  @override
  String get couldNotWorkOutTheDefaultUnitForThisProduct =>
      'تعذّر تحديد الوحدة الافتراضية لهذا المنتج.';
  @override
  String get createAReturn => 'إنشاء مرتجع';
  @override
  String get createAReturnInvoice => 'إنشاء فاتورة مرتجع';
  @override
  String get credit => 'آجل';
  @override
  String currentBalance(Object p1) => 'الرصيد الحالي: $p1';
  @override
  String get currentInvoice => 'الفاتورة الحالية';
  @override
  String get currentInvoiceLines => 'بنود الفاتورة الحالية';
  @override
  String currentPaperSize(Object p1) => 'مقاس الورق الحالي: $p1';
  @override
  String get customer => 'عميل';
  @override
  String get customer2 => 'العميل';
  @override
  String get customerAddress => 'عنوان العميل';
  @override
  String get customerPhone => 'هاتف العميل';
  @override
  String date(Object p1) => 'التاريخ: $p1';
  @override
  String get date2 => 'التاريخ';
  @override
  String get delete => 'حذف';
  @override
  String get deletedProduct => 'منتج محذوف';
  @override
  String get directPrintingIsNotSupportedInAWebBrowser =>
      'الطباعة المباشرة غير مدعومة على متصفح الويب.';
  @override
  String get discount => 'الخصم';
  @override
  String get draft => 'مسودة';
  @override
  String get due => 'المطلوب';
  @override
  String get edit => 'تعديل';
  @override
  String get enterAValidPrice => 'أدخل سعراً صحيحاً.';
  @override
  String get enterAnAmountAboveZeroOnOneOfThePayments =>
      'أدخل مبلغاً أكبر من صفر في إحدى الدفعات.';
  @override
  String extraGoesOntoTheCustomerBalance(Object p1) =>
      'زيادة تُضاف لرصيد العميل: $p1';
  @override
  String extraWhatDoYouWantToDoWithIt(Object p1) =>
      'الزيادة $p1 — تعمل فيها إيه؟';
  @override
  String get friday => 'الجمعة';
  @override
  String get giveTheChangeInCash => 'ارجّع الباقي كاش';
  @override
  String has(Object p1) => 'الكمية المتاحة من «$p1» هي ';
  @override
  String get heldCartRestored => 'تم استعادة السلة المعلقة.';
  @override
  String get holdInvoice => 'تعليق الفاتورة';
  @override
  String get invalidNumber => 'رقم غير صحيح';
  @override
  String get invoiceAmount => 'قيمة الفاتورة';

  @override
  String get paymentAmount => 'المبلغ';

  @override
  String get enterTheAmountToCompleteTheSale => 'اكتب المبلغ عشان تكمّل البيع';
  @override
  String get invoiceCancelled => 'تم إلغاء الفاتورة';
  @override
  String get invoiceConfirmed => 'تم تأكيد الفاتورة';
  @override
  String get invoiceDetails => 'تفاصيل الفاتورة';
  @override
  String get invoiceHeld => 'تم تعليق الفاتورة.';
  @override
  String get invoiceNumber => 'رقم الفاتورة';
  @override
  String invoiceNumberN(Object p1) => 'رقم الفاتورة: $p1\n';
  @override
  String invoiceNumberNdate(Object p1, Object p2) =>
      'رقم الفاتورة: $p1\nالتاريخ: $p2';
  @override
  String get invoiceSavedButTheReceiptCouldNotBeShown =>
      'تم حفظ الفاتورة، لكن تعذّر عرض الإيصال.';
  @override
  String get invoiceTotal => 'إجمالي الفاتورة';
  @override
  String get itCannotBeEditedAfterConfirming => 'لا يمكن التعديل بعد التأكيد.';
  @override
  String get itCannotBeEditedInItsCurrentState =>
      'لا يمكن التعديل في الحالة الحالية.';
  @override
  String get itMayHaveBeenDeletedOrYouDoNotHaveAccessToIt =>
      'ربما تم حذفها أو لا تملك صلاحية الوصول إليها.';
  @override
  String get itWillBeSentAutomaticallyWhenTheConnectionIsBack =>
      'سيُرسل تلقائياً عند عودة الاتصال';
  @override
  String get item => 'الصنف';
  @override
  String items(Object p1) => 'الأصناف: $p1';
  @override
  String get items2 => 'الأصناف';
  @override
  String last(Object p1) => 'آخر $p1';
  @override
  String get lastReceipt => 'آخر إيصال';
  @override
  String left(Object p1) => '$p1 متبقٍ';
  @override
  String get leftOnTheCustomer => 'المتبقي على العميل';
  @override
  String leftOnTheCustomer2(Object p1) => 'المتبقي على العميل: $p1';
  @override
  String lines(Object p1) => 'البنود ($p1)';
  @override
  String get monday => 'الإثنين';
  @override
  String get moreThanOneProductMatchesPickTheProductFromTheLi =>
      'يوجد أكثر من منتج مطابق. اختر المنتج من القائمة.';
  @override
  String get net => 'الصافي';
  @override
  String get newBalance => 'الرصيد الحالي';
  @override
  String get newBalanceInHisFavour => 'الرصيد الحالي (له عندنا)';
  @override
  String get newCustomerBalance => 'الرصيد الحالي';
  @override
  String get customerCurrentBalance => 'رصيد العميل الحالي';
  @override
  String get includesAllInvoices => 'شامل كل فواتيره، مش الفاتورة دي لوحدها';
  @override
  String get remainingOnInvoice => 'المتبقي على الفاتورة';
  @override
  String get netDue => 'صافي المستحق';
  @override
  String get customerCreditBalance => 'أرصدة دائنة للعميل';
  @override
  String get lineItemsDiscount => 'خصم على البنود';
  @override
  String get newInvoice => 'فاتورة جديدة';
  @override
  String noBalanceDueFor(Object p1) => 'لا يوجد رصيد مستحق على $p1';
  @override
  String get noBranch => 'لا يوجد فرع';
  @override
  String get noCustomerMatchesThatSearch => 'لا يوجد عميل مطابق للبحث.';
  @override
  String get noCustomersYet => 'لا يوجد عملاء مسجلون بعد.';
  @override
  String get noEarlierInvoices => 'لا توجد فواتير سابقة.';
  @override
  String get noHeldCart => 'لا توجد سلة معلقة.';
  @override
  String get noLines => 'لا توجد بنود.';
  @override
  String get noMatchingProductFound => 'لم يتم العثور على منتج مطابق.';
  @override
  String get noPrintersFound => 'لم يتم العثور على طابعات.';
  @override
  String get noProductMatchesThatSearch => 'لا يوجد منتج مطابق للبحث.';
  @override
  String get noRefund => 'بدون استرداد';
  @override
  String get noResults => 'لا نتائج';
  @override
  String noStockLeftFor(Object p1) => 'لا يوجد مخزون متاح من «$p1».';
  @override
  String get notEnoughStockLowerTheQuantityOrRefreshTheStock =>
      'الرصيد غير كافٍ. يرجى تقليل الكمية أو تحديث المخزون.';
  @override
  String get notEnoughStockTheInvoiceCannotGoThrough =>
      'الرصيد غير كافٍ. لا يمكن إتمام الفاتورة.';
  @override
  String get notYetOffline => 'لسه — أوفلاين';
  @override
  String get oneOfTheProductsIsNotAvailableRemoveItAndTryAgai =>
      'أحد المنتجات غير متاح. يرجى إزالته وإعادة المحاولة.';
  @override
  String get oneOfTheReferencesDoesNotExist => 'أحد المراجع غير موجود.';
  @override
  String get oneOfTheSelectedProductsIsNotAvailable =>
      'أحد المنتجات المختارة غير متاح.';
  @override
  String get oneOfTheSelectedUnitsIsNotAvailable =>
      'إحدى الوحدات المختارة غير متاحة.';
  @override
  String get oneOfTheUnitsIsNotAvailable => 'إحدى الوحدات غير متاحة.';
  @override
  String only(Object p1) => '$p1 فقط.';
  @override
  String onlyAvailable(Object p1, Object p2) => '«$p1»: المتاح $p2 فقط.';
  @override
  String onlyAvailableAndYouAlreadyHaveInTheCart(
          Object p1, Object p2, Object p3) =>
      '«$p1»: المتاح $p2 فقط، ولديك بالفعل $p3 في السلة.';
  @override
  String onlyIsAvailable(Object p1) => 'عذراً، الكمية المتاحة هي $p1 فقط.';
  @override
  String onlyLeft(Object p1) => '$p1 فقط. ';
  @override
  String get options => 'خيارات';
  @override
  String get other => 'أخرى';
  @override
  String get out => 'نفد';
  @override
  String get outOfRange => 'خارج النطاق';
  @override
  String get outOfStock => 'غير متوفر';
  @override
  String get overpaymentFromAnOfflineInvoice => 'دفعة زيادة من فاتورة أوفلاين';
  @override
  String get overpaymentFromInvoice => 'دفعة زيادة من فاتورة ';
  @override
  String overpaymentFromInvoice2(Object p1) => 'دفعة زيادة من فاتورة $p1';
  @override
  String get paid => 'المدفوع';
  @override
  String get paidInFull => 'المدفوع مطابق للمطلوب';
  @override
  String get pay => 'دفع';
  @override
  String pay2(Object p1) => 'دفع $p1';
  @override
  String get payment => 'الدفع';
  @override
  String get paymentMethod => 'طريقة الدفع';
  @override
  String get paymentMethods => 'طرق الدفع';
  @override
  String get paymentRecorded => 'تم تسجيل الدفعة بنجاح.';
  @override
  String get pickAProductFromTheCategoriesOrSearchForIt =>
      'اختر منتجاً من التصنيفات أو ابحث عنه';
  @override
  String get pointOfSale => 'نقطة البيع';
  @override
  String get previousBalance => 'الرصيد السابق';

  @override
  String get previousBalanceInHisFavour => 'الرصيد السابق (له عندنا)';
  @override
  String get price => 'السعر';
  @override
  String get print => 'طباعة';
  @override
  String get printReceipt => 'طباعة الإيصال';
  @override
  String get printSettings => 'إعدادات الطباعة';
  @override
  String get printTheInvoiceAfterTheSale => 'اطبع الإيصال بعد الدفع';
  @override
  String get printTheLastCompletedReceipt => 'طباعة آخر إيصال مكتمل';
  @override
  String get quantity => 'الكمية';
  @override
  String get quantityRejected => 'كمية مرفوضة';
  @override
  String get recordCreditSale => 'تسجيل البيع الآجل';
  @override
  String get refreshTheDataAgain => 'إعادة تحديث البيانات';
  @override
  String get refreshing => 'جارٍ التحديث…';
  @override
  String get refundingABalanceNeedsACustomer => 'استرداد الرصيد يتطلب عميلًا.';
  @override
  String get removeCustomer => 'إزالة العميل';
  @override
  String get removeFromCart => 'حذف من السلة';

  @override
  String get priceLockedEditFromProduct =>
      'السعر مقفول للصنف ده. عدّله من شاشة الصنف.';
  @override
  String get reprint => 'إعادة الطباعة';
  @override
  String get reprintReceipt => 'إعادة طباعة الإيصال';

  @override
  String get receiptSentToPrinter => 'تم إرسال الإيصال للطابعة.';

  @override
  String get noSavedPrinterConnectOneFirst =>
      'مفيش طابعة محفوظة على الجهاز. اربط طابعة من إعدادات الطباعة.';

  @override
  String get theInvoiceHasNoLinesToPrint => 'الفاتورة دي ملهاش بنود تتطبع.';

  @override
  String get couldNotPrintTheReceipt => 'تعذّرت طباعة الإيصال.';

  @override
  String get couldNotChangeTheUnit =>
      'مش قادر أغيّر الوحدة — الصنف موجود في السلة بنفس الوحدة، أو الكمية أكبر من المتاح.';
  @override
  String get restoreCart => 'استعادة السلة';
  @override
  String restoreTheHeldCartItems(Object p1) =>
      'استعادة السلة المعلقة ($p1 صنف).';
  @override
  String get resultsAppearHereAndTheCartStaysInThePanelNextTo =>
      'ستظهر النتائج هنا، وتبقى السلة في اللوحة المجاورة.';
  @override
  String get returnCancelled => 'تم إلغاء المرتجع.';
  @override
  String get returnRecorded => 'تم تسجيل المرتجع بنجاح.';
  @override
  String returns(Object p1) => 'المرتجعات ($p1)';
  @override
  String get reviewTheLinesOnTheCurrentInvoice =>
      'مراجعة بنود الفاتورة الحالية';
  @override
  String get saleCompleted => 'تم البيع بنجاح';
  @override
  String get saleCompletedAndPrinted => 'تم إتمام البيع والطباعة المباشرة.';
  @override
  String get saleCompletedButPrintingFailed =>
      'تم إتمام البيع، لكن تعذّرت الطباعة.';
  @override
  String get saleCompletedWithoutPrinting => 'تم إتمام البيع بدون طباعة.';
  @override
  String get saleRecordedAndTheDataRefreshedFromTheServer =>
      'تم تسجيل البيع وتحديث البيانات من الخادم.';
  @override
  String get saleRecordedButSomeDataCouldNotBeRefreshedDoNotS =>
      'تم تسجيل البيع، لكن تعذّر تحديث بعض البيانات. لا تعِد البيع، أعد التحديث فقط.';
  @override
  String get saleRecordedButTheDataCouldNotBeRefreshedDoNotSe =>
      'تم تسجيل البيع، لكن تعذّر تحديث البيانات. لا تعِد البيع، أعد تحديث البيانات فقط.';
  @override
  String get salesInvoice => 'فاتورة مبيعات';
  @override
  String get saturday => 'السبت';
  @override
  String get saveTheCartAsideAndStartANewOne =>
      'حفظ السلة مؤقتاً وبدء سلة جديدة.';
  @override
  String get savedButSomethingWentWrongWhilePrinting =>
      'تم الحفظ، لكن حدث خطأ أثناء الطباعة.';
  @override
  String get savedOnThisDevice => 'تم الحفظ محلياً';
  @override
  String get savedOnThisDeviceAndPrinted =>
      'تم الحفظ محلياً والطباعة المباشرة.';
  @override
  String get savedOnThisDeviceButPrintingFailed =>
      'تم الحفظ محلياً، لكن تعذّرت الطباعة.';
  @override
  String get savedOnThisDeviceWithoutPrinting => 'تم الحفظ محلياً بدون طباعة.';
  @override
  String get scanBarcode => 'مسح الباركود';
  @override
  String get searchAgain => 'بحث مرة أخرى';
  @override
  String get searchByNameCodeOrScanTheBarcode =>
      'ابحث بالاسم أو الكود أو امسح الباركود';
  @override
  String get searchByNamePhoneOrCode => 'ابحث بالاسم أو الهاتف أو الكود...';
  @override
  String get searchForAProduct => 'ابحث عن منتج';
  @override
  String get searchForAProductOrScanItsBarcodeToAddIt =>
      'ابحث عن منتج أو امسح الباركود لإضافته.';
  @override
  String get searchForAProductOrScanTheBarcode =>
      'ابحث عن منتج أو امسح الباركود';
  @override
  String get searchResults => 'نتائج البحث';
  @override
  String get selectACustomerFirst => 'يتطلب اختيار عميل أولًا';
  @override
  String selectedCustomer(Object p1) => 'العميل المحدد: $p1';
  @override
  String seller(Object p1) => 'البائع: $p1';
  @override
  String get sendAnyItemBackToStock => 'إرجاع أي صنف إلى المخزون';
  @override
  String get share => 'مشاركة';
  @override
  String get shoppingCart => 'سلة المشتريات';
  @override
  String get somethingUnexpectedWentWrongTryAgain =>
      'حدث خطأ غير متوقع. يرجى المحاولة مرة أخرى.';
  @override
  String get somethingWentWrongWhileLoadingTheProductList =>
      'حدث خطأ أثناء تحميل قائمة المنتجات.';
  @override
  String stillDue(Object p1) => 'المتبقي: $p1';
  @override
  String get stock => 'المخزون…';
  @override
  String get subtotal => 'المجموع الفرعي';
  @override
  String get sunday => 'الأحد';
  @override
  String get t58Mm => '58 مم';
  @override
  String get t80Mm => '80 مم';
  @override
  String get tax => 'الضريبة';
  @override
  String taxNumber(Object p1) => 'الرقم الضريبي: $p1';
  @override
  String get text => 'م';
  @override
  String text2(Object p1, Object p2, Object p3, Object p4, Object p5, Object p6,
          Object p7) =>
      '$p1، $p2/$p3/$p4 — $p5:$p6 $p7';
  @override
  String get thankYouForShoppingWithUs => 'شكرًا لتعاملكم معنا';
  @override
  String get thatDidNotGoThrough => 'تعذّر إتمام العملية.';
  @override
  String get thatDidNotGoThroughTryAgain =>
      'تعذّر إتمام العملية. يرجى المحاولة مرة أخرى.';
  @override
  String get theServerIsBehindTheAppTryAgain =>
      'تعذّر حفظ التعديل، جرّب تاني. لو اتكرر كلّم المسؤول.';
  @override
  String get thatInvoiceDoesNotExistOrWasDeleted =>
      'الفاتورة المطلوبة غير موجودة أو تم حذفها.';
  @override
  String get thatInvoiceNumberIsAlreadyUsed => 'رقم الفاتورة مستخدم بالفعل.';
  @override
  String get thatPaymentIsNotValidCheckTheAmountAndTheMethod =>
      'قيمة الدفع غير صحيحة. يرجى مراجعة المبلغ والطريقة.';
  @override
  String get thatQuantityIsNotAvailable => 'الكمية المطلوبة غير متاحة.';
  @override
  String get theAmountPaidIsMoreThanTheInvoiceTotal =>
      'المبلغ المدفوع أكبر من إجمالي الفاتورة.';
  @override
  String get theBranchIsNotAvailablePickItAgain =>
      'الفرع غير متاح. يرجى إعادة اختياره.';
  @override
  String get theCartIsEmpty => 'السلة فارغة';
  @override
  String get theCartIsEmptyAddAProductBeforePaying =>
      'السلة فارغة. أضف منتجاً قبل الدفع.';
  @override
  String get theDiscountIsLargerThanTheInvoiceSubtotal =>
      'الخصم أكبر من المجموع الفرعي للفاتورة.';
  @override
  String theDiscountIsLargerThanTheTotal(Object p1) =>
      'الخصم أكبر من الإجمالي ($p1).';
  @override
  String theDiscountIsLargerThanTheTotal2(Object p1) =>
      'الخصم أكبر من الإجمالي ($p1).';
  @override
  String get theFullInvoiceAmountGoesOntoTheCustomerSBalance =>
      'سيتم إضافة كامل قيمة الفاتورة إلى رصيد العميل.';
  @override
  String get theInvoiceDoesNotExist => 'الفاتورة غير موجودة.';
  @override
  String get theInvoiceDoesNotExist2 => 'الفاتورة غير موجودة';
  @override
  String get theInvoiceTotalHasToBeMoreThanZero =>
      'إجمالي الفاتورة يجب أن يكون أكبر من صفر.';
  @override
  String get theInvoiceWillBeCancelledAndTheQuantitiesReturne =>
      'سيتم إلغاء الفاتورة وإرجاع الكميات إلى المخزون.';
  @override
  String get theInvoiceWillBeCancelledThisCannotBeUndone =>
      'سيتم إلغاء الفاتورة. لا يمكن التراجع عن هذا الإجراء.';
  @override
  String get theInvoiceWillBeConfirmedAndTheQuantitiesTakenOu =>
      'سيتم تأكيد الفاتورة وخصم الكميات من المخزون. ';
  @override
  String get theInvoiceWillBeConfirmedAndTheQuantitiesTakenOu2 =>
      'سيتم تأكيد الفاتورة وخصم الكميات من المخزون. لا يمكن التعديل بعد التأكيد.';
  @override
  String get theOriginalInvoiceIsNotConfirmed => 'الفاتورة الأصلية غير مؤكدة.';
  @override
  String get thePreviousBalanceCoversThisInvoiceNothingToPay =>
      'الرصيد السابق يغطي الفاتورة — لا مبلغ مطلوب';
  @override
  String get thePriceCannotBeNegative => 'السعر لا يمكن أن يكون سالباً.';
  @override
  String get thePriceIsOutOfTheAllowedRange => 'السعر خارج النطاق المسموح.';
  @override
  String get theQuantityHasToBeMoreThanZero =>
      'الكمية يجب أن تكون أكبر من صفر.';
  @override
  String get theQuantityIsMoreThanWhatIsAvailable => 'الكمية تتجاوز المتاح.';
  @override
  String get theQuantityMayNotBeEnoughOrThePriceIsOutOfTheAll =>
      'قد تكون الكمية غير كافية أو السعر خارج النطاق المسموح.';
  @override
  String get theReturnDoesNotExist => 'المرتجع غير موجود.';
  @override
  String get theReturnHasNoLines => 'المرتجع بدون بنود.';
  @override
  String get theReturnWillBeCancelledAndTheQuantitiesPutBackI =>
      'سيتم إلغاء المرتجع وإرجاع الكميات للمخزون، ';
  @override
  String get theReturnWillBeCancelledAndTheQuantitiesPutBackI2 =>
      'سيتم إلغاء المرتجع وإرجاع الكميات للمخزون، وسيُعاد أي رصيد مُخصَّص للعميل.';
  @override
  String get theReturnWillBeCancelledThisCannotBeUndone =>
      'سيتم إلغاء المرتجع. لا يمكن التراجع عن هذا الإجراء.';
  @override
  String get theSaleCannotGoThroughTheAccountIsSuspendedOrIts =>
      'لا يمكن إتمام البيع. الحساب موقوف أو اشتراكه منتهي.';
  @override
  String get theSaleDidNotGoThroughTryAgain =>
      'تعذّر إتمام البيع. يرجى المحاولة مرة أخرى.';

  String get theAppNeedsOneOnlineOpen =>
      'التطبيق لسه ما جهّزش بيانات الشركة على الجهاز. افتح التطبيق مرة '
      'والنت شغال، وبعدها البيع هيشتغل أوفلاين.';

  String get theSaleWasNotSavedNoStorage =>
      'مساحة التخزين على الجهاز اتملّت، والبيعة ما اتسجلتش. فضّي مساحة على '
      'الجهاز (صور أو تطبيقات مش مستخدمة) وبعدها سجّل البيعة تاني.';
  @override
  String get theSelectedBranchIsNotAvailablePickItAgain =>
      'الفرع المختار غير متاح. يرجى إعادة اختياره.';
  @override
  String get theSelectedCustomerIsNotAvailablePickThemAgain =>
      'العميل المختار غير متاح. يرجى إعادة اختياره.';
  @override
  String get theSessionExpiredOrYouDoNotHavePermission =>
      'انتهت صلاحية الجلسة أو لا تملك صلاحية.';
  @override
  String get theSessionExpiredOrYouDoNotHavePermissionSignInA =>
      'انتهت صلاحية الجلسة أو لا تملك صلاحية. يرجى تسجيل الدخول مجددًا.';
  @override
  String get theSessionHasExpiredSignInAgain =>
      'انتهت صلاحية الجلسة. يرجى تسجيل الدخول مجددًا.';
  @override
  String get theUnitsAreStillLoadingTryAgain =>
      'جاري تحميل بيانات الوحدات، حاول مرة أخرى.';
  @override
  String get thisCannotBeDoneInTheCurrentState =>
      'لا يمكن إتمام العملية في الحالة الحالية.';
  @override
  String get thisCannotBeDoneToTheInvoiceInItsCurrentState =>
      'لا يمكن إجراء هذه العملية على الفاتورة في حالتها الحالية.';
  @override
  String get thursday => 'الخميس';
  @override
  String get total => 'الإجمالي';
  @override
  String get totalDue => 'الإجمالي المطلوب';
  @override
  String get totals => 'الإجماليات';
  @override
  String get tryAgain => 'إعادة المحاولة';
  @override
  String get tuesday => 'الثلاثاء';
  @override
  String get typeTheProductNameOrCodeOrScanTheBarcode =>
      'اكتب اسم المنتج أو الكود أو امسح الباركود.';
  @override
  String get unavailable => 'غير متاح';
  @override
  String get unit => 'الوحدة';
  @override
  String get unitPrice => 'سعر الوحدة';
  @override
  String get unknown => 'غير معروفة';
  @override
  String get unknown2 => 'غير معروف';
  @override
  String get usbPrinter => 'طابعة USB';
  @override
  String get useAnExternalBarcodeReaderOrTypeTheNumberIn =>
      'استخدم قارئ باركود خارجي أو اكتب الرقم يدويًا.';
  @override
  String get wednesday => 'الأربعاء';
  @override
  String get whyAPreviousBalance => 'رصيد سابق ليه';
  @override
  String get yesCancel => 'نعم، إلغاء';
  @override
  String youAlreadyHaveInTheCart(Object p1) => 'لديك بالفعل $p1 في السلة.';
  @override
  String get zoomIn => 'تكبير';
  @override
  String get zoomOut => 'تصغير';
  // ---- end phase 1 catalog ----
}
