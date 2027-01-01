// lib/shared/widgets/offline_banner.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../core/network/network_status_provider.dart';
import '../../core/storage/local_blob_store_provider.dart';
import '../../core/storage/storage_pressure.dart';

/// Auto-hiding banner that appears at the top of the app when the device
/// loses connectivity, or when the local storage is nearly full.
///
/// Takes **zero height** while everything is fine, so it is safe to always
/// include it in [AppShell]. The show/hide transition is animated to avoid
/// layout jank when the network flaps.
///
/// تنبيه المساحة بيظهر وانت **متصل** بس: وانت أوفلاين الرسالة اللي بتهم
/// الكاشير هي إن النت مقطوع، ورسالتين فوق بعض بيتلخبطوا. أول ما يوصل النت
/// ويبقى فيه عمليات معلّقة كتير، التنبيه بيظهر لوحده.
///
/// Placement: should be inserted *inside* the shell's `SafeArea` (below
/// the status bar on mobile) and *above* the page content.
class OfflineBanner extends ConsumerWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool isOnline = ref.watch(isOnlineProvider);
    final StoragePressure pressure = ref.watch(storagePressureProvider);

    Widget? body;
    if (!isOnline) {
      body = const _BannerBody(
        icon: Icons.cloud_off_outlined,
        message: 'لا يوجد اتصال بالإنترنت — بعض الميزات غير متاحة.',
      );
    } else if (pressure.level != StoragePressureLevel.ok) {
      body = _StorageBanner(pressure: pressure);
    }

    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeInOut,
      alignment: Alignment.topCenter,
      child: body ??
          const SizedBox(width: double.infinity, height: AppSpacing.s0),
    );
  }
}

/// رسالة مساحة التخزين. نفس شكل بانر الشبكة بالظبط، عشان التنبيهين
/// يبانوا كجزء من نفس الشريط.
class _StorageBanner extends StatelessWidget {
  const _StorageBanner({required this.pressure});

  final StoragePressure pressure;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool isFull = pressure.isFull;

    return _BannerBody(
      icon: isFull ? Icons.sd_card_alert_outlined : Icons.sd_storage_outlined,
      message: isFull
          ? 'مساحة التخزين على الجهاز امتلت — ارفع العمليات المعلّقة قبل ما '
              'تسجّل عمليات جديدة.'
          : 'مساحة التخزين على الجهاز قربت تمتلي — اتصل بالإنترنت عشان '
              'العمليات المعلّقة تترفع.',
      // الأحمر لما المساحة امتلت (مفيش تسجيل جديد)، والأصفر للتنبيه.
      backgroundOverride: isFull ? scheme.errorContainer : null,
      foregroundOverride: isFull ? scheme.onErrorContainer : null,
    );
  }
}

class _BannerBody extends StatelessWidget {
  const _BannerBody({
    required this.icon,
    required this.message,
    this.backgroundOverride,
    this.foregroundOverride,
  });

  final IconData icon;
  final String message;
  final Color? backgroundOverride;
  final Color? foregroundOverride;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;

    // Amber palette — follows Material's warning convention and reads
    // clearly in both light and dark themes.
    final Color background = backgroundOverride ??
        (isDark ? AppColors.warningBgDark : AppColors.warningBg);
    final Color foreground = foregroundOverride ??
        (isDark ? AppColors.warningFgOnDark : AppColors.warningFgDeep);

    return Material(
      color: background,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: <Widget>[
            Icon(
              icon,
              size: 18,
              color: foreground,
            ),
            const SizedBox(width: AppSpacing.s8),
            Expanded(
              child: Text(
                message,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: foreground,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
