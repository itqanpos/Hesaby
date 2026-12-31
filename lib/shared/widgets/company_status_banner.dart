// lib/shared/widgets/company_status_banner.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../app/router.dart';
import '../../features/companies/domain/entities/company_subscription.dart';
import '../../features/companies/presentation/providers/company_status_provider.dart';
import '../../features/companies/presentation/providers/subscription_providers.dart';

/// The one subscription banner in the app.
///
/// It lives in [AppShell], so it appears on every screen, and it is the only
/// banner: the home page used to draw two more of its own
/// (`HomeSubscriptionExpiryBanner` and `SubscriptionBanner`), so an expired
/// account saw two or three stacked bars saying the same thing. A nested
/// [AppShell] (an embedded tab inside another page) draws none, so the bar
/// never appears twice on one screen.
///
/// It is one thin line: icon, text, action. Not a block.
///
/// It stays quiet for a healthy subscription and for a platform admin, who
/// needs to see every screen regardless.
class CompanyStatusBanner extends ConsumerWidget {
  const CompanyStatusBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final CompanyBannerVisual visual = companyBannerFor(
      info: ref.watch(companyStatusProvider),
      sub: ref.watch(subscriptionProvider),
    );
    if (visual.kind == CompanyBannerKind.none) return const SizedBox.shrink();

    // شريط رفيع بسطر واحد: أيقونة + النص + «ترقية/تجديد». البلوك القديم
    // (عنوان فوقه سطر فرعي في عمود) كان واخد مساحة أكبر من اللازم في كل
    // شاشة، ومحمد طلب سطر واحد.
    final Widget content = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s12,
        vertical: AppSpacing.s6,
      ),
      child: Row(
        children: <Widget>[
          Icon(visual.icon, color: visual.foreground, size: AppSpacing.s16),
          const SizedBox(width: AppSpacing.s8),
          Expanded(
            child: Text(
              visual.subtitle == null
                  ? visual.title
                  : '${visual.title} — ${visual.subtitle}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: visual.foreground,
                fontSize: AppFontSize.f12,
                fontWeight: FontWeight.w700,
                height: 1.2,
              ),
            ),
          ),
          if (visual.actionLabel != null) ...<Widget>[
            const SizedBox(width: AppSpacing.s6),
            Text(
              visual.actionLabel!,
              style: TextStyle(
                color: visual.foreground,
                fontWeight: FontWeight.w800,
                fontSize: AppFontSize.f11,
              ),
            ),
            const SizedBox(width: AppSpacing.s2),
            Icon(
              Icons.chevron_left,
              color: visual.foreground,
              size: AppSpacing.s16,
            ),
          ],
        ],
      ),
    );

    return Material(
      color: visual.background,
      child: visual.actionLabel == null
          ? content
          : InkWell(
              onTap: () => context.goNamed(AppRouter.subscriptionName),
              child: content,
            ),
    );
  }
}

/// Which banner to show, if any.
enum CompanyBannerKind { none, suspended, expired, trial, expiringSoon }

/// The banner's text and colours, resolved from state alone.
///
/// A plain function so the whole decision is testable without a widget tree:
/// the states that must never show a bar (healthy, admin) and the ones that
/// must are the part that broke.
@immutable
class CompanyBannerVisual {
  const CompanyBannerVisual({
    required this.kind,
    required this.title,
    required this.background,
    required this.foreground,
    required this.icon,
    this.subtitle,
    this.actionLabel,
  });

  final CompanyBannerKind kind;
  final String title;
  final String? subtitle;
  final Color background;
  final Color foreground;
  final IconData icon;
  final String? actionLabel;

  static const CompanyBannerVisual none = CompanyBannerVisual(
    kind: CompanyBannerKind.none,
    title: '',
    background: AppColors.transparent,
    foreground: AppColors.transparent,
    icon: Icons.info_outline,
  );
}

CompanyBannerVisual companyBannerFor({
  required CompanyStatusInfo info,
  required CompanySubscription? sub,
}) {
  // A suspension outranks everything: the account is blocked on purpose.
  if (info.isSuspended) {
    final String reason = info.reason?.trim() ?? '';
    return CompanyBannerVisual(
      kind: CompanyBannerKind.suspended,
      title: 'الحساب موقوف',
      subtitle: reason.isNotEmpty
          ? '$reason — جميع العمليات الجديدة معطلة.'
          : 'تواصل مع إدارة المنصة لإعادة التفعيل.',
      background: AppColors.dangerBgSoft,
      foreground: AppColors.dangerDeep,
      icon: Icons.block,
    );
  }

  // Expired or cancelled: read-only until renewal.
  if (info.isExpired || (sub?.isExpired ?? false)) {
    return const CompanyBannerVisual(
      kind: CompanyBannerKind.expired,
      title: 'انتهى اشتراكك — الحساب للقراءة فقط',
      subtitle: 'جدّد الآن لاستعادة البيع والشراء والتعديل.',
      background: AppColors.dangerBgSoft,
      foreground: AppColors.dangerDeep,
      icon: Icons.error_outline,
      actionLabel: 'تجديد',
    );
  }

  final int? days = sub?.daysRemaining;

  // Trial: always visible while it lasts, louder in the last three days.
  if (sub?.isTrial ?? false) {
    final bool ending = days != null && days <= 3;
    return CompanyBannerVisual(
      kind: CompanyBannerKind.trial,
      title: days == null
          ? 'أنت في الفترة التجريبية'
          : days == 0
              ? 'تجربتك تنتهي اليوم'
              : 'تجربة مجانية — باقي $days ${days == 1 ? "يوم" : "أيام"}',
      subtitle: ending
          ? 'ارفع باقتك قبل ما الحساب يتوقف.'
          : 'اختر باقتك قبل انتهاء التجربة.',
      background: ending ? AppColors.warningBgWarm : AppColors.warningBgCream,
      foreground: ending ? AppColors.warningFgStrong : AppColors.warningFgMuted,
      icon: ending ? Icons.hourglass_bottom : Icons.card_giftcard_outlined,
      actionLabel: 'ترقية',
    );
  }

  // Paid period about to end.
  if (sub?.isExpiringSoon ?? false) {
    return CompanyBannerVisual(
      kind: CompanyBannerKind.expiringSoon,
      title: days == null
          ? 'اشتراكك يقترب من الانتهاء'
          : days == 0
              ? 'اشتراكك ينتهي اليوم'
              : 'اشتراكك ينتهي بعد $days ${days == 1 ? "يوم" : "أيام"}',
      subtitle: 'جدّد الآن لتجنب توقف الخدمة.',
      background: AppColors.warningBgCream,
      foreground: AppColors.warningFgMuted,
      icon: Icons.event_available_outlined,
      actionLabel: 'تجديد',
    );
  }

  return CompanyBannerVisual.none;
}
