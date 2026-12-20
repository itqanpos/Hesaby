// lib/features/purchases/presentation/pages/purchase_detail_desktop_layout.dart

import 'package:flutter/material.dart';

import '../../../../shared/desktop/desktop_kit.dart';

import '../../../../core/utils/formatters.dart';
import '../../domain/entities/purchase.dart';
import '../../domain/entities/purchase_item.dart';
import '../../domain/entities/supplier_payment.dart';
import '../widgets/purchase_detail_cards.dart';
import '../widgets/purchase_payments_card.dart';
import '../widgets/purchase_support.dart';
import '../../../../app/theme/app_colors.dart';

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
    this.returns = 0,
    required this.isBusy,
    required this.onBack,
    required this.onPrint,
    required this.onEdit,
    required this.onConfirm,
    required this.onCancel,
    this.onDeleteDraft,
    required this.onAddPayment,
    this.onReturn,
  });

  final Purchase purchase;
  final String supplierName;
  final List<PurchaseItem> items;
  final Map<String, String> productNames;
  final Map<String, String> unitNames;
  final List<SupplierPayment> manualPayments;
  final double totalPaid;
  final double remaining;

  /// مرتجعات الشراء المؤكدة على الفاتورة — بتظهر في كارت الدفعات عشان
  /// يبان ليه المتبقي أقل من «الإجمالي − المدفوع».
  final double returns;
  final bool isBusy;
  final VoidCallback onBack;
  final VoidCallback onPrint;
  final VoidCallback onEdit;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;

  /// حذف المسودة نهائيًا (المسودة بس).
  final VoidCallback? onDeleteDraft;
  final VoidCallback onAddPayment;

  /// تسجيل مرتجع شراء على الفاتورة. بيظهر للفواتير المؤكدة بس — والودجت
  /// كان موجود في الشاشة الموبايل ومش موصول بالديسكتوب خالص.
  final VoidCallback? onReturn;

  static DeskBadge _statusBadge(String status) => switch (status) {
        PurchaseStatus.draft => const DeskBadge(
            label: 'مسودة',
            foreground: DeskColors.warning,
            background: DeskColors.warningBg,
          ),
        PurchaseStatus.confirmed => DeskBadge(
            // نفس كلمة الشاشة والورق: «مؤكدة» من [purchaseStatusLabel].
            label: purchaseStatusLabel(PurchaseStatus.confirmed),
            foreground: DeskColors.success,
            background: DeskColors.successBg,
          ),
        PurchaseStatus.cancelled => const DeskBadge(
            label: 'ملغاة',
            foreground: DeskColors.danger,
            background: DeskColors.dangerBg,
          ),
        _ => const DeskBadge(
            label: 'غير معروفة',
            foreground: DeskColors.neutral,
            background: Color(0xFFF3F6F5),
          ),
      };

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Desk.pagePadding,
        Desk.gap,
        Desk.pagePadding,
        AppSpacing.s0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DeskPageBar(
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
              if (purchase.isConfirmed && onReturn != null)
                DeskIconAction(
                  icon: Icons.keyboard_return_outlined,
                  tooltip: 'تسجيل مرتجع شراء',
                  label: 'مرتجع شراء',
                  onPressed: isBusy ? null : onReturn,
                ),
              if (purchase.isDraft && onDeleteDraft != null)
                DeskIconAction(
                  icon: Icons.delete_outline,
                  tooltip: 'حذف المسودة',
                  label: 'حذف',
                  onPressed: isBusy ? null : onDeleteDraft,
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
          const SizedBox(height: Desk.gap),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: Desk.gap),
                    child: PurchaseItemsCard(
                      items: items,
                      productNames: productNames,
                      unitNames: unitNames,
                    ),
                  ),
                ),
                const SizedBox(width: Desk.gap),
                SizedBox(
                  width: 382,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: Desk.gap),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        PurchaseHeaderCard(
                          purchase: purchase,
                          supplierName: supplierName,
                        ),
                        const SizedBox(height: Desk.gap),
                        PurchaseTotalsCard(purchase: purchase),
                        const SizedBox(height: Desk.gap),
                        PurchasePaymentsCard(
                          supplierName: supplierName,
                          purchaseTotal: purchase.total,
                          initialPaidAmount: purchase.paidAmount,
                          initialPaymentMethod: purchase.paymentMethod,
                          payments: manualPayments,
                          totalPaid: totalPaid,
                          remaining: remaining,
                          returns: returns,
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
            hints: <(String, String)>[
              ('Esc', 'رجوع'),
              ('F5', 'تحديث'),
            ],
          ),
        ],
      ),
    );
  }
}
