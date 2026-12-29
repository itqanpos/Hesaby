// lib/features/notifications/presentation/widgets/push_enable_card.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/push_providers.dart';
import '../../../../app/theme/app_colors.dart';

/// Asks the user to allow notifications on this device.
///
/// It shows nothing once the device is registered, and nothing when the build
/// has no push configuration, so a phone or browser that cannot receive push
/// never sees a dead button.
class PushEnableCard extends ConsumerStatefulWidget {
  const PushEnableCard({super.key, required this.app});

  /// Which app the token belongs to: `hesaby` or `rep`.
  final String app;

  @override
  ConsumerState<PushEnableCard> createState() => _PushEnableCardState();
}

class _PushEnableCardState extends ConsumerState<PushEnableCard>
    with WidgetsBindingObserver {
  /// الكارت بيعيد قراءة إذن النظام كل مرة يظهر وكل مرة التطبيق يرجع من
  /// الخلفية.
  ///
  /// السيناريو اللي كان بيوجع: المستخدم يفعّل الإشعارات من إعدادات الموبايل،
  /// يرجع للتطبيق، ويلاقي «تفعيل» لسه موجود — لأن الحالة كانت بتتحسب مرة
  /// واحدة عند أول بناء ومفيش حاجة بتعيد قراءتها.
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  void _refresh() {
    // بعد أول إطار: `refresh` بيغيّر حالة provider، وتغييرها أثناء البناء
    // بيرمي.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(pushStatusProvider.notifier).refresh(app: widget.app);
    });
  }

  @override
  Widget build(BuildContext context) {
    final PushStatus status = ref.watch(pushStatusProvider);

    switch (status.state) {
      case PushState.unsupported:
      case PushState.notConfigured:
      case PushState.enabled:
        return const SizedBox.shrink();
      case PushState.idle:
      case PushState.working:
      case PushState.denied:
      case PushState.unsupportedBrowser:
      case PushState.needsHomeScreen:
      case PushState.iosTooOld:
      case PushState.failed:
        break;
    }

    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final bool needsHomeScreen = status.state == PushState.needsHomeScreen;
    final bool iosTooOld = status.state == PushState.iosTooOld;
    final bool unsupported = status.state == PushState.unsupportedBrowser ||
        needsHomeScreen ||
        iosTooOld;
    final bool denied = status.state == PushState.denied || unsupported;
    final bool failed = status.state == PushState.failed;
    final bool busy = status.isBusy;
    // «جرّب تاني» بيظهر في حالتين بس: النظام رفض الإذن (ممكن يقبل لو
    // لسه بيسمح بالنافذة)، أو التسجيل فشل. الحالات اللي المتصفح نفسه مش
    // بيدعمها مالهاش زرار، لأن مفيش حاجة تتجرب.
    final bool canRetry = status.state == PushState.denied || failed;
    // الرفض الدائم على أندرويد ما بيعرضش النافذة تاني، فبنفتح إعدادات
    // التطبيق في النظام بدل ما نفضل نطلب من غير فايدة.
    final bool canOpenSettings = status.state == PushState.denied;

    final IconData icon = needsHomeScreen
        ? Icons.add_to_home_screen
        : unsupported
            ? Icons.public_off
            : denied
                ? Icons.notifications_off_outlined
                : failed
                    ? Icons.error_outline
                    : Icons.notifications_active_outlined;

    final String title = needsHomeScreen
        ? 'افتح التطبيق من الأيقونة'
        : iosTooOld
            ? 'الآيفون محتاج iOS 16.4 أو أحدث'
            : unsupported
                ? 'المتصفح ده مش بيدعم الإشعارات'
                : denied
                    ? 'الإشعارات مقفولة على الجهاز'
                    : failed
                        ? 'مقدرناش نفعّل الإشعارات'
                        : 'فعّل الإشعارات على الجهاز';

    final String body = needsHomeScreen
        ? 'على الآيفون: افتح الموقع في Safari، دوس "مشاركة" ثم "إضافة إلى '
            'الشاشة الرئيسية"، وبعدها افتح حسابي من الأيقونة اللي اتضافت. '
            'الإشعارات مش شغالة في تاب Safari العادي.'
        : iosTooOld
            ? 'الإشعارات على الآيفون محتاجة iOS 16.4 أو أحدث. حدّث النظام، '
                'أو استخدم تطبيق أندرويد.'
            : unsupported
                ? 'افتح حسابي من Chrome أو Safari. المتصفح اللي جوّه واتساب '
                    'أو فيسبوك مش بيدعم الإشعارات.'
                : denied
                    ? 'فعّلها من إعدادات الإشعارات، وبعدين ارجع هنا تاني.'
                    : failed
                        ? (status.message ?? 'حصل خطأ غير متوقع.')
                        : 'هيوصلك تنبيه أول ما يحصل جديد: مخزون قرب يخلص، '
                            'فاتورة متأخرة، أو طلب بضاعة.';

    return Card(
      margin: const EdgeInsets.fromLTRB(AppSpacing.s12, AppSpacing.s12, AppSpacing.s12, AppSpacing.s4),
      elevation: 0,
      color: colors.surfaceContainerHighest.withValues(alpha: 0.5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            CircleAvatar(
              radius: 20,
              backgroundColor: denied || failed
                  ? colors.errorContainer
                  : colors.primaryContainer,
              child: Icon(
                icon,
                size: 22,
                color: denied || failed
                    ? colors.onErrorContainer
                    : colors.onPrimaryContainer,
              ),
            ),
            const SizedBox(width: AppSpacing.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s4),
                  Text(
                    body,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                  if (canRetry || !unsupported) ...<Widget>[
                    const SizedBox(height: AppSpacing.s10),
                    Wrap(
                      spacing: AppSpacing.s8,
                      runSpacing: AppSpacing.s4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        FilledButton.tonalIcon(
                          onPressed: busy
                              ? null
                              : () => ref
                                  .read(pushStatusProvider.notifier)
                                  .enable(app: widget.app),
                          icon: busy
                              ? const SizedBox(
                                  width: AppSpacing.s16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2),
                                )
                              : const Icon(Icons.notifications_active,
                                  size: 18),
                          label: Text(
                            busy
                                ? 'بنفعّل...'
                                : canRetry
                                    ? 'جرّب تاني'
                                    : 'تفعيل',
                          ),
                        ),
                        if (canOpenSettings) ...<Widget>[
                          TextButton(
                            onPressed: () => ref
                                .read(pushStatusProvider.notifier)
                                .openSettings(),
                            child: const Text('إعدادات الإشعارات'),
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
