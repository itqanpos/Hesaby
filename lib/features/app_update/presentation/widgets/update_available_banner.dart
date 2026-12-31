// lib/features/app_update/presentation/widgets/update_available_banner.dart

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../app/theme/app_colors.dart';

import '../../data/install_apk.dart';
import '../../data/update_download_service.dart';
import '../../domain/app_release.dart';
import '../providers/app_update_providers.dart';

/// معاينة محلية للبانر على الويب أثناء التطوير (`--dart-define=UPDATE_BANNER_PREVIEW=true`).
/// القيمة الافتراضية false، فالنسخة اللي بتوصل للعميل ما بتتأثرش.
const bool kUpdateBannerPreview =
    bool.fromEnvironment('UPDATE_BANNER_PREVIEW');

/// شريط «فيه تحديث» — بيتنزّل ويستبّ جوه التطبيق، مش بيفتح المتصفح.
///
/// بيظهر على أندرويد بس: الويب بيتحدّث لوحده مع أول تحميل، والويندوز ليه
/// مسار تحديث مختلف.
class AppUpdateBanner extends ConsumerStatefulWidget {
  const AppUpdateBanner({super.key});

  static bool get _platformSupported =>
      kUpdateBannerPreview ||
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  @override
  ConsumerState<AppUpdateBanner> createState() => _AppUpdateBannerState();
}

class _AppUpdateBannerState extends ConsumerState<AppUpdateBanner> {
  static const String _dismissedKey = 'app_update_dismissed_build';

  final UpdateDownloadService _downloader = UpdateDownloadService();
  bool _downloading = false;
  bool _installRequested = false;
  int _received = 0;
  int? _total;
  String? _error;
  int? _dismissedBuild;

  @override
  void initState() {
    super.initState();
    _loadDismissed();
  }

  Future<void> _loadDismissed() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() => _dismissedBuild = prefs.getInt(_dismissedKey));
    } on Object {
      // لو التخزين المحلي فشل، البانر يظهر عادي — الأهم إن المستخدم يعرف.
    }
  }

  Future<void> _dismiss(AppRelease release) async {
    setState(() => _dismissedBuild = release.buildNumber);
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_dismissedKey, release.buildNumber);
    } on Object {
      // مش مشكلة: هيختفي في الجلسة دي بس.
    }
  }

  Future<void> _start(AppRelease release) async {
    final String? url = release.downloadUrl?.trim();
    if (url == null || url.isEmpty) {
      setState(() => _error = 'الإصدار ده مالوش رابط تحميل.');
      return;
    }
    setState(() {
      _downloading = true;
      _installRequested = false;
      _received = 0;
      _total = release.fileSizeBytes;
      _error = null;
    });

    final UpdateDownloadResult result = await _downloader.download(
      url: url,
      fileName: 'hesabi-${release.versionName}-${release.buildNumber}.apk',
      expectedBytes: release.fileSizeBytes,
      onProgress: (int received, int? total) {
        if (!mounted) return;
        setState(() {
          _received = received;
          _total = total ?? _total;
        });
      },
    );

    if (!mounted) return;
    if (result.cancelled) {
      setState(() => _downloading = false);
      return;
    }
    if (!result.ok) {
      setState(() {
        _downloading = false;
        _error = result.failed ?? 'تعذّر تنزيل التحديث.';
      });
      return;
    }

    // الملف كامل: بنفتح مثبّت النظام. المستخدم هو اللي بيأكد التسطيب، ولو
    // رفض بنقول له واضح بدل ما الشاشة تفضل ساكتة.
    final String? installError = await ApkInstaller().open(result.filePath!);
    if (!mounted) return;
    setState(() {
      _downloading = false;
      _installRequested = installError == null;
      _error = installError;
    });
  }

  void _cancel() {
    _downloader.cancel();
    setState(() => _downloading = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!AppUpdateBanner._platformSupported) return const SizedBox.shrink();

    final AsyncValue<AppRelease?> pending = ref.watch(pendingAppUpdateProvider);
    final AppRelease? release = pending.valueOrNull;
    if (release == null) return const SizedBox.shrink();
    if (!release.isMandatory && _dismissedBuild == release.buildNumber) {
      return const SizedBox.shrink();
    }

    final ThemeData theme = Theme.of(context);
    final Color accent = theme.colorScheme.primary;
    final double? progress = (_total != null && _total! > 0)
        ? (_received / _total!).clamp(0.0, 1.0)
        : null;
    final String downloadedText = _mb(_received);
    final String totalText = _total != null ? _mb(_total!) : release.sizeText;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(
          AppSpacing.s12, AppSpacing.s8, AppSpacing.s12, AppSpacing.s0),
      padding: const EdgeInsets.all(AppSpacing.s12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.r12),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.system_update, color: accent, size: 20),
              const SizedBox(width: AppSpacing.s8),
              Expanded(
                child: Text(
                  _downloading
                      ? 'جارٍ تنزيل التحديث'
                      : 'فيه تحديث جديد — الإصدار ${release.versionName}',
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              if (release.isMandatory)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: AppSpacing.s8),
                  child: Text('إجباري',
                      style: theme.textTheme.labelSmall
                          ?.copyWith(color: theme.colorScheme.error)),
                ),
            ],
          ),
          if (_downloading) ...<Widget>[
            const SizedBox(height: AppSpacing.s8),
            Text(
              totalText.isEmpty
                  ? downloadedText
                  : '$downloadedText / $totalText',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.s6),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.r8),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: AppSpacing.s8,
                backgroundColor: accent.withValues(alpha: 0.15),
              ),
            ),
            const SizedBox(height: AppSpacing.s8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: _cancel,
                icon: const Icon(Icons.close, size: 18),
                label: const Text('إلغاء التنزيل'),
              ),
            ),
          ] else ...<Widget>[
            if ((release.notes ?? '').trim().isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.s4),
              Text(release.notes!.trim(), style: theme.textTheme.bodySmall),
            ],
            if (release.sizeText.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.s4),
              Text('حجم التحديث ${release.sizeText}',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.hintColor)),
            ],
            if (_error != null) ...<Widget>[
              const SizedBox(height: AppSpacing.s6),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            if (_installRequested) ...<Widget>[
              const SizedBox(height: AppSpacing.s6),
              Text(
                'فتحنا مثبّت التطبيقات. لو التسطيب مرفوض، اضغط «تحديث» تاني.',
                style: theme.textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: AppSpacing.s8),
            Row(
              children: <Widget>[
                FilledButton.icon(
                  onPressed: () => _start(release),
                  icon: const Icon(Icons.download, size: 18),
                  label: const Text('تحديث الآن'),
                ),
                if (!release.isMandatory) ...<Widget>[
                  const SizedBox(width: AppSpacing.s8),
                  TextButton(
                    onPressed: () => _dismiss(release),
                    child: const Text('لاحقًا'),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  static String _mb(int bytes) =>
      '${(bytes / (1024 * 1024)).toStringAsFixed(1)} ميجا';
}
