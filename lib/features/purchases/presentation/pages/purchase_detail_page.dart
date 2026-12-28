// lib/features/purchases/presentation/pages/purchase_detail_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/router.dart';
import '../../../../core/money/money.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/pull_to_refresh.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/domain/entities/unit.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../../products/presentation/providers/unit_providers.dart';
import '../../../settings/presentation/providers/company_settings_providers.dart';
import '../../../suppliers/domain/entities/supplier.dart';
import '../../../suppliers/presentation/providers/supplier_providers.dart';
import '../../domain/entities/purchase.dart';
import '../../domain/entities/purchase_item.dart';
import '../../domain/entities/purchase_return.dart';
import '../../domain/entities/purchase_receipt.dart';
import '../../domain/entities/supplier_payment.dart';
import '../../domain/repositories/purchase_repository.dart';
import '../providers/purchase_providers.dart';
import '../providers/supplier_payment_providers.dart';
import '../widgets/purchase_detail_cards.dart';
import '../widgets/purchase_payments_card.dart';
import '../widgets/purchase_support.dart';
import 'purchase_detail_desktop_layout.dart';

import '../dialogs/purchase_print_dialog.dart';
import '../dialogs/supplier_payment_dialog.dart';
import '../../../../shared/layouts/page_action.dart';
import '../../domain/purchase_paid_totals.dart';
import '../purchase_cancel_message.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../../shared/widgets/app_feedback.dart';

/// Read-only view of a single purchase order, with actions to edit,
/// confirm, cancel, record payments, and print the receipt.
class PurchaseDetailPage extends ConsumerStatefulWidget {
  const PurchaseDetailPage({super.key});

  @override
  ConsumerState<PurchaseDetailPage> createState() =>
      _PurchaseDetailPageState();
}

class _PurchaseDetailPageState extends ConsumerState<PurchaseDetailPage> {
  bool _isActing = false;

  @override
  Widget build(BuildContext context) {
    final GoRouterState state = GoRouterState.of(context);
    final String? id = state.pathParameters['id'];

    if (id == null || id.isEmpty) {
      return AppShell(
        appBar: AppBar(
          title: const Text('تفاصيل الفاتورة'),
        ),
        body: const AppEmptyView(
          icon: Icons.receipt_long_outlined,
          title: 'فاتورة غير معروفة',
          message: 'لم يتم تحديد رقم الفاتورة.',
        ),
      );
    }

    final AsyncValue<List<Purchase>> purchasesAsync =
        ref.watch(purchasesProvider);
    final AsyncValue<List<PurchaseItem>> itemsAsync =
        ref.watch(purchaseItemsProvider(id));
    final AsyncValue<List<SupplierPayment>> paymentsAsync =
        ref.watch(supplierPaymentsForPurchaseProvider(id));
    final AsyncValue<List<Supplier>> suppliersAsync =
        ref.watch(suppliersProvider);
    final AsyncValue<List<Product>> productsAsync =
        ref.watch(productsProvider);
    final AsyncValue<List<Unit>> unitsAsync = ref.watch(unitsProvider);
    // المدفوع والمرتجعات من نفس المصدر اللي قايمة المشتريات بتقرا منه، عشان
    // «المتبقي» يطلع نفس الرقم في الشاشتين.
    final AsyncValue<PurchaseMoneyMaps> moneyMapsAsync =
        ref.watch(purchaseMoneyMapsProvider);

    final bool anyLoading = purchasesAsync.isLoading ||
        itemsAsync.isLoading ||
        paymentsAsync.isLoading ||
        suppliersAsync.isLoading ||
        productsAsync.isLoading ||
        unitsAsync.isLoading ||
        moneyMapsAsync.isLoading;

    final Object? firstError = purchasesAsync.error ??
        itemsAsync.error ??
        paymentsAsync.error ??
        suppliersAsync.error ??
        productsAsync.error ??
        unitsAsync.error;

    final bool desktop = isDeskLayout(context);

    // نفس الحساب اللي جوه الـbody، مرفوع فوق عشان قائمة ⋮ تقدر تستخدمه.
    final Purchase? actionPurchase = _findPurchase(
      ref.watch(purchasesProvider).value ?? const <Purchase>[],
      id,
    );
    String actionSupplierName = '';
    if (actionPurchase != null) {
      for (final Supplier s in suppliersAsync.value ?? const <Supplier>[]) {
        if (s.id == actionPurchase.supplierId) {
          actionSupplierName = s.name;
          break;
        }
      }
    }
    final PurchaseMoneyMaps actionMaps =
        moneyMapsAsync.value ?? PurchaseMoneyMaps.empty;
    final double actionRemaining = actionPurchase == null
        ? 0
        : remainingFromPaidTotals(
            total: actionPurchase.total,
            paidTotal: actionMaps.paidFor(actionPurchase.id),
            returns: actionMaps.returnsFor(actionPurchase.id),
          );

    return AppShell(
      hideAppBar: desktop,
      constrainContentWidth: !desktop,
      backgroundColor: desktop ? Theme.of(context).scaffoldBackgroundColor : null,
      appBar: AppBar(
        title: const Text('تفاصيل الفاتورة'),
      ),
      // «طباعة» بقت بند جوه ⋮ — الهيدر: رجوع + إشعارات + ⋮ بس.
      //
      // «تسجيل دفعة» و«مرتجع شراء» كانوا تحت الطي في آخر صفحة طويلة،
      // والمستخدم مش المفروض يدوّر عليهم. الاتنين في القائمة كمان، بنفس
      // الشروط اللي تحت (المؤكدة بس للدفع والمرتجع).
      pageActions: <PageAction>[
        PageAction(
          icon: Icons.print_outlined,
          label: 'طباعة',
          isEnabled: !(anyLoading || _isActing),
          onSelected: () => _print(context),
        ),
        // المسودة بس: حذف نهائي. المؤكدة بتتلغي (وكمياتها ترجع للمخزون)
        // مش بتتحذف — عشان كده البند ده مش بيظهر غير للمسودة.
        if (actionPurchase != null && actionPurchase.isDraft)
          PageAction(
            icon: Icons.delete_outline,
            label: 'حذف المسودة',
            isDestructive: true,
            isEnabled: !(anyLoading || _isActing),
            onSelected: () => _deleteDraft(context, actionPurchase),
          ),
        // «تسجيل دفعة» و«مرتجع شراء» كانوا تحت الطي في آخر صفحة طويلة،
        // والمستخدم مش المفروض يدوّر عليهم. الاتنين في القائمة كمان.
        if (actionPurchase != null && actionPurchase.isConfirmed) ...<PageAction>[
          PageAction(
            icon: Icons.payments_outlined,
            label: 'تسجيل دفعة',
            isEnabled: !(anyLoading || _isActing),
            onSelected: () => _recordPayment(
              context,
              purchase: actionPurchase,
              supplierName: actionSupplierName,
              remaining: actionRemaining,
            ),
          ),
          PageAction(
            icon: Icons.keyboard_return_outlined,
            label: 'مرتجع شراء',
            isEnabled: !(anyLoading || _isActing),
            onSelected: () => _openReturn(context, actionPurchase),
          ),
        ],
      ],
      body: PullToRefresh(
        onRefresh: () async {
          ref.invalidate(purchasesProvider);
          ref.invalidate(purchaseItemsProvider(id));
          ref.invalidate(supplierPaymentsForPurchaseProvider(id));
        },
        child: Builder(
        builder: (BuildContext context) {
          if (anyLoading) {
            return const AppLoader();
          }

          if (firstError != null) {
            return AppErrorView(
              title: 'تعذّر تحميل الفاتورة',
              message: purchaseErrorMessage(firstError),
              retryLabel: 'إعادة المحاولة',
              onRetry: () {
                ref.invalidate(purchasesProvider);
                ref.invalidate(purchaseItemsProvider(id));
                ref.invalidate(supplierPaymentsForPurchaseProvider(id));
                ref.invalidate(suppliersProvider);
                ref.invalidate(productsProvider);
                ref.invalidate(unitsProvider);
                ref.invalidate(purchaseMoneyMapsProvider);
              },
            );
          }

          final List<Purchase> purchases =
              purchasesAsync.value ?? const <Purchase>[];
          final List<PurchaseItem> items =
              itemsAsync.value ?? const <PurchaseItem>[];
          final List<SupplierPayment> payments =
              paymentsAsync.value ?? const <SupplierPayment>[];
          final List<Supplier> suppliers =
              suppliersAsync.value ?? const <Supplier>[];
          final List<Product> products =
              productsAsync.value ?? const <Product>[];
          final List<Unit> units = unitsAsync.value ?? const <Unit>[];

          final Purchase? purchase = _findPurchase(purchases, id);
          if (purchase == null) {
            return AppErrorView(
              title: 'الفاتورة غير موجودة',
              message:
                  'ربما تم حذفها أو لا تملك صلاحية الوصول إليها.',
              retryLabel: 'إعادة المحاولة',
              onRetry: () => ref.invalidate(purchasesProvider),
            );
          }

          final String supplierName =
              _resolveSupplierName(suppliers, purchase.supplierId);
          final Map<String, String> productNames = <String, String>{
            for (final Product product in products)
              product.id: product.name,
          };
          final Map<String, String> unitNames = <String, String>{
            for (final Unit unit in units) unit.id: unit.name,
          };

          // المدفوع والمتبقي من الحساب المشترك في
          // `domain/purchase_paid_totals.dart` — نفس اللي قايمة المشتريات
          // وكشف المورد بيستخدموه. قبل كده الشاشة كانت بتحسب
          // «الإجمالي − المدفوع» بس، وتقصّ الناتج عند صفر، فكانت بتتجاهل
          // مرتجعات الشراء وتقول 0.00 بينما القايمة تقول -21.00.
          final PurchaseMoneyMaps? moneyMaps = moneyMapsAsync.valueOrNull;
          final double manualPaymentsSum = Money.sum(
            payments
                .where((SupplierPayment p) =>
                    !isInitialSupplierPaymentNote(p.notes))
                .map((SupplierPayment p) => p.amount),
          ).toDouble();
          final double totalPaid = moneyMaps?.paidFor(purchase.id) ??
              paidTotalForPurchase(
                paidAmount: purchase.paidAmount,
                payments: manualPaymentsSum,
              );
          final double returnsTotal =
              moneyMaps?.returnsFor(purchase.id) ?? 0;
          final double remaining = remainingFromPaidTotals(
            total: purchase.total,
            paidTotal: totalPaid,
            returns: returnsTotal,
          );

          // فصل الدفعات اليدوية لعرضها بشكل منفصل تحت الدفعة الأولية
          final List<SupplierPayment> manualPayments = payments
              .where((p) => p.notes != 'دفعة عند الإنشاء')
              .toList();

          if (desktop) {
            return PurchaseDetailDesktopLayout(
              purchase: purchase,
              supplierName: supplierName,
              items: items,
              productNames: productNames,
              unitNames: unitNames,
              manualPayments: manualPayments,
              totalPaid: totalPaid,
              remaining: remaining,
              returns: returnsTotal,
              isBusy: _isActing,
              onBack: () => context.pop(),
              onPrint: () => _print(context),
              onEdit: () => _openEdit(context, purchase),
              onConfirm: () => _confirm(context, purchase),
              onCancel: () => _cancel(context, purchase),
              onAddPayment: () => _recordPayment(
                context,
                purchase: purchase,
                supplierName: supplierName,
                remaining: remaining,
              ),
              onReturn: () => _openReturn(context, purchase),
              onDeleteDraft: () => _deleteDraft(context, purchase),
            );
          }

          final List<PurchaseReturn> returns =
              ref.watch(purchaseReturnsProvider(id)).valueOrNull ??
                  const <PurchaseReturn>[];

          return SingleChildScrollView(physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: AppSpacing.s24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // كارت واحد متصل زي فاتورة المبيعات: بيانات الفاتورة + البنود
                // + الإجماليات، والفصل بينهم بخط رفيع بدل جبايات كروت.
                _PurchaseInvoiceCard(
                  children: <Widget>[
                    PurchaseHeaderCard(
                      embedded: true,
                      purchase: purchase,
                      supplierName: supplierName,
                    ),
                    PurchaseItemsCard(
                      embedded: true,
                      items: items,
                      productNames: productNames,
                      unitNames: unitNames,
                    ),
                    PurchaseTotalsCard(
                      embedded: true,
                      purchase: purchase,
                      paidTotal: totalPaid,
                      remaining: remaining,
                      returns: returnsTotal,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.s12),
                // الأزرار تحت الكارت على طول، والباقي (تعديل/إلغاء/حذف
                // مسودة/طباعة) في قائمة ⋮ فوق.
                _PrimaryActionsRow(
                  purchase: purchase,
                  isBusy: _isActing,
                  onConfirm: () => _confirm(context, purchase),
                  onEdit: () => _openEdit(context, purchase),
                  onAddPayment: () => _recordPayment(
                    context,
                    purchase: purchase,
                    supplierName: supplierName,
                    remaining: remaining,
                  ),
                  onReturn: () => _openReturn(context, purchase),
                ),
                const SizedBox(height: AppSpacing.s12),
                // سجل الدفعات بس — الأرقام بقت في صندوق الإجماليات فوق.
                PurchasePaymentsCard(
                  showTotals: false,
                  supplierName: supplierName,
                  purchaseTotal: purchase.total,
                  initialPaidAmount: purchase.paidAmount,
                  initialPaymentMethod: purchase.paymentMethod,
                  payments: manualPayments, // نمرر الدفعات اليدوية فقط
                  totalPaid: totalPaid,
                  remaining: remaining,
                  returns: returnsTotal,
                  canPay: !purchase.isCancelled,
                  onAddPayment: () => _recordPayment(
                    context,
                    purchase: purchase,
                    supplierName: supplierName,
                    remaining: remaining,
                  ),
                ),
                const SizedBox(height: AppSpacing.s12),
                PurchaseReturnsCard(returns: returns),
              ],
            ),
          );
        },
      ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------------

  void _openEdit(BuildContext context, Purchase purchase) {
    context.goNamed(
      AppRouter.purchaseEditName,
      pathParameters: <String, String>{'id': purchase.id},
    );
  }

  void _openReturn(BuildContext context, Purchase purchase) {
    context.goNamed(
      AppRouter.purchaseReturnName,
      pathParameters: <String, String>{'id': purchase.id},
    );
  }

  Future<void> _print(BuildContext context) async {
    final GoRouterState state = GoRouterState.of(context);
    final String? id = state.pathParameters['id'];
    if (id == null || id.isEmpty) {
      return;
    }

    final Purchase? purchase = _findPurchase(
      ref.read(purchasesProvider).value ?? const <Purchase>[],
      id,
    );
    if (purchase == null) {
      return;
    }

    final Supplier? supplier = _findSupplier(
      ref.read(suppliersProvider).value ?? const <Supplier>[],
      purchase.supplierId,
    );

    final List<PurchaseItem> items =
        ref.read(purchaseItemsProvider(id)).value ??
            const <PurchaseItem>[];
    final List<Product> products =
        ref.read(productsProvider).value ?? const <Product>[];
    final List<Unit> units =
        ref.read(unitsProvider).value ?? const <Unit>[];

    final Map<String, String> productNames = <String, String>{
      for (final Product p in products) p.id: p.name,
    };
    final Map<String, String> unitNames = <String, String>{
      for (final Unit u in units) u.id: u.name,
    };

    final CompanyContextState contextState =
        ref.read(companyContextProvider);
    final String companyName =
        contextState.currentCompany?.name ?? '—';
    final String branchName =
        contextState.currentBranch?.name ?? '—';
    final String footer = ref.read(receiptFooterProvider);

    final PurchaseReceipt receipt = PurchaseReceipt(
      purchaseId: purchase.id,
      invoiceNumber: purchase.invoiceNumber,
      purchaseDate: purchase.purchaseDate,
      companyName: companyName,
      branchName: branchName,
      supplierName: supplier?.name ?? 'مورد محذوف',
      supplierPhone: supplier?.phone,
      supplierEmail: supplier?.email,
      supplierAddress: supplier?.address,
      lines: <PurchaseReceiptLine>[
        for (final PurchaseItem item in items)
          PurchaseReceiptLine(
            productName:
                productNames[item.productId] ?? 'منتج محذوف',
            unitName: unitNames[item.unitId] ?? 'وحدة',
            quantity: item.quantity,
            unitCost: item.unitCost,
            lineTotal: item.lineTotal,
          ),
      ],
      subtotal: purchase.subtotal,
      discount: purchase.discount,
      taxAmount: purchase.taxAmount,
      total: purchase.total,
      status: purchase.status,
      notes: purchase.notes,
      footer: footer,
      // نفس أرقام الشاشة على الورق: الخصم والضريبة والمدفوع والمرتجعات
      // والمتبقي كانت ناقصة من الطباعة.
      paidTotal: _printPaidTotal(purchase, id),
      returnsAmount: ref.read(purchaseMoneyMapsProvider).valueOrNull
              ?.returnsFor(purchase.id) ??
          0,
    );

    if (!context.mounted) {
      return;
    }
    await showPurchasePrintDialog(context: context, receipt: receipt);
  }

  /// المدفوع اللي هيطبع على الورق — من نفس خريطة المدفوعات المشتركة، ولو
  /// لسه ما وصلتش بنحسبها من الفاتورة والدفعات المحمّلة.
  double _printPaidTotal(Purchase purchase, String purchaseId) {
    final PurchaseMoneyMaps? maps =
        ref.read(purchaseMoneyMapsProvider).valueOrNull;
    if (maps != null && maps.paid.containsKey(purchaseId)) {
      return maps.paidFor(purchaseId);
    }
    final List<SupplierPayment> payments =
        ref.read(supplierPaymentsForPurchaseProvider(purchaseId)).value ??
            const <SupplierPayment>[];
    final double manual = Money.sum(
      payments
          .where((SupplierPayment p) =>
              !isInitialSupplierPaymentNote(p.notes))
          .map((SupplierPayment p) => p.amount),
    ).toDouble();
    return paidTotalForPurchase(
      paidAmount: purchase.paidAmount,
      payments: manual,
    );
  }

  Future<void> _recordPayment(
    BuildContext context, {
    required Purchase purchase,
    required String supplierName,
    required double remaining,
  }) async {
    final bool? saved = await showSupplierPaymentDialog(
      context: context,
      supplierId: purchase.supplierId,
      supplierName: supplierName,
      purchaseId: purchase.id,
      purchaseLabel: purchase.invoiceNumber,
      suggestedAmount: remaining > 0 ? remaining : null,
    );
    if (saved == true && context.mounted) {
      ref.invalidate(supplierPaymentsForPurchaseProvider(purchase.id));
    }
  }

  /// حذف مسودة نهائيًا. المؤكدة مالهاش حذف — بتتلغي وكمياتها تترجع.
  Future<void> _deleteDraft(BuildContext context, Purchase purchase) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('حذف المسودة'),
        content: const Text(
          'المسودة هتتحذف نهائيًا ومش هتظهر في القائمة تاني. '
          'ده مش إلغاء فاتورة — مفيش كميات ولا حركات مخزون مرتبطة بيها.',
        ),
        actions: <Widget>[
          AppButton(
            label: 'رجوع',
            variant: AppButtonVariant.text,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          AppButton(
            label: 'حذف',
            variant: AppButtonVariant.danger,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) {
      return;
    }

    setState(() => _isActing = true);
    try {
      await ref.read(purchasesProvider.notifier).deleteDraft(purchase.id);
    } on PurchaseException catch (error) {
      if (!context.mounted) {
        return;
      }
      showPurchaseError(context, error);
      return;
    } on Object {
      if (!context.mounted) {
        return;
      }
      showPurchaseError(
        context,
        const PurchaseException(type: PurchaseFailureType.unknown),
      );
      return;
    } finally {
      if (mounted) {
        setState(() => _isActing = false);
      }
    }
    // المسودة اتحذفت: الرسالة والرجوع بعد الـtry.
    if (!context.mounted) return;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    // الصفحة دي بتعرض مسودة مش موجودة بعد الحذف، فالرجوع للقائمة أنضف.
    context.pop();
    showAppMessageWith(messenger, scheme, 'المسودة اتحذفت');
  }

  Future<void> _confirm(BuildContext context, Purchase purchase) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('تأكيد الفاتورة'),
        content: const Text(
          'سيتم تأكيد الفاتورة وإضافة الكميات إلى المخزون. '
          'لا يمكن التعديل بعد التأكيد.',
        ),
        actions: <Widget>[
          AppButton(
            label: 'رجوع',
            variant: AppButtonVariant.text,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          AppButton(
            label: 'تأكيد',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) {
      return;
    }

    setState(() => _isActing = true);
    try {
      await ref
          .read(purchasesProvider.notifier)
          .confirmPurchase(purchase.id);
    } on PurchaseException catch (error) {
      if (!context.mounted) {
        return;
      }
      showPurchaseError(context, error);
      return;
    } on Object {
      if (!context.mounted) {
        return;
      }
      showPurchaseError(
        context,
        const PurchaseException(type: PurchaseFailureType.unknown),
      );
      return;
    } finally {
      if (mounted) {
        setState(() => _isActing = false);
      }
    }
    // الفاتورة اتأكدت: الرسالة بره الـtry.
    if (!context.mounted) return;
    showAppMessage(context, 'تم تأكيد الفاتورة');
  }

  Future<void> _cancel(BuildContext context, Purchase purchase) async {
    final bool wasConfirmed = purchase.isConfirmed;

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('إلغاء الفاتورة'),
        content: Text(purchaseCancelMessage(confirmed: wasConfirmed)),
        actions: <Widget>[
          AppButton(
            label: 'رجوع',
            variant: AppButtonVariant.text,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          AppButton(
            label: 'إلغاء الفاتورة',
            variant: AppButtonVariant.danger,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) {
      return;
    }

    setState(() => _isActing = true);
    try {
      await ref
          .read(purchasesProvider.notifier)
          .cancelPurchase(purchase.id);
    } on PurchaseException catch (error) {
      if (!context.mounted) {
        return;
      }
      showPurchaseError(context, error);
      return;
    } on Object {
      if (!context.mounted) {
        return;
      }
      showPurchaseError(
        context,
        const PurchaseException(type: PurchaseFailureType.unknown),
      );
      return;
    } finally {
      if (mounted) {
        setState(() => _isActing = false);
      }
    }
    // الفاتورة اتلغت: الرسالة بره الـtry.
    if (!context.mounted) return;
    showAppMessage(context, 'تم إلغاء الفاتورة');
  }

  // ---------------------------------------------------------------------------
  // Lookup helpers
  // ---------------------------------------------------------------------------

  static Purchase? _findPurchase(List<Purchase> purchases, String id) {
    for (final Purchase purchase in purchases) {
      if (purchase.id == id) {
        return purchase;
      }
    }
    return null;
  }

  static Supplier? _findSupplier(
    List<Supplier> suppliers,
    String supplierId,
  ) {
    for (final Supplier supplier in suppliers) {
      if (supplier.id == supplierId) {
        return supplier;
      }
    }
    return null;
  }

  static String _resolveSupplierName(
    List<Supplier> suppliers,
    String supplierId,
  ) {
    for (final Supplier supplier in suppliers) {
      if (supplier.id == supplierId) {
        return supplier.name;
      }
    }
    return 'مورد محذوف';
  }
}


// Actions section
// -----------------------------------------------------------------------------

class PurchaseActionsSection extends StatelessWidget {
  const PurchaseActionsSection({
    required this.purchase,
    required this.isBusy,
    required this.onEdit,
    required this.onConfirm,
    required this.onCancel,
    this.onReturn,
    this.onDeleteDraft,
  });

  final Purchase purchase;
  final bool isBusy;
  final VoidCallback onEdit;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;

  /// تسجيل مرتجع شراء على الفاتورة. متاح للفواتير المؤكدة فقط.
  final VoidCallback? onReturn;

  /// حذف المسودة نهائيًا. متاح للمسودة فقط.
  final VoidCallback? onDeleteDraft;

  @override
  Widget build(BuildContext context) {
    final List<Widget> buttons = <Widget>[];

    if (purchase.canEdit) {
      buttons.add(
        Expanded(
          child: AppButton(
            label: 'تعديل',
            icon: Icons.edit_outlined,
            variant: AppButtonVariant.secondary,
            onPressed: isBusy ? null : onEdit,
          ),
        ),
      );
    }

    if (purchase.isConfirmed && onReturn != null) {
      if (buttons.isNotEmpty) {
        buttons.add(const SizedBox(width: AppSpacing.s12));
      }
      buttons.add(
        Expanded(
          child: AppButton(
            label: 'مرتجع شراء',
            icon: Icons.keyboard_return_outlined,
            variant: AppButtonVariant.secondary,
            onPressed: isBusy ? null : onReturn,
          ),
        ),
      );
    }

    if (purchase.isDraft) {
      if (buttons.isNotEmpty) {
        buttons.add(const SizedBox(width: AppSpacing.s12));
      }
      buttons.add(
        Expanded(
          child: AppButton(
            label: 'تأكيد',
            icon: Icons.check_circle_outline,
            isLoading: isBusy,
            onPressed: isBusy ? null : onConfirm,
          ),
        ),
      );
    }

    if (purchase.isDraft && onDeleteDraft != null) {
      if (buttons.isNotEmpty) {
        buttons.add(const SizedBox(width: AppSpacing.s12));
      }
      buttons.add(
        Expanded(
          child: AppButton(
            label: 'حذف المسودة',
            icon: Icons.delete_outline,
            variant: AppButtonVariant.danger,
            onPressed: isBusy ? null : onDeleteDraft,
          ),
        ),
      );
    }

    if (purchase.canTransition) {
      if (buttons.isNotEmpty) {
        buttons.add(const SizedBox(width: AppSpacing.s12));
      }
      buttons.add(
        Expanded(
          child: AppButton(
            label: 'إلغاء الفاتورة',
            icon: Icons.cancel_outlined,
            variant: AppButtonVariant.danger,
            onPressed: isBusy ? null : onCancel,
          ),
        ),
      );
    }

    if (buttons.isEmpty) {
      return const SizedBox.shrink();
    }

    // لحد ٣ زراير في صف واحد. المسودة بقت ٤ (تعديل، تأكيد، حذف، إلغاء)،
    // والموبايل ما بيستوعبش أربعة في صف — فبتتقسم صفّين.
    // `buttons` فيه فواصل `SizedBox` بين الزراير، فبنسقطها قبل التقسيم
    // وبنحط الفواصل من جديد جوه كل صف.
    final List<Widget> items = buttons
        .where((Widget w) => w is! SizedBox)
        .toList(growable: false);
    if (items.length <= 3) {
      return Row(children: buttons);
    }
    final List<Widget> rows = <Widget>[];
    for (int i = 0; i < items.length; i += 2) {
      final bool hasSecond = i + 1 < items.length;
      if (i > 0) {
        rows.add(const SizedBox(height: AppSpacing.s12));
      }
      rows.add(
        Row(
          children: <Widget>[
            items[i],
            if (hasSecond) ...<Widget>[
              const SizedBox(width: AppSpacing.s12),
              items[i + 1],
            ],
            if (!hasSecond) const Spacer(),
          ],
        ),
      );
    }
    return Column(children: rows);
  }
}

// -----------------------------------------------------------------------------
// كارت الفاتورة الموحّد + الأزرار الأساسية
// -----------------------------------------------------------------------------

/// كارت الفاتورة: بيانات + بنود + إجماليات في إطار واحد، مفصولين بخط رفيع.
class _PurchaseInvoiceCard extends StatelessWidget {
  const _PurchaseInvoiceCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (int i = 0; i < children.length; i++) ...<Widget>[
              if (i > 0) Divider(height: 1, color: scheme.outlineVariant),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// الأزرار اللي المستخدم محتاجها من غير سكرول. الباقي في قائمة ⋮.
class _PrimaryActionsRow extends StatelessWidget {
  const _PrimaryActionsRow({
    required this.purchase,
    required this.isBusy,
    required this.onConfirm,
    required this.onEdit,
    required this.onAddPayment,
    required this.onReturn,
  });

  final Purchase purchase;
  final bool isBusy;
  final VoidCallback onConfirm;
  final VoidCallback onEdit;
  final VoidCallback onAddPayment;
  final VoidCallback onReturn;

  @override
  Widget build(BuildContext context) {
    final List<Widget> buttons = <Widget>[];

    if (purchase.isDraft) {
      buttons.add(
        Expanded(
          child: AppButton(
            label: 'تأكيد',
            icon: Icons.check_circle_outline,
            isLoading: isBusy,
            onPressed: isBusy ? null : onConfirm,
          ),
        ),
      );
      buttons.add(const SizedBox(width: AppSpacing.s8));
      buttons.add(
        Expanded(
          child: AppButton(
            label: 'تعديل',
            variant: AppButtonVariant.secondary,
            onPressed: isBusy ? null : onEdit,
          ),
        ),
      );
    } else if (purchase.isConfirmed) {
      buttons.add(
        Expanded(
          child: AppButton(
            label: 'تسجيل دفعة',
            icon: Icons.payments_outlined,
            onPressed: isBusy ? null : onAddPayment,
          ),
        ),
      );
      buttons.add(const SizedBox(width: AppSpacing.s8));
      buttons.add(
        Expanded(
          child: AppButton(
            label: 'مرتجع شراء',
            variant: AppButtonVariant.secondary,
            onPressed: isBusy ? null : onReturn,
          ),
        ),
      );
    }

    if (buttons.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
      child: Row(children: buttons),
    );
  }
}
