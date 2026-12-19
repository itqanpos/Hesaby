// lib/features/product_import/data/contact_import_executor.dart

import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../sales/domain/entities/customer_adjustment.dart';
import '../../sales/domain/repositories/sales_repository.dart';
import '../../suppliers/domain/repositories/supplier_repository.dart';
import '../domain/entities/contact_import.dart';
import '../domain/entities/import_plan.dart';
import '../domain/services/contact_match_source.dart';
import 'import_error_text.dart';

/// كتابة خطة العملاء/الموردين على القاعدة بعد تأكيد المستخدم.
abstract interface class ContactImportExecutor {
  Future<ContactImportResult> execute({
    required String companyId,
    required ContactImportKind kind,
    required ContactImportPlan plan,
    required String fileName,
    /// هل العضو الحالي معاه `customers.manage`؟ سياسة الإدخال على
    /// `customer_balance_adjustments` بتشترطها، فمن غيرها الصف بيتكتب
    /// والرصيد بيتخطى بتحذير واضح بدل ما الفشل يتبلع.
    bool canWriteBalances = true,
    void Function(int done, int total)? onProgress,
  });
}

/// التنفيذ على Supabase: السجل الأول، وبعده رصيده الافتتاحي (للعملاء).
class SupabaseContactImportExecutor implements ContactImportExecutor {
  SupabaseContactImportExecutor({
    required CustomerRepository customers,
    required SupplierRepository suppliers,
    required ContactBalanceWriter balances,
  })  : _customers = customers,
        _suppliers = suppliers,
        _balances = balances;

  final CustomerRepository _customers;
  final SupplierRepository _suppliers;
  final ContactBalanceWriter _balances;

  /// لازم يكون الكود الإنجليزي: على الجدول قيد
  /// `customer_balance_adjustments_reason_valid` بيقبل
  /// (opening_balance, correction, discount, penalty, other) بس — النص
  /// العربي كان بيترفض بـ23514 والاستيراد يقول «الرصيد ما اتسجلش».
  /// العرض على الشاشة بيفضل «رصيد افتتاحي» عن طريق `_reasonLabel`.
  static const String _balanceReason = AdjustmentReason.openingBalance;

  @override
  Future<ContactImportResult> execute({
    required String companyId,
    required ContactImportKind kind,
    required ContactImportPlan plan,
    required String fileName,
    bool canWriteBalances = true,
    void Function(int done, int total)? onProgress,
  }) async {
    final List<ContactImportRow> writable =
        plan.rows.where((ContactImportRow row) => row.isWritable).toList();
    final List<ImportFailure> failures = <ImportFailure>[];
    final String stamp = 'استيراد من $fileName';
    int added = 0;
    int updated = 0;
    int balances = 0;
    int balancesSkipped = 0;

    for (int index = 0; index < writable.length; index++) {
      final ContactImportRow row = writable[index];
      try {
        String contactId;
        if (row.status == ImportRowStatus.update) {
          final String? id = row.existingId;
          if (id == null) {
            throw const ImportException('السجل الموجود مش معروف.');
          }
          contactId = id;
          updated++;
        } else {
          contactId = kind == ContactImportKind.customer
              ? (await _customers.createCustomer(
                  companyId: companyId,
                  name: row.name,
                  phone: row.phone.isEmpty ? null : row.phone,
                  notes: stamp,
                ))
                  .id
              : (await _suppliers.createSupplier(
                  companyId: companyId,
                  name: row.name,
                  phone: row.phone.isEmpty ? null : row.phone,
                  notes: stamp,
                ))
                  .id;
          added++;
        }

        if (kind == ContactImportKind.customer && row.balanceToWrite != 0) {
          if (!canWriteBalances) {
            // مفيش صلاحية أرصدة: السجل نفسه بيتحفظ، والرصيد بيتخطى ويتقال.
            balancesSkipped++;
            onProgress?.call(index + 1, writable.length);
            continue;
          }
          try {
            await _balances.addCustomerBalance(
              companyId: companyId,
              customerId: contactId,
              amount: row.balanceToWrite,
              reason: _balanceReason,
              notes: stamp,
            );
            balances++;
          } catch (error) {
            failures.add(ImportFailure(
              rowNumber: row.rowNumber,
              message: 'السجل اتكتب بس الرصيد ما اتسجلش: ${_short(error)}',
            ));
          }
        }
      } catch (error) {
        // سقف الباقة: وقوف فوري برسالة السيرفر بدل تكرار نفس الفشل.
        final PlanLimitError? limit = PlanLimitError.from(_causeOf(error));
        if (limit != null) {
          throw ImportException(limit.message);
        }
        failures.add(ImportFailure(
          rowNumber: row.rowNumber,
          message: 'مش قادر أحفظ الصف: ${_short(error)}',
        ));
      }
      onProgress?.call(index + 1, writable.length);
    }

    return ContactImportResult(
      added: added,
      updated: updated,
      balances: balances,
      balancesSkipped: balancesSkipped,
      failures: failures,
    );
  }

  Object? _causeOf(Object error) {
    if (error is CustomerException) return error.cause;
    if (error is SupplierException) return error.cause;
    return error;
  }

  String _codeOf(Object? cause) {
    if (cause is PostgrestException) {
      final String? code = cause.code;
      return code == null ? '' : ' ($code)';
    }
    return '';
  }

  String _short(Object error) {
    if (error is ImportException) return error.message;
    // تسوية الرصيد بترمي PostgrestException خام (مش CustomerException)،
    // وكانت بتطلع «خطأ غير متوقع» من غير أي تفصيل.
    if (error is PostgrestException) {
      if (error.code == '42501') return 'مش مسموح بإضافة تسوية رصيد';
      return 'خطأ من السيرفر (${error.code ?? '?'})';
    }
    if (error is CustomerException) {
      return switch (error.type) {
        CustomerFailureType.nameConflict => 'الاسم موجود عند عميل تاني',
        CustomerFailureType.phoneConflict => 'التليفون مستخدم عند عميل تاني',
        CustomerFailureType.unauthorized => 'مالكش صلاحية تضيف عميل',
        CustomerFailureType.network => 'الشبكة قطعت',
        _ => 'خطأ من السيرفر${_codeOf(error.cause)}',
      };
    }
    if (error is SupplierException) {
      return switch (error.type) {
        SupplierFailureType.nameConflict => 'الاسم موجود عند مورد تاني',
        SupplierFailureType.phoneConflict => 'التليفون مستخدم عند مورد تاني',
        SupplierFailureType.unauthorized => 'مالكش صلاحية تضيف مورد',
        SupplierFailureType.network => 'الشبكة قطعت',
        _ => 'خطأ من السيرفر',
      };
    }
    return 'خطأ غير متوقع';
  }
}
