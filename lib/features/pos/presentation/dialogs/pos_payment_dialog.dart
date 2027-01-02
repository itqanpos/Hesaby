// lib/features/pos/presentation/dialogs/pos_payment_dialog.dart

import 'package:flutter/material.dart';

import '../../../../shared/widgets/app_feedback.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/money/pasted_number.dart';
import '../../../../core/invalidation/data_invalidation.dart';
import '../../../../core/money/money.dart';
import '../../../../core/network/network_status_provider.dart';
import '../../../../core/network/offline_writer.dart';
import '../../../../core/network/operation_queue.dart';
import '../../../../core/printing/app_print_engine.dart';
import '../../../../core/responsive/responsive_helper.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/logger.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../companies/presentation/providers/company_status_provider.dart';
import '../../data/pos_sale_key_store.dart';
import '../../domain/offline_stock_guard.dart';
import '../../domain/pos_cart_fingerprint.dart';
import '../../../sales/domain/entities/sale_entities.dart';
import '../../../sales/domain/entities/sale_payment.dart';
import '../../../sales/domain/repositories/sales_repository.dart';
import '../../../sales/presentation/providers/sales_providers.dart';
import '../../../warehouses/presentation/providers/pos_warehouse_provider.dart';
import '../../../settings/data/services/company_logo_loader.dart';
import '../../../settings/domain/entities/print_style_settings.dart';
import '../../../settings/presentation/providers/company_settings_providers.dart';
import '../../../settings/presentation/providers/user_profile_providers.dart';
import '../../data/services/cash_drawer_service.dart';
import '../../data/services/pdf_receipt_builder.dart';
import '../../data/services/pos_preferences.dart';
import '../../domain/entities/pos_cart.dart';
import '../../domain/entities/pos_cart_line.dart';
import '../../domain/receipt_balance.dart';
import '../../../cash/presentation/providers/cash_providers.dart';
import '../../../cash/presentation/widgets/shift_gate.dart';
import '../../../custody/presentation/providers/custody_providers.dart';
import '../../domain/entities/receipt.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/domain/entities/unit.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../../products/presentation/providers/unit_providers.dart';
import '../services/receipt_contents_by_line.dart';
import '../../domain/pos_payment_legs.dart';
import '../../pos_payment_split.dart';
import '../providers/printer_providers.dart';
import '../state/pos_providers.dart';
import 'pos_payment_entry.dart';
import 'pos_complete_sale_button.dart';
import 'pos_payment_widgets.dart';
import 'pos_receipt_dialog.dart';
import 'pos_sale_success_card.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../app/theme/app_colors.dart';

/// Opens the POS payment dialog.
///
/// The phone gets the bottom sheet it has always had. Desktop/Windows gets a
/// centred modal with room for the balance block, the payment row and the
/// print/submit buttons side by side, sized for a mouse and a keyboard.
Future<bool?> showPosPaymentDialog({required BuildContext context}) {
  if (context.isWindowsPlatform) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) => Dialog(
        // أبيض زي الشيت المعتمد — مش لافندر الثيم الافتراضي.
        backgroundColor: AppColors.surface,
        insetPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.s32, vertical: AppSpacing.s32),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880, maxHeight: 760),
          child: const _PosPaymentSheet(modal: true),
        ),
      ),
    );
  }

  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    enableDrag: false,
    backgroundColor: AppColors.transparent,
    builder: (BuildContext sheetContext) => const _PosPaymentSheet(),
  );
}

// ============================================================================
// Payment sheet
// ============================================================================

class _PosPaymentSheet extends ConsumerStatefulWidget {
  const _PosPaymentSheet({this.modal = false});

  /// Rendered inside a centred dialog instead of a bottom sheet.
  final bool modal;

  @override
  ConsumerState<_PosPaymentSheet> createState() => _PosPaymentSheetState();
}

class _PosPaymentSheetState extends ConsumerState<_PosPaymentSheet>
    with SheetErrorHost {
  late final PosCart _cart;
  late final PosTotals _totals;

  late final List<PosPaymentEntry> _payments;

  bool _isSubmitting = false;

  /// هل الكاشير كتب مبلغ في أي خانة؟ لحد ما يكتب، مش بنعرض خطأ «أدخل مبلغاً»
  /// على شيت لسه مفتوح — الزرار نفسه قافل أصلاً.
  bool _touchedPayment = false;
  SalesFailureType? _serverFailure;
  Sale? _confirmedSale;
  bool _refreshFailure = false;
  bool _isRefreshingAfterSale = false;

  /// مفتاح تكرار السلة: بيتولّد مرة واحدة لكل محاولة دفع وبيتبعت مع كل إعادة
  /// إرسال. لو القاعدة حفظت الفاتورة وضاع الرد، المحاولة التانية بترجّع نفس
  /// الفاتورة بدل ما تعمل نسخة تانية.
  String? _clientUuid;

  /// سألنا السيرفر مرة واحدة بالفعل عن الفاتورة دي قبل ما نحطها في الطابور.
  bool _serverLookupDone = false;

  /// الباقي اللي بيرجع للعميل كاش في البيعة اللي بتتم دلوقتي.
  double _changeDue = 0;

  /// لما عميل مسجل يدفع أكتر من الفاتورة: تحويل الزيادة لرصيده (الافتراضي)
  /// ولا إرجاعها باقي كاش. العميل النقدي ملوش اختيار — باقي دايماً.
  bool _excessToBalance = true;

  /// هل الفاتورة تطبع بعد ما تتحفظ؟ الزر بيقول «إتمام البيع والطباعة» لما
  /// تكون متعلّمة و«دفع» لما تكون مش متعلّمة. مبدئياً متعلّمة: ده اللي
  /// الكاشير كان بيشوفه قبل كده (نافذة الإيصال بتظهر بعد كل بيع).
  bool _printReceipt = true;

  /// محمد عايز التغييرات دي في نسخة الويندوز بس، وشكل الموبايل يفضل زي ما
  /// هو. الشيت واحد للتخطيطين، فده اللي بيفرّق بينهم: على الموبايل مفيش
  /// «المتبقي على العميل» ولا مربع طباعة والزر «إتمام البيع» زي الأول.
  bool _windowsLayout = true;

  @override
  void initState() {
    super.initState();
    _cart = ref.read(posCartProvider);
    _totals = ref.read(posTotalsProvider);

    // ✅ الحقل بيبدأ فاضي — الكاشير بيكتب المبلغ بنفسه بعد ما يشوف الأرصدة.
    // الكاشير بيختار طريقة الدفع من لوحة السلة على الديسكتوب، والنافذة تبدأ
    // عليها؛ لو مفيش اختيار تفضل نقدي زي الأول.
    _payments = <PosPaymentEntry>[
      PosPaymentEntry(
        method: ref.read(posPreferredPaymentMethodProvider),
        amount: 0,
      ),
    ];
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _windowsLayout = context.isWindowsPlatform;
  }

  @override
  void dispose() {
    for (final PosPaymentEntry p in _payments) {
      p.dispose();
    }
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Derived
  // ---------------------------------------------------------------------------

  double get _saleTotal => _totals.total;

  /// تقسيم المبلغ المكتوب بين الفاتورة والرصيد السابق والباقي/الزيادة.
  /// نفس الدالة اللي بتتحفظ بيها البيعة، فاللي الكاشير شايفه هو اللي بيتسجل.
  PosPaymentSplit get _split => PosPaymentSplit.of(
        saleTotal: _saleTotal,
        previousBalance: _cart.customerBalance,
        totalPaid: _isCredit ? 0 : _totalPaid,
        hasCustomer: _cart.hasCustomer,
        excessToBalance: _excessToBalance,
      );

  /// المطلوب كله: الفاتورة + الرصيد السابق.
  double get _settlementTotal => _split.settlementTotal;

  double get _totalPaid =>
      Money.sum(_payments.map((PosPaymentEntry p) => p.amount)).toDouble();

  /// المتبقي على العميل بعد المبلغ اللي اتكتب.
  double get _remaining => _split.remaining;

  /// الزيادة عن المطلوب كله (مش عن الفاتورة لوحدها).
  double get _overpay => _split.excess;

  /// البيع الآجل = مفيش دفعات. ومش بيتفعّل غير لو الإعداد مفتوح وفيه عميل
  /// محفوظ (مفيش رصيد يتحمّل عليه المبلغ غير كده).
  bool get _isCredit =>
      _payments.isEmpty &&
      ref.read(allowCreditSaleProvider) &&
      _cart.hasCustomer;

  /// لا يوجد مبلغ مطلوب (الرصيد الدائن يغطي)
  bool get _hasNoDue => _settlementTotal <= 0.001;

  // ---------------------------------------------------------------------------
  // Payment list mutations
  // ---------------------------------------------------------------------------

  void _addPayment() {
    setState(() {
      _payments.add(PosPaymentEntry(
        method: PosPaymentMethod.cash,
        amount: 0,
      ));
    });
  }

  void _removePayment(int index) {
    setState(() {
      _payments[index].dispose();
      _payments.removeAt(index);
      if (_payments.isEmpty) {
        _payments.add(PosPaymentEntry(
          method: PosPaymentMethod.cash,
          amount: 0,
        ));
      }
    });
  }

  void _updateMethod(int index, String method) {
    setState(() => _payments[index].method = method);
  }

  void _updateAmount(int index, String raw) {
    // الأرقام العربية بتتحوّل لاتيني، والفاصل الغامض بيفضل في الخانة (صفر هنا
    // بيمنع الإرسال، وده أأمن من إننا نخمّن الرقم).
    final double parsed =
        double.tryParse(readPastedNumber(raw).normalized.trim()) ?? 0;
    setState(() {
      _touchedPayment = true;
      _payments[index].amount = parsed < 0 ? 0 : parsed;
    });
  }

  void _selectCredit() {
    setState(() {
      for (final PosPaymentEntry p in _payments) {
        p.dispose();
      }
      _payments.clear();
    });
  }

  void _selectPayNow() {
    setState(() {
      if (_payments.isEmpty) {
        _payments.add(PosPaymentEntry(
          method: PosPaymentMethod.cash,
          amount: 0,
        ));
      }
    });
  }

  // ---------------------------------------------------------------------------
  // Validation
  // ---------------------------------------------------------------------------

  String? _validationError() {
    if (_cart.isEmpty) return L10n.current.theCartIsEmptyAddAProductBeforePaying;
    if (_cart.discount > _cart.subtotal) {
      return L10n.current.theDiscountIsLargerThanTheInvoiceSubtotal;
    }
    if (_saleTotal <= 0) {
      return L10n.current.theInvoiceTotalHasToBeMoreThanZero;
    }

    if (_isCredit) {
      if (!_cart.hasCustomer) {
        return L10n.current.aCreditSaleNeedsASavedCustomer;
      }
      return null;
    }

    if (_payments.isEmpty) {
      return L10n.current.addAtLeastOnePaymentMethod;
    }

    // ✅ الإصلاح 3: لا نطلب دفعًا إن كان الرصيد الدائن يغطي
    if (_settlementTotal > 0 && _totalPaid <= 0) {
      return L10n.current.enterAnAmountAboveZeroOnOneOfThePayments;
    }

    if (_totalPaid < _saleTotal && !_cart.hasCustomer) {
      return L10n.current.aPartialPaymentNeedsASavedCustomer;
    }

    return null;
  }

  /// الفشل اللي الكاشير مش هيقدر يصلحه من جوه شيت الدفع: لازم يعدّل السلة أو
  /// يفتح وردية. الزرار بيتقفل عليه بدل ما يفضل شكله شغال ويدوس من غير أي رد.
  bool get _isBlockingFailure => switch (_serverFailure) {
        SalesFailureType.insufficientStock ||
        SalesFailureType.productNotFound ||
        SalesFailureType.unitNotFound ||
        SalesFailureType.emptySale ||
        SalesFailureType.shiftRequired ||
        SalesFailureType.shiftPreviousDayOpen =>
          true,
        _ => false,
      };

  /// هل اللي بيبيع مندوب عهدة؟ ساعتها «الرصيد غير كافٍ» معناها إن الكمية مش في
  /// عهدته، مش إن مخزن الفرع ناقص — والنص لازم يقول كده.
  bool _sellerHasCustody() =>
      ref.watch(ownCustodyDashboardProvider).valueOrNull?.isCustody ?? false;

  String? _failureText() {
    final SalesFailureType? failure = _serverFailure;
    if (failure == null) return null;
    if (failure == SalesFailureType.insufficientStock && _sellerHasCustody()) {
      return 'الكمية دي مش في عهدتك. راجع عهدتك أو اطلب تحويل من المخزن.';
    }
    return posFailureMessageFor(failure);
  }

  // ---------------------------------------------------------------------------
  // Submit
  // ---------------------------------------------------------------------------

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();

    if (!ref.read(companyCanWriteProvider)) {
      showSheetMessage(
        L10n.current.theSaleCannotGoThroughTheAccountIsSuspendedOrIts,
        kind: AppMessageKind.error,
      );
      return;
    }

    if (_validationError() != null) return;

    // حد الائتمان: **تحذير مش منع**. لو رصيد العميل بعد الفاتورة هيعدّي
    // الحد، بنعرض الأرقام والكاشير بيقرر. مفيش أي قفل للبيع.
    if (!await _confirmCreditLimit()) return;

    final CompanyContextState contextState = ref.read(companyContextProvider);
    final String? branchId = contextState.currentBranch?.id;
    if (branchId == null) {
      setState(() => _serverFailure = SalesFailureType.branchNotFound);
      return;
    }

    setState(() {
      _isSubmitting = true;
      _serverFailure = null;
    });

    // مفتاح واحد للسلة طول محاولات الدفع — **ويفضل هو هو** لو التطبيق اتقفل
    // أو الأندرويد قتل العملية بعد ما السيرفر كمّت البيعة وضاع الرد.
    //
    // المفتاح محفوظ على الجهاز مع بصمة السلة: نفس السلة (نفس الأصناف
    // والكميات والأسعار والعميل والخصم) = نفس المفتاح، والسيرفر بيرجّع
    // الفاتورة اللي اتكتبت بدل ما يكتب تانية. سلة اتغيّرت = مفتاح جديد،
    // وده صح لأنها بيعة تانية.
    _clientUuid ??= await _resolveClientUuid();

    final bool isOnline = ref.read(isOnlineProvider);
    if (!isOnline) {
      await _submitOffline(contextState: contextState, branchId: branchId);
      return;
    }

    await _submitOnline(contextState: contextState, branchId: branchId);
  }

  /// مفتاح التكرار لسلة الدفع دي: المحفوظ لو البصمة مطابقة، وإلا جديد.
  Future<String> _resolveClientUuid() async {
    final String fingerprint = posCartFingerprint(ref.read(posCartProvider));
    final PosSaleKey? saved = await PosSaleKeyStore.load();
    if (saved != null && saved.fingerprint == fingerprint) {
      return saved.clientUuid;
    }
    final String uuid = OfflineWriter.newClientUuid();
    await PosSaleKeyStore.save(
      PosSaleKey(clientUuid: uuid, fingerprint: fingerprint),
    );
    return uuid;
  }

  /// بترجّع `true` لو البيع يكمل. بتحذّر بس لما العميل عنده حد والرصيد
  /// بعد الفاتورة هيعدّيه.
  Future<bool> _confirmCreditLimit() async {
    final String? customerId = _cart.customerId;
    if (customerId == null) return true;

    final List<Customer> customers =
        ref.read(customersProvider).valueOrNull ?? const <Customer>[];
    Customer? customer;
    for (final Customer c in customers) {
      if (c.id == customerId) {
        customer = c;
        break;
      }
    }
    if (customer == null || !customer.hasCreditLimit) return true;

    final PosPaymentSplit split = _split;
    // رصيد العميل بعد الفاتورة — نفس الحساب اللي الشاشة بتعرضه
    // (`resultingBalance`)، عشان التحذير ما يختلفش عن الرقم اللي الكاشير شايفه.
    final double afterBalance = split.resultingBalance;
    final double limit = customer.creditLimit!;
    if (afterBalance <= limit) return true;

    // وضع الشركة: تحذير (الافتراضي) أو منع البيع.
    final bool block =
        ref.read(companyContextProvider).currentCompany?.blocksOverCreditLimit ??
            false;
    if (block) {
      await showDialog<void>(
        context: context,
        builder: (BuildContext ctx) => AlertDialog(
          title: Row(
            children: <Widget>[
              const Icon(Icons.block, color: AppColors.danger),
              const SizedBox(width: AppSpacing.s8),
              const Expanded(child: Text('البيع متوقف — العميل عدّى حد الائتمان')),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _creditRow('الحد المسموح', limit),
              _creditRow('الرصيد الحالي', split.previousBalance),
              _creditRow('بعد الفاتورة', afterBalance, strong: true),
              _creditRow('الزيادة', afterBalance - limit, danger: true),
              const SizedBox(height: AppSpacing.s8),
              const Text(
                'الشركة مختارة «منع البيع» فوق حد الائتمان. سدّد جزء من '
                'الرصيد أو زوّد الحد من شاشة العميل، وبعدها كمّل الفاتورة.',
                style: TextStyle(
                  fontSize: AppFontSize.f11_5,
                  height: 1.5,
                  color: AppColors.meta,
                ),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('تمام'),
            ),
          ],
        ),
      );
      return false;
    }

    final bool? proceed = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Row(
          children: <Widget>[
            const Icon(Icons.warning_amber_rounded, color: AppColors.warning),
            const SizedBox(width: AppSpacing.s8),
            const Expanded(child: Text('العميل عدّى حد الائتمان')),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _creditRow('الحد المسموح', limit),
            _creditRow('الرصيد الحالي', split.previousBalance),
            _creditRow('بعد الفاتورة', afterBalance, strong: true),
            _creditRow('الزيادة', afterBalance - limit, danger: true),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('رجوع'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('كمّل البيع'),
          ),
        ],
      ),
    );
    return proceed ?? false;
  }

  Widget _creditRow(String label, double value,
      {bool strong = false, bool danger = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s3),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(label,
                style: const TextStyle(
                    fontSize: AppFontSize.f12_5, color: AppColors.label)),
          ),
          Text(
            AppFormatters.money(value),
            textDirection: TextDirection.ltr,
            style: TextStyle(
              fontSize: strong ? AppFontSize.f14 : AppFontSize.f12_5,
              fontWeight: strong || danger ? FontWeight.w800 : FontWeight.w600,
              color: danger ? AppColors.danger : AppColors.ink,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _submitOnline({
    required CompanyContextState contextState,
    required String branchId,
  }) async {
    // A cash leg is money in the drawer, and the drawer belongs to a person
    // and to a day. Ask for the shift before anything is written.
    final bool hasCashLeg =
        !_isCredit && _payments.any((PosPaymentEntry e) => e.method == 'cash');
    if (hasCashLeg) {
      final bool ready = await ensureShiftReadyForCash(context, ref);
      if (!ready || !mounted) {
        if (mounted) {
          setState(() => _isSubmitting = false);
        }
        return;
      }
    }

    // The shift travels with the cash leg, so the database stamps the
    // movement with it instead of working the shift out by itself.
    final String? cashShiftId =
        hasCashLeg ? await resolveCashShiftId(ref, at: DateTime.now()) : null;

    final SalesNotifier notifier = ref.read(salesProvider.notifier);
    Sale? createdSale;

    try {
      final PosPaymentSplit split = _split;
      final double appliedToSale = split.appliedToSale;
      // المبلغ اللي بيروح على حساب العميل: سداد رصيد سابق + زيادة محفوظة له.
      final double appliedToBalance = split.customerPayment;
      _changeDue = split.changeToCustomer;

      // The legs go with the invoice: one transaction, and the cash register
      // sees the money when the invoice is confirmed.
      final List<SalePayment> salePayments = <SalePayment>[];
      double remaining = appliedToSale;
      for (final PosPaymentEntry entry in _payments) {
        if (remaining <= 0) break;
        final double amt = entry.amount < remaining ? entry.amount : remaining;
        if (amt > 0) {
          salePayments.add(SalePayment(
            amount: amt,
            method: entry.method,
            shiftId: entry.method == 'cash' ? cashShiftId : null,
          ));
          remaining -= amt;
        }
      }

      final Sale sale = await notifier.createSale(
        branchId: branchId,
        customerId: _cart.customerId,
        saleDate: DateTime.now(),
        items: <SaleItemDraft>[
          for (final PosCartLine line in _cart.lines)
            SaleItemDraft(
              productId: line.productId,
              unitId: line.unitId,
              quantity: line.quantity,
              unitPrice: line.unitPrice,
              // ملاحظة السطر بتتحفظ مع بند الفاتورة (`sale_items.notes`).
              notes: line.notes,
              // مكوّنات الكرتونة المشكّلة بتتبعت مع البند وبتتجمّد في القاعدة.
              components: <SaleItemComponentDraft>[
                for (final PosCartComponent c in line.components)
                  SaleItemComponentDraft(
                    productId: c.productId,
                    unitId: c.unitId,
                    quantity: c.quantity,
                    unitPrice: c.unitPrice,
                  ),
              ],
            ),
        ],
        discount: _cart.discount,
        taxAmount: _totals.taxAmount,
        paidAmount: appliedToSale,
        payments: salePayments,
        clientUuid: _clientUuid,
      );
      createdSale = sale;

      // مخزن البيعة: كل مخزن رصيده لوحده، فالمسودة بتتعلّم المخزن اللي
      // الكاشير شايفه قبل التأكيد — الحركة بتتكتب وقت التأكيد وبتاخد مخزنها
      // من الفاتورة. لو الدالة لسه مش على القاعدة، البيعة بتكمل على الافتراضي.
      final String? companyIdForWarehouse = contextState.currentCompany?.id;
      final String? warehouseId = companyIdForWarehouse == null
          ? null
          : ref
              .read(
                posWarehouseProvider(
                  PosWarehouseScope(
                    companyId: companyIdForWarehouse,
                    branchId: branchId,
                  ),
                ),
              )
              .valueOrNull
              ?.selected
              ?.id;
      if (warehouseId != null) {
        await ref.read(posWarehouseRepositoryProvider).setSaleWarehouse(
              saleId: sale.id,
              warehouseId: warehouseId,
            );
      }

      final Sale confirmed = await notifier.confirmSale(sale.id);
      _confirmedSale = confirmed;
      // البيعة قفلت: مفتاحها خلص، والسلة اللي بعدها بتاخد مفتاح جديد.
      // بنحتفظ بيه عشان دفعة سداد الرصيد القديم تتسجل بنفس المفتاح — من
      // غيره الفاتورة ما بتعرفش إنها اتحصّلت، والـsnapshot بيطلع ناقصها
      // (INV-2026-0163: paid_at_sale 95 وnew_balance 16 بدل 100 و11).
      final String? saleClientUuid = _clientUuid;
      _clientUuid = null;
      _serverLookupDone = false;
      // البيعة اتأكدت: المفتاح خلص ومش هيتلزق ببيعة تالية.
      await PosSaleKeyStore.clear();
      DataInvalidation.afterSale(ref);
      // البيع النقدي بيحط فلوس في الدرج. التنضيف اليدوي هنا كان بيغطي
      // `cashOverviewProvider` و`cashTransactionsProvider` بس، وسايب
      // `treasuryBalancesProvider` (اللي كارت «الرصيد الحالي» بيقرا منه)
      // و`drawerCashProvider` على أرقامهم القديمة — وده بالظبط اللي QA شافه:
      // بيع 22.00 نقدي والشاشة واقفة على 3,118.00.
      DataInvalidation.afterCashMovement(ref);
      ref.invalidate(activeShiftProvider);

      if (appliedToBalance > 0 && _cart.customerId != null) {
        final String method =
            _payments.isNotEmpty ? _payments.last.method : 'cash';
        await ref.read(customersProvider.notifier).recordPayment(
              customerId: _cart.customerId!,
              amount: appliedToBalance,
              method: method,
              shiftId: method == 'cash' ? cashShiftId : null,
              clientUuid: saleClientUuid,
              notes: L10n.current.overpaymentFromInvoice2(
                confirmed.invoiceNumber ?? confirmed.id,
              ),
            );
      }

      if (!mounted) return;

      final Receipt receipt = _buildReceipt(
        saleId: confirmed.id,
        invoiceNumber: confirmed.invoiceNumber,
        saleDate: confirmed.saleDate,
        contextState: contextState,
        // The confirmed row carries the balance snapshot the database froze,
        // the same one the invoice screen and a reprint read.
        confirmedSale: confirmed,
        balancePaidInThisSale: appliedToBalance,
        // «داخل الكرتونة» من صفوف الفاتورة المحفوظة، زي الريبريس بالحرف.
        contentsByLine: await _contentsByLineForSale(confirmed.id),
      );

      ref.read(posCartProvider.notifier).reset();
      await _afterSubmit(receipt);
    } on SaleException catch (error) {
      if (error.type == SalesFailureType.refreshFailed ||
          _confirmedSale != null) {
        _confirmedSale ??= error.cause is Sale ? error.cause! as Sale : null;
        if (_confirmedSale != null) ref.read(posCartProvider.notifier).reset();
        if (!mounted) return;
        setState(() {
          _isSubmitting = false;
          _refreshFailure = true;
          _serverFailure = null;
        });
        await _refreshAfterConfirmedSale();
        return;
      }
      // مفيش تحويل تلقائي للطابور هنا: التحويل الصامت كان بيخلي البيعة
      // تتسجل بطريقة دفع واحدة والإجمالي (باج INV-2026-0058/0059). الطابور
      // بقى للـoffline الحقيقي بس (`isOnline == false`)، وأي فشل هنا بيظهر
      // للمستخدم بدل ما يتخزن بصمت.
      if (!mounted) return;
      // الفاتورة اتكتبت مسودة والتأكيد هو اللي رفض: السبب الحقيقي هو اللي
      // لازم يظهر (مخزون مش كفاية، وردية، صلاحية). التحويل لـ`unknown` كان
      // بيحوّل كل فشل بعد المسودة لـ«تعذّر إتمام البيع» ويخفي السبب تمامًا —
      // ده اللي خلّى فشل مخزون العهدة يبان كأنه خطأ مجهول.
      setState(() {
        _isSubmitting = false;
        _serverFailure = error.type;
      });
    } on CustomerException catch (error) {
      if (!mounted) return;
      if (_confirmedSale != null) {
        ref.read(posCartProvider.notifier).reset();
        setState(() {
          _isSubmitting = false;
          _refreshFailure = true;
          _serverFailure = null;
        });
        await _refreshAfterConfirmedSale();
        return;
      }
      setState(() {
        _isSubmitting = false;
        _serverFailure = error.type == CustomerFailureType.shiftRequired
            ? SalesFailureType.shiftRequired
            : SalesFailureType.unknown;
      });
    } on Object {
      if (!mounted) return;
      if (createdSale != null) {
        ref.read(posCartProvider.notifier).reset();
        setState(() {
          _isSubmitting = false;
          _refreshFailure = true;
          _serverFailure = null;
        });
        await _refreshAfterConfirmedSale();
        return;
      }
      try {
        await _submitOffline(contextState: contextState, branchId: branchId);
      } on OperationQueueStorageException {
        // الفشل طلع من مسار الأوفلاين بعد فشل أونلاين: نفس المعالجة.
        if (!mounted) return;
        setState(() {
          _isSubmitting = false;
          _serverFailure = SalesFailureType.storageFull;
        });
      } on OfflineWriteException {
        if (!mounted) return;
        setState(() {
          _isSubmitting = false;
          _serverFailure = SalesFailureType.offlineNotReady;
        });
      }
    }
  }

  /// يسأل السيرفر إن كانت البيعة اتسجلت فعلًا بمفتاح التكرار.
  ///
  /// أي فشل في السؤال معناه «مش عارفين»، وبنرجّع false عشان البيعة تتحفظ في
  /// الطابور بدل ما تضيع. الرد له مهلة قصيرة: السؤال ده على مسار الدفع،
  /// والكاشير واقف مستني.
  Future<bool> _serverHasThisSale(
    CompanyContextState contextState,
    String clientUuid,
  ) async {
    final String? companyId = contextState.currentCompany?.id;
    if (companyId == null) return false;
    try {
      final String? saleId = await ref
          .read(salesRepositoryProvider)
          .findIdByClientUuid(companyId: companyId, clientUuid: clientUuid)
          .timeout(const Duration(seconds: 5));
      return saleId != null;
    } on Object {
      return false;
    }
  }

  Future<void> _refreshAfterConfirmedSale() async {
    if (_isRefreshingAfterSale || !mounted) return;
    setState(() => _isRefreshingAfterSale = true);
    try {
      final List<Future<void>> refreshes = <Future<void>>[
        ref.read(salesProvider.notifier).refresh(),
        ref.read(cashOverviewProvider.notifier).refresh(),
        ref.read(cashTransactionsProvider.notifier).refresh(),
        ref.read(activeShiftProvider.notifier).refresh(),
      ];
      final String? customerId = _cart.customerId;
      if (customerId != null) {
        refreshes.add(ref.read(customersProvider.notifier).refresh());
        refreshes.add(
            ref.read(customerPaymentsProvider(customerId).notifier).refresh());
      }
      await Future.wait<void>(refreshes);
      if (!mounted) return;
      setState(() {
        _refreshFailure = false;
        _isRefreshingAfterSale = false;
      });
      showSheetMessage(
        L10n.current.saleRecordedAndTheDataRefreshedFromTheServer,
        kind: AppMessageKind.success,
      );
      // The transaction is confirmed. Close the payment sheet instead of
      // leaving an enabled submit button that could charge the same sale twice.
      Navigator.of(context).pop(true);
    } on Object catch (error, stackTrace) {
      AppLogger.error(
          'Sale saved; cash/shift refresh failed.', error, stackTrace);
      if (!mounted) return;
      setState(() => _isRefreshingAfterSale = false);
    }
  }

  Future<void> _submitOffline({
    required CompanyContextState contextState,
    required String branchId,
  }) async {
    // لو القاعدة كانت حفظت الفاتورة (الرد ضاع أو القراءة بعد الحفظ فشلت)
    // تسجيلها في الطابور بيعمل نسخة تانية لما الطابور يتنفّذ. بنسأل السيرفر
    // مرة واحدة بالمفتاح؛ لو لقيناها بنكمل المسار الأونلاين اللي هيرجّع نفس
    // الفاتورة ويكمّل تأكيدها.
    if (!_serverLookupDone && _clientUuid != null) {
      _serverLookupDone = true;
      final bool saved = await _serverHasThisSale(contextState, _clientUuid!);
      if (saved && mounted) {
        await _submitOnline(contextState: contextState, branchId: branchId);
        return;
      }
    }

    final List<Map<String, Object?>> items = <Map<String, Object?>>[
      for (final PosCartLine line in _cart.lines)
        <String, Object?>{
          'product_id': line.productId,
          'unit_id': line.unitId,
          'quantity': line.quantity,
          // بالوحدة الأساسية — بيها حارس المتاح بيحسب المحجوز في الطابور
          // (رصيد الجهاز بالقطعة، والسطر ممكن يكون بالكرتونة).
          'base_quantity': baseQuantityOf(
            quantity: line.quantity,
            factor: line.conversionFactor,
          ),
          'unit_price': line.unitPrice,
          'notes': null,
        },
    ];

    final PosPaymentSplit split = _split;
    final double appliedToSale = split.appliedToSale;
    final double appliedToBalance = split.customerPayment;
    _changeDue = split.changeToCustomer;

    // الأرجل كاملة — نفس توزيع المسار الأونلاين بالحرف. لو ضاعت هنا،
    // الدفع المقسوم بيتسجل بطريقة واحدة والإجمالي (باج INV-2026-0058/0059).
    final List<Map<String, Object?>> offlineLegs = _isCredit
        ? const <Map<String, Object?>>[]
        : buildPosPaymentLegs(
            entries: <PosPaymentInput>[
              for (final PosPaymentEntry e in _payments)
                PosPaymentInput(method: e.method, amount: e.amount),
            ],
            appliedToSale: appliedToSale,
            cashShiftId: await resolveCashShiftId(ref, at: DateTime.now()),
          );

    final String? paymentMethod = _isCredit
        ? null
        : (offlineLegs.isNotEmpty
            ? offlineLegs.first['payment_method'] as String?
            : (_payments.isNotEmpty ? _payments.first.method : 'cash'));

    // الحفظ على الجهاز **قبل** أي حاجة تانية: لو رفض (مساحة ممتلئة) البيعة
    // مش موجودة في أي مكان، فلازم ما نطبعش ريسيت ولا نفضّي السلة.
    final String? saleUuid;
    try {
      saleUuid = await OfflineWriter.enqueueSale(
        ref: ref,
        branchId: branchId,
        customerId: _cart.customerId,
        saleDate: DateTime.now(),
        items: items,
        discount: _cart.discount,
        taxAmount: _totals.taxAmount,
        paidAmount: appliedToSale,
        paymentMethod: paymentMethod,
        notes: null,
        payments: offlineLegs,
        clientUuid: _clientUuid,
      );
    } on OperationQueueStorageException {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _serverFailure = SalesFailureType.storageFull;
      });
      return;
    } on OfflineWriteException {
      // مفيش سياق شركة/فرع على الجهاز: مفيش حاجة تتسجل عليها.
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _serverFailure = SalesFailureType.offlineNotReady;
      });
      return;
    }

    if (saleUuid == null) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _serverFailure = SalesFailureType.unknown;
      });
      return;
    }

    // البيعة بقت في الطابور بمفتاحها، فأي محاولة جديدة للسلة دي هتلاقي نفسها.
    _serverLookupDone = false;
    // المفتاح خلص: العملية نفسها في الطابور ومعاها الـuuid.
    await PosSaleKeyStore.clear();

    if (appliedToBalance > 0 && _cart.customerId != null) {
      await OfflineWriter.enqueueCustomerPayment(
        ref: ref,
        customerId: _cart.customerId!,
        amount: appliedToBalance,
        method: paymentMethod ?? 'cash',
        notes: L10n.current.overpaymentFromAnOfflineInvoice,
      );
    }

    if (!mounted) return;

    final Receipt receipt = _buildReceipt(
      saleId: saleUuid,
      invoiceNumber: null,
      saleDate: DateTime.now(),
      contextState: contextState,
      // An offline sale has no server row yet, so there is no snapshot to read.
      balancePaidInThisSale: appliedToBalance,
      // ولا صفوف مكوّنات على السيرفر لسه — بنقراها من السلة نفسها.
      contentsByLine: contentsByLineFromCart(_cart.lines),
    );

    ref.read(posCartProvider.notifier).reset();
    await _afterSubmit(receipt, isOffline: true);
  }

  Future<void> _afterSubmit(Receipt receipt, {bool isOffline = false}) async {
    // The sale is already saved when this runs, so the pay button stops
    // spinning now. Whatever happens while the receipt is on screen, the
    // cashier must never be left looking at a sheet that is still
    // "submitting" a sale that already went through.
    if (mounted) setState(() => _isSubmitting = false);

    try {
      if (!_printReceipt) {
        // مفيش طباعة مطلوبة: البيعة اتسجلت، والكارت بيقول كده في سطر واحد.
        if (mounted) {
          await PosSaleSuccessCard.show(
            context,
            receipt,
            outcome: PosSaleOutcome.printSkipped,
          );
        }
        return;
      }

      final bool directPrint =
          ref.read(companySettingsProvider).valueOrNull?.printDirectEnabled ??
              false;
      final bool hasSavedPrinter =
          (await ref.read(savedPrinterProvider.future)) != null;

      // «إتمام البيع» زرار واحد بيعمل التلاتة: يسجل، يطبع، ويفتح الدرج —
      // على الموبايل كمان مش على الديسكتوب بس. معاينة الإيصال بقت للحالات
      // اللي الطباعة مش ممكنة فيها بس (مفيش طابعة محفوظة أو الطباعة فشلت)،
      // عشان مايبقاش فيه مسارين طباعة بيعملوا فروق.
      bool printed = false;
      bool attempted = false;
      if (directPrint && hasSavedPrinter) {
        attempted = true;
        try {
          final engine = ref.read(appPrintEngineProvider);
          final logo = await _loadLogoBytes();
          final style = _readStyle();
          printed = await engine.printThermal(
            receipt: receipt,
            paperWidthDots: _thermalWidthDots(),
            logoBytes: logo,
            style: style,
            // أول طباعة وقت البيع: الدرج بيفتح. إعادة الطباعة لأ.
            pulseDrawer: true,
          );
        } on Object catch (error, stackTrace) {
          AppLogger.error(
              'POS payment dialog: handled failure', error, stackTrace);
          printed = false;
        }
      }

      if (!mounted) return;
      if (printed) {
        // الطباعة خلصت: الدرج بيفتح بعدها، وبعدين كارت «تم البيع».
        await _openDrawerAfterPrint();
        if (!mounted) return;
        await PosSaleSuccessCard.show(
          context,
          receipt,
          outcome: PosSaleOutcome.printed,
        );
      } else if (attempted) {
        // البيعة اتسجلت والطباعة فشلت: كارت بيقول كده، وفيه «أعد المحاولة».
        await PosSaleSuccessCard.show(
          context,
          receipt,
          outcome: PosSaleOutcome.printFailed,
          onRetry: () => _retryPrint(receipt, isOffline: isOffline),
        );
      } else {
        // مفيش طباعة مباشرة متاحة: السبب بيتقال للمستخدم في سطر واحد على
        // الكارت (مقفولة في الإعدادات ولا مفيش طابعة مربوطة)، والبديل معاه.
        await PosSaleSuccessCard.show(
          context,
          receipt,
          outcome: PosSaleOutcome.printSkipped,
          skipReason: directPrint
              ? PosPrintSkipReason.noPrinter
              : PosPrintSkipReason.directPrintOff,
        );
      }
    } on Object catch (error, stackTrace) {
      AppLogger.error(
        'POS payment dialog: could not show the receipt',
        error,
        stackTrace,
      );
      if (mounted) {
        showSheetMessage(
          L10n.current.invoiceSavedButTheReceiptCouldNotBeShown,
          kind: AppMessageKind.error,
        );
      }
    } finally {
      // One way out of the sheet, always: the sale is done.
      if (mounted) Navigator.of(context).pop(true);
    }
  }

  /// الدرج بيفتح بعد نجاح الطباعة. فشل الفتح مش بيفشّل البيعة ومش بيغيّر
  /// الرسالة اللي الكاشير شايفها.
  Future<void> _openDrawerAfterPrint() async {
    try {
      await CashDrawerService.open(ref);
    } on Object catch (error, stackTrace) {
      AppLogger.error('POS payment dialog: drawer open failed', error, stackTrace);
    }
  }

  /// «أعد المحاولة» بعد فشل الطباعة: نفس مسار الطباعة مرة تانية، ولو فشل
  /// برضه بنعرض معاينة الإيصال عشان الإيصال يبقى في إيد الكاشير.
  Future<void> _retryPrint(Receipt receipt, {required bool isOffline}) async {
    bool printed = false;
    try {
      printed = await ref.read(appPrintEngineProvider).printThermal(
            receipt: receipt,
            paperWidthDots: _thermalWidthDots(),
            logoBytes: await _loadLogoBytes(),
            style: _readStyle(),
            pulseDrawer: false,
          );
    } on Object catch (error, stackTrace) {
      AppLogger.error('POS payment dialog: retry print failed', error, stackTrace);
      printed = false;
    }
    if (printed) {
      await _openDrawerAfterPrint();
      return;
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) => PosReceiptDialog(
        receipt: receipt,
        isOffline: isOffline,
      ),
    );
  }

  Future<Uint8List?> _loadLogoBytes() async {
    final settings = ref.read(companySettingsProvider).valueOrNull;
    if (settings == null || settings.companyId.isEmpty) return null;
    try {
      return await const CompanyLogoLoader().load(
        companyId: settings.companyId,
        logoUrl: settings.logoUrl,
      );
    } on Object catch (error, stackTrace) {
      AppLogger.error('POS payment dialog: handled failure', error, stackTrace);
      return null;
    }
  }

  PrintStyleSettings _readStyle() {
    final settings = ref.read(companySettingsProvider).valueOrNull;
    if (settings == null) return const PrintStyleSettings.defaults();
    return PrintStyleSettings.fromCompanySettings(settings);
  }

  int _thermalWidthDots() {
    final size = ref.read(posPaperSizeProvider).valueOrNull ??
        PosPreferences.defaultPaperSize;
    return size == ReceiptPaperSize.mm58 ? 384 : 576;
  }

  /// محتويات الكرتونة للسطور، من صفوف الفاتورة المحفوظة بعد ما تتأكد.
  ///
  /// لو القراءة فشلت أو الوقت عدّى، بنرجع لمكوّنات السلة: أحسن من سطر ناقص،
  /// والسلة لسه ما اتصفّرتش في اللحظة دي.
  Future<Map<String, String>> _contentsByLineForSale(String saleId) async {
    try {
      final List<SaleItem> items = await ref
          .read(salesRepositoryProvider)
          .listSaleItems(saleId)
          .timeout(const Duration(seconds: 8));
      if (items.isEmpty) return contentsByLineFromCart(_cart.lines);
      return contentsByLineFromSaleItems(
        items: items,
        productNames: <String, String>{
          for (final Product product
              in ref.read(productsProvider).valueOrNull ?? const <Product>[])
            product.id: product.name,
        },
        unitNames: <String, String>{
          for (final Unit unit
              in ref.read(unitsProvider).valueOrNull ?? const <Unit>[])
            unit.id: unit.name,
        },
      );
    } on Object {
      return contentsByLineFromCart(_cart.lines);
    }
  }

  Receipt _buildReceipt({
    required String saleId,
    required String? invoiceNumber,
    required DateTime saleDate,
    required CompanyContextState contextState,
    Sale? confirmedSale,
    double balancePaidInThisSale = 0,
    /// محتويات كل سطر كرتونة، مفتاحها [receiptLineKey]. فاضية = مفيش كرتونة.
    Map<String, String> contentsByLine = const <String, String>{},
  }) {
    final cashierName = ref.read(userProfileProvider).valueOrNull?.fullName;

    String? customerAddress;
    String? customerPhone;
    if (_cart.customerId != null) {
      final AsyncValue<List<Customer>> customersAsync =
          ref.read(customersProvider);
      final List<Customer>? customers = customersAsync.valueOrNull;
      if (customers != null) {
        final Customer? customer = customers.cast<Customer?>().firstWhere(
              (Customer? c) => c?.id == _cart.customerId,
              orElse: () => null,
            );
        if (customer != null) {
          customerAddress = customer.address;
          customerPhone = customer.phone;
        }
      }
    }

    final double totalPaid = _isCredit ? 0 : _totalPaid;
    // الباقي اللي بيرجع كاش مبيقلّلش من اللي اتحصّل من العميل.
    final double settledAmount =
        settledPaidAmount(tendered: totalPaid, changeDue: _changeDue);
    // نفس الأرقام اللي شاشة الفاتورة وإعادة الطباعة بيقروا: snapshot الفاتورة
    // لو موجود، وإلا حساب السلة (بيعة أوفلاين ملهاش صف على السيرفر).
    final ReceiptBalance balance = receiptBalanceFor(
      hasCustomer: _cart.hasCustomer,
      confirmedSale: confirmedSale,
      cartCustomerBalance: _cart.customerBalance,
      saleTotal: _saleTotal,
      settledAmount: settledAmount,
      balancePaidInThisSale: balancePaidInThisSale,
    );

    return Receipt(
      saleId: saleId,
      invoiceNumber: invoiceNumber,
      dateTime: saleDate,
      companyName: contextState.currentCompany?.name ?? '—',
      branchName: contextState.currentBranch?.name ?? '—',
      companyAddress: contextState.currentCompany?.address,
      companyPhone: contextState.currentCompany?.phone,
      companyTaxNumber: contextState.currentCompany?.taxNumber,
      companyCommercialRegister:
          contextState.currentCompany?.commercialRegister,
      showTaxNumberOnPrint: ref.read(showTaxNumberOnPrintProvider),
      showCommercialRegisterOnPrint:
          ref.read(showCommercialRegisterOnPrintProvider),
      showCurrencySymbol: ref.read(showCurrencySymbolProvider),
      showQrOnPrint: ref.read(showQrOnPrintProvider),
      lines: <ReceiptLine>[
        for (final PosCartLine line in _cart.lines)
          ReceiptLine(
            productName: line.productName,
            unitName: line.unitName,
            quantity: line.quantity,
            unitPrice: line.unitPrice,
            lineTotal: line.lineTotal,
            // نفس نص إعادة الطباعة: من صفوف الفاتورة المحفوظة.
            contentsLabel: contentsByLine[
                receiptLineKey(line.productId, line.unitId)],
          ),
      ],
      subtotal: _cart.subtotal,
      discount: _cart.discount,
      taxAmount: _totals.taxAmount,
      total: _saleTotal,
      paidAmount: settledAmount,
      changeDue: _changeDue,
      payments: _isCredit
          ? const <ReceiptPayment>[]
          : <ReceiptPayment>[
              for (final PosPaymentEntry entry in _payments)
                if (entry.amount > 0)
                  ReceiptPayment(
                    method: entry.method,
                    amount: entry.amount,
                  ),
            ],
      customerName: _cart.customerName,
      customerAddress: customerAddress,
      customerPhone: customerPhone,
      cashierName: cashierName,
      previousBalance: balance.previousBalance,
      newBalance: balance.newBalance,
      footer: ref.read(receiptFooterProvider),
    );
  }

  // ---------------------------------------------------------------------------
  // Pieces shared by the phone sheet and the desktop dialog
  // ---------------------------------------------------------------------------

  Widget _headerRow(BuildContext context, {required bool withHandle}) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (withHandle) ...<Widget>[
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: scheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.s12),
        ],
        Row(
          children: <Widget>[
            Text(L10n.current.payment, style: theme.textTheme.titleLarge),
            const Spacer(),
            IconButton(
              onPressed:
                  _isSubmitting ? null : () => Navigator.of(context).pop(false),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      ],
    );
  }

  /// فاصل رفيع بين بلوك الإجماليات وبلوك طرق الدفع — نفس لون الحدود.
  Widget _sectionDivider(ColorScheme scheme) =>
      Divider(height: 1, thickness: 1, color: scheme.outlineVariant);

  Widget _modeSwitch() {
    // «آجل» مش بيظهر لو الإعداد مقفول أو مفيش عميل محفوظ: الزر اللي بيضغط
    // ويترفض أسوأ من زر مش ظاهر مع سبب مكتوب.
    final bool creditEnabled = ref.watch(allowCreditSaleProvider);
    if (!creditEnabled || !_cart.hasCustomer) {
      return PosInfoBanner(
        icon: Icons.info_outline,
        message: creditEnabled
            ? L10n.current.aCreditSaleNeedsASavedCustomer
            : L10n.current.creditSaleDisabled,
      );
    }

    return SegmentedButton<bool>(
      segments: <ButtonSegment<bool>>[
        ButtonSegment<bool>(
          value: false,
          label: Text(L10n.current.pay),
          icon: Icon(Icons.payments_outlined, size: 16),
        ),
        ButtonSegment<bool>(
          value: true,
          label: Text(L10n.current.credit),
          icon: Icon(Icons.schedule, size: 16),
        ),
      ],
      selected: <bool>{_isCredit},
      // مش بنعطّله وقت الحفظ: التعطيل بيمسح لون التحديد والكاشير بيشوف
      // «دفع» بيضا ومش عارف هو مختار إيه. بنتجاهل الضغط بدل ما نعطّل.
      onSelectionChanged: (Set<bool> s) {
              if (_isSubmitting) return;
              if (s.first) {
                _selectCredit();
              } else {
                _selectPayNow();
              }
            },
      style: SegmentedButton.styleFrom(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.meta,
        // المقسّم «دفع / آجل» تيل زي التصميم المعتمد.
        selectedBackgroundColor: AppColors.tealAction,
        selectedForegroundColor: AppColors.onAction,
        side: const BorderSide(color: AppColors.posFieldBorder),
      ),
    );
  }

  Widget _paymentsSection(ThemeData theme) {
    // آجل: مفيش طرق دفع ومفيش شرح. محمد: «النصوص الأساسية فقط» — الكاشير
    // عارف إن الآجل على حساب العميل، والمبلغ ظاهر قدامه فوق.
    if (_isCredit) {
      return const SizedBox.shrink();
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(L10n.current.paymentMethods, style: theme.textTheme.labelLarge),
        const SizedBox(height: AppSpacing.s8),
        for (int i = 0; i < _payments.length; i++) ...<Widget>[
          PosPaymentEntryCard(
            entry: _payments[i],
            index: i,
            canRemove: _payments.length > 1,
            enabled: !_isSubmitting,
            onMethodChanged: (String m) => _updateMethod(i, m),
            onAmountChanged: (String v) => _updateAmount(i, v),
            onRemove: () => _removePayment(i),
            // الزرار قافل لحد ما الكاشير يكتب مبلغ — نقول له السبب تحت الخانة.
            amountHelper: _totalPaid <= 0.01
                ? L10n.current.enterTheAmountToCompleteTheSale
                : null,
          ),
          const SizedBox(height: AppSpacing.s8),
        ],
        CustomPaint(
          painter: const PosDashedBorderPainter(
            color: AppColors.posFieldBorder,
            radius: AppRadius.r12,
          ),
          child: TextButton.icon(
            onPressed: _isSubmitting ? null : _addPayment,
            icon: const Icon(Icons.add, size: 18),
            label: Text(L10n.current.addAPaymentMethod),
          ),
        ),
        const SizedBox(height: AppSpacing.s8),
        PosRemainingIndicator(
          remaining: _remaining,
          overpay: _overpay,
          totalPaid: _totalPaid,
          hasNoDue: _hasNoDue,
          hasCustomer: _cart.hasCustomer,
          excessToBalance: _excessToBalance,
          // «المتبقي» بقى في المربع (الصف الذهبي)، فالسطر تحت تكرار.
          showRemainingLine: false,
        ),
        if (_cart.hasCustomer && _overpay > 0.01) ...<Widget>[
          const SizedBox(height: AppSpacing.s8),
          PosExcessChoice(
            amount: _overpay,
            toBalance: _excessToBalance,
            enabled: !_isSubmitting,
            onChanged: (bool value) => setState(() => _excessToBalance = value),
          ),
        ],
      ],
    );
  }

  Widget _errorSection(String? displayError) {
    if (_refreshFailure) {
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.s12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            PosErrorBanner(
              message:
                  L10n.current.saleRecordedButSomeDataCouldNotBeRefreshedDoNotS,
            ),
            const SizedBox(height: AppSpacing.s8),
            AppButton(
              label: _isRefreshingAfterSale
                  ? L10n.current.refreshing
                  : L10n.current.refreshTheDataAgain,
              icon: Icons.refresh,
              isLoading: _isRefreshingAfterSale,
              onPressed:
                  _isRefreshingAfterSale ? null : _refreshAfterConfirmedSale,
            ),
          ],
        ),
      );
    }

    if (displayError == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.s12),
      child: _serverFailure == SalesFailureType.shiftRequired
          ? const CashShiftRequiredBanner()
          : PosErrorBanner(message: displayError),
    );
  }

  Widget _submitSection(bool canSubmit) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (_windowsLayout) ...<Widget>[
          PosPrintToggle(
            value: _printReceipt,
            enabled: !_isSubmitting,
            onChanged: (bool value) => setState(() => _printReceipt = value),
          ),
          const SizedBox(height: AppSpacing.s10),
        ],
        // التصميم المعتمد: زرار واحد «إتمام»، سبينر جوّه الزرار، ومفيش أي
        // حالة وسيطة بين الضغط و«تم البيع».
        PosCompleteSaleButton(
          loading: _isSubmitting,
          onPressed: canSubmit ? _submit : null,
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Layouts
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final double keyboardInset = MediaQuery.viewInsetsOf(context).bottom;

    final String? validationError = _validationError();
    final String? failureMessage = _failureText();
    final String? displayError =
        failureMessage ?? (_touchedPayment ? validationError : null);
    final bool canSubmit = !_isSubmitting &&
        !_refreshFailure &&
        _confirmedSale == null &&
        validationError == null &&
        !_isBlockingFailure;

    final Widget balancesCard = PosTotalsCard(
      saleTotal: _saleTotal,
      customerBalance: _cart.customerBalance,
      hasCustomer: _cart.hasCustomer,
      paidAmount: _isCredit ? 0 : _totalPaid,
      remaining: _isCredit ? _settlementTotal : _remaining,
      desktopStyle: _windowsLayout,
    );

    if (widget.modal) {
      return Padding(
        padding: EdgeInsets.only(bottom: keyboardInset),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            // لو الكاشير صغّر نافذة البرنامج: عمود واحد بدل الاتنين، عشان
            // الخانات متبقاش مضغوطة.
            final bool twoColumns = constraints.maxWidth >= 700;

            final Widget balancesColumn = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                balancesCard,
                const SizedBox(height: AppSpacing.s14),
                _sectionDivider(scheme),
                const SizedBox(height: AppSpacing.s14),
                _modeSwitch(),
              ],
            );

            final Widget paymentsColumn = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _paymentsSection(theme),
                _errorSection(displayError),
              ],
            );

            return SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.s28, 22, AppSpacing.s28, AppSpacing.s24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _headerRow(context, withHandle: false),
                    buildSheetError(),
                    const SizedBox(height: AppSpacing.s16),
                    PosCustomerRow(customerName: _cart.customerName),
                    const SizedBox(height: AppSpacing.s14),
                    if (twoColumns)
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Expanded(flex: 5, child: balancesColumn),
                            const SizedBox(width: AppSpacing.s28),
                            Expanded(
                              flex: 4,
                              // المبلغ والطباعة والزر في نفس العمود: الطباعة
                              // والزر ملزوقين تحت خالص، فالنافذة تبان مليانة.
                              child: Column(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  paymentsColumn,
                                  if (_confirmedSale == null)
                                    _submitSection(canSubmit),
                                ],
                              ),
                            ),
                          ],
                        ),
                      )
                    else ...<Widget>[
                      balancesColumn,
                      const SizedBox(height: AppSpacing.s18),
                      paymentsColumn,
                      if (_confirmedSale == null) ...<Widget>[
                        const SizedBox(height: AppSpacing.s18),
                        _submitSection(canSubmit),
                      ],
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(20),
          ),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.s16, AppSpacing.s12, AppSpacing.s16, AppSpacing.s16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _headerRow(context, withHandle: true),
                  buildSheetError(),
                  PosCustomerRow(customerName: _cart.customerName),
                  const SizedBox(height: AppSpacing.s12),
                  balancesCard,
                  const SizedBox(height: AppSpacing.s16),
                  _modeSwitch(),
                  const SizedBox(height: AppSpacing.s16),
                  _paymentsSection(theme),
                  _errorSection(displayError),
                  const SizedBox(height: AppSpacing.s20),
                  if (_confirmedSale == null) _submitSection(canSubmit),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// Localization
// ============================================================================

String posFailureMessageFor(SalesFailureType type) => switch (type) {
      SalesFailureType.network =>
        L10n.current.couldNotReachTheServerCheckYourInternetConnectio,
      SalesFailureType.unauthorized =>
        L10n.current.theSessionHasExpiredSignInAgain,
      SalesFailureType.notFound => L10n.current.theInvoiceDoesNotExist,
      SalesFailureType.invalidStatusTransition =>
        L10n.current.thisCannotBeDoneInTheCurrentState,
      SalesFailureType.emptySale => L10n.current.aSaleNeedsAtLeastOneLine,
      SalesFailureType.invoiceNumberConflict => L10n.current.thatInvoiceNumberIsAlreadyUsed,
      SalesFailureType.customerNotFound =>
        L10n.current.aCreditSaleNeedsASavedCustomer,
      SalesFailureType.branchNotFound => L10n.current.theBranchIsNotAvailablePickItAgain,
      SalesFailureType.productNotFound =>
        L10n.current.oneOfTheProductsIsNotAvailableRemoveItAndTryAgai,
      SalesFailureType.unitNotFound => L10n.current.oneOfTheUnitsIsNotAvailable,
      SalesFailureType.insufficientStock =>
        L10n.current.notEnoughStockLowerTheQuantityOrRefreshTheStock,
      SalesFailureType.invalidPayment =>
        L10n.current.thatPaymentIsNotValidCheckTheAmountAndTheMethod,
      SalesFailureType.shiftRequired =>
        L10n.current.cashCannotBeRecordedWithoutAnOpenShiftOpenAShift,
      SalesFailureType.paymentLegsMissing =>
        L10n.current.thisInvoiceHasNoPaymentsRecordedEnterThePaymentsFirst,
      SalesFailureType.shiftPreviousDayOpen =>
        L10n.current.aShiftFromAnEarlierDayIsStillOpenCloseItFirstCou,
      SalesFailureType.refreshFailed =>
        L10n.current.saleRecordedButTheDataCouldNotBeRefreshedDoNotSe,
      SalesFailureType.invalidResponse =>
        L10n.current.couldNotReadTheDataTryAgain,
      SalesFailureType.serverOutOfDate =>
        L10n.current.theServerIsBehindTheAppTryAgain,
      SalesFailureType.offlineNotReady =>
        L10n.current.theAppNeedsOneOnlineOpen,
      SalesFailureType.storageFull =>
        L10n.current.theSaleWasNotSavedNoStorage,
      SalesFailureType.unknown => L10n.current.theSaleDidNotGoThroughTryAgain,
    };
