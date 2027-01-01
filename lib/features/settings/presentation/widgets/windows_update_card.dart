// lib/features/settings/presentation/widgets/windows_update_card.dart
//
// كارت «تحديث التطبيق» في الإعدادات: بيعرض النسخة الشغالة، وبيتحقق من آخر
// إصدار منشور، ولو فيه أحدث بينزّله ويستبدل التطبيق ويعيد فتحه.

import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/update/app_release.dart';
import '../../../../core/update/update_providers.dart';
import '../../../../core/version/app_version_text.dart';
import '../../../../shared/widgets/app_button.dart';

/// كارت التحديث. بيرجع `SizedBox.shrink` على أي منصة غير ويندوز، فالشاشة
/// نفسها مش محتاجة تعرف المنصة.
class WindowsUpdateCard extends ConsumerStatefulWidget {
  const WindowsUpdateCard({super.key});

  @override
  ConsumerState<WindowsUpdateCard> createState() => _WindowsUpdateCardState();
}

class _WindowsUpdateCardState extends ConsumerState<WindowsUpdateCard> {
  @override
  void initState() {
    super.initState();
    if (!selfUpdateSupported) return;
    // تحقق صامت عند أول بناء: مفيش وميض «جارٍ التحقق» ولا إزعاج.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(windowsUpdateProvider.notifier).check(silent: true);
    });
  }

  Future<void> _confirmAndInstall(AppRelease release) async {
    final bool? go = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('تحديث التطبيق'),
        content: Text(
          'هيتم تنزيل الإصدار ${release.version ?? 'الجديد'} '
          'واستبدال ملفات التطبيق.\n\n'
          'التطبيق هيفتح تاني لوحده بعد التحديث. بياناتك (الشركة، الفواتير، '
          'الإعدادات) مش هتتأثر — بتتخزن بره ملفات التطبيق.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('بعدين'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('حدّث دلوقتي'),
          ),
        ],
      ),
    );
    if (go != true || !mounted) return;
    await ref.read(windowsUpdateProvider.notifier).install();
  }

  @override
  Widget build(BuildContext context) {
    if (!selfUpdateSupported) return const SizedBox.shrink();

    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final UpdateState update =
        ref.watch(windowsUpdateProvider).valueOrNull ?? const UpdateState();

    return Container(
      padding: const EdgeInsets.all(AppSpacing.s14),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.system_update_alt, size: 20, color: scheme.primary),
              const SizedBox(width: AppSpacing.s8),
              Text(
                'تحديث التطبيق',
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const Spacer(),
              AppVersionText(style: theme.textTheme.bodySmall),
            ],
          ),
          const SizedBox(height: AppSpacing.s8),
          if (update.installing) ...<Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'بيتنزّل التحديث… بيكمّل لو قفلت النافذة.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                TextButton(
                  onPressed: () =>
                      ref.read(windowsUpdateProvider.notifier).cancelInstall(),
                  child: const Text('إلغاء'),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s4),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: update.progress,
                minHeight: 6,
              ),
            ),
          ] else if (update.hasUpdate) ...<Widget>[
            Text(
              'فيه إصدار أحدث: ${update.release!.version ?? '#${update.release!.build}'}',
              style: theme.textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            if (update.release!.notes != null) ...<Widget>[
              const SizedBox(height: AppSpacing.s4),
              Text(
                update.release!.notes!,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: AppSpacing.s10),
            AppButton(
              label: 'تحديث الآن',
              icon: Icons.download_outlined,
              onPressed: () => _confirmAndInstall(update.release!),
            ),
          ] else ...<Widget>[
            Text(
              update.error ??
                  (update.checked
                      ? 'أنت على آخر إصدار منشور.'
                      : 'بنتحقق من آخر إصدار…'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: update.error != null
                    ? scheme.error
                    : scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.s10),
            AppButton(
              label: update.error != null ? 'إعادة المحاولة' : 'تحقق من التحديثات',
              variant: AppButtonVariant.outline,
              icon: Icons.refresh,
              isLoading: update.checking,
              onPressed: update.checking
                  ? null
                  : () => ref.read(windowsUpdateProvider.notifier).check(),
            ),
          ],
        ],
      ),
    );
  }
}
