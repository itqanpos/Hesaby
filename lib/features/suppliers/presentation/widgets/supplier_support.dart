// lib/features/suppliers/presentation/widgets/supplier_support.dart

import 'package:flutter/material.dart';
import '../../../../core/utils/validators.dart';
import '../../domain/repositories/supplier_repository.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../shared/utils/server_error_message.dart';

// ============================================================================
// Enums
// ============================================================================

enum SupplierAction { statement, recordPayment, edit, toggleActive, delete }

enum SupplierStatusFilter { all, active, inactive }

enum SupplierSortOption {
  nameAsc,
  nameDesc,
  newest,
  oldest,
  balanceDesc,
  balanceAsc,
}

// ============================================================================
// Localization helpers
// ============================================================================

void showSupplierError(BuildContext context, SupplierException error) {
  showAppError(context, supplierFailureMessage(error.type));
}

String supplierErrorMessage(Object error) {
  // رسالة السيرفر الحقيقية الأول (حد الباقة، قيود البيانات…)
  final String? server = serverMessageOf(error);
  if (server != null) return server;
  if (error is SupplierException) {
    return supplierFailureMessage(error.type);
  }
  return 'حدث خطأ غير متوقع. يرجى المحاولة مرة أخرى.';
}

String supplierFailureMessage(SupplierFailureType type) => switch (type) {
      SupplierFailureType.network =>
        'تعذّر الاتصال بالخادم. يرجى التحقق من اتصالك بالإنترنت.',
      SupplierFailureType.unauthorized =>
        'انتهت صلاحية الجلسة أو لا تملك صلاحية. يرجى تسجيل الدخول مجددًا.',
      SupplierFailureType.notFound =>
        'المورد المطلوب غير موجود أو تم حذفه.',
      SupplierFailureType.nameConflict =>
        'يوجد مورد آخر بنفس الاسم في هذه الشركة.',
      SupplierFailureType.codeConflict =>
        'يوجد مورد آخر بنفس الكود في هذه الشركة.',
      SupplierFailureType.phoneConflict =>
        'يوجد مورد آخر بنفس رقم الهاتف في هذه الشركة.',
      SupplierFailureType.inUse =>
        'لا يمكن حذف المورد لوجود سجلات مرتبطة به. يمكنك تعطيله بدلًا من ذلك.',
      SupplierFailureType.invalidResponse =>
        'تعذّر قراءة بيانات الموردين. يرجى المحاولة لاحقًا.',
      SupplierFailureType.unknown =>
        'تعذّر إتمام العملية. يرجى المحاولة مرة أخرى.',
    };

String supplierValidationMessage(ValidationError error) => switch (error) {
      ValidationError.required => 'هذا الحقل مطلوب',
      ValidationError.invalidEmail => 'صيغة البريد الإلكتروني غير صحيحة',
      ValidationError.invalidPhone => 'صيغة رقم الهاتف غير صحيحة',
      ValidationError.tooShort => 'القيمة قصيرة جدًا',
      ValidationError.tooLong => 'القيمة طويلة جدًا',
      ValidationError.invalidNumber => 'يجب إدخال رقم صحيح',
      ValidationError.mustBePositive => 'يجب أن تكون القيمة موجبة',
    };
