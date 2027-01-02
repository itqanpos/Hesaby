// lib/features/purchases/presentation/widgets/purchase_support.dart

import 'package:flutter/material.dart';
import '../../domain/entities/purchase.dart';
import '../../domain/repositories/purchase_repository.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../shared/utils/server_error_message.dart';

// ============================================================================
// Localization helpers
// ============================================================================

/// بيستخدم [purchaseStatusLabel] من الـdomain — نفس الكلمة في كل الأماكن.
export '../../domain/purchase_status_labels.dart' show purchaseStatusLabel;

(Color background, Color foreground) purchaseStatusColors(
  ColorScheme scheme,
  String status,
) {
  switch (status) {
    case PurchaseStatus.draft:
      return (scheme.surfaceContainerHighest, scheme.onSurfaceVariant);
    case PurchaseStatus.confirmed:
      return (scheme.primaryContainer, scheme.onPrimaryContainer);
    case PurchaseStatus.cancelled:
      return (scheme.errorContainer, scheme.onErrorContainer);
    default:
      return (scheme.surfaceContainerHighest, scheme.onSurfaceVariant);
  }
}

String purchasePaymentMethodLabel(String method) {
  switch (method) {
    case 'cash':
      return 'نقدي';
    case 'card':
      return 'بطاقة';
    case 'bank_transfer':
      return 'تحويل بنكي';
    case 'instapay':
      return 'InstaPay';
    case 'credit':
      return 'آجل';
    default:
      return method;
  }
}

void showPurchaseError(BuildContext context, PurchaseException error) {
  showAppError(context, purchaseFailureMessage(error.type));
}

String purchaseErrorMessage(Object error) {
  // رسالة السيرفر الحقيقية الأول (حد الباقة، قيود البيانات…)
  final String? server = serverMessageOf(error);
  if (server != null) return server;
  if (error is PurchaseException) {
    return purchaseFailureMessage(error.type);
  }
  return 'حدث خطأ غير متوقع. يرجى المحاولة مرة أخرى.';
}

String purchaseFailureMessage(PurchaseFailureType type) => switch (type) {
      PurchaseFailureType.network =>
        'تعذّر الاتصال بالخادم. يرجى التحقق من اتصالك بالإنترنت.',
      PurchaseFailureType.unauthorized =>
        'انتهت صلاحية الجلسة أو لا تملك صلاحية. يرجى تسجيل الدخول مجددًا.',
      PurchaseFailureType.notFound =>
        'الفاتورة المطلوبة غير موجودة أو تم حذفها.',
      PurchaseFailureType.updateNotApplied =>
        'تعذّر تأكيد الفاتورة — لم يتغيّر أي صف في قاعدة البيانات. أعد المحاولة، ولو تكرر أبلغ الدعم.',
      PurchaseFailureType.invalidStatusTransition =>
        'لا يمكن إجراء هذه العملية على الفاتورة في حالتها الحالية.',
      PurchaseFailureType.emptyPurchase =>
        'لا يمكن تأكيد فاتورة بدون بنود.',
      PurchaseFailureType.invoiceNumberConflict =>
        'يوجد فاتورة أخرى بنفس الرقم في هذه الشركة.',
      PurchaseFailureType.supplierNotFound =>
        'المورد المختار غير متاح. يرجى إعادة اختياره.',
      PurchaseFailureType.branchNotFound =>
        'الفرع المختار غير متاح. يرجى إعادة اختياره.',
      PurchaseFailureType.productNotFound =>
        'أحد المنتجات المختارة غير متاح.',
      PurchaseFailureType.unitNotFound =>
        'إحدى الوحدات المختارة غير متاحة.',
      PurchaseFailureType.insufficientStock =>
        'لا يمكن عكس الفاتورة؛ بعض الكميات استُهلكت بالفعل.',
      PurchaseFailureType.shiftRequired =>
        'الدفع محتاج وردية مفتوحة. افتح وردية من شاشة الخزنة وأعد المحاولة — مفيش حاجة اتحفظت.',
      PurchaseFailureType.shiftPreviousDayOpen =>
        'فيه وردية مفتوحة من يوم سابق، والدفع لازم يتسجل على وردية النهاردة. '
            'اقفل الوردية القديمة بالمعدود والفرق وبعدين أعد المحاولة — مفيش حاجة اتحفظت.',
      PurchaseFailureType.paidAmountLocked =>
        'المبلغ المدفوع مقفول بعد تأكيد الفاتورة. سجّل دفعة مورد بدل ما تعدّل المبلغ.',
      PurchaseFailureType.paidAmountMismatch =>
        'الفاتورة عليها دفعة مورد مسجلة، والمبلغ المدفوع لازم يطابقها قبل التأكيد.',
      PurchaseFailureType.returnExceedsPurchased =>
        'الكمية المطلوب ترجيعها أكبر من المتبقي من الفاتورة بعد المرتجعات السابقة.',
      PurchaseFailureType.returnWithoutItems =>
        'حدّد كمية في بند واحد على الأقل قبل تسجيل المرتجع.',
      PurchaseFailureType.invalidRefundMethod =>
        'طريقة الاسترداد غير معروفة. اختر «خصم من مستحق المورد» أو استرداد نقدي/بطاقة.',
      PurchaseFailureType.noMainWarehouse =>
        'الفرع مالوش مخزن رئيسي، فمش ممكن ترجيع الكميات. راجع إعدادات المخازن.',
      PurchaseFailureType.noCashAccount =>
        'مفيش حساب كاش أو بطاقة افتراضي للشركة، فمش ممكن تسجيل الاسترداد. اضبط الحساب من الخزنة.',
      PurchaseFailureType.purchaseItemNotFound =>
        'بند الفاتورة المطلوب ترجيعه مش موجود. أعد تحميل الفاتورة وحاول تاني.',
      PurchaseFailureType.invalidResponse =>
        'تعذّر قراءة بيانات الفاتورة. يرجى المحاولة لاحقًا.',
      PurchaseFailureType.unknown =>
        'تعذّر إتمام العملية. يرجى المحاولة مرة أخرى.',
    };
