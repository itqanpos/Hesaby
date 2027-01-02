// lib/l10n/app_localizations_en.dart
import 'package:flutter/widgets.dart';

import 'app_localizations.dart';

/// English strings.
class AppLocalizationsEn extends AppLocalizations {
  const AppLocalizationsEn();

  @override
  TextDirection get direction => TextDirection.ltr;

  @override
  String get appName => 'Hesabi';

  @override
  String get appTagline =>
      'An all-in-one platform for POS, inventory, sales and accounting';

  @override
  String get homeTitle => 'Welcome to Hesabi';

  @override
  String get homeSubtitle =>
      'This is the Phase 0 foundation build, used to verify that the project '
      'infrastructure works correctly.';

  @override
  String get homePhaseLabel => 'Phase 0 — Foundation';

  @override
  String get homeFoundationStatusTitle => 'Foundation status';

  @override
  String get homeStatusFlutter => 'Flutter framework';

  @override
  String get homeStatusRouting => 'Routing';

  @override
  String get homeStatusTheme => 'Theme';

  @override
  String get homeStatusLocalization => 'Localization';

  @override
  String get homeStatusResponsive => 'Responsive layout';

  @override
  String get homeStatusSupabase => 'Supabase connection';

  @override
  String get homeStatusReady => 'Ready';

  @override
  String get homeStatusPending => 'Not configured';

  @override
  String get homeEnvironmentLabel => 'Environment';

  @override
  String get homeEnvironmentDevelopment => 'Development';

  @override
  String get homeEnvironmentStaging => 'Staging';

  @override
  String get homeEnvironmentProduction => 'Production';

  @override
  String get errorTitle => 'Something went wrong';

  @override
  String get errorRouteNotFound => 'The requested page could not be found.';

  @override
  String get actionGoHome => 'Back to home';
  // ---- POS, invoices and printing (phase 1 catalog) ----
  @override
  String get aConfirmedReturnCannotBeEdited =>
      'A confirmed return cannot be edited.';
  @override
  String get aCreditSaleNeedsASavedCustomer =>
      'A credit sale needs a saved customer.';

  @override
  String get creditSaleDisabled =>
      'Credit sales are turned off in the company settings.';
  @override
  String get aPartialPaymentNeedsASavedCustomer =>
      'A partial payment needs a saved customer.';
  @override
  String get aSaleNeedsAtLeastOneLine => 'A sale needs at least one line.';
  @override
  String get aShiftFromAnEarlierDayIsStillOpenCloseItFirstCou =>
      'A shift from an earlier day is still open. Close it first (count and difference).';
  @override
  String get thisInvoiceHasNoPaymentsRecordedEnterThePaymentsFirst =>
      'This invoice has no recorded payments. Enter the payments first.';
  @override
  String get enterPayments => 'Enter payments';
  @override
  String get actions => 'Actions';
  @override
  String get addAPaymentMethod => 'Add a payment method';
  @override
  String get addAtLeastOnePaymentMethod => 'Add at least one payment method.';
  @override
  String get addToCart => 'Add to cart';
  @override
  String get addToTheCustomerBalance => 'Add to the customer balance';
  @override
  String get all => 'All';
  @override
  String get allowedRange => 'Allowed range: ';
  @override
  String allowedRange2(Object p1) => 'Allowed range: $p1';
  @override
  String get am => 'AM';
  @override
  String get anInvoiceNeedsAtLeastOneLineToBeConfirmed =>
      'An invoice needs at least one line to be confirmed.';
  @override
  String get andAnyBalanceAppliedToTheCustomerWillBeReversed =>
      'and any balance applied to the customer will be reversed.';
  @override
  String get anotherInvoiceInThisCompanyAlreadyHasThatNumber =>
      'Another invoice in this company already has that number.';
  @override
  String available(Object p1) => '$p1 available';
  @override
  String available2(Object p1) => 'Available: $p1';
  @override
  String available3(Object p1) => '$p1 available';
  @override
  String get back => 'Back';
  @override
  String get back2 => 'Back';
  @override
  String get balance => 'Balance';
  @override
  String get balanceFiguresWereNotSavedForThisInvoice =>
      'Balance figures were not saved for this invoice';
  @override
  String get bankTransfer => 'Bank transfer';
  @override
  String barcodeIsNotInTheCatalog(Object p1) =>
      'Barcode $p1 is not in the catalog.';
  @override
  String get bluetoothPrinter => 'Bluetooth printer';
  @override
  String get cameraScanningIsNotSupportedOnThisDevice =>
      'Camera scanning is not supported on this device. ';
  @override
  String get cameraScanningIsNotSupportedOnThisDeviceUseAnExt =>
      'Camera scanning is not supported on this device. Use an external barcode reader or type the number in.';
  @override
  String get cancel => 'Cancel';
  @override
  String get cancelInvoice => 'Cancel invoice';
  @override
  String get cancelReturn => 'Cancel return';
  @override
  String get cancelTheCurrentInvoiceAndRemoveEveryLine =>
      'Cancel the current invoice and remove every line?';
  @override
  String get cancelled => 'Cancelled';
  @override
  String get cancelled2 => 'Cancelled';
  @override
  String get card => 'Card';
  @override
  String get cart => 'Cart';
  @override
  String get cash => 'Cash';
  @override
  String get cashCannotBeRecordedWithoutAnOpenShiftOpenAShift =>
      'Cash cannot be recorded without an open shift. Open a shift and continue.';
  @override
  String get posSellingFrom => 'Selling from';
  @override
  String get posChooseWarehouse => 'Warehouse you are selling from';
  @override
  String get posWarehouseDefault => 'Branch default';

  @override
  String get cashCustomer => 'Cash customer';
  @override
  String get cashier => 'Cashier';
  @override
  String get change => 'Change';
  @override
  String get changeBranch => 'Change branch';
  @override
  String changeForTheCustomer(Object p1) => 'Change for the customer: $p1';
  @override
  String get changeForTheCustomer2 => 'Change for the customer';
  @override
  String get checkThatBluetoothIsOnAndThePrinterIsPaired =>
      'Check that Bluetooth is on and the printer is paired.';
  @override
  String get checkThatThePrinterIsConnectedByUsbAndInstalledO =>
      'Check that the printer is connected by USB and installed on the system.';
  @override
  String get chooseACustomer => 'Choose a customer';
  @override
  String get chooseAPrinter => 'Choose a printer';
  @override
  String get chooseTheBranch => 'Choose the branch';
  @override
  String get chooseTheBranchBeforeAddingProducts =>
      'Choose the branch before adding products.';
  @override
  String get clearSearch => 'Clear search';
  @override
  String get close => 'Close';
  @override
  String get collectFromCustomer => 'Collect from customer';
  @override
  String commercialRegister(Object p1) => 'Commercial register: $p1';
  @override
  String get completeSale => 'Complete sale';
  @override
  String get completeSaleAndPrint => 'Complete sale and print';
  @override
  String get confirm => 'Confirm';
  @override
  String get confirmInvoice => 'Confirm invoice';
  @override
  String get confirmed => 'Confirmed';
  @override
  String get confirmed2 => 'Confirmed';
  @override
  String couldNotAdd(Object p1) => 'Could not add $p1. ';
  @override
  String couldNotAddTheQuantityMayNotBeEnoughOrThePriceIs(Object p1) =>
      'Could not add $p1. The quantity may not be enough, or the price is out of the allowed range.';
  @override
  String couldNotAddToTheCart(Object p1) => 'Could not add $p1 to the cart.';
  @override
  String get couldNotCancelTheReturnTryAgain =>
      'Could not cancel the return. Try again.';
  @override
  String get couldNotLoadTheCustomersTryAgain =>
      'Could not load the customers. Try again.';
  @override
  String get couldNotLoadTheInvoice => 'Could not load the invoice';
  @override
  String get couldNotLoadThePreview => 'Could not load the preview.';
  @override
  String get couldNotLoadTheProducts => 'Could not load the products';
  @override
  String get couldNotLoadTheStock => 'Could not load the stock';
  @override
  String get couldNotPrepareTheInvoiceForPrinting =>
      'Could not prepare the invoice for printing.';
  @override
  String get couldNotReachTheServer => 'Could not reach the server.';
  @override
  String get couldNotReachTheServerCheckYourInternetConnectio =>
      'Could not reach the server. Check your internet connection.';
  @override
  String get couldNotReadTheData => 'Could not read the data.';
  @override
  String get couldNotReadTheDataTryAgain =>
      'Could not read the data. Try again.';
  @override
  String get couldNotReadTheInvoiceDataTryAgainLater =>
      'Could not read the invoice data. Try again later.';
  @override
  String get couldNotSearchForPrintersCheckThatBluetoothIsOnO =>
      'Could not search for printers. Check that Bluetooth is on or the USB cable is connected.';
  @override
  String get couldNotShareTheInvoice => 'Could not share the invoice.';
  @override
  String get couldNotShareTheReceipt => 'Could not share the receipt.';
  @override
  String get couldNotWorkOutTheDefaultUnitForThisProduct =>
      'Could not work out the default unit for this product.';
  @override
  String get createAReturn => 'Create a return';
  @override
  String get createAReturnInvoice => 'Create a return invoice';
  @override
  String get credit => 'Credit';
  @override
  String currentBalance(Object p1) => 'Current balance: $p1';
  @override
  String get currentInvoice => 'Current invoice';
  @override
  String get currentInvoiceLines => 'Current invoice lines';
  @override
  String currentPaperSize(Object p1) => 'Current paper size: $p1';
  @override
  String get customer => 'Customer';
  @override
  String get customer2 => 'Customer';
  @override
  String get customerAddress => 'Customer address';
  @override
  String get customerPhone => 'Customer phone';
  @override
  String date(Object p1) => 'Date: $p1';
  @override
  String get date2 => 'Date';
  @override
  String get delete => 'Delete';
  @override
  String get deletedProduct => 'Deleted product';
  @override
  String get directPrintingIsNotSupportedInAWebBrowser =>
      'Direct printing is not supported in a web browser.';
  @override
  String get discount => 'Discount';
  @override
  String get draft => 'Draft';
  @override
  String get due => 'Due';
  @override
  String get edit => 'Edit';
  @override
  String get enterAValidPrice => 'Enter a valid price.';
  @override
  String get enterAnAmountAboveZeroOnOneOfThePayments =>
      'Enter an amount above zero on one of the payments.';
  @override
  String extraGoesOntoTheCustomerBalance(Object p1) =>
      'Extra goes onto the customer balance: $p1';
  @override
  String extraWhatDoYouWantToDoWithIt(Object p1) =>
      'Extra $p1 — what do you want to do with it?';
  @override
  String get friday => 'Friday';
  @override
  String get giveTheChangeInCash => 'Give the change in cash';
  @override
  String has(Object p1) => '$p1 has ';
  @override
  String get heldCartRestored => 'Held cart restored.';
  @override
  String get holdInvoice => 'Hold invoice';
  @override
  String get invalidNumber => 'Invalid number';
  @override
  String get invoiceAmount => 'Invoice amount';

  @override
  String get paymentAmount => 'Amount';

  @override
  String get enterTheAmountToCompleteTheSale =>
      'Enter the amount to complete the sale';
  @override
  String get invoiceCancelled => 'Invoice cancelled';
  @override
  String get invoiceConfirmed => 'Invoice confirmed';
  @override
  String get invoiceDetails => 'Invoice details';
  @override
  String get invoiceHeld => 'Invoice held.';
  @override
  String get invoiceNumber => 'Invoice number';
  @override
  String invoiceNumberN(Object p1) => 'Invoice number: $p1\n';
  @override
  String invoiceNumberNdate(Object p1, Object p2) =>
      'Invoice number: $p1\nDate: $p2';
  @override
  String get invoiceSavedButTheReceiptCouldNotBeShown =>
      'Invoice saved, but the receipt could not be shown.';
  @override
  String get invoiceTotal => 'Invoice total';
  @override
  String get itCannotBeEditedAfterConfirming =>
      'It cannot be edited after confirming.';
  @override
  String get itCannotBeEditedInItsCurrentState =>
      'It cannot be edited in its current state.';
  @override
  String get itMayHaveBeenDeletedOrYouDoNotHaveAccessToIt =>
      'It may have been deleted, or you do not have access to it.';
  @override
  String get itWillBeSentAutomaticallyWhenTheConnectionIsBack =>
      'It will be sent automatically when the connection is back';
  @override
  String get item => 'Item';
  @override
  String items(Object p1) => 'Items: $p1';
  @override
  String get items2 => 'Items';
  @override
  String last(Object p1) => 'Last $p1';
  @override
  String get lastReceipt => 'Last receipt';
  @override
  String left(Object p1) => '$p1 left';
  @override
  String get leftOnTheCustomer => 'Left on the customer';
  @override
  String leftOnTheCustomer2(Object p1) => 'Left on the customer: $p1';
  @override
  String lines(Object p1) => 'Lines ($p1)';
  @override
  String get monday => 'Monday';
  @override
  String get moreThanOneProductMatchesPickTheProductFromTheLi =>
      'More than one product matches. Pick the product from the list.';
  @override
  String get net => 'Net';
  @override
  String get newBalance => 'Current balance';
  @override
  String get newBalanceInHisFavour => 'Current balance (in his favour)';
  @override
  String get newCustomerBalance => 'Current balance';
  @override
  String get customerCurrentBalance => 'Current customer balance';
  @override
  String get includesAllInvoices =>
      'Across all their invoices, not just this one';
  @override
  String get remainingOnInvoice => 'Remaining on this invoice';
  @override
  String get netDue => 'Net due';
  @override
  String get customerCreditBalance => 'Credit balance for the customer';
  @override
  String get lineItemsDiscount => 'Discount on items';
  @override
  String get newInvoice => 'New invoice';
  @override
  String noBalanceDueFor(Object p1) => 'No balance due for $p1';
  @override
  String get noBranch => 'No branch';
  @override
  String get noCustomerMatchesThatSearch => 'No customer matches that search.';
  @override
  String get noCustomersYet => 'No customers yet.';
  @override
  String get noEarlierInvoices => 'No earlier invoices.';
  @override
  String get noHeldCart => 'No held cart.';
  @override
  String get noLines => 'No lines.';
  @override
  String get noMatchingProductFound => 'No matching product found.';
  @override
  String get noPrintersFound => 'No printers found.';
  @override
  String get noProductMatchesThatSearch => 'No product matches that search.';
  @override
  String get noRefund => 'No refund';
  @override
  String get noResults => 'No results';
  @override
  String noStockLeftFor(Object p1) => 'No stock left for $p1.';
  @override
  String get notEnoughStockLowerTheQuantityOrRefreshTheStock =>
      'Not enough stock. Lower the quantity or refresh the stock.';
  @override
  String get notEnoughStockTheInvoiceCannotGoThrough =>
      'Not enough stock. The invoice cannot go through.';
  @override
  String get notYetOffline => 'Not yet, offline';
  @override
  String get oneOfTheProductsIsNotAvailableRemoveItAndTryAgai =>
      'One of the products is not available. Remove it and try again.';
  @override
  String get oneOfTheReferencesDoesNotExist =>
      'One of the references does not exist.';
  @override
  String get oneOfTheSelectedProductsIsNotAvailable =>
      'One of the selected products is not available.';
  @override
  String get oneOfTheSelectedUnitsIsNotAvailable =>
      'One of the selected units is not available.';
  @override
  String get oneOfTheUnitsIsNotAvailable =>
      'One of the units is not available.';
  @override
  String only(Object p1) => 'only $p1.';
  @override
  String onlyAvailable(Object p1, Object p2) => '$p1: only $p2 available.';
  @override
  String onlyAvailableAndYouAlreadyHaveInTheCart(
          Object p1, Object p2, Object p3) =>
      '$p1: only $p2 available, and you already have $p3 in the cart.';
  @override
  String onlyIsAvailable(Object p1) => 'Only $p1 is available.';
  @override
  String onlyLeft(Object p1) => 'only $p1 left. ';
  @override
  String get options => 'Options';
  @override
  String get other => 'Other';
  @override
  String get out => 'Out';
  @override
  String get outOfRange => 'Out of range';
  @override
  String get outOfStock => 'Out of stock';
  @override
  String get overpaymentFromAnOfflineInvoice =>
      'Overpayment from an offline invoice';
  @override
  String get overpaymentFromInvoice => 'Overpayment from invoice ';
  @override
  String overpaymentFromInvoice2(Object p1) => 'Overpayment from invoice $p1';
  @override
  String get paid => 'Paid';
  @override
  String get paidInFull => 'Paid in full';
  @override
  String get pay => 'Pay';
  @override
  String pay2(Object p1) => 'Pay $p1';
  @override
  String get payment => 'Payment';
  @override
  String get paymentMethod => 'Payment method';
  @override
  String get paymentMethods => 'Payment methods';
  @override
  String get paymentRecorded => 'Payment recorded.';
  @override
  String get pickAProductFromTheCategoriesOrSearchForIt =>
      'Pick a product from the categories or search for it';
  @override
  String get pointOfSale => 'Point of sale';
  @override
  String get previousBalance => 'Previous balance';

  @override
  String get previousBalanceInHisFavour => 'Previous balance (in his favour)';
  @override
  String get price => 'Price';
  @override
  String get print => 'Print';
  @override
  String get printReceipt => 'Print receipt';
  @override
  String get printSettings => 'Print settings';
  @override
  String get printTheInvoiceAfterTheSale => 'Print the receipt after payment';
  @override
  String get printTheLastCompletedReceipt => 'Print the last completed receipt';
  @override
  String get quantity => 'Quantity';
  @override
  String get quantityRejected => 'Quantity rejected';
  @override
  String get recordCreditSale => 'Record credit sale';
  @override
  String get refreshTheDataAgain => 'Refresh the data again';
  @override
  String get refreshing => 'Refreshing…';
  @override
  String get refundingABalanceNeedsACustomer =>
      'Refunding a balance needs a customer.';
  @override
  String get removeCustomer => 'Remove customer';
  @override
  String get removeFromCart => 'Remove from cart';

  @override
  String get priceLockedEditFromProduct =>
      'Price is locked for this item. Edit it from the product screen.';
  @override
  String get reprint => 'Reprint';
  @override
  String get reprintReceipt => 'Reprint receipt';

  @override
  String get receiptSentToPrinter => 'Receipt sent to the printer.';

  @override
  String get noSavedPrinterConnectOneFirst =>
      'No printer is saved on this device. Connect one from print settings.';

  @override
  String get theInvoiceHasNoLinesToPrint =>
      'This invoice has no lines to print.';

  @override
  String get couldNotPrintTheReceipt => 'Could not print the receipt.';

  @override
  String get couldNotChangeTheUnit =>
      'Could not change the unit - the product is already in the cart with that unit, or the quantity is above what is available.';
  @override
  String get restoreCart => 'Restore cart';
  @override
  String restoreTheHeldCartItems(Object p1) =>
      'Restore the held cart ($p1 items).';
  @override
  String get resultsAppearHereAndTheCartStaysInThePanelNextTo =>
      'Results appear here, and the cart stays in the panel next to it.';
  @override
  String get returnCancelled => 'Return cancelled.';
  @override
  String get returnRecorded => 'Return recorded.';
  @override
  String returns(Object p1) => 'Returns ($p1)';
  @override
  String get reviewTheLinesOnTheCurrentInvoice =>
      'Review the lines on the current invoice';
  @override
  String get saleCompleted => 'Sale completed';
  @override
  String get saleCompletedAndPrinted => 'Sale completed and printed.';
  @override
  String get saleCompletedButPrintingFailed =>
      'Sale completed, but printing failed.';
  @override
  String get saleCompletedWithoutPrinting => 'Sale completed without printing.';
  @override
  String get saleRecordedAndTheDataRefreshedFromTheServer =>
      'Sale recorded and the data refreshed from the server.';
  @override
  String get saleRecordedButSomeDataCouldNotBeRefreshedDoNotS =>
      'Sale recorded, but some data could not be refreshed. Do not sell again, just refresh.';
  @override
  String get saleRecordedButTheDataCouldNotBeRefreshedDoNotSe =>
      'Sale recorded, but the data could not be refreshed. Do not sell again, just refresh.';
  @override
  String get salesInvoice => 'Sales invoice';
  @override
  String get saturday => 'Saturday';
  @override
  String get saveTheCartAsideAndStartANewOne =>
      'Save the cart aside and start a new one.';
  @override
  String get savedButSomethingWentWrongWhilePrinting =>
      'Saved, but something went wrong while printing.';
  @override
  String get savedOnThisDevice => 'Saved on this device';
  @override
  String get savedOnThisDeviceAndPrinted => 'Saved on this device and printed.';
  @override
  String get savedOnThisDeviceButPrintingFailed =>
      'Saved on this device, but printing failed.';
  @override
  String get savedOnThisDeviceWithoutPrinting =>
      'Saved on this device without printing.';
  @override
  String get scanBarcode => 'Scan barcode';
  @override
  String get searchAgain => 'Search again';
  @override
  String get searchByNameCodeOrScanTheBarcode =>
      'Search by name, code, or scan the barcode';
  @override
  String get searchByNamePhoneOrCode => 'Search by name, phone or code...';
  @override
  String get searchForAProduct => 'Search for a product';
  @override
  String get searchForAProductOrScanItsBarcodeToAddIt =>
      'Search for a product or scan its barcode to add it.';
  @override
  String get searchForAProductOrScanTheBarcode =>
      'Search for a product or scan the barcode';
  @override
  String get searchResults => 'Search results';
  @override
  String get selectACustomerFirst => 'Select a customer first';
  @override
  String selectedCustomer(Object p1) => 'Selected customer: $p1';
  @override
  String seller(Object p1) => 'Seller: $p1';
  @override
  String get sendAnyItemBackToStock => 'Send any item back to stock';
  @override
  String get share => 'Share';
  @override
  String get shoppingCart => 'Shopping cart';
  @override
  String get somethingUnexpectedWentWrongTryAgain =>
      'Something unexpected went wrong. Try again.';
  @override
  String get somethingWentWrongWhileLoadingTheProductList =>
      'Something went wrong while loading the product list.';
  @override
  String stillDue(Object p1) => 'Still due: $p1';
  @override
  String get stock => 'Stock…';
  @override
  String get subtotal => 'Subtotal';
  @override
  String get sunday => 'Sunday';
  @override
  String get t58Mm => '58 mm';
  @override
  String get t80Mm => '80 mm';
  @override
  String get tax => 'Tax';
  @override
  String taxNumber(Object p1) => 'Tax number: $p1';
  @override
  String get text => '#';
  @override
  String text2(Object p1, Object p2, Object p3, Object p4, Object p5, Object p6,
          Object p7) =>
      '$p1, $p2/$p3/$p4 — $p5:$p6 $p7';
  @override
  String get thankYouForShoppingWithUs => 'Thank you for shopping with us';
  @override
  String get thatDidNotGoThrough => 'That did not go through.';
  @override
  String get thatDidNotGoThroughTryAgain =>
      'That did not go through. Try again.';
  @override
  String get theServerIsBehindTheAppTryAgain =>
      'Could not save the change, try again. If it keeps failing, contact the administrator.';
  @override
  String get thatInvoiceDoesNotExistOrWasDeleted =>
      'That invoice does not exist or was deleted.';
  @override
  String get thatInvoiceNumberIsAlreadyUsed =>
      'That invoice number is already used.';
  @override
  String get thatPaymentIsNotValidCheckTheAmountAndTheMethod =>
      'That payment is not valid. Check the amount and the method.';
  @override
  String get thatQuantityIsNotAvailable => 'That quantity is not available.';
  @override
  String get theAmountPaidIsMoreThanTheInvoiceTotal =>
      'The amount paid is more than the invoice total.';
  @override
  String get theBranchIsNotAvailablePickItAgain =>
      'The branch is not available. Pick it again.';
  @override
  String get theCartIsEmpty => 'The cart is empty';
  @override
  String get theCartIsEmptyAddAProductBeforePaying =>
      'The cart is empty. Add a product before paying.';
  @override
  String get theDiscountIsLargerThanTheInvoiceSubtotal =>
      'The discount is larger than the invoice subtotal.';
  @override
  String theDiscountIsLargerThanTheTotal(Object p1) =>
      'The discount is larger than the total ($p1).';
  @override
  String theDiscountIsLargerThanTheTotal2(Object p1) =>
      'The discount is larger than the total ($p1).';
  @override
  String get theFullInvoiceAmountGoesOntoTheCustomerSBalance =>
      'The full invoice amount goes onto the customer\'s balance.';
  @override
  String get theInvoiceDoesNotExist => 'The invoice does not exist.';
  @override
  String get theInvoiceDoesNotExist2 => 'The invoice does not exist';
  @override
  String get theInvoiceTotalHasToBeMoreThanZero =>
      'The invoice total has to be more than zero.';
  @override
  String get theInvoiceWillBeCancelledAndTheQuantitiesReturne =>
      'The invoice will be cancelled and the quantities returned to stock.';
  @override
  String get theInvoiceWillBeCancelledThisCannotBeUndone =>
      'The invoice will be cancelled. This cannot be undone.';
  @override
  String get theInvoiceWillBeConfirmedAndTheQuantitiesTakenOu =>
      'The invoice will be confirmed and the quantities taken out of stock. ';
  @override
  String get theInvoiceWillBeConfirmedAndTheQuantitiesTakenOu2 =>
      'The invoice will be confirmed and the quantities taken out of stock. It cannot be edited after confirming.';
  @override
  String get theOriginalInvoiceIsNotConfirmed =>
      'The original invoice is not confirmed.';
  @override
  String get thePreviousBalanceCoversThisInvoiceNothingToPay =>
      'The previous balance covers this invoice, nothing to pay';
  @override
  String get thePriceCannotBeNegative => 'The price cannot be negative.';
  @override
  String get thePriceIsOutOfTheAllowedRange =>
      'The price is out of the allowed range.';
  @override
  String get theQuantityHasToBeMoreThanZero =>
      'The quantity has to be more than zero.';
  @override
  String get theQuantityIsMoreThanWhatIsAvailable =>
      'The quantity is more than what is available.';
  @override
  String get theQuantityMayNotBeEnoughOrThePriceIsOutOfTheAll =>
      'The quantity may not be enough, or the price is out of the allowed range.';
  @override
  String get theReturnDoesNotExist => 'The return does not exist.';
  @override
  String get theReturnHasNoLines => 'The return has no lines.';
  @override
  String get theReturnWillBeCancelledAndTheQuantitiesPutBackI =>
      'The return will be cancelled and the quantities put back into stock, ';
  @override
  String get theReturnWillBeCancelledAndTheQuantitiesPutBackI2 =>
      'The return will be cancelled and the quantities put back into stock, and any balance applied to the customer will be reversed.';
  @override
  String get theReturnWillBeCancelledThisCannotBeUndone =>
      'The return will be cancelled. This cannot be undone.';
  @override
  String get theSaleCannotGoThroughTheAccountIsSuspendedOrIts =>
      'The sale cannot go through. The account is suspended or its subscription has ended.';
  @override
  String get theSaleDidNotGoThroughTryAgain =>
      'The sale did not go through. Try again.';

  String get theAppNeedsOneOnlineOpen =>
      'This device has no saved company data yet. Open the app once with '
      'internet, then offline selling will work.';

  String get theSaleWasNotSavedNoStorage =>
      'Device storage is full and the sale was NOT saved. Free some space '
      'and record the sale again.';
  @override
  String get theSelectedBranchIsNotAvailablePickItAgain =>
      'The selected branch is not available. Pick it again.';
  @override
  String get theSelectedCustomerIsNotAvailablePickThemAgain =>
      'The selected customer is not available. Pick them again.';
  @override
  String get theSessionExpiredOrYouDoNotHavePermission =>
      'The session expired or you do not have permission.';
  @override
  String get theSessionExpiredOrYouDoNotHavePermissionSignInA =>
      'The session expired or you do not have permission. Sign in again.';
  @override
  String get theSessionHasExpiredSignInAgain =>
      'The session has expired. Sign in again.';
  @override
  String get theUnitsAreStillLoadingTryAgain =>
      'The units are still loading. Try again.';
  @override
  String get thisCannotBeDoneInTheCurrentState =>
      'This cannot be done in the current state.';
  @override
  String get thisCannotBeDoneToTheInvoiceInItsCurrentState =>
      'This cannot be done to the invoice in its current state.';
  @override
  String get thursday => 'Thursday';
  @override
  String get total => 'Total';
  @override
  String get totalDue => 'Total due';
  @override
  String get totals => 'Totals';
  @override
  String get tryAgain => 'Try again';
  @override
  String get tuesday => 'Tuesday';
  @override
  String get typeTheProductNameOrCodeOrScanTheBarcode =>
      'Type the product name or code, or scan the barcode.';
  @override
  String get unavailable => 'Unavailable';
  @override
  String get unit => 'Unit';
  @override
  String get unitPrice => 'Unit price';
  @override
  String get unknown => 'Unknown';
  @override
  String get unknown2 => 'Unknown';
  @override
  String get usbPrinter => 'USB printer';
  @override
  String get useAnExternalBarcodeReaderOrTypeTheNumberIn =>
      'Use an external barcode reader or type the number in.';
  @override
  String get wednesday => 'Wednesday';
  @override
  String get whyAPreviousBalance => 'Why a previous balance';
  @override
  String get yesCancel => 'Yes, cancel';
  @override
  String youAlreadyHaveInTheCart(Object p1) =>
      'You already have $p1 in the cart.';
  @override
  String get zoomIn => 'Zoom in';
  @override
  String get zoomOut => 'Zoom out';
  // ---- end phase 1 catalog ----
}
