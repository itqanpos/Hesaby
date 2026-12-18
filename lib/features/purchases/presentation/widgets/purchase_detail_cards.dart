// lib/features/purchases/presentation/widgets/purchase_detail_cards.dart

import 'package:flutter/material.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/entities/purchase.dart';
import '../../domain/entities/purchase_item.dart';
import 'purchase_support.dart';

// Header card
// -----------------------------------------------------------------------------

class PurchaseHeaderCard extends StatelessWidget {
  const PurchaseHeaderCard({
    required this.purchase,
    required this.supplierName,
  });

  final Purchase purchase;
  final String supplierName;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final (Color badgeBg, Color badgeFg) = purchaseStatusColors(
      scheme,
      purchase.status,
    );

    final String? invoice = purchase.invoiceNumber;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'بيانات الفاتورة',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    child: Text(
                      purchaseStatusLabel(purchase.status),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: badgeFg,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _row(
              theme,
              label: 'رقم الفاتورة',
              value: (invoice != null && invoice.isNotEmpty)
                  ? invoice
                  : '—',
            ),
            _row(theme, label: 'المورد', value: supplierName),
            _row(
              theme,
              label: 'تاريخ الفاتورة',
              value: AppFormatters.date(purchase.purchaseDate),
            ),
            if (purchase.wasConfirmed && purchase.confirmedAt != null)
              _row(
                theme,
                label: 'تم التأكيد في',
                value: AppFormatters.dateTime(purchase.confirmedAt!),
              ),
            if (purchase.wasCancelled && purchase.cancelledAt != null)
              _row(
                theme,
                label: 'تم الإلغاء في',
                value: AppFormatters.dateTime(purchase.cancelledAt!),
              ),
            if (purchase.hasNotes)
              _row(
                theme,
                label: 'ملاحظات',
                value: purchase.notes!,
                multiline: true,
              ),
          ],
        ),
      ),
    );
  }

  Widget _row(
    ThemeData theme, {
    required String label,
    required String value,
    bool multiline = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment:
            multiline ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: <Widget>[
          SizedBox(
            width: 120,
            child: Text(
              '$label:',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Items card (Converted to DataTable)
// -----------------------------------------------------------------------------

class PurchaseItemsCard extends StatelessWidget {
  const PurchaseItemsCard({
    required this.items,
    required this.productNames,
    required this.unitNames,
  });

  final List<PurchaseItem> items;
  final Map<String, String> productNames;
  final Map<String, String> unitNames;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('بنود الفاتورة', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            if (items.isEmpty)
              Text(
                'لا توجد بنود في هذه الفاتورة.',
                style: theme.textTheme.bodySmall,
              )
            else if (MediaQuery.sizeOf(context).width < 420)
              // شاشة موبايل ضيقة (326-400dp): الـDataTable بيحتاج تمرير أفقي
              // وعمود «الإجمالي» بيطلع برة الشاشة، فالفاتورة تتقري ناقصة.
              // هنا بنود في سطرين: الاسم فوق، والكمية × السعر تحت، والإجمالي
              // على اليمين — كله ظاهر من غير تمرير.
              Column(
                children: <Widget>[
                  for (final PurchaseItem item in items)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  productNames[item.productId] ?? 'منتج محذوف',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${AppFormatters.quantity(item.quantity)} '
                                  '${unitNames[item.unitId] ?? ''} × '
                                  '${AppFormatters.money(item.unitCost)}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            AppFormatters.money(item.lineTotal),
                            textDirection: TextDirection.ltr,
                            style: TextStyle(
                              color: scheme.primary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  headingRowColor: WidgetStateProperty.all(scheme.surfaceContainerHighest),
                  dataRowMinHeight: 40,
                  dataRowMaxHeight: 60,
                  columnSpacing: 16,
                  columns: const [
                    DataColumn(label: Text('المنتج', style: TextStyle(fontWeight: FontWeight.bold))),
                    DataColumn(label: Text('الكمية', style: TextStyle(fontWeight: FontWeight.bold)), numeric: true),
                    DataColumn(label: Text('السعر', style: TextStyle(fontWeight: FontWeight.bold)), numeric: true),
                    DataColumn(label: Text('الإجمالي', style: TextStyle(fontWeight: FontWeight.bold)), numeric: true),
                  ],
                  rows: items.map((item) {
                    return DataRow(
                      cells: [
                        DataCell(
                          SizedBox(
                            width: 140,
                            child: Text(
                              productNames[item.productId] ?? 'منتج محذوف',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                        DataCell(Text('${AppFormatters.quantity(item.quantity)} ${unitNames[item.unitId] ?? ''}')),
                        DataCell(Text(AppFormatters.money(item.unitCost))),
                        DataCell(Text(
                          AppFormatters.money(item.lineTotal),
                          style: TextStyle(color: scheme.primary, fontWeight: FontWeight.bold),
                        )),
                      ],
                    );
                  }).toList(),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Totals card
// -----------------------------------------------------------------------------

class PurchaseTotalsCard extends StatelessWidget {
  const PurchaseTotalsCard({required this.purchase});

  final Purchase purchase;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('الإجماليات', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            _line(
              theme,
              'المجموع الفرعي',
              AppFormatters.money(purchase.subtotal),
            ),
            const SizedBox(height: 4),
            _line(
              theme,
              'الخصم',
              AppFormatters.money(purchase.discount),
            ),
            const SizedBox(height: 4),
            _line(
              theme,
              'الضريبة',
              AppFormatters.money(purchase.taxAmount),
            ),
            const Divider(height: 20),
            _line(
              theme,
              'الإجمالي',
              AppFormatters.money(purchase.total),
              emphasized: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _line(
    ThemeData theme,
    String label,
    String value, {
    bool emphasized = false,
  }) {
    return Row(
      children: <Widget>[
        Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
        Text(
          value,
          style: emphasized
              ? theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.primary,
                )
              : theme.textTheme.bodyMedium,
        ),
      ],
    );
  }
}

