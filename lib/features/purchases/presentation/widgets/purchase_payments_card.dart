// lib/features/purchases/presentation/widgets/purchase_payments_card.dart

import 'package:flutter/material.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../domain/entities/supplier_payment.dart';
import '../../../../app/theme/app_colors.dart';
import 'purchase_support.dart';

// Payments card
// -----------------------------------------------------------------------------

class PurchasePaymentsCard extends StatelessWidget {
  const PurchasePaymentsCard({
    required this.supplierName,
    required this.purchaseTotal,
    required this.initialPaidAmount,
    required this.initialPaymentMethod,
    required this.payments,
    required this.totalPaid,
    required this.remaining,
    required this.canPay,
    required this.onAddPayment,
    this.returns = 0,
    this.showTotals = true,
  });

  final String supplierName;
  final double purchaseTotal;
  final double initialPaidAmount;
  final String initialPaymentMethod;
  final List<SupplierPayment> payments;
  final double totalPaid;
  final double remaining;

  /// مرتجعات الشراء المؤكدة على الفاتورة. بتظهر كسطر لوحدها لأن المتبقي
  /// بيتحسب بعدها: الإجمالي − المدفوع − المرتجعات.
  final double returns;

  final bool canPay;
  final VoidCallback onAddPayment;

  /// `false` = سجل دفعات بس. الأرقام (إجمالي/مدفوع/متبقي) بتظهر في صندوق
  /// الإجماليات فوق، فالكارت هنا مايكرّرهاش.
  final bool showTotals;

  /// صندوق ملاحظة صغير تحت الأرقام (نفس شكل شارة «مدفوعة بالكامل»).
  Widget _noteBox(
    ThemeData theme, {
    required IconData icon,
    required Color color,
    required String text,
  }) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12, vertical: AppSpacing.s8),
        child: Row(
          children: <Widget>[
            Icon(icon, color: color, size: 18),
            const SizedBox(width: AppSpacing.s8),
            Expanded(
              child: Text(
                text,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final bool isFullyPaid = remaining == 0;
    // مرتجع أكبر من الصافي: المدفوع + المرتجعات عدّوا الإجمالي، فالمتبقي
    // سالب ورصيد المورد بيبقى ليه. الشارة الخضرا «مدفوعة بالكامل» بتبان
    // بس لما المتبقي صفر بالظبط، مش لما يبقى سالب.
    final bool isOverSettled = remaining < 0;
    final bool hasAnyPayment = initialPaidAmount > 0 || payments.isNotEmpty;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    showTotals ? 'الدفعات للمورد' : 'سجل الدفعات',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (showTotals && canPay && remaining > 0)
                  AppButton(
                    label: 'تسجيل دفعة',
                    icon: Icons.add,
                    variant: AppButtonVariant.secondary,
                    size: AppButtonSize.small,
                    onPressed: onAddPayment,
                  ),
              ],
            ),

            const SizedBox(height: AppSpacing.s12),

            if (showTotals) ...<Widget>[
            _summaryRow(
              theme,
              label: 'إجمالي الفاتورة',
              value: AppFormatters.money(purchaseTotal),
            ),
            const SizedBox(height: AppSpacing.s4),
            _summaryRow(
              theme,
              label: 'المدفوع',
              value: AppFormatters.money(totalPaid),
              color: const Color(0xFF0F7B6C),
            ),
            if (returns != 0) ...<Widget>[
              const SizedBox(height: AppSpacing.s4),
              _summaryRow(
                theme,
                label: 'مرتجع شراء',
                value: AppFormatters.money(returns),
                color: const Color(0xFFC62828),
              ),
            ],
            const SizedBox(height: AppSpacing.s4),
            _summaryRow(
              theme,
              label: 'المتبقي',
              value: AppFormatters.money(remaining),
              color: isFullyPaid
                  ? const Color(0xFF0F7B6C)
                  : (isOverSettled
                      ? const Color(0xFF8A5A00)
                      : const Color(0xFFC62828)),
              emphasized: true,
            ),

            if (isOverSettled) ...<Widget>[
              const SizedBox(height: AppSpacing.s8),
              _noteBox(
                theme,
                icon: Icons.info_outline,
                color: const Color(0xFF8A5A00),
                text: 'المدفوع والمرتجعات أكبر من إجمالي الفاتورة بـ '
                    '${AppFormatters.money(-remaining)}',
              ),
            ],
            if (isFullyPaid) ...<Widget>[
              const SizedBox(height: AppSpacing.s8),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFF0F7B6C).withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.s12,
                    vertical: AppSpacing.s8,
                  ),
                  child: Row(
                    children: <Widget>[
                      const Icon(
                        Icons.check_circle,
                        color: Color(0xFF0F7B6C),
                        size: 18,
                      ),
                      const SizedBox(width: AppSpacing.s8),
                      Expanded(
                        child: Text(
                          'الفاتورة مدفوعة بالكامل',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: const Color(0xFF0F7B6C),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],

            const Divider(height: 24),
            ],

            if (!hasAnyPayment)
              Text(
                'لا توجد دفعات مسجلة على هذه الفاتورة بعد.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              )
            else ...<Widget>[
              // الدفعة الأولية (عند إنشاء الفاتورة)
              if (initialPaidAmount > 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.s6),
                  child: PurchaseInitialPaymentRow(
                    amount: initialPaidAmount,
                    method: initialPaymentMethod,
                  ),
                ),
              // الدفعات اللاحقة (اليدوية)
              for (int i = 0; i < payments.length; i++)
                Padding(
                  padding: EdgeInsets.only(
                    bottom: i == payments.length - 1 ? AppSpacing.s0 : AppSpacing.s6,
                  ),
                  child: PurchasePaymentRow(payment: payments[i]),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _summaryRow(
    ThemeData theme, {
    required String label,
    required String value,
    Color? color,
    bool emphasized = false,
  }) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(label, style: theme.textTheme.bodyMedium),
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
    );
  }
}

class PurchaseInitialPaymentRow extends StatelessWidget {
  const PurchaseInitialPaymentRow({required this.amount, required this.method});

  final double amount;
  final String method;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF0F7B6C).withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: const Color(0xFF0F7B6C).withValues(alpha: 0.25),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12, vertical: AppSpacing.s8),
        child: Row(
          children: <Widget>[
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: const Color(0xFF0F7B6C).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.payments_outlined,
                size: 16,
                color: Color(0xFF0F7B6C),
              ),
            ),
            const SizedBox(width: AppSpacing.s10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    'دفعة عند الإنشاء · ${purchasePaymentMethodLabel(method)}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s2),
                  Text(
                    'مسجَّلة مع إنشاء الفاتورة',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              AppFormatters.money(amount),
              style: theme.textTheme.titleSmall?.copyWith(
                color: const Color(0xFF0F7B6C),
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PurchasePaymentRow extends StatelessWidget {
  const PurchasePaymentRow({required this.payment});

  final SupplierPayment payment;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12, vertical: AppSpacing.s8),
        child: Row(
          children: <Widget>[
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: const Color(0xFF0F7B6C).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.payments_outlined,
                size: 16,
                color: Color(0xFF0F7B6C),
              ),
            ),
            const SizedBox(width: AppSpacing.s10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    payment.methodLabel,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s2),
                  Text(
                    AppFormatters.date(payment.paymentDate),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (payment.hasReference) ...<Widget>[
                    const SizedBox(height: AppSpacing.s2),
                    Text(
                      'مرجع: ${payment.reference}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
            Text(
              AppFormatters.money(payment.amount),
              style: theme.textTheme.titleSmall?.copyWith(
                color: const Color(0xFF0F7B6C),
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

