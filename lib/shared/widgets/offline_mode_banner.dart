// lib/shared/widgets/offline_mode_banner.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/app_colors.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';

/// شريط فوق كل الشاشات لما التطبيق يفتح بهوية محفوظة من غير جلسة سيرفر.
///
/// الحالة دي بتحصل لما التوكن يكون منتهي والنت مقطوع: التطبيق بيفتح (أحسن من
/// شاشة دخول مالهاش أي معنى بدون نت)، بس لازم الكاشير يعرف إن:
/// * الأرقام اللي قدامه من آخر نسخة محفوظة،
/// * والبيع بيتسجل على الجهاز وهيتزامن لما النت يرجع.
class OfflineModeBanner extends ConsumerWidget {
  const OfflineModeBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool offline = ref.watch(
      authProvider.select((AuthState s) => s.isOffline),
    );
    if (!offline) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      color: AppColors.warning.withValues(alpha: 0.12),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s12,
        vertical: AppSpacing.s6,
      ),
      child: Row(
        children: <Widget>[
          const Icon(
            Icons.cloud_off_outlined,
            size: AppSpacing.s14,
            color: AppColors.warning,
          ),
          const SizedBox(width: AppSpacing.s6),
          Expanded(
            child: Text(
              'وضع أوفلاين: البيانات من آخر نسخة محفوظة، والبيع بيتسجل على '
              'الجهاز وهيتزامن أول ما النت يرجع.',
              style: const TextStyle(
                fontSize: AppFontSize.f11,
                color: AppColors.warning,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
