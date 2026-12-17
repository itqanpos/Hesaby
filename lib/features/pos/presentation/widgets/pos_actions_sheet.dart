// lib/features/pos/presentation/widgets/pos_actions_sheet.dart

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../sales/domain/entities/sale_entities.dart';
import '../../../sales/presentation/dialogs/customer_payment_dialog.dart';
import '../../../sales/presentation/providers/sales_providers.dart';
import '../../../sales/presentation/pages/sale_return_form_page.dart'; // ⬅️ استيراد شاشة المرتجع الجديدة
import '../../data/services/pdf_receipt_builder.dart';
import '../../data/services/pos_preferences.dart';
import '../../data/held_cart_store.dart';
import '../../domain/entities/pos_cart.dart';
import '../dialogs/pos_print_settings_sheet.dart';
import '../state/pos_providers.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../shared/layouts/page_action.dart';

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
class _PosActions {
  const _PosActions();

  static NumberFormat get _money => NumberFormat.currency(
    locale: 'en_US',
    symbol: '${AppFormatters.currencySymbol} ',
    decimalDigits: 2,
  );

  /// الإجراءات الثمانية: سبعة زي الشيت القديم + سطر «الحفظ للجلسة» كبند
  /// معطّل في الآخر.
  List<PageAction> build(BuildContext context, WidgetRef ref) {
    final PosCart cart = ref.read(posCartProvider);
    final PosCart? heldCart = ref.read(heldCartProvider);
    final ReceiptPaperSize size = ref.read(posPaperSizeProvider).valueOrNull ??
        PosPreferences.defaultPaperSize;
    final bool canCollect =
        cart.customerName != null && cart.customerBalance > 0;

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
        onSelected: () => _reprintLastReceipt(context, ref),
      ),
      PageAction(
        icon: Icons.assignment_return_outlined,
        label: L10n.current.createAReturnInvoice,
        onSelected: () => _openReturns(context),
      ),
      PageAction(
        icon: Icons.info_outline,
        label: 'الحفظ لهذه الجلسة فقط',
        isEnabled: false,
        onSelected: () {},
      ),
    ];
  }

  // ---------------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------------

  void _openPrintSettings(BuildContext context) {
    Navigator.of(context).pop();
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

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(L10n.current.paymentRecorded)),
      );
  }

  /// بيعلّق السلة الحالية (وبيحفظها على الجهاز) ثم يفرغ السلة.
  Future<void> _holdCart(BuildContext context, WidgetRef ref) async {
    final PosCart cart = ref.read(posCartProvider);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final NavigatorState navigator = Navigator.of(context);
    await ref.read(heldCartProvider.notifier).hold(cart);
    ref.read(posCartProvider.notifier).reset();
    navigator.pop();
    // الرسالة بعد الـpop كانت بتتنادى على context اتشال من الشجرة، فماكانتش
    // بتظهر خالص. بنمسك الـmessenger قبل الـpop.
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(L10n.current.invoiceHeld)));
  }

  /// يستعيد السلة المعلقة.
  Future<void> _restoreCart(BuildContext context, WidgetRef ref) async {
    final PosCart? heldCart = ref.read(heldCartProvider);
    if (heldCart == null) return;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final NavigatorState navigator = Navigator.of(context);
    ref.read(posCartProvider.notifier).restore(heldCart);
    await ref.read(heldCartProvider.notifier).clear();
    navigator.pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(L10n.current.heldCartRestored)));
  }

  Future<void> _viewCurrentReceipt(BuildContext context, WidgetRef ref) async {
    final cart = ref.read(posCartProvider);
    if (cart.isEmpty) return;

    Navigator.of(context).pop();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(L10n.current.currentInvoiceLines),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: cart.lines.length,
            itemBuilder: (ctx, i) {
              final line = cart.lines[i];
              return ListTile(
                title: Text(line.productName),
                subtitle: Text(
                  '${_money.format(line.unitPrice)} × ${line.quantity} ${line.unitName}',
                ),
                trailing: Text(_money.format(line.lineTotal)),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(L10n.current.close),
          ),
        ],
      ),
    );
  }

  Future<void> _reprintLastReceipt(BuildContext context, WidgetRef ref) async {
    final salesAsync = ref.read(salesProvider);
    final sales = salesAsync.valueOrNull;
    if (sales == null || sales.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L10n.current.noEarlierInvoices)),
      );
      return;
    }

    final lastSale = sales.first;
    Navigator.of(context).pop();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(L10n.current.lastReceipt),
        content: Text(
          L10n.current.invoiceNumberNdate(
            lastSale.invoiceNumber ?? lastSale.id,
            _formatDate(lastSale.saleDate),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(L10n.current.cancel),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              // TODO: إعادة طباعة الإيصال
            },
            child: Text(L10n.current.reprint),
          ),
        ],
      ),
    );
  }

  // ⬇️ تم تعديل الدالة لتفتح شاشة المرتجع الجديدة
  Future<void> _openReturns(BuildContext context) async {
    final navigator = Navigator.of(context);
    navigator.pop(); // إغلاق القائمة السفلية
    
    if (!context.mounted) return;

    // فتح الشاشة المستقلة للمرتجع
    await navigator.push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => const SaleReturnFormPage(),
      ),
    );
  }

  static String _formatDate(DateTime date) {
    return DateFormat('yyyy/MM/dd HH:mm').format(date.toLocal());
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

