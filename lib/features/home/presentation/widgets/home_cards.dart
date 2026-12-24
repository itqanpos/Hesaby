// lib/features/home/presentation/widgets/home_cards.dart

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';
import '../../../../../app/theme/app_colors.dart';
import '../../../../shared/permissions/route_access.dart';
import '../../../../app/router.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../companies/presentation/widgets/branch_selector.dart';
import '../../../companies/presentation/widgets/company_selector.dart';
import '../../../settings/domain/entities/user_profile.dart';
import '../../../sales/presentation/providers/sales_providers.dart';
import '../../../settings/presentation/providers/user_profile_providers.dart';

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
            const SizedBox(height: AppSpacing.s18),
            Text(
              'ابدأ رحلتك مع حسابي',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                height: 1.2,
              ),
            ),
            const SizedBox(height: AppSpacing.s8),
            Text(
              'أنشئ شركتك في خطوة واحدة لتبدأ البيع، إدارة المخزون، '
              'وتتبع الأرباح. سننشئ لك فرعًا رئيسيًا وتجربة مجانية 7 أيام.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.5,
              ),
            ),
            const SizedBox(height: AppSpacing.s20),
            AppButton(
              label: 'أنشئ شركتك الآن',
              icon: Icons.arrow_forward,
              expanded: true,
              size: AppButtonSize.large,
              onPressed: () => _goToCreateCompany(context),
            ),
            const SizedBox(height: AppSpacing.s12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(
                  Icons.verified_outlined,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpacing.s6),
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
                const SizedBox(width: AppSpacing.s12),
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
                      const SizedBox(height: AppSpacing.s2),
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
            const SizedBox(height: AppSpacing.s16),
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
                const SizedBox(width: AppSpacing.s12),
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
                      const SizedBox(height: AppSpacing.s3),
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
            const SizedBox(height: AppSpacing.s12),
            const CompanySelector(),
            const SizedBox(height: AppSpacing.s6),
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

class HomePosHeroBanner extends ConsumerWidget {
  const HomePosHeroBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // بانر نقطة البيع بيختفي لو نقطة البيع نفسها محجوبة.
    if (!ref.watch(canOpenPathProvider(AppRouter.posPath))) {
      return const SizedBox.shrink();
    }
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Material(
      color: AppColors.transparent,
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
                const SizedBox(width: AppSpacing.s16),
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
                      const SizedBox(height: AppSpacing.s4),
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

// ============================================================================
// كارت «بيع جديد» (اتجاه محمد المعتمد ٢٤ ديسمبر)
// ============================================================================

/// كارت تيل في أعلى الرئيسية: «بيع جديد» + «افتح نقطة البيع»، وجوّه مبيعات
/// النهاردة وعدد الفواتير. الأرقام من نفس المزوّد اللي بيغذّي المؤشرات
/// (`salesDayMonthTotalsProvider`) — شكل بس، مفيش أي حساب جديد.
class HomePosHeroCard extends ConsumerWidget {
  const HomePosHeroCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(canOpenPathProvider(AppRouter.posPath))) {
      return const SizedBox.shrink();
    }

    final CompanyContextState companyContext = ref.watch(companyContextProvider);
    final SalesDayMonthTotals? dayMonth = ref
        .watch(
          salesDayMonthTotalsProvider(
            SalesDayMonthArgs(
              companyId: companyContext.currentCompany?.id ?? '',
              branchId: companyContext.currentBranch?.id,
            ),
          ),
        )
        .valueOrNull;

    final NumberFormat money = NumberFormat('#,##0.00', 'en_US');
    final String salesText =
        dayMonth == null ? '—' : money.format(dayMonth.todayTotal);
    final String invoicesText =
        dayMonth == null ? '—' : '${dayMonth.todayCount} فاتورة';

    final Color teal = AppColors.tealAction;

    return Material(
      color: AppColors.transparent,
      borderRadius: BorderRadius.circular(AppSpacing.s20),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppSpacing.s20),
        onTap: () => context.pushNamed(AppRouter.posName),
        child: Container(
          decoration: BoxDecoration(
            color: teal,
            borderRadius: BorderRadius.circular(AppSpacing.s20),
          ),
          padding: const EdgeInsets.all(AppSpacing.s16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppColors.onAction.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(AppSpacing.s14),
                    ),
                    child: const Icon(
                      Icons.point_of_sale_outlined,
                      color: AppColors.onAction,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const Text(
                          'بيع جديد',
                          style: TextStyle(
                            color: AppColors.onAction,
                            fontSize: AppFontSize.f26,
                            fontWeight: FontWeight.w800,
                            height: 1.1,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.s2),
                        Text(
                          'افتح نقطة البيع',
                          style: TextStyle(
                            color: AppColors.onAction.withValues(alpha: 0.88),
                            fontSize: AppFontSize.f13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s8),
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.onAction.withValues(alpha: 0.16),
                      shape: BoxShape.circle,
                    ),
                    // السهم لازم يشاور للشمال في RTL («افتح» مش «رجوع»)،
                    // والأيقونات الاتجاهية بتتعكس مع الاتجاه — فبنعكسها هنا
                    // صراحةً بدل ما نعتمد على الاتجاه.
                    child: Transform.flip(
                      flipX: true,
                      child: const Icon(
                        Icons.chevron_left,
                        color: AppColors.onAction,
                        size: 22,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.s12),
              Divider(color: AppColors.onAction.withValues(alpha: 0.22), height: 1),
              const SizedBox(height: AppSpacing.s12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          'مبيعات النهاردة',
                          style: TextStyle(
                            color: AppColors.onAction.withValues(alpha: 0.88),
                            fontSize: AppFontSize.f12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.s2),
                        Text(
                          salesText,
                          textDirection: ui.TextDirection.ltr,
                          style: const TextStyle(
                            color: AppColors.onAction,
                            fontSize: AppFontSize.f24,
                            fontWeight: FontWeight.w800,
                            height: 1.1,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    invoicesText,
                    style: TextStyle(
                      color: AppColors.onAction.withValues(alpha: 0.92),
                      fontSize: AppFontSize.f13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
