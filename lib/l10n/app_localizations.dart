// lib/l10n/app_localizations.dart
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';

/// Localized strings used by the application.
///
/// A hand-written [LocalizationsDelegate] is used instead of generated ARB
/// code so that the foundation stays deterministic and code-generation free.
/// Adding a language is a matter of adding one subclass.
abstract class AppLocalizations {
  const AppLocalizations();

  /// Default locale of the application.
  static const Locale defaultLocale = Locale('ar', 'EG');

  /// Locales supported by the application, most preferred first.
  ///
  /// Because `ar_EG` is listed first, it is also the fallback locale used
  /// when the device locale is not supported.
  /// مؤقتًا العربي بس.
  ///
  /// الإنجليزي بيرجع لما كتالوج النصوص يبقى موجود: نصوص التطبيق دلوقتي
  /// عربي مثبتة، فلو اللغة بقت en الاتجاه بيتقلب LTR والنص يفضل عربي.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar', 'EG'),
  ];

  /// Locales this delegate can build strings for.
  ///
  /// Wider than [supportedLocales] on purpose: the English catalog for the POS,
  /// the invoices and the printing is complete, so the delegate can build it
  /// (previews and golden renders use it), while the app still offers Arabic
  /// only until every screen is translated.
  static const List<Locale> availableLocales = <Locale>[
    Locale('ar', 'EG'),
    Locale('en'),
  ];

  /// The delegate that resolves [AppLocalizations] for a [Locale].
  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// Returns the [AppLocalizations] instance of the current [context].
  static AppLocalizations of(BuildContext context) {
    final AppLocalizations? instance = Localizations.of<AppLocalizations>(
      context,
      AppLocalizations,
    );
    assert(
      instance != null,
      'AppLocalizations.of() was called with a context that does not contain '
      'an AppLocalizations delegate.',
    );
    return instance!;
  }

  /// Reading direction of the active language.
  ///
  /// Printing and PDF building read it: the thermal receipt is rasterised, so
  /// nothing flips the line order for us.
  TextDirection get direction;

  String get appName;
  String get appTagline;

  String get homeTitle;
  String get homeSubtitle;
  String get homePhaseLabel;
  String get homeFoundationStatusTitle;
  String get homeStatusFlutter;
  String get homeStatusRouting;
  String get homeStatusTheme;
  String get homeStatusLocalization;
  String get homeStatusResponsive;
  String get homeStatusSupabase;
  String get homeStatusReady;
  String get homeStatusPending;
  String get homeEnvironmentLabel;
  String get homeEnvironmentDevelopment;
  String get homeEnvironmentStaging;
  String get homeEnvironmentProduction;

  String get errorTitle;
  String get errorRouteNotFound;
  String get actionGoHome;
  // ---- POS, invoices and printing (phase 1 catalog) ----
  String get aConfirmedReturnCannotBeEdited;
  String get aCreditSaleNeedsASavedCustomer;

  /// البيع الآجل مقفول من إعدادات الشركة.
  String get creditSaleDisabled;
  String get aPartialPaymentNeedsASavedCustomer;
  String get aSaleNeedsAtLeastOneLine;
  String get aShiftFromAnEarlierDayIsStillOpenCloseItFirstCou;
  String get thisInvoiceHasNoPaymentsRecordedEnterThePaymentsFirst;
  String get enterPayments;
  String get actions;
  String get addAPaymentMethod;
  String get addAtLeastOnePaymentMethod;
  String get addToCart;
  String get addToTheCustomerBalance;
  String get all;
  String get allowedRange;
  String allowedRange2(Object p1);
  String get am;
  String get anInvoiceNeedsAtLeastOneLineToBeConfirmed;
  String get andAnyBalanceAppliedToTheCustomerWillBeReversed;
  String get anotherInvoiceInThisCompanyAlreadyHasThatNumber;
  String available(Object p1);
  String available2(Object p1);
  String available3(Object p1);
  String get back;
  String get back2;
  String get balance;
  String get balanceFiguresWereNotSavedForThisInvoice;
  String get bankTransfer;
  String barcodeIsNotInTheCatalog(Object p1);
  String get bluetoothPrinter;
  String get cameraScanningIsNotSupportedOnThisDevice;
  String get cameraScanningIsNotSupportedOnThisDeviceUseAnExt;
  String get cancel;
  String get cancelInvoice;
  String get cancelReturn;
  String get cancelTheCurrentInvoiceAndRemoveEveryLine;
  String get cancelled;
  String get cancelled2;
  String get card;
  String get cart;
  String get cash;
  String get cashCannotBeRecordedWithoutAnOpenShiftOpenAShift;

  /// شريط مخزن نقطة البيع.
  String get posSellingFrom;
  String get posChooseWarehouse;
  String get posWarehouseDefault;

  String get cashCustomer;
  String get cashier;
  String get change;
  String get changeBranch;
  String changeForTheCustomer(Object p1);
  String get changeForTheCustomer2;
  String get checkThatBluetoothIsOnAndThePrinterIsPaired;
  String get checkThatThePrinterIsConnectedByUsbAndInstalledO;
  String get chooseACustomer;
  String get chooseAPrinter;
  String get chooseTheBranch;
  String get chooseTheBranchBeforeAddingProducts;
  String get clearSearch;
  String get close;
  String get collectFromCustomer;
  String commercialRegister(Object p1);
  String get completeSale;
  String get completeSaleAndPrint;
  String get confirm;
  String get confirmInvoice;
  String get confirmed;
  String get confirmed2;
  String couldNotAdd(Object p1);
  String couldNotAddTheQuantityMayNotBeEnoughOrThePriceIs(Object p1);
  String couldNotAddToTheCart(Object p1);
  String get couldNotCancelTheReturnTryAgain;
  String get couldNotLoadTheCustomersTryAgain;
  String get couldNotLoadTheInvoice;
  String get couldNotLoadThePreview;
  String get couldNotLoadTheProducts;
  String get couldNotLoadTheStock;
  String get couldNotPrepareTheInvoiceForPrinting;
  String get couldNotReachTheServer;
  String get couldNotReachTheServerCheckYourInternetConnectio;
  String get couldNotReadTheData;
  String get couldNotReadTheDataTryAgain;
  String get couldNotReadTheInvoiceDataTryAgainLater;
  String get couldNotSearchForPrintersCheckThatBluetoothIsOnO;
  String get couldNotShareTheInvoice;
  String get couldNotShareTheReceipt;
  String get couldNotWorkOutTheDefaultUnitForThisProduct;
  String get createAReturn;
  String get createAReturnInvoice;
  String get credit;
  String currentBalance(Object p1);
  String get currentInvoice;
  String get currentInvoiceLines;
  String currentPaperSize(Object p1);
  String get customer;
  String get customer2;
  String get customerAddress;
  String get customerPhone;
  String date(Object p1);
  String get date2;
  String get delete;
  String get deletedProduct;
  String get directPrintingIsNotSupportedInAWebBrowser;
  String get discount;
  String get draft;
  String get due;
  String get edit;
  String get enterAValidPrice;
  String get enterAnAmountAboveZeroOnOneOfThePayments;
  String extraGoesOntoTheCustomerBalance(Object p1);
  String extraWhatDoYouWantToDoWithIt(Object p1);
  String get friday;
  String get giveTheChangeInCash;
  String has(Object p1);
  String get heldCartRestored;
  String get holdInvoice;
  String get invalidNumber;
  String get invoiceAmount;

  /// ليبل خانة المبلغ في شاشة الدفع.
  String get paymentAmount;

  /// نص مساعد تحت خانة المبلغ لما تكون فاضية.
  String get enterTheAmountToCompleteTheSale;
  String get invoiceCancelled;
  String get invoiceConfirmed;
  String get invoiceDetails;
  String get invoiceHeld;
  String get invoiceNumber;
  String invoiceNumberN(Object p1);
  String invoiceNumberNdate(Object p1, Object p2);
  String get invoiceSavedButTheReceiptCouldNotBeShown;
  String get invoiceTotal;
  String get itCannotBeEditedAfterConfirming;
  String get itCannotBeEditedInItsCurrentState;
  String get itMayHaveBeenDeletedOrYouDoNotHaveAccessToIt;
  String get itWillBeSentAutomaticallyWhenTheConnectionIsBack;
  String get item;
  String items(Object p1);
  String get items2;
  String last(Object p1);
  String get lastReceipt;
  String left(Object p1);
  String get leftOnTheCustomer;
  String leftOnTheCustomer2(Object p1);
  String lines(Object p1);
  String get monday;
  String get moreThanOneProductMatchesPickTheProductFromTheLi;
  String get net;
  String get newBalance;
  String get newBalanceInHisFavour;
  String get newCustomerBalance;

  /// رصيد العميل دلوقتي، مش ناتج من الفاتورة اللي على الشاشة.
  String get customerCurrentBalance;

  /// تحت رصيد العميل: الرقم شامل كل فواتيره.
  String get includesAllInvoices;

  /// المتبقي على الفاتورة نفسها (إجمالي − مدفوع − مرتجعات).
  String get remainingOnInvoice;

  /// المستحق على العميل بعد خصم الإشعارات الدائنة.
  String get netDue;

  /// رصيد دائن للعميل على الفاتورة (مرتجع/إشعار أكبر من المدفوع).
  String get customerCreditBalance;

  /// خصم اتحسب على البنود نفسها، مش على الفاتورة.
  String get lineItemsDiscount;
  String get newInvoice;
  String noBalanceDueFor(Object p1);
  String get noBranch;
  String get noCustomerMatchesThatSearch;
  String get noCustomersYet;
  String get noEarlierInvoices;
  String get noHeldCart;
  String get noLines;
  String get noMatchingProductFound;
  String get noPrintersFound;
  String get noProductMatchesThatSearch;
  String get noRefund;
  String get noResults;
  String noStockLeftFor(Object p1);
  String get notEnoughStockLowerTheQuantityOrRefreshTheStock;
  String get notEnoughStockTheInvoiceCannotGoThrough;
  String get notYetOffline;
  String get oneOfTheProductsIsNotAvailableRemoveItAndTryAgai;
  String get oneOfTheReferencesDoesNotExist;
  String get oneOfTheSelectedProductsIsNotAvailable;
  String get oneOfTheSelectedUnitsIsNotAvailable;
  String get oneOfTheUnitsIsNotAvailable;
  String only(Object p1);
  String onlyAvailable(Object p1, Object p2);
  String onlyAvailableAndYouAlreadyHaveInTheCart(
      Object p1, Object p2, Object p3);
  String onlyIsAvailable(Object p1);
  String onlyLeft(Object p1);
  String get options;
  String get other;
  String get out;
  String get outOfRange;
  String get outOfStock;
  String get overpaymentFromAnOfflineInvoice;
  String get overpaymentFromInvoice;
  String overpaymentFromInvoice2(Object p1);
  String get paid;
  String get paidInFull;
  String get pay;
  String pay2(Object p1);
  String get payment;
  String get paymentMethod;
  String get paymentMethods;
  String get paymentRecorded;
  String get pickAProductFromTheCategoriesOrSearchForIt;
  String get pointOfSale;
  String get previousBalance;

  /// «الرصيد السابق (له عندنا)» — لما الرصيد السابق يكون دائن للعميل.
  String get previousBalanceInHisFavour;
  String get price;
  String get print;
  String get printReceipt;
  String get printSettings;
  String get printTheInvoiceAfterTheSale;
  String get printTheLastCompletedReceipt;
  String get quantity;
  String get quantityRejected;
  String get recordCreditSale;
  String get refreshTheDataAgain;
  String get refreshing;
  String get refundingABalanceNeedsACustomer;
  String get removeCustomer;
  String get removeFromCart;

  /// خانة السعر مقفولة لصنف ملوش حدود سعر مسجّلة.
  String get priceLockedEditFromProduct;
  String get reprint;
  String get reprintReceipt;

  /// إعادة طباعة آخر فاتورة من شيت إجراءات نقطة البيع.
  String get receiptSentToPrinter;
  String get noSavedPrinterConnectOneFirst;
  String get theInvoiceHasNoLinesToPrint;
  String get couldNotPrintTheReceipt;

  /// تغيير وحدة سطر في السلة من السطر نفسه.
  String get couldNotChangeTheUnit;
  String get restoreCart;
  String restoreTheHeldCartItems(Object p1);
  String get resultsAppearHereAndTheCartStaysInThePanelNextTo;
  String get returnCancelled;
  String get returnRecorded;
  String returns(Object p1);
  String get reviewTheLinesOnTheCurrentInvoice;
  String get saleCompleted;
  String get saleCompletedAndPrinted;
  String get saleCompletedButPrintingFailed;
  String get saleCompletedWithoutPrinting;
  String get saleRecordedAndTheDataRefreshedFromTheServer;
  String get saleRecordedButSomeDataCouldNotBeRefreshedDoNotS;
  String get saleRecordedButTheDataCouldNotBeRefreshedDoNotSe;
  String get salesInvoice;
  String get saturday;
  String get saveTheCartAsideAndStartANewOne;
  String get savedButSomethingWentWrongWhilePrinting;
  String get savedOnThisDevice;
  String get savedOnThisDeviceAndPrinted;
  String get savedOnThisDeviceButPrintingFailed;
  String get savedOnThisDeviceWithoutPrinting;
  String get scanBarcode;
  String get searchAgain;
  String get searchByNameCodeOrScanTheBarcode;
  String get searchByNamePhoneOrCode;
  String get searchForAProduct;
  String get searchForAProductOrScanItsBarcodeToAddIt;
  String get searchForAProductOrScanTheBarcode;
  String get searchResults;
  String get selectACustomerFirst;
  String selectedCustomer(Object p1);
  String seller(Object p1);
  String get sendAnyItemBackToStock;
  String get share;
  String get shoppingCart;
  String get somethingUnexpectedWentWrongTryAgain;
  String get somethingWentWrongWhileLoadingTheProductList;
  String stillDue(Object p1);
  String get stock;
  String get subtotal;
  String get sunday;
  String get t58Mm;
  String get t80Mm;
  String get tax;
  String taxNumber(Object p1);
  String get text;
  String text2(Object p1, Object p2, Object p3, Object p4, Object p5, Object p6,
      Object p7);
  String get thankYouForShoppingWithUs;
  String get thatDidNotGoThrough;
  String get thatDidNotGoThroughTryAgain;
  String get theServerIsBehindTheAppTryAgain;
  String get thatInvoiceDoesNotExistOrWasDeleted;
  String get thatInvoiceNumberIsAlreadyUsed;
  String get thatPaymentIsNotValidCheckTheAmountAndTheMethod;
  String get thatQuantityIsNotAvailable;
  String get theAmountPaidIsMoreThanTheInvoiceTotal;
  String get theBranchIsNotAvailablePickItAgain;
  String get theCartIsEmpty;
  String get theCartIsEmptyAddAProductBeforePaying;
  String get theDiscountIsLargerThanTheInvoiceSubtotal;
  String theDiscountIsLargerThanTheTotal(Object p1);
  String theDiscountIsLargerThanTheTotal2(Object p1);
  String get theFullInvoiceAmountGoesOntoTheCustomerSBalance;
  String get theInvoiceDoesNotExist;
  String get theInvoiceDoesNotExist2;
  String get theInvoiceTotalHasToBeMoreThanZero;
  String get theInvoiceWillBeCancelledAndTheQuantitiesReturne;
  String get theInvoiceWillBeCancelledThisCannotBeUndone;
  String get theInvoiceWillBeConfirmedAndTheQuantitiesTakenOu;
  String get theInvoiceWillBeConfirmedAndTheQuantitiesTakenOu2;
  String get theOriginalInvoiceIsNotConfirmed;
  String get thePreviousBalanceCoversThisInvoiceNothingToPay;
  String get thePriceCannotBeNegative;
  String get thePriceIsOutOfTheAllowedRange;
  String get theQuantityHasToBeMoreThanZero;
  String get theQuantityIsMoreThanWhatIsAvailable;
  String get theQuantityMayNotBeEnoughOrThePriceIsOutOfTheAll;
  String get theReturnDoesNotExist;
  String get theReturnHasNoLines;
  String get theReturnWillBeCancelledAndTheQuantitiesPutBackI;
  String get theReturnWillBeCancelledAndTheQuantitiesPutBackI2;
  String get theReturnWillBeCancelledThisCannotBeUndone;
  String get theSaleCannotGoThroughTheAccountIsSuspendedOrIts;
  String get theSaleDidNotGoThroughTryAgain;

  /// البيعة ما اتسجلتش على الجهاز: مساحة التخزين اتملّت.
  String get theSaleWasNotSavedNoStorage;

  /// التطبيق لسه ما جهّزش بيانات الشركة على الجهاز.
  String get theAppNeedsOneOnlineOpen;
  String get theSelectedBranchIsNotAvailablePickItAgain;
  String get theSelectedCustomerIsNotAvailablePickThemAgain;
  String get theSessionExpiredOrYouDoNotHavePermission;
  String get theSessionExpiredOrYouDoNotHavePermissionSignInA;
  String get theSessionHasExpiredSignInAgain;
  String get theUnitsAreStillLoadingTryAgain;
  String get thisCannotBeDoneInTheCurrentState;
  String get thisCannotBeDoneToTheInvoiceInItsCurrentState;
  String get thursday;
  String get total;
  String get totalDue;
  String get totals;
  String get tryAgain;
  String get tuesday;
  String get typeTheProductNameOrCodeOrScanTheBarcode;
  String get unavailable;
  String get unit;
  String get unitPrice;
  String get unknown;
  String get unknown2;
  String get usbPrinter;
  String get useAnExternalBarcodeReaderOrTypeTheNumberIn;
  String get wednesday;
  String get whyAPreviousBalance;
  String get yesCancel;
  String youAlreadyHaveInTheCart(Object p1);
  String get zoomIn;
  String get zoomOut;
  // ---- end phase 1 catalog ----
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => AppLocalizations.availableLocales.any(
        (Locale available) => available.languageCode == locale.languageCode,
      );

  @override
  Future<AppLocalizations> load(Locale locale) =>
      SynchronousFuture<AppLocalizations>(_lookup(locale));

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations _lookup(Locale locale) => switch (locale.languageCode) {
      'ar' => const AppLocalizationsAr(),
      'en' => const AppLocalizationsEn(),
      _ => const AppLocalizationsAr(),
    };

/// The strings of the active locale, reachable from widgets and from services
/// (receipt and PDF builders) without threading a [BuildContext] through.
class L10n {
  const L10n._();

  static AppLocalizations current = const AppLocalizationsAr();
}
