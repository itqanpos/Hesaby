// lib/features/purchases/presentation/providers/purchase_providers.dart

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/network/supabase_client_provider.dart';

import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../data/datasources/purchase_remote_datasource.dart';
import '../../data/repositories/purchase_repository_impl.dart';
import '../../../../core/invalidation/data_invalidation.dart';
import '../../domain/entities/purchase.dart';
import '../../domain/entities/purchase_item.dart';
import '../../domain/entities/purchase_return.dart';
import '../../domain/repositories/purchase_repository.dart';
import '../../../../core/utils/post_commit.dart';

final Provider<PurchaseRepository> purchaseRepositoryProvider =
    Provider<PurchaseRepository>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  return PurchaseRepositoryImpl(PurchaseRemoteDataSource(client));
});

class PurchasesNotifier extends AsyncNotifier<List<Purchase>> {
  @override
  Future<List<Purchase>> build() async {
    final String? companyId = ref.watch(
      companyContextProvider.select(
        (CompanyContextState state) => state.currentCompany?.id,
      ),
    );

    if (companyId == null) {
      return const <Purchase>[];
    }

    return ref.read(purchaseRepositoryProvider).listPurchases(companyId);
  }

  // ⬇️ إضافة paidAmount و paymentMethod
  Future<Purchase> createPurchase({
    required String branchId,
    required String supplierId,
    required DateTime purchaseDate,
    List<PurchaseItemDraft> items = const <PurchaseItemDraft>[],
    String? invoiceNumber,
    double discount = 0,
    double taxAmount = 0,
    double paidAmount = 0,
    String paymentMethod = 'cash',
    String? notes,
    String? warehouseId,
    String status = 'confirmed',
  }) async {
    final String companyId = _requireCurrentCompanyId();

    final Purchase created =
        await ref.read(purchaseRepositoryProvider).createPurchase(
              companyId: companyId,
              branchId: branchId,
              supplierId: supplierId,
              purchaseDate: purchaseDate,
              items: items,
              invoiceNumber: invoiceNumber,
              discount: discount,
              taxAmount: taxAmount,
              paidAmount: paidAmount,
              paymentMethod: paymentMethod,
              notes: notes,
              warehouseId: warehouseId,
              status: status,
            );

    // الفاتورة بتتحفظ "مؤكدة" من الدالة نفسها في معظم الحالات، وساعتها
    // الشاشة مش بتنادي confirmPurchase — فالحركات المخزنية والدرج
    // وراتب المورد كلهم بيتكتبوا من غير ما أي شاشة تتحدّث. الشاشات كانت
    // تفضل بأرقام قبل الشراء لحد ما التطبيق يتقفل ويتفتح.
    DataInvalidation.afterPurchaseFromNotifier(ref);
    await PostCommit.run('تحديث قايمة المشتريات', _reload);
    return created;
  }

  // ⬇️ إضافة paidAmount و paymentMethod
  Future<Purchase> updateDraft({
    required String purchaseId,
    required String branchId,
    required String supplierId,
    required DateTime purchaseDate,
    required List<PurchaseItemDraft> items,
    String? invoiceNumber,
    double discount = 0,
    double taxAmount = 0,
    double paidAmount = 0,
    String paymentMethod = 'cash',
    String? notes,
  }) async {
    final String companyId = _requireCurrentCompanyId();

    final Purchase updated =
        await ref.read(purchaseRepositoryProvider).updateDraft(
              purchaseId: purchaseId,
              companyId: companyId,
              branchId: branchId,
              supplierId: supplierId,
              purchaseDate: purchaseDate,
              items: items,
              invoiceNumber: invoiceNumber,
              discount: discount,
              taxAmount: taxAmount,
              paidAmount: paidAmount,
              paymentMethod: paymentMethod,
              notes: notes,
            );

    ref.invalidate(purchaseItemsProvider(purchaseId));
    await PostCommit.run('تحديث قايمة المشتريات', _reload);
    return updated;
  }

  /// يسجّل مرتجع شراء على فاتورة مؤكدة.
  ///
  /// الدالة في قاعدة البيانات بتعمل الهيدر والبنود وحركة المخزون السالبة
  /// وحركة الكاش لو الاسترداد نقدي، فكل اللي علينا بعدها إننا نحدّث اللي
  /// الشاشات شايفاه.
  Future<PurchaseReturn> createPurchaseReturn({
    required String purchaseId,
    required String branchId,
    required String supplierId,
    required DateTime returnDate,
    required List<PurchaseReturnDraft> items,
    required String refundMethod,
    String? notes,
  }) async {
    final String companyId = _requireCurrentCompanyId();

    final PurchaseReturn created =
        await ref.read(purchaseRepositoryProvider).createPurchaseReturn(
              companyId: companyId,
              branchId: branchId,
              supplierId: supplierId,
              purchaseId: purchaseId,
              returnDate: returnDate,
              items: items,
              refundMethod: refundMethod,
              notes: notes,
            );

    ref.invalidate(purchaseReturnsProvider(purchaseId));
    ref.invalidate(purchaseReturnedQuantitiesProvider(purchaseId));
    // المخزون ورصيد المورد والدرج كلهم اتحركوا مع المرتجع.
    DataInvalidation.afterPurchaseFromNotifier(ref);
    await PostCommit.run('تحديث مرتجعات الموردين', _reload);
    return created;
  }

  Future<Purchase> confirmPurchase(String purchaseId) async {
    final Purchase confirmed =
        await ref.read(purchaseRepositoryProvider).confirmPurchase(purchaseId);

    ref.invalidate(purchaseItemsProvider(purchaseId));
    // The supplier balance, the stock and the drawer all moved with this
    // confirmation; without this the screens keep the pre-confirm numbers.
    DataInvalidation.afterPurchaseFromNotifier(ref);
    await PostCommit.run('تحديث المشتريات والمخزون', _reload);
    return confirmed;
  }

  Future<Purchase> cancelPurchase(String purchaseId) async {
    final Purchase cancelled =
        await ref.read(purchaseRepositoryProvider).cancelPurchase(purchaseId);

    ref.invalidate(purchaseItemsProvider(purchaseId));
    DataInvalidation.afterPurchaseFromNotifier(ref);
    await PostCommit.run('تحديث المشتريات والمخزون', _reload);
    return cancelled;
  }

  /// حذف مسودة نهائيًا. المؤكدة مالهاش حذف — بتتلغي بس.
  Future<void> deleteDraft(String purchaseId) async {
    await ref.read(purchaseRepositoryProvider).deleteDraft(purchaseId);
    ref.invalidate(purchaseItemsProvider(purchaseId));
    DataInvalidation.afterPurchaseFromNotifier(ref);
    await PostCommit.run('تحديث قايمة المشتريات', _reload);
  }

  String _requireCurrentCompanyId() {
    final CompanyContextState context = ref.read(companyContextProvider);
    final String? companyId = context.currentCompany?.id;
    if (companyId == null) {
      throw const PurchaseException(
        type: PurchaseFailureType.unauthorized,
        cause: 'No company is currently selected.',
      );
    }
    return companyId;
  }

  Future<void> _reload() async {
    ref.invalidateSelf();
    // الأرقام المجمّعة (المدفوع/المرتجعات) بتتغير مع أي تعديل على فاتورة.
    ref.invalidate(purchaseMoneyMapsProvider);
    await future;
  }
}

final AsyncNotifierProvider<PurchasesNotifier, List<Purchase>>
    purchasesProvider =
    AsyncNotifierProvider<PurchasesNotifier, List<Purchase>>(
  PurchasesNotifier.new,
);

class PurchaseItemsNotifier
    extends FamilyAsyncNotifier<List<PurchaseItem>, String> {
  @override
  Future<List<PurchaseItem>> build(String purchaseId) async {
    if (purchaseId.isEmpty) {
      return const <PurchaseItem>[];
    }
    return ref.read(purchaseRepositoryProvider).listPurchaseItems(purchaseId);
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }
}

final purchaseItemsProvider = AsyncNotifierProvider.family<
    PurchaseItemsNotifier, List<PurchaseItem>, String>(
  PurchaseItemsNotifier.new,
);

/// مرتجعات الشراء المسجّلة على فاتورة معيّنة.
final FutureProviderFamily<List<PurchaseReturn>, String>
    purchaseReturnsProvider =
    FutureProvider.family<List<PurchaseReturn>, String>(
  (Ref ref, String purchaseId) async {
    final String? companyId = ref.watch(
      companyContextProvider.select(
        (CompanyContextState state) => state.currentCompany?.id,
      ),
    );
    if (companyId == null || purchaseId.isEmpty) {
      return const <PurchaseReturn>[];
    }
    return ref.read(purchaseRepositoryProvider).listPurchaseReturns(
          companyId: companyId,
          purchaseId: purchaseId,
        );
  },
);

/// الكمية المرتجعة فعليًا لكل بند فاتورة، مفتاحها `purchase_item_id`.
final FutureProviderFamily<Map<String, double>, String>
    purchaseReturnedQuantitiesProvider =
    FutureProvider.family<Map<String, double>, String>(
  (Ref ref, String purchaseId) async {
    if (purchaseId.isEmpty) {
      return const <String, double>{};
    }
    return ref
        .read(purchaseRepositoryProvider)
        .returnedQuantities(purchaseId);
  },
);

/// المدفوع والمرتجعات المؤكدة لكل فاتورة، مفتاحه `purchase_id`.
///
/// شاشة المشتريات كانت بتحسب «المدفوع» من `paid_amount` بس، وشاشة الموردين
/// من `supplier_payments` بس، فطلعت رقمين مختلفين لنفس الفواتير. الاتنين
/// بقوا بيقروا نفس الخريطة اللي بتتحسب بالدالة المشتركة في
/// `domain/purchase_paid_totals.dart`.
@immutable
class PurchaseMoneyMaps {
  const PurchaseMoneyMaps({required this.paid, required this.returns});

  /// المدفوع على كل فاتورة = `paid_amount` + الدفعات المسجلة.
  final Map<String, double> paid;

  /// مرتجعات الشراء المؤكدة على كل فاتورة.
  final Map<String, double> returns;

  static const PurchaseMoneyMaps empty = PurchaseMoneyMaps(
    paid: <String, double>{},
    returns: <String, double>{},
  );

  double paidFor(String purchaseId) => paid[purchaseId] ?? 0;

  double returnsFor(String purchaseId) => returns[purchaseId] ?? 0;
}

final FutureProvider<PurchaseMoneyMaps> purchaseMoneyMapsProvider =
    FutureProvider<PurchaseMoneyMaps>((Ref ref) async {
  final String? companyId = ref.watch(
    companyContextProvider.select(
      (CompanyContextState state) => state.currentCompany?.id,
    ),
  );
  if (companyId == null) return PurchaseMoneyMaps.empty;

  final PurchaseRepository repository = ref.watch(purchaseRepositoryProvider);
  final List<Map<String, double>> results =
      await Future.wait(<Future<Map<String, double>>>[
    repository.paidTotalsByPurchase(companyId),
    repository.confirmedReturnsByPurchase(companyId),
  ]);

  return PurchaseMoneyMaps(paid: results[0], returns: results[1]);
});
