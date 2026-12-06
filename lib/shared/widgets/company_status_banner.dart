// lib/shared/widgets/company_status_banner.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../features/admin/presentation/providers/platform_admin_provider.dart';
import '../../features/companies/domain/entities/company_subscription.dart';
import '../../features/companies/presentation/providers/company_status_provider.dart';
import '../../features/companies/presentation/providers/subscription_providers.dart';

/// The one subscription banner in the app.
///
/// It lives in [AppShell], so it appears on every screen, and it is the only
/// banner: the home page used to draw two more of its own
/// (`HomeSubscriptionExpiryBanner` and `SubscriptionBanner`), so an expired
/// account saw two or three stacked bars saying the same thing.
///
/// It stays quiet for a healthy subscription and for a platform admin, who
/// needs to see every screen regardless.
class CompanyStatusBanner extends ConsumerWidget {
  const CompanyStatusBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(isPlatformAdminProvider)) return const SizedBox.shrink();

    final CompanyBannerVisual visual = companyBannerFor(
      info: ref.watch(companyStatusProvider),
      sub: ref.watch(subscriptionProvider),
    );
    if (visual.kind == CompanyBannerKind.none) return const SizedBox.shrink();

    final Widget content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: <Widget>[
          Icon(visual.icon, color: visual.foreground, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  visual.title,
                  style: TextStyle(
                    color: visual.foreground,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    height: 1.3,
                  ),
                ),
                if (visual.subtitle != null) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    visual.subtitle!,
                    style: TextStyle(
                      color: visual.foreground.withValues(alpha: 0.85),
                      fontSize: 11,
                      height: 1.4,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (visual.actionLabel != null) ...<Widget>[
            const SizedBox(width: 8),
            Text(
              visual.actionLabel!,
              style: TextStyle(
                color: visual.foreground,
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
            ),
            const SizedBox(width: 2),
            Icon(Icons.chevron_left, color: visual.foreground, size: 18),
          ],
        ],
      ),
    );

    return Material(
      color: visual.background,
      child: visual.actionLabel == null
          ? content
          : InkWell(
              onTap: () => context.pushNamed(AppRouter.subscriptionName),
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
    background: Colors.transparent,
    foreground: Colors.transparent,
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
      background: const Color(0xFFFFEBEE),
      foreground: const Color(0xFFB71C1C),
      icon: Icons.block,
    );
  }

  // Expired or cancelled: read-only until renewal.
  if (info.isExpired || (sub?.isExpired ?? false)) {
    return const CompanyBannerVisual(
      kind: CompanyBannerKind.expired,
      title: 'انتهى اشتراكك — الحساب للقراءة فقط',
      subtitle: 'جدّد الآن لاستعادة البيع والشراء والتعديل.',
      background: Color(0xFFFFEBEE),
      foreground: Color(0xFFB71C1C),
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
      background: ending ? const Color(0xFFFFE0B2) : const Color(0xFFFFF8E1),
      foreground: ending ? const Color(0xFFE65100) : const Color(0xFF8D6E00),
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
      background: const Color(0xFFFFF8E1),
      foreground: const Color(0xFF8D6E00),
      icon: Icons.event_available_outlined,
      actionLabel: 'تجديد',
    );
  }

  return CompanyBannerVisual.none;
}
