import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/custody_repository.dart';
import '../domain/custody_dashboard.dart';
import '../domain/custody_ledger_entry.dart';

final custodyRepoProvider = Provider<CustodyRepository>((ref) {
  return CustodyRepository(Supabase.instance.client);
});

/// مدير: قائمة المندوبين مع أرصدتهم
final custodyRepsProvider = FutureProvider.autoDispose
    .family<List<CustodyRepSummary>, String>((ref, companyId) {
  return ref.watch(custodyRepoProvider).listReps(companyId);
});

/// مندوب: لوحته الخاصة (null إذا لم يكن مندوباً)
final ownCustodyDashboardProvider = FutureProvider.autoDispose
    .family<CustodyDashboard?, String>((ref, companyId) {
  return ref.watch(custodyRepoProvider).getOwnDashboard(companyId);
});

/// مدير: سجل حركات مندوب معيّن
typedef RepLedgerArgs = ({String companyId, String repId});

final custodyRepLedgerProvider = FutureProvider.autoDispose
    .family<List<CustodyLedgerEntry>, RepLedgerArgs>((ref, args) {
  return ref.watch(custodyRepoProvider).getRepLedger(
        companyId: args.companyId,
        repId: args.repId,
      );
});

/// ترجمة أخطاء PostgreSQL إلى رسائل عربية
String translateCustodyError(Object error) {
  final msg = error.toString();
  if (msg.contains('Insufficient source treasury balance')) {
    return 'رصيد الخزينة غير كافٍ لإتمام العملية';
  }
  if (msg.contains('Insufficient rep treasury balance')) {
    return 'رصيد عهدة المندوب غير كافٍ للإرجاع';
  }
  if (msg.contains('Permission denied')) {
    return 'ليس لديك صلاحية لهذه العملية';
  }
  if (msg.contains('no custody treasury')) {
    return 'المندوب غير مجهّز بعهدة — فعّل العهدة أولاً';
  }
  if (msg.contains('No active cash_account')) {
    return 'لا توجد خزينة رئيسية نشطة لهذه الشركة';
  }
  if (msg.contains('Amount must be positive')) {
    return 'المبلغ يجب أن يكون أكبر من صفر';
  }
  if (msg.contains('Invalid direction')) {
    return 'اتجاه العملية غير صالح';
  }
  if (msg.contains('has no custody treasury')) {
    return 'المندوب غير مجهّز — اضغط «تفعيل العهدة» أولاً';
  }
  return 'حدث خطأ غير متوقع: $msg';
}
