// lib/features/purchases/presentation/pages/purchase_form_page.dart

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../warehouses/presentation/providers/pos_warehouse_provider.dart';

import '../../../../core/responsive/responsive_helper.dart';
import '../../../../core/utils/logger.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../cash/domain/entities/cash_entities.dart';
import '../../../cash/presentation/providers/cash_providers.dart';
import '../../../cash/presentation/widgets/shift_gate.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/domain/entities/unit.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../../products/presentation/providers/unit_providers.dart';
import '../../domain/entities/purchase.dart';
import '../../domain/entities/purchase_cart.dart';
import '../../domain/entities/purchase_cart_line.dart';
import '../../domain/entities/purchase_item.dart';
import '../../domain/repositories/purchase_repository.dart';
import '../../../suppliers/domain/entities/supplier.dart';
import '../../../suppliers/presentation/providers/supplier_providers.dart';
import '../dialogs/supplier_payment_dialog.dart';
import '../providers/purchase_providers.dart';
import '../state/purchase_cart_notifier.dart';
import '../state/scan_draft_apply.dart';
import '../providers/purchase_scan_draft_provider.dart';
import 'purchase_scan_draft_page.dart';
import '../state/purchase_providers.dart';
import 'purchase_desktop_layout.dart';
import 'purchase_mobile_layout.dart';
import '../../../../shared/utils/server_error_message.dart';
import '../../../../../shared/widgets/app_feedback.dart';
import '../../../../core/utils/post_commit.dart';

class PurchaseFormPage extends ConsumerStatefulWidget {
  const PurchaseFormPage({super.key, this.purchaseId});

  final String? purchaseId;

  @override
  ConsumerState<PurchaseFormPage> createState() =>
      _PurchaseFormPageState();
}

class _PurchaseFormPageState extends ConsumerState<PurchaseFormPage> {
  bool _isLoadingExisting = false;
  bool _isSubmitting = false;
  Object? _loadError;

  /// الفاتورة المحمّلة في وضع التعديل — حالتها بتحدد هل «المدفوع» مقفول.
  Purchase? _loadedPurchase;

  /// «المدفوع» مقفول بعد ما الفاتورة تخرج من المسودة.
  ///
  /// `guard_purchases_paid_amount` بيرفض أي تعديل على `paid_amount` لفاتورة
  /// مش مسودة، والتصميم صح: بتسجّل دفعة مش بتعدّل مستند مؤكد. قبل كده
  /// الخانة كانت مفتوحة، فأول حفظ بيترمي للمستخدم خطأ تقني غامض.
  bool get _paidAmountLocked {
    final Purchase? existing = _loadedPurchase;
    return _isEditMode && existing != null && !existing.isDraft;
  }

  bool get _isEditMode => widget.purchaseId != null;

  /// «تسجيل دفعة» — الطريق الصح لتغيير المدفوع بدل تعديل الفاتورة.
  Future<void> _recordPaymentForLoaded() async {
    final Purchase? purchase = _loadedPurchase;
    if (purchase == null) return;

    String supplierName = '';
    try {
      final List<Supplier> suppliers = await ref.read(suppliersProvider.future);
      for (final Supplier s in suppliers) {
        if (s.id == purchase.supplierId) {
          supplierName = s.name;
          break;
        }
      }
    } catch (_) {
      // الاسم للعرض بس — مش هنوقف الدفعة عشانه.
    }
    if (!mounted) return;

    final bool? saved = await showSupplierPaymentDialog(
      context: context,
      supplierId: purchase.supplierId,
      supplierName: supplierName,
      purchaseId: purchase.id,
      purchaseLabel: purchase.invoiceNumber,
      suggestedAmount: purchase.total - purchase.paidAmount > 0
          ? purchase.total - purchase.paidAmount
          : null,
    );
    if (saved == true && mounted) {
      await _loadExisting();
      if (mounted) {
        setState(() {});
      }
    }
  }

  @override
  void initState() {
    super.initState();
    if (_isEditMode) {
      _isLoadingExisting = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _loadExisting();
      });
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final PurchaseCartNotifier cart =
            ref.read(purchaseCartProvider.notifier);
        cart.reset();
        // ✅ التاريخ أصبح تلقائياً (لن نعرضه في الواجهة)
        cart.setPurchaseDate(DateTime.now());

        // مسودة قراءة الفاتورة (لو المستخدم جه من «صوّر فاتورة»). بتتقرا مرة
        // واحدة وبتتفضّى، عشان الرجوع للفورم مايكرّرش السطور.
        final ScannedPurchaseDraft? draft =
            ref.read(pendingPurchaseScanDraftProvider);
        if (draft != null) {
          ref.read(pendingPurchaseScanDraftProvider.notifier).state = null;
          unawaited(_applyScanDraft(draft));
        }
      });
    }
  }

  /// يملّي السلة من مسودة القراءة، ويقول للمستخدم اللي اتخطى — مش بيسكت.
  Future<void> _applyScanDraft(ScannedPurchaseDraft draft) async {
    List<Supplier> suppliers = const <Supplier>[];
    List<Unit> units = const <Unit>[];
    List<Product> catalog = const <Product>[];
    try {
      suppliers = await ref.read(suppliersProvider.future);
      units = await ref.read(unitsProvider.future);
      catalog = await ref.read(productsProvider.future);
    } on Object catch (error, stackTrace) {
      AppLogger.error('scan draft preload failed', error, stackTrace);
    }
    if (!mounted) return;

    final ScanDraftApplyResult result = applyScanDraftToCart(
      cart: ref.read(purchaseCartProvider.notifier),
      draft: draft,
      catalog: catalog,
      units: units,
      suppliers: suppliers,
    );

    if (!mounted) return;
    if (!result.supplierMatched && draft.supplierName.isNotEmpty) {
      showAppMessage(context, 'المورد «${draft.supplierName}» مش في القايمة — اختاره');
    }
    if (result.skippedLines > 0) {
      showAppMessage(
        context,
        '${result.skippedLines} سطر مش موجود في الأصناف — راجعه',
        kind: AppMessageKind.warning,
      );
    }
  }

  CashAccountType _mapPaymentMethodToAccountType(String method) {
    switch (method) {
      case 'cash':
        return CashAccountType.cash;
      case 'card':
        return CashAccountType.card;
      case 'bank_transfer':
        return CashAccountType.bank;
      case 'instapay':
        return CashAccountType.instapay;
      default:
        return CashAccountType.other;
    }
  }

  Future<void> _loadExisting() async {
    final String? purchaseId = widget.purchaseId;
    if (purchaseId == null) {
      return;
    }

    try {
      final Purchase purchase = await ref
          .read(purchaseRepositoryProvider)
          .getPurchase(purchaseId);
      _loadedPurchase = purchase;
      final List<PurchaseItem> items = await ref
          .read(purchaseRepositoryProvider)
          .listPurchaseItems(purchaseId);

      final List<Product> products =
          await ref.read(productsProvider.future);
      final List<Unit> units = await ref.read(unitsProvider.future);

      final Map<String, Product> productsById = <String, Product>{
        for (final Product p in products) p.id: p,
      };
      final Map<String, Unit> unitsById = <String, Unit>{
        for (final Unit u in units) u.id: u,
      };

      if (!mounted) return;

      final PurchaseCartNotifier cart =
          ref.read(purchaseCartProvider.notifier);
      cart.reset();

      cart.setPurchaseDate(purchase.purchaseDate);
      cart.setNotes(purchase.notes ?? '');
      cart.setDiscount(purchase.discount);
      cart.setTaxAmount(purchase.taxAmount);
      cart.setSupplier(id: purchase.supplierId, name: '');

      for (final PurchaseItem item in items) {
        final Product? product = productsById[item.productId];
        final Unit? unit = unitsById[item.unitId];

        if (product == null || unit == null) continue;

        cart.addProduct(
          product: product,
          unit: unit,
          quantity: item.quantity,
          unitCost: item.unitCost,
        );
      }

      setState(() {
        _isLoadingExisting = false;
        _loadError = null;
      });
    } on PurchaseException catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoadingExisting = false;
        _loadError = error;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoadingExisting = false;
        _loadError = error;
      });
    }
  }

  Future<void> _save({required bool andConfirm}) async {
    if (_isSubmitting) return;
    FocusScope.of(context).unfocus();

    // اختيار «نقدي» وترك خانة المدفوع فاضية معناه إن الفاتورة اندفعت كاش.
    // الفورم بيفتح على «نقدي» والخانة فاضية، فشراء نقدي كان بيتحفظ آجل:
    // مدفوع 0.00، المورد «عليه» الإجمالي، والقيد 1301 / 2201 بدل 1301 / 1101.
    final PurchaseCart before = ref.read(purchaseCartProvider);
    if (andConfirm &&
        before.paidAmount == 0 &&
        before.paymentMethod != 'credit' &&
        before.total > 0) {
      ref.read(purchaseCartProvider.notifier).setPaidAmount(before.total);
    }

    final PurchaseCart cart = ref.read(purchaseCartProvider);

    // فاتورة مؤكدة: «المدفوع» مقفول، والحارس في الداتابيز بيرفض أي تعديل
    // عليه. بنمنع الحفظ هنا برسالة مفهومة قبل ما الطلب يروح للسيرفر —
    // بدل ما المستخدم يشوف استثناء `paid_amount_locked` الغامض.
    final Purchase? loaded = _loadedPurchase;
    if (_isEditMode &&
        loaded != null &&
        !loaded.isDraft &&
        (cart.paidAmount - loaded.paidAmount).abs() > 0.005) {
      _snack('المبلغ المدفوع بيتغيّر بتسجيل دفعة، مش بتعديل الفاتورة.');
      return;
    }

    if (!cart.hasSupplier || cart.supplierId == null) {
      _snack('اختر المورد أولًا.');
      return;
    }
    if (cart.isEmpty) {
      _snack('أضف بندًا واحدًا على الأقل.');
      return;
    }

    // «المدفوع» رقم بيدخل الدرج والقيود. سالب أو أكبر من الإجمالي = فاتورة
    // بمبلغ مدفوع غلط (شوفنا 550,000 على إجمالي 500).
    if (cart.paidAmount < 0) {
      _snack('المبلغ المدفوع مينفعش يكون سالب.');
      return;
    }

    // «آجل» معناها الفاتورة كلها على حساب المورد. مدفوع أكبر من صفر مع الطريقة
    // دي كان هيكتب دفعة مورد بطريقة credit، والـCHECK على
    // supplier_payments.payment_method بيرفضها، فبنوقف قبل الطلب ونقول الحل.
    if (cart.paymentMethod == 'credit' && cart.paidAmount > 0.005) {
      _blockSave(
        title: 'آجل معناها مفيش دفع',
        message: 'المدفوع ${AppFormatters.money(cart.paidAmount)} '
            'والطريقة «آجل». سجّل المدفوع بطريقة دفع فعلية، أو خلّي المدفوع '
            'صفر واحفظها آجل وسجّل الدفعة بعدين من كشف حساب المورد.',
      );
      return;
    }
    if (cart.paidAmount > cart.total + 0.005) {
      _blockSave(
        title: 'المبلغ المدفوع أكبر من إجمالي الفاتورة',
        message: 'الإجمالي ${AppFormatters.money(cart.total)} '
            'والمدفوع ${AppFormatters.money(cart.paidAmount)}. '
            'صحّح المبلغ المدفوع، أو احفظ الفاتورة كمسودة.',
      );
      return;
    }

    // الحراس دي بتخص **التأكيد** بس: المسودة مبتكتبش حركة نقدية (الدفعة
    // بتتأجل للتأكيد)، فمنعها بحارس الخزنة/الوردية كان بيسدّ الحل الوحيد
    // اللي الرسالة نفسها بتقترحه (طارق، ٢٥ ديسمبر: «احفظها كمسودة» رجّع
    // نفس البانر وقايمة المشتريات فضلت صفر).
    if (andConfirm && cart.paidAmount > 0) {
      final overview = ref.read(cashOverviewProvider).valueOrNull;
      if (overview != null) {
        final targetType =
            _mapPaymentMethodToAccountType(cart.paymentMethod);
        double currentBalance = 0.0;
        for (final balance in overview.balances) {
          if (balance.account.type == targetType) {
            currentBalance = balance.balance;
            break;
          }
        }
        if (cart.paidAmount > currentBalance) {
          // الحارس ده بيوقف الحفظ في حالتين، ولكل واحدة حل مختلف:
          //   * مفيش وردية خالص  -> الحل: افتح وردية بالمبلغ اللي في الدرج.
          //   * وردية مفتوحة والرصيد مش كافي -> الحل: قلّل المدفوع أو مسودة.
          // طارق (٢٥ ديسمبر): وردية مفتوحة، كاش متاح 600، فاتورة 900،
          // والرسالة قالته «افتح وردية» وهو ورديته مفتوحة.
          Shift? openShift;
          try {
            openShift = await ref.read(activeShiftProvider.future);
          } on Object {
            openShift = null;
          }
          if (!mounted) return;
          final String available = AppFormatters.money(currentBalance);
          final String paying = AppFormatters.money(cart.paidAmount);
          if (openShift == null) {
            _blockSave(
              title: 'مش هينفع ندفع من الخزنة',
              // النص بيوصف طريق موجود فعلًا: الافتتاحي بيتسجل بفتح وردية
              // بالمبلغ اللي في الدرج. «سجّل رصيد افتتاحي» مكانش له شاشة.
              message: 'الخزنة فيها $available '
                  'والفاتورة بتدفع $paying نقدي. '
                  'افتح وردية بالمبلغ اللي في الدرج وأعد المحاولة، '
                  'أو احفظها كمسودة وسجّل الدفعة بعدين.',
              actionLabel: 'افتح الخزنة',
              onAction: () => context.push(AppRouter.cashRegisterPath),
            );
          } else {
            _blockSave(
              title: 'الخزنة مش فيها المبلغ',
              message: 'الوردية مفتوحة، والمتاح في الخزنة $available '
                  'والفاتورة بتدفع $paying نقدي. '
                  'قلّل المدفوع، أو احفظها كمسودة وسجّل الدفعة بعدين.',
            );
          }
          return;
        }
      }
    }

    final CompanyContextState contextState =
        ref.read(companyContextProvider);
    final String? branchId = contextState.currentBranch?.id;
    if (branchId == null) {
      _snack('الفرع غير متاح. يرجى إعادة اختياره.');
      return;
    }

    // A paid purchase writes a cash movement, and the shift guard refuses one
    // without an open shift. Check first, so the shop is told before an
    // invoice is created instead of after a confusing failure.
    if (andConfirm && cart.paidAmount > 0) {
      // نفس بوابة كل شاشة بتكتب حركة نقدية (بيع، مرتجع، مصروف، تحصيل):
      // لو الإعداد «إغلاق الوردية غير مطلوب» (الافتراضي) بترجع true فورًا،
      // والقاعدة بتفتح وردية للكاشير تلقائيًا وتربط الحركة بيها. قبل كده
      // الفاتورة كان ليها فحص خاص بيها بيرفض الحفظ من غير وردية **حتى لو
      // الإعداد مقفول** — ويرجع بصمت (رسالة ٣ ثواني في أعلى الصفحة).
      final bool shiftReady = await ensureShiftReadyForCash(context, ref);
      if (!shiftReady || !mounted) return;
      final Shift? shift = ref.read(activeShiftProvider).valueOrNull;
      if (shift == null) return;
      // وردية مفتوحة من يوم سابق: القاعدة بترفض أي حركة نقدية مش على وردية
      // النهاردة (عشان الدرج مايتقفلش على اليوم الغلط). قبل كده الرفض كان
      // بييجي بعد المحاولة وبرسالة بتقول «اتحفظت مسودة» وهي مش محفوظة.
      final DateTime openedLocal = shift.openedAt.toLocal();
      final DateTime now = DateTime.now();
      final bool openedEarlierDay = DateTime(
        openedLocal.year,
        openedLocal.month,
        openedLocal.day,
      ).isBefore(DateTime(now.year, now.month, now.day));
      if (openedEarlierDay) {
        _snack(
          'فيه وردية مفتوحة من ${AppFormatters.date(openedLocal)}. '
          'اقفلها بالمعدود والفرق وبعدين أعد المحاولة — مفيش حاجة اتحفظت.',
        );
        return;
      }
    }

    setState(() => _isSubmitting = true);

    final PurchasesNotifier notifier =
        ref.read(purchasesProvider.notifier);

    try {
      final List<PurchaseItemDraft> items = <PurchaseItemDraft>[
        for (final PurchaseCartLine line in cart.lines)
          PurchaseItemDraft(
            productId: line.productId,
            unitId: line.unitId,
            quantity: line.quantity,
            unitCost: line.unitCost,
            notes: line.notes,
          ),
      ];

      Purchase saved;
      if (_isEditMode) {
        saved = await notifier.updateDraft(
          purchaseId: widget.purchaseId!,
          branchId: branchId,
          supplierId: cart.supplierId!,
          purchaseDate: cart.purchaseDate ?? DateTime.now(), // نحتفظ بالأصل
          items: items,
          invoiceNumber: null, // ✅ لا نرسل رقم فاتورة (يتولد تلقائياً)
          discount: cart.discount,
          taxAmount: cart.taxAmount,
          paidAmount: cart.paidAmount,
          paymentMethod: cart.paymentMethod,
          notes: cart.notes.trim().isEmpty ? null : cart.notes.trim(),
        );
      } else {
        saved = await notifier.createPurchase(
          branchId: branchId,
          warehouseId: await _currentWarehouseId(branchId),
          supplierId: cart.supplierId!,
          purchaseDate: DateTime.now(), // ✅ التاريخ تلقائي
          items: items,
          invoiceNumber: null, // ✅ لا نرسل رقم فاتورة
          discount: cart.discount,
          taxAmount: cart.taxAmount,
          paidAmount: cart.paidAmount,
          paymentMethod: cart.paymentMethod,
          notes: cart.notes.trim().isEmpty ? null : cart.notes.trim(),
          // «حفظ كمسودة» = draft دايمًا، حتى لو فيه مبلغ مدفوع.
          status: andConfirm ? 'confirmed' : 'draft',
        );
      }

      if (andConfirm) {
        if (saved.status != 'confirmed') {
          await notifier.confirmPurchase(saved.id);
        }
      }

    } on PurchaseException catch (error) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      _snack(_failureMessage(error.type));
      return;
    } on Object {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      _snack('تعذّر حفظ الفاتورة. حاول مرة أخرى.');
      return;
    }

    // الفاتورة اتحفظت (واتأكدت لو andConfirm): تفريغ السلة والرسالة والرجوع
    // بره الـtry، عشان أي استثناء فيهم ما يظهرش كفشل على فاتورة محفوظة.
    if (!mounted) return;
    PostCommit.runSync('تفريغ سلة المشتريات', () {
      ref.read(purchaseCartProvider.notifier).reset();
      ref.read(purchaseSearchProvider.notifier).clear();
    });
    showAppMessage(context, andConfirm ? 'تم حفظ وتأكيد الفاتورة.' : 'تم حفظ المسودة.');
    Navigator.of(context).pop(true);
  }

  void _snack(String message) {
    showAppMessage(context, message);
  }

  /// بلوك قبل الحفظ مالوش داعي يختفي في ٣ ثواني: المستخدم محتاج يعرف السبب
  /// ويعمل إيه. بانر بيفضل لحد ما يتقفل، وفيه زر للخطوة اللي بعدها.
  void _blockSave({
    required String title,
    required String message,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    showAppMessage(
      context,
      message,
      title: title,
      kind: AppMessageKind.error,
      actionLabel: actionLabel,
      onAction: onAction,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoadingExisting) {
      return AppShell(
        appBar: AppBar(title: const Text('تعديل فاتورة')),
        body: const AppLoader(),
      );
    }

    if (_loadError != null) {
      return AppShell(
        appBar: AppBar(title: const Text('تعديل فاتورة')),
        body: AppErrorView(
          title: 'تعذّر تحميل الفاتورة',
          message: _errorMessage(_loadError!),
          retryLabel: 'إعادة المحاولة',
          onRetry: () {
            setState(() {
              _isLoadingExisting = true;
              _loadError = null;
            });
            _loadExisting();
          },
        ),
      );
    }

    return AppShell(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        title: Text(_isEditMode ? 'تعديل فاتورة' : 'فاتورة جديدة'),
      ),
      body: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.escape): () {
            ref.read(purchaseSearchProvider.notifier).clear();
          },
          const SingleActivator(LogicalKeyboardKey.f9): () {
            if (!_isSubmitting) {
              _save(andConfirm: true);
            }
          },
        },
        child: Focus(
          autofocus: true,
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final double width = constraints.maxWidth.isFinite
                  ? constraints.maxWidth
                  : ResponsiveHelper.contentMaxWidth;
              final DeviceType deviceType =
                  ResponsiveHelper.deviceTypeOf(width);

              return switch (deviceType) {
                DeviceType.mobile => PurchaseMobileLayout(
                    onSaveDraft: () => _save(andConfirm: false),
                    onSaveAndConfirm: () => _save(andConfirm: true),
                    isSubmitting: _isSubmitting,
                    // الفاتورة مؤكدة/ملغاة: «المدفوع» مقفول — الداتابيز
                    // بترفض تعديله، والمبلغ بيتغيّر بتسجيل دفعة.
                    paidAmountLocked: _paidAmountLocked,
                    onRecordPayment: _recordPaymentForLoaded,
                  ),
                DeviceType.tablet ||
                DeviceType.desktop ||
                DeviceType.wideDesktop =>
                  PurchaseDesktopLayout(
                    onSaveDraft: () => _save(andConfirm: false),
                    onSaveAndConfirm: () => _save(andConfirm: true),
                    isSubmitting: _isSubmitting,
                    paidAmountLocked: _paidAmountLocked,
                    onRecordPayment: _recordPaymentForLoaded,
                  ),
              };
            },
          ),
        ),
      ),
    );
  }

  /// مخزن الشراء الحالي للفرع (الافتراضي أو اللي الكاشير اختاره).
  Future<String?> _currentWarehouseId(String branchId) async {
    final String? companyId = ref.read(
      companyContextProvider.select(
        (CompanyContextState s) => s.currentCompany?.id,
      ),
    );
    if (companyId == null) return null;
    final PosWarehouseState? state = await ref.read(
      posWarehouseProvider(
        PosWarehouseScope(companyId: companyId, branchId: branchId),
      ).future,
    );
    return state?.selected?.id;
  }
}

String _errorMessage(Object error) {
  // رسالة السيرفر الحقيقية الأول (حد الباقة، قيود البيانات…)
  final String? server = serverMessageOf(error);
  if (server != null) return server;
  if (error is PurchaseException) {
    return _failureMessage(error.type);
  }
  return 'حدث خطأ غير متوقع. يرجى المحاولة مرة أخرى.';
}

String _failureMessage(PurchaseFailureType type) => switch (type) {
      PurchaseFailureType.network =>
        'تعذّر الاتصال بالخادم. يرجى التحقق من اتصالك بالإنترنت.',
      PurchaseFailureType.unauthorized =>
        'انتهت صلاحية الجلسة أو لا تملك صلاحية. يرجى تسجيل الدخول مجددًا.',
      PurchaseFailureType.notFound =>
        'الفاتورة المطلوبة غير موجودة.',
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
        'الفرع مالوش مخزن رئيسي، فمش ممكن ترجيع الكميات.',
      PurchaseFailureType.noCashAccount =>
        'مفيش حساب كاش أو بطاقة افتراضي للشركة، فمش ممكن تسجيل الاسترداد.',
      PurchaseFailureType.purchaseItemNotFound =>
        'بند الفاتورة المطلوب ترجيعه مش موجود. أعد تحميل الفاتورة وحاول تاني.',
      PurchaseFailureType.invalidResponse =>
        'القيم المُدخلة غير صحيحة. يرجى التحقق من الكميات والأسعار.',
      PurchaseFailureType.unknown =>
        'تعذّر حفظ الفاتورة. يرجى المحاولة مرة أخرى.',
    };
