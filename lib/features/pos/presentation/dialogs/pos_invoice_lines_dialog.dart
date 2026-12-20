// lib/features/pos/presentation/dialogs/pos_invoice_lines_dialog.dart

import 'package:flutter/material.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../shared/widgets/invoice_items_table.dart';
import '../../domain/entities/pos_cart.dart';
import '../../domain/entities/pos_cart_line.dart';
import '../../../../app/theme/app_colors.dart';

/// ديالوج «بنود الفاتورة الحالية» في نقطة البيع.
///
/// كان بيعرض البنود كنص في ListTile؛ بقى نفس جدول «المنتجات» اللي في شاشة
/// تفاصيل الفاتورة (نفس الـwidget المشترك) وتحته ملخص الإجماليات، عشان
/// الكاشير يشوف اللي هيتطبع بنفس الشكل.
Future<void> showPosInvoiceLinesDialog({
  required BuildContext context,
  required PosCart cart,
}) {
  return showDialog<void>(
    context: context,
    builder: (BuildContext dialogContext) => _PosInvoiceLinesDialog(cart: cart),
  );
}

class _PosInvoiceLinesDialog extends StatelessWidget {
  const _PosInvoiceLinesDialog({required this.cart});

  final PosCart cart;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return AlertDialog(
      title: Text(L10n.current.currentInvoiceLines),
      contentPadding: const EdgeInsets.fromLTRB(AppSpacing.s16, AppSpacing.s8, AppSpacing.s16, AppSpacing.s8),
      content: SizedBox(
        width: double.maxFinite,
        child: ConstrainedBox(
          // الجدول + الملخص بيكبروا مع عدد البنود؛ بنحدد سقف ونسكرول جواه
          // بدل ما الديالوج يطفح على شاشة موبايل صغيرة.
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.6,
          ),
          child: SingleChildScrollView(
            child: cart.isEmpty ? _empty(scheme) : _lines(scheme),
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(L10n.current.close),
        ),
      ],
    );
  }

  Widget _lines(ColorScheme scheme) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        InvoiceItemsTable(
          rows: <InvoiceItemRow>[
            for (final PosCartLine line in cart.lines)
              InvoiceItemRow(
                name: line.productName,
                quantityLabel:
                    '${AppFormatters.quantity(line.quantity)} ${line.unitName}',
                unitPrice: line.unitPrice,
                lineTotal: line.lineTotal,
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.s12),
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: scheme.outline),
            borderRadius: BorderRadius.circular(8),
          ),
          padding: const EdgeInsets.all(AppSpacing.s12),
          child: Column(
            children: <Widget>[
              InvoiceTotalsRow(
                label: L10n.current.subtotal,
                value: AppFormatters.money(cart.subtotal),
              ),
              // أي حاجة بتغيّر الإجمالي لازم تبان، وإلا «المجموع 64 والإجمالي
              // 59» من غير تفسير — نفس منطق كارت الإجماليات في تفاصيل الفاتورة.
              if (cart.discount > 0)
                InvoiceTotalsRow(
                  label: L10n.current.discount,
                  value: AppFormatters.money(-cart.discount),
                  color: const Color(0xFF1B7F3B),
                ),
              if (cart.taxAmount > 0)
                InvoiceTotalsRow(
                  label: L10n.current.tax,
                  value: AppFormatters.money(cart.taxAmount),
                ),
              const Divider(height: 20),
              InvoiceTotalsRow(
                label: L10n.current.invoiceTotal,
                value: AppFormatters.money(cart.total),
                emphasized: true,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _empty(ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            Icons.receipt_long_outlined,
            size: 40,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(height: AppSpacing.s10),
          Text(
            L10n.current.noLines,
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
