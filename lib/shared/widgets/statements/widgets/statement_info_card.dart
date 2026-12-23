// lib/shared/widgets/statements/widgets/statement_info_card.dart
//
// Party identity card shown at the top of every account statement.
// Visual parity with the legacy `_CustomerInfoCard` / `_SupplierInfoCard`
// from v14, but driven entirely by [StatementView].

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../app_feedback.dart';
import '../models/statement_models.dart';

class StatementInfoCard extends StatelessWidget {
  const StatementInfoCard({
    required this.view,
    required this.avatarIcon,
    required this.computedClosingBalance,
    this.creditLimit,
    super.key,
  });

  /// حد الائتمان — للعملاء بس. `null` = مفيش حد، والكارت بيفضل زي ما هو
  /// (الموردين مش بيمروا بيه أصلًا).
  final double? creditLimit;

  /// Flattened statement view carrying the party identity.
  final StatementView view;

  /// Avatar icon — `Icons.person_outline` for customers,
  /// `Icons.local_shipping_outlined` for suppliers.
  final IconData avatarIcon;

  /// The authoritative closing balance computed by
  /// [ComputedStatement.closingBalance]. Used instead of
  /// [StatementView.closingBalance] so any drift between the domain
  /// entity and the recomputed value is never silently displayed.
  final double computedClosingBalance;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final List<String> meta = <String>[];
    final String? code = view.partyCode;
    if (code != null && code.trim().isNotEmpty) {
      meta.add('كود: $code');
    }
    final String? phone = view.partyPhone;
    final bool hasPhone = phone != null && phone.trim().isNotEmpty;
    // رقم العميل والمورد في سطر لوحده، والدوس عليه بيفتح الاتصال. النسخ
    // اتشال من الكارت (قرار محمد) — بيفضل في قائمة الإجراءات لو احتاجه حد.

    final double bal = computedClosingBalance;
    final bool weOwe = bal > 0.01;
    final bool theyOweUs = bal < -0.01;
    final Color balanceColor = weOwe
        ? scheme.error
        : theyOweUs
            ? AppColors.successDeep
            : scheme.onSurfaceVariant;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                CircleAvatar(
                  backgroundColor: scheme.primaryContainer,
                  foregroundColor: scheme.onPrimaryContainer,
                  child: Icon(avatarIcon),
                ),
                const SizedBox(width: AppSpacing.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        view.partyName,
                        style: theme.textTheme.titleMedium,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (meta.isNotEmpty) ...<Widget>[
                        const SizedBox(height: AppSpacing.s2),
                        Text(
                          meta.join(' · '),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      if (hasPhone) ...<Widget>[
                        const SizedBox(height: AppSpacing.s4),
                        _PhoneLine(phone: phone),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s12),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    view.partyBalanceLabel,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: balanceColor,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                Text(
                  AppFormatters.balanceWithCurrency(bal),
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: balanceColor,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            if (creditLimit != null && creditLimit! > 0) ...<Widget>[
              const SizedBox(height: AppSpacing.s6),
              _CreditLimitLine(balance: bal, limit: creditLimit!),
            ],
          ],
        ),
      ),
    );
  }
}

/// سطر حد الائتمان في كارت الطرف: الحد والمتبقي، أو التحذير لو عدّاه.
class _CreditLimitLine extends StatelessWidget {
  const _CreditLimitLine({required this.balance, required this.limit});

  final double balance;
  final double limit;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final double remaining = limit - balance;
    final bool over = remaining < -0.005;
    final bool near = !over && remaining <= limit * 0.2;
    final Color color =
        over ? AppColors.danger : (near ? AppColors.warning : AppColors.meta);
    final String text = over
        ? 'عدّى حد الائتمان بـ ${AppFormatters.money(-remaining)}'
        : 'حد الائتمان ${AppFormatters.money(limit)} · متبقي ${AppFormatters.money(remaining)}';
    return Row(
      children: <Widget>[
        Icon(over || near ? Icons.warning_amber_rounded : Icons.speed_outlined,
            size: 14, color: color),
        const SizedBox(width: AppSpacing.s4),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

/// رقم الطرف في سطر مستقل: الدوس عليه بيفتح تطبيق الاتصال.
///
/// العميل والمورد الاتنين بنفس السلوك — محمد طلب الاتصال للاتنين، وشال
/// النسخ من الكارت.
class _PhoneLine extends StatelessWidget {
  const _PhoneLine({required this.phone});

  final String phone;

  Future<void> _dial(BuildContext context) async {
    final String digits = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.isEmpty) return;

    bool launched = false;
    try {
      launched = await launchUrl(Uri(scheme: 'tel', path: digits));
    } on Object {
      launched = false;
    }
    if (!launched && context.mounted) {
      showAppError(context, 'تعذّر فتح تطبيق الاتصال.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: InkWell(
        onTap: () => _dial(context),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.phone_outlined,
                size: 16,
                color: scheme.primary,
              ),
              const SizedBox(width: AppSpacing.s6),
              Flexible(
                child: Text(
                  phone,
                  // الأرقام بتتعرض من الشمال لليمين زي ما بتتقرا في
                  // التليفون، مش بترتيب العربي.
                  textDirection: TextDirection.ltr,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
