// lib/features/notifications/presentation/widgets/push_enable_card.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/push_providers.dart';

/// Asks the user to allow notifications on this device.
///
/// It shows nothing once the device is registered, and nothing when the build
/// has no push configuration, so a phone or browser that cannot receive push
/// never sees a dead button.
class PushEnableCard extends ConsumerWidget {
  const PushEnableCard({super.key, required this.app});

  /// Which app the token belongs to: `hesaby` or `rep`.
  final String app;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
      case PushState.failed:
        break;
    }

    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final bool unsupported = status.state == PushState.unsupportedBrowser;
    final bool denied = status.state == PushState.denied || unsupported;
    final bool failed = status.state == PushState.failed;
    final bool busy = status.isBusy;

    final IconData icon = unsupported
        ? Icons.public_off
        : denied
            ? Icons.notifications_off_outlined
            : failed
                ? Icons.error_outline
                : Icons.notifications_active_outlined;

    final String title = unsupported
        ? 'المتصفح ده مش بيدعم الإشعارات'
        : denied
            ? 'الإشعارات متقفلة من المتصفح'
            : failed
                ? 'مقدرناش نفعّل الإشعارات'
                : 'فعّل الإشعارات على الجهاز';

    final String body = unsupported
        ? 'افتح حسابي من Chrome أو Safari. على الآيفون لازم تضيف الموقع '
            'للشاشة الرئيسية الأول. المتصفح اللي جوّه واتساب أو فيسبوك '
            'مش بيدعم الإشعارات.'
        : denied
            ? 'فعّلها من إعدادات الموقع في المتصفح، وبعدين ارجع هنا تاني.'
            : failed
                ? (status.message ?? 'حصل خطأ غير متوقع.')
                : 'هيوصلك تنبيه أول ما يحصل جديد: مخزون قرب يخلص، '
                    'فاتورة متأخرة، أو طلب بضاعة.';

    return Card(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      elevation: 0,
      color: colors.surfaceContainerHighest.withValues(alpha: 0.5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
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
            const SizedBox(width: 12),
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
                  const SizedBox(height: 4),
                  Text(
                    body,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                  if (!denied) ...<Widget>[
                    const SizedBox(height: 10),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FilledButton.tonalIcon(
                        onPressed: busy
                            ? null
                            : () => ref
                                .read(pushStatusProvider.notifier)
                                .enable(app: app),
                        icon: busy
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.notifications_active, size: 18),
                        label: Text(
                          busy
                              ? 'بنفعّل...'
                              : failed
                                  ? 'جرّب تاني'
                                  : 'تفعيل',
                        ),
                      ),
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
