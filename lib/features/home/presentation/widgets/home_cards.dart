// lib/features/home/presentation/widgets/home_cards.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/router.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../companies/domain/entities/company_subscription.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../companies/presentation/providers/subscription_providers.dart';
import '../../../companies/presentation/widgets/branch_selector.dart';
import '../../../companies/presentation/widgets/company_selector.dart';
import '../../../settings/domain/entities/user_profile.dart';
import '../../../settings/presentation/providers/user_profile_providers.dart';

// ============================================================================
// Subscription Expiry Banner
// ============================================================================

class HomeSubscriptionExpiryBanner extends ConsumerWidget {
  const HomeSubscriptionExpiryBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final CompanySubscription? sub = ref.watch(subscriptionProvider);
    if (sub == null) return const SizedBox.shrink();

    final bool isExpired = sub.isExpired;
    final int? daysLeft = sub.daysRemaining;
    final bool isExpiringSoon =
        !isExpired && daysLeft != null && daysLeft <= 7;

    if (!isExpired && !isExpiringSoon) return const SizedBox.shrink();

    final Color bg =
        isExpired ? const Color(0xFFC62828) : const Color(0xFFEF6C00);
    final String title =
        isExpired ? 'انتهى اشتراكك' : 'اشتراكك ينتهي خلال $daysLeft أيام';
    final String subtitle = isExpired
        ? 'الحساب الآن للقراءة فقط. جدّد الآن لمتابعة العمل.'
        : 'جدّد الآن لتجنب توقف الخدمة.';

    return Material(
      color: bg,
      child: InkWell(
        onTap: () => context.pushNamed(AppRouter.accountName),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: <Widget>[
              const Icon(
                Icons.warning_amber_rounded,
                color: Colors.white,
                size: 24,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_left, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// Onboarding card
// ============================================================================

class HomeOnboardingCard extends ConsumerWidget {
  const HomeOnboardingCard();

  Future<void> _goToCreateCompany(BuildContext context) async {
    await context.pushNamed(AppRouter.createCompanyName);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          colors: <Color>[
            scheme.primary.withValues(alpha: 0.10),
            scheme.tertiary.withValues(alpha: 0.08),
          ],
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
        ),
        border: Border.all(
          color: scheme.primary.withValues(alpha: 0.25),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  Icons.rocket_launch_outlined,
                  color: scheme.onPrimary,
                  size: 28,
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'ابدأ رحلتك مع حسابي',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'أنشئ شركتك في خطوة واحدة لتبدأ البيع، إدارة المخزون، '
              'وتتبع الأرباح. سننشئ لك فرعًا رئيسيًا وتجربة مجانية 7 أيام.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 20),
            AppButton(
              label: 'أنشئ شركتك الآن',
              icon: Icons.arrow_forward,
              expanded: true,
              size: AppButtonSize.large,
              onPressed: () => _goToCreateCompany(context),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(
                  Icons.verified_outlined,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Text(
                  'مجانًا · بدون بطاقة بنكية',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// Choose-company card
// ============================================================================

class HomeChooseCompanyCard extends StatelessWidget {
  const HomeChooseCompanyCard();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.apartment_outlined,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        'اختر شركة للبدء',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'أنت عضو في أكثر من شركة. اختر واحدة للمتابعة.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const CompanySelector(),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// Greeting card
// ============================================================================

class HomeGreetingCard extends ConsumerWidget {
  const HomeGreetingCard();

  static String _greeting() {
    final int h = DateTime.now().hour;
    if (h < 12) return 'صباح الخير';
    if (h < 17) return 'طاب يومك';
    return 'مساء الخير';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final AsyncValue<UserProfile?> profileAsync =
        ref.watch(userProfileProvider);
    final AuthState auth = ref.watch(authProvider);
    final CompanyContextState ctx = ref.watch(companyContextProvider);

    final String? fullName = profileAsync.valueOrNull?.fullName;
    final String email = auth.session?.email ?? '';
    final String displayName =
        (fullName != null && fullName.trim().isNotEmpty)
            ? fullName.trim()
            : (email.isNotEmpty ? email.split('@').first : 'أهلًا');

    final String companyName = ctx.currentCompany?.name ?? 'حسابي';
    final String? branchName = ctx.currentBranch?.name;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                CircleAvatar(
                  radius: 22,
                  backgroundColor: scheme.primaryContainer,
                  foregroundColor: scheme.onPrimaryContainer,
                  child: Text(
                    displayName.characters.first.toUpperCase(),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        '${_greeting()}، $displayName',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        branchName != null && branchName.isNotEmpty
                            ? '$companyName · $branchName'
                            : companyName,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const CompanySelector(),
            const SizedBox(height: 6),
            const BranchSelector(),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// POS hero
// ============================================================================

class HomePosHeroBanner extends StatelessWidget {
  const HomePosHeroBanner();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => context.pushNamed(AppRouter.posName),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              colors: <Color>[
                scheme.primary,
                Color.lerp(scheme.primary, scheme.primaryContainer, 0.6) ??
                    scheme.primaryContainer,
              ],
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: scheme.primary.withValues(alpha: 0.25),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: scheme.onPrimary.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(
                    Icons.point_of_sale_outlined,
                    color: scheme.onPrimary,
                    size: 32,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        'نقطة البيع',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: scheme.onPrimary,
                          fontWeight: FontWeight.w800,
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'ابدأ بيعًا سريعًا الآن',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onPrimary.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: scheme.onPrimary.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.arrow_forward_ios_outlined,
                    color: scheme.onPrimary,
                    size: 18,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
