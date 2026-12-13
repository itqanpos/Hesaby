// lib/features/purchases/presentation/pages/purchase_detail_desktop_layout.dart

import 'package:flutter/material.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_chrome.dart';
import '../../../../shared/desktop/desktop_controls.dart';
import '../../../../shared/desktop/desktop_tokens.dart';
import '../../domain/entities/purchase.dart';
import '../../domain/entities/purchase_item.dart';
import '../../domain/entities/supplier_payment.dart';
import '../widgets/purchase_detail_cards.dart';
import '../widgets/purchase_payments_card.dart';

/// تفاصيل فاتورة الشراء على الديسكتوب: توب بار فيه كل الإجراءات،
/// والبنود في عمود واسع والإجماليات والدفعات في عمود جانبي.
class PurchaseDetailDesktopLayout extends StatelessWidget {
  const PurchaseDetailDesktopLayout({
    super.key,
    required this.purchase,
    required this.supplierName,
    required this.items,
    required this.productNames,
    required this.unitNames,
    required this.manualPayments,
    required this.totalPaid,
    required this.remaining,
    required this.isBusy,
    required this.onBack,
    required this.onPrint,
    required this.onEdit,
    required this.onConfirm,
    required this.onCancel,
    required this.onAddPayment,
  });

  final Purchase purchase;
  final String supplierName;
  final List<PurchaseItem> items;
  final Map<String, String> productNames;
  final Map<String, String> unitNames;
  final List<SupplierPayment> manualPayments;
  final double totalPaid;
  final double remaining;
  final bool isBusy;
  final VoidCallback onBack;
  final VoidCallback onPrint;
  final VoidCallback onEdit;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;
  final VoidCallback onAddPayment;

  static DeskBadge _statusBadge(String status) => switch (status) {
        PurchaseStatus.draft => const DeskBadge(
            label: 'مسودة',
            color: DeskTokens.amber,
            background: DeskTokens.amberSoft,
          ),
        PurchaseStatus.confirmed => const DeskBadge(
            label: 'معتمدة',
            color: DeskTokens.green,
            background: DeskTokens.greenSoft,
          ),
        PurchaseStatus.cancelled => const DeskBadge(
            label: 'ملغاة',
            color: DeskTokens.red,
            background: DeskTokens.redSoft,
          ),
        _ => const DeskBadge(
            label: 'غير معروفة',
            color: DeskTokens.muted,
            background: Color(0xFFF3F6F5),
          ),
      };

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        DeskTokens.pagePadding,
        DeskTokens.gap,
        DeskTokens.pagePadding,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DeskTopBar(
            title: purchase.hasInvoiceNumber
                ? 'فاتورة شراء ${purchase.invoiceNumber}'
                : 'فاتورة شراء',
            subtitle: '$supplierName · ${AppFormatters.date(purchase.purchaseDate)}',
            chips: <Widget>[_statusBadge(purchase.status)],
            actions: <Widget>[
              DeskIconAction(
                icon: Icons.arrow_forward,
                tooltip: 'رجوع',
                onPressed: onBack,
              ),
              DeskIconAction(
                icon: Icons.print_outlined,
                tooltip: 'طباعة',
                onPressed: isBusy ? null : onPrint,
              ),
              if (purchase.canEdit)
                DeskIconAction(
                  icon: Icons.edit_outlined,
                  tooltip: 'تعديل',
                  label: 'تعديل',
                  onPressed: isBusy ? null : onEdit,
                ),
              if (purchase.canTransition)
                DeskIconAction(
                  icon: Icons.cancel_outlined,
                  tooltip: 'إلغاء الفاتورة',
                  label: 'إلغاء',
                  onPressed: isBusy ? null : onCancel,
                ),
              if (purchase.isDraft)
                DeskPrimaryButton(
                  label: 'اعتماد',
                  icon: Icons.check_circle_outline,
                  onPressed: isBusy ? null : onConfirm,
                ),
            ],
          ),
          const SizedBox(height: DeskTokens.gap),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: DeskTokens.gap),
                    child: PurchaseItemsCard(
                      items: items,
                      productNames: productNames,
                      unitNames: unitNames,
                    ),
                  ),
                ),
                const SizedBox(width: DeskTokens.gap),
                SizedBox(
                  width: DeskTokens.detailWidth,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: DeskTokens.gap),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        PurchaseHeaderCard(
                          purchase: purchase,
                          supplierName: supplierName,
                        ),
                        const SizedBox(height: DeskTokens.gap),
                        PurchaseTotalsCard(purchase: purchase),
                        const SizedBox(height: DeskTokens.gap),
                        PurchasePaymentsCard(
                          supplierName: supplierName,
                          purchaseTotal: purchase.total,
                          initialPaidAmount: purchase.paidAmount,
                          initialPaymentMethod: purchase.paymentMethod,
                          payments: manualPayments,
                          totalPaid: totalPaid,
                          remaining: remaining,
                          canPay: !purchase.isCancelled,
                          onAddPayment: onAddPayment,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const DeskKeyBar(
            hints: <DeskKeyHint>[
              DeskKeyHint('Esc', 'رجوع'),
              DeskKeyHint('F5', 'تحديث'),
            ],
          ),
        ],
      ),
    );
  }
}
