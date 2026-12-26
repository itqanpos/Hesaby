// lib/features/pos/presentation/widgets/pos_actions_sheet.dart

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../sales/domain/entities/sale_entities.dart';
import '../../../sales/presentation/dialogs/customer_payment_dialog.dart';
import '../../../sales/presentation/providers/sales_providers.dart';
import '../../../sales/presentation/services/sale_print_actions.dart';
import '../../../sales/presentation/pages/sale_return_form_page.dart'; // ⬅️ استيراد شاشة المرتجع الجديدة
import '../../data/services/pdf_receipt_builder.dart';
import '../../data/services/pos_preferences.dart';
import '../../data/held_cart_store.dart';
import '../../domain/entities/pos_cart.dart';
import '../dialogs/pos_print_settings_sheet.dart';
import '../state/pos_providers.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../shared/layouts/page_action.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../dialogs/pos_invoice_lines_dialog.dart';

/// Opens the POS actions menu — نفس منيو ⋮ اللي في هيدر الفواتير.
///
/// كان شيت من تحت بعنوان «خيارات» فيه ٧ صفوف بأيقونات ووصف؛ بقى منيو صغيرة
/// من فوق بنفس مكوّن [showPageActionsMenu] ونفس المقاسات. العناصر غير
/// المتاحة بتفضل ظاهرة ومقفولة، والوصف الطويل اتشال لأن مكانه الشاشة اللي
/// بتفتح. سطر «الحفظ يطبق على الجلسة الحالية فقط» بقى آخر بند (معطّل) عشان
/// المعلومة ما تضيعش.
Future<void> showPosActionsSheet({
  required BuildContext context,
  required WidgetRef ref,
  BuildContext? anchor,
}) async {
  await showPageActionsMenu(
    context: context,
    anchorContext: anchor ?? context,
    actions: const _PosActions().build(context, ref),
  );
}

/// السلة المعلّقة: بتتحفظ على الجهاز، وبترجع أول ما الشاشة تفتح.
class HeldCartNotifier extends Notifier<PosCart?> {
  @override
  PosCart? build() {
    // القراءة من الجهاز مش async في `build`، فبنحمّل بعد أول بناء.
    unawaited(_hydrate());
    return null;
  }

  Future<void> _hydrate() async {
    final PosCart? stored = await HeldCartStore.load();
    if (stored != null && state == null) {
      state = stored;
    }
  }

  /// بيعلّق [cart] ويحفظها على الجهاز.
  Future<void> hold(PosCart cart) async {
    state = cart;
    await HeldCartStore.save(cart);
  }

  /// بيمسح السلة المعلّقة من الذاكرة ومن الجهاز.
  Future<void> clear() async {
    state = null;
    await HeldCartStore.save(null);
  }
}

final NotifierProvider<HeldCartNotifier, PosCart?> heldCartProvider =
    NotifierProvider<HeldCartNotifier, PosCart?>(HeldCartNotifier.new);

/// بيبني إجراءات «خيارات» نقطة البيع كداتا للمنيو المشترك.
///
/// ⚠️ **ممنوع `Navigator.pop()` جوه أي إجراء.** [showPageActionsMenu] بيقفل
/// القائمة بنفسه قبل ما ينادي `onSelected`، فالـpop الزيادة كان بيقفل شاشة
/// نقطة البيع نفسها — ولما تكون هي المسار الوحيد (من السايد بار أو من كارت
/// الرئيسية) الستاك بيفضل فاضي والشاشة تبقى سودا. لو الإجراء محتاج يقفل حاجة
/// تانية، يقفلها بسياقها هي، مش بسياق الشاشة.
class _PosActions {
  const _PosActions();

  /// الإجراءات الثمانية: سبعة زي الشيت القديم + سطر «الحفظ للجلسة» كبند
  /// معطّل في الآخر.
  List<PageAction> build(BuildContext context, WidgetRef ref) {
    final PosCart cart = ref.read(posCartProvider);
    final PosCart? heldCart = ref.read(heldCartProvider);
    final ReceiptPaperSize size = ref.read(posPaperSizeProvider).valueOrNull ??
        PosPreferences.defaultPaperSize;
    final bool canCollect =
        cart.customerName != null && cart.customerBalance > 0;
    // آخر فاتورة تتطبع تاني: القايمة مرتبة بالأحدث، وأول عنصر هو آخر فاتورة.
    // لو مفيش فواتير الزرار مقفول، والسبب مكتوب في الـtooltip.
    final List<Sale>? sales = ref.read(salesProvider).valueOrNull;
    final bool canReprint = posHasReprintableSale(sales);

    return <PageAction>[
      PageAction(
        icon: Icons.payments_outlined,
        label: L10n.current.collectFromCustomer,
        isEnabled: canCollect,
        onSelected: () => _openCustomerPayment(context, ref, cart),
      ),
      PageAction(
        icon: Icons.print_outlined,
        label: L10n.current.printSettings,
        tooltip: L10n.current.currentPaperSize(_labelOf(size)),
        onSelected: () => _openPrintSettings(context),
      ),
      PageAction(
        icon: Icons.pause_circle_outline,
        label: L10n.current.holdInvoice,
        isEnabled: cart.isNotEmpty,
        onSelected: () => _holdCart(context, ref),
      ),
      PageAction(
        icon: Icons.shopping_bag_outlined,
        label: L10n.current.restoreCart,
        isEnabled: heldCart != null,
        onSelected: () => _restoreCart(context, ref),
      ),
      PageAction(
        icon: Icons.receipt_long_outlined,
        label: L10n.current.currentInvoice,
        isEnabled: cart.isNotEmpty,
        onSelected: () => _viewCurrentReceipt(context, ref),
      ),
      PageAction(
        icon: Icons.history_outlined,
        label: L10n.current.reprintReceipt,
        isEnabled: canReprint,
        tooltip: canReprint ? null : L10n.current.noEarlierInvoices,
        onSelected: () => _reprintLastReceipt(context, ref),
      ),
      PageAction(
        icon: Icons.assignment_return_outlined,
        label: L10n.current.createAReturnInvoice,
        onSelected: () => _openReturns(context),
      ),
    ];
  }

  // ---------------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------------

  void _openPrintSettings(BuildContext context) {
    showPosPrintSettingsSheet(context: context);
  }

  Future<void> _openCustomerPayment(
    BuildContext context,
    WidgetRef ref,
    PosCart cart,
  ) async {
    final String? customerId = cart.customerId;
    final String? customerName = cart.customerName;
    if (customerId == null || customerName == null) {
      return;
    }

    final Customer? updated = await showCustomerPaymentDialog(
      context: context,
      customerId: customerId,
      customerName: customerName,
      currentBalance: cart.customerBalance,
    );

    if (updated == null || !context.mounted) {
      return;
    }

    ref.read(posCartProvider.notifier).updateCustomerBalance(updated.balance);

    showAppMessage(
      context,
      L10n.current.paymentRecorded,
      kind: AppMessageKind.success,
    );
  }

  /// بيعلّق السلة الحالية (وبيحفظها على الجهاز) ثم يفرغ السلة.
  Future<void> _holdCart(BuildContext context, WidgetRef ref) async {
    final PosCart cart = ref.read(posCartProvider);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    await ref.read(heldCartProvider.notifier).hold(cart);
    ref.read(posCartProvider.notifier).reset();
    // القائمة بتقفل نفسها جوه showPageActionsMenu، فمفيش pop هنا. بنمسك
    // الـmessenger قبل الـawait عشان الرسالة تظهر على الشاشة اللي فاضلة.
    showAppMessageWith(
      messenger,
      scheme,
      L10n.current.invoiceHeld,
      kind: AppMessageKind.success,
    );
  }

  /// يستعيد السلة المعلقة.
  Future<void> _restoreCart(BuildContext context, WidgetRef ref) async {
    final PosCart? heldCart = ref.read(heldCartProvider);
    if (heldCart == null) return;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    ref.read(posCartProvider.notifier).restore(heldCart);
    await ref.read(heldCartProvider.notifier).clear();
    showAppMessageWith(
      messenger,
      scheme,
      L10n.current.heldCartRestored,
      kind: AppMessageKind.success,
    );
  }

  Future<void> _viewCurrentReceipt(BuildContext context, WidgetRef ref) async {
    final cart = ref.read(posCartProvider);

    await showPosInvoiceLinesDialog(context: context, cart: cart);
  }

  /// إعادة طباعة آخر فاتورة اتسجلت.
  ///
  /// نفس مسار الطباعة اللي بيشتغل بعد البيع — نفس المحرك ونفس الإيصال المبني
  /// من صف الفاتورة — بس على فاتورة قديمة والدرج مايتفتحش. قبل كده الزرار كان
  /// بيفتح ديالوج «آخر إيصال» وبعدين `TODO` مفيش بعده: يقفل وميطبعش حاجة.
  Future<void> _reprintLastReceipt(BuildContext context, WidgetRef ref) async {
    final List<Sale>? sales = ref.read(salesProvider).valueOrNull;
    if (!posHasReprintableSale(sales)) {
      showAppMessage(context, L10n.current.noEarlierInvoices);
      return;
    }
    final Sale lastSale = sales!.first;

    final PosReprintResult result = await reprintSaleReceipt(
      ref: ref,
      sale: lastSale,
    );
    if (!context.mounted) return;

    switch (result) {
      case PosReprintResult.printed:
        showAppMessage(context, L10n.current.receiptSentToPrinter);
      case PosReprintResult.noPrinter:
        showAppError(context, L10n.current.noSavedPrinterConnectOneFirst);
      case PosReprintResult.noItems:
        showAppError(context, L10n.current.theInvoiceHasNoLinesToPrint);
      case PosReprintResult.printFailed:
        showAppError(context, L10n.current.couldNotPrintTheReceipt);
    }
  }

  // ⬇️ تم تعديل الدالة لتفتح شاشة المرتجع الجديدة
  Future<void> _openReturns(BuildContext context) async {
    // فتح الشاشة المستقلة للمرتجع
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => const SaleReturnFormPage(),
      ),
    );
  }

  static String _labelOf(ReceiptPaperSize size) {
    switch (size) {
      case ReceiptPaperSize.mm58:
        return L10n.current.t58Mm;
      case ReceiptPaperSize.mm80:
        return L10n.current.t80Mm;
      case ReceiptPaperSize.a4:
        return 'A4';
    }
  }
}

