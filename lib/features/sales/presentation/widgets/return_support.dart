// lib/features/sales/presentation/widgets/return_support.dart

import '../../../../l10n/app_localizations.dart';
import '../../domain/repositories/sales_repository.dart';

/// رسالة عربية واحدة لكل أخطاء المرتجعات — مشتركة بين شاشة الفاتورة
/// وشاشة المرتجعات، عشان نفس الخطأ ما يطلعش بنصين.
String returnFailureMessage(ReturnFailureType type) {
  switch (type) {
    case ReturnFailureType.network:
      return L10n.current.couldNotReachTheServer;
    case ReturnFailureType.unauthorized:
      return L10n.current.theSessionExpiredOrYouDoNotHavePermission;
    case ReturnFailureType.notFound:
      return L10n.current.theReturnDoesNotExist;
    case ReturnFailureType.saleNotConfirmed:
      return L10n.current.theOriginalInvoiceIsNotConfirmed;
    case ReturnFailureType.emptyReturn:
      return L10n.current.theReturnHasNoLines;
    case ReturnFailureType.excessiveQuantity:
      return L10n.current.theQuantityIsMoreThanWhatIsAvailable;
    case ReturnFailureType.standaloneReturnRequiresCustomer:
      return 'اختر عميلًا للمرتجع المستقل.';
    case ReturnFailureType.refundExceedsCollected:
      return 'قيمة المرتجع أكبر من المدفوع على الفاتورة، ومفيش عميل يتقيّد على رصيده.';
    case ReturnFailureType.creditNoteRequiresCustomer:
      return L10n.current.refundingABalanceNeedsACustomer;
    case ReturnFailureType.invalidStatusTransition:
      return L10n.current.itCannotBeEditedInItsCurrentState;
    case ReturnFailureType.immutableConfirmedReturn:
      return L10n.current.aConfirmedReturnCannotBeEdited;
    case ReturnFailureType.referenceNotFound:
      return L10n.current.oneOfTheReferencesDoesNotExist;
    case ReturnFailureType.shiftRequired:
      return L10n.current.cashCannotBeRecordedWithoutAnOpenShiftOpenAShift;
    case ReturnFailureType.shiftPreviousDayOpen:
      return L10n.current.aShiftFromAnEarlierDayIsStillOpenCloseItFirstCou;
    case ReturnFailureType.invalidResponse:
      return L10n.current.couldNotReadTheData;
    case ReturnFailureType.unknown:
      return L10n.current.thatDidNotGoThrough;
  }
}
