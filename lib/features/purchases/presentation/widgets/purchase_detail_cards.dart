// lib/features/purchases/presentation/widgets/purchase_detail_cards.dart

import 'package:flutter/material.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/entities/purchase.dart';
import '../../domain/entities/purchase_item.dart';
import '../../domain/entities/purchase_return.dart';
import '../../../../app/theme/app_colors.dart';
import 'purchase_support.dart';

// Header card
// -----------------------------------------------------------------------------

class PurchaseHeaderCard extends StatelessWidget {
  const PurchaseHeaderCard({
    required this.purchase,
    required this.supplierName,
    this.embedded = false,
  });

  final Purchase purchase;
  final String supplierName;

  /// جوه كارت الفاتورة الموحّد: من غير إطار ولا حواف خارجية.
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final (Color badgeBg, Color badgeFg) = purchaseStatusColors(
      scheme,
      purchase.status,
    );

    final String? invoice = purchase.invoiceNumber;
    final String title = (invoice != null && invoice.isNotEmpty)
        ? invoice
        : 'بدون رقم فاتورة';

    return _CardBox(
      embedded: embedded,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // زي فاتورة المبيعات: رقم الفاتورة هو العنوان، والحالة شارتها جنبه.
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.s10,
                      vertical: AppSpacing.s4,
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
            const SizedBox(height: AppSpacing.s10),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    supplierName,
                    style: theme.textTheme.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                Text(
                  AppFormatters.date(purchase.purchaseDate),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            if (purchase.wasConfirmed && purchase.confirmedAt != null)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.s2),
                child: Text(
                  'اتأكدت ${AppFormatters.dateTime(purchase.confirmedAt!)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            if (purchase.wasCancelled && purchase.cancelledAt != null)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.s2),
                child: Text(
                  'اتلغت ${AppFormatters.dateTime(purchase.cancelledAt!)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.error,
                  ),
                ),
              ),
            if (purchase.hasNotes) ...<Widget>[
              const SizedBox(height: AppSpacing.s8),
              Text(
                purchase.notes!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class PurchaseItemsCard extends StatelessWidget {
  const PurchaseItemsCard({
    required this.items,
    required this.productNames,
    required this.unitNames,
    this.embedded = false,
  });

  final List<PurchaseItem> items;
  final Map<String, String> productNames;
  final Map<String, String> unitNames;

  /// جوه كارت الفاتورة الموحّد: من غير إطار.
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return _CardBox(
      embedded: embedded,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('بنود الفاتورة', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.s12),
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
                      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s6),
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
                                const SizedBox(height: AppSpacing.s2),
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
                          const SizedBox(width: AppSpacing.s8),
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
  const PurchaseTotalsCard({
    required this.purchase,
    this.embedded = false,
    this.paidTotal,
    this.remaining,
    this.returns = 0,
  });

  final Purchase purchase;

  /// جوه كارت الفاتورة الموحّد: من غير إطار.
  final bool embedded;

  /// المدفوع على الفاتورة (الدفعة الأولى + الدفعات اليدوية). `null` معناها
  /// الشاشة مش حاسبة المدفوع، فالسطر مايظهرش.
  final double? paidTotal;

  /// المتبقي للمورد بعد المدفوع والمرتجعات. `null` = السطر مايظهرش.
  final double? remaining;

  /// مرتجعات الشراء المؤكدة على الفاتورة.
  final double returns;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final double? paid = paidTotal;
    final double? rest = remaining;
    const Color green = Color(0xFF1B7F3B);
    final Color remainingColor = rest == null
        ? scheme.onSurface
        : (rest > 0.005
            ? scheme.error
            : (rest < -0.005 ? const Color(0xFF8A5A00) : green));

    return _CardBox(
      embedded: embedded,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'الإجماليات',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: AppSpacing.s12),
            // نفس ترتيب وألوان صندوق فاتورة المبيعات: الصفوف اللي قيمتها
            // صفر مش بتظهر، والإجمالي بارز، وبعده المدفوع والمتبقي.
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: scheme.outline),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.s12),
                child: Column(
                  children: <Widget>[
                    // زي فاتورة المبيعات: المجموع الفرعي بيظهر بس لما فيه
                    // حاجة بتغيّر الإجمالي (خصم/ضريبة) — غير كده بيتكرر مع
                    // «الإجمالي» بنفس الرقم.
                    if (purchase.discount > 0 ||
                        purchase.taxAmount > 0 ||
                        (purchase.subtotal - purchase.total).abs() > 0.005)
                      _line(
                        theme,
                        'المجموع الفرعي',
                        AppFormatters.money(purchase.subtotal),
                      ),
                    if (purchase.discount > 0)
                      _line(
                        theme,
                        'الخصم',
                        AppFormatters.money(-purchase.discount),
                        color: green,
                      ),
                    if (purchase.taxAmount > 0)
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
                    if (returns > 0) ...<Widget>[
                      const Divider(height: 20),
                      _line(
                        theme,
                        'مرتجعات الشراء',
                        AppFormatters.money(-returns),
                        color: green,
                      ),
                    ],
                    if (paid != null) ...<Widget>[
                      const Divider(height: 20),
                      _line(
                        theme,
                        'المدفوع',
                        AppFormatters.money(paid),
                        color: green,
                      ),
                    ],
                    if (rest != null)
                      _line(
                        theme,
                        'المتبقي للمورد',
                        AppFormatters.money(rest),
                        color: remainingColor,
                        emphasized: true,
                      ),
                  ],
                ),
              ),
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
    Color? color,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s3),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: emphasized ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
          Text(
            value,
            style: (emphasized
                    ? theme.textTheme.titleMedium
                    : theme.textTheme.bodyMedium)
                ?.copyWith(
              color: color ?? theme.colorScheme.onSurface,
              fontWeight: emphasized ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// مرتجعات الشراء على الفاتورة
// -----------------------------------------------------------------------------

/// مرتجعات الشراء المؤكدة على الفاتورة — نفس مكان كارت المرتجعات في
/// فاتورة المبيعات. بيظهر بس لما يكون فيه مرتجع.
class PurchaseReturnsCard extends StatelessWidget {
  const PurchaseReturnsCard({super.key, required this.returns});

  final List<PurchaseReturn> returns;

  @override
  Widget build(BuildContext context) {
    if (returns.isEmpty) return const SizedBox.shrink();

    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return _CardBox(
      embedded: false,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  Icons.assignment_return_outlined,
                  size: 20,
                  color: scheme.primary,
                ),
                const SizedBox(width: AppSpacing.s8),
                Text(
                  'المرتجعات (${AppFormatters.integer(returns.length)})',
                  style: theme.textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s10),
            for (final PurchaseReturn ret in returns)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.s4),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            ret.returnNumber,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            '${AppFormatters.date(ret.returnDate)} · '
                            '${PurchaseRefundMethod.label(ret.refundMethod)}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      AppFormatters.money(ret.total),
                      style: theme.textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CardBox extends StatelessWidget {
  const _CardBox({required this.embedded, required this.child});

  final bool embedded;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (embedded) return child;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: child,
      ),
    );
  }
}
