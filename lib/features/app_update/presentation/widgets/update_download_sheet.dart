// lib/features/app_update/presentation/widgets/update_download_sheet.dart
//
// تنزيل التحديث جوه التطبيق: شريط تقدم + إلغاء + فتح مثبّت أندرويد.
//
// نفس المسار بيستخدمه البانر وزرار «تحميل» في الإشعارات — عشان أي مدخل
// للتحديث في التطبيق يعمل نفس الحاجة، ومحدش يتودّى للمتصفح تاني.

import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../data/install_apk.dart';
import '../../data/update_download_service.dart';
import '../../domain/app_release.dart';

/// بيفتح نافذة تنزيل التحديث. بترجّع true لو التسطيب اتفتح.
Future<bool> showAppUpdateSheet(
  BuildContext context, {
  required AppRelease release,
}) async {
  final bool? installed = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (BuildContext sheetContext) => UpdateDownloadSheet(release: release),
  );
  return installed ?? false;
}

class UpdateDownloadSheet extends StatefulWidget {
  const UpdateDownloadSheet({super.key, required this.release});

  final AppRelease release;

  @override
  State<UpdateDownloadSheet> createState() => _UpdateDownloadSheetState();
}

class _UpdateDownloadSheetState extends State<UpdateDownloadSheet> {
  final UpdateDownloadService _downloader = UpdateDownloadService();
  bool _downloading = false;
  bool _installRequested = false;
  int _received = 0;
  int? _total;
  String? _error;

  @override
  void initState() {
    super.initState();
    // التنزيل بيبدأ على طول: المستخدم دوس «تحميل» أصلًا.
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    _downloader.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    final String? url = widget.release.downloadUrl?.trim();
    if (url == null || url.isEmpty) {
      setState(() => _error = 'الإصدار ده مالوش رابط تحميل.');
      return;
    }
    setState(() {
      _downloading = true;
      _installRequested = false;
      _received = 0;
      _total = widget.release.fileSizeBytes;
      _error = null;
    });

    final UpdateDownloadResult result = await _downloader.download(
      url: url,
      fileName:
          'hesabi-${widget.release.versionName}-${widget.release.buildNumber}.apk',
      expectedBytes: widget.release.fileSizeBytes,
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

    final String? installError = await ApkInstaller().open(result.filePath!);
    if (!mounted) return;
    setState(() {
      _downloading = false;
      _installRequested = installError == null;
      _error = installError;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color accent = theme.colorScheme.primary;
    final double? progress = (_total != null && _total! > 0)
        ? (_received / _total!).clamp(0.0, 1.0)
        : null;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.s16, AppSpacing.s0, AppSpacing.s16, AppSpacing.s16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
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
                        : 'تحديث الإصدار ${widget.release.versionName}',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s8),
            if (_downloading) ...<Widget>[
              Text(
                '${_mb(_received)}${_total != null ? ' / ${_mb(_total!)}' : ''}',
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
              TextButton.icon(
                onPressed: () {
                  _downloader.cancel();
                  Navigator.of(context).pop(false);
                },
                icon: const Icon(Icons.close, size: 18),
                label: const Text('إلغاء التنزيل'),
              ),
            ] else ...<Widget>[
              if (_installRequested)
                Text(
                  'فتحنا مثبّت التطبيقات. لو التسطيب مرفوض، اضغط «إعادة المحاولة».',
                  style: theme.textTheme.bodySmall,
                ),
              if (_error != null)
                Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              const SizedBox(height: AppSpacing.s8),
              Row(
                children: <Widget>[
                  FilledButton.icon(
                    onPressed: _start,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('إعادة المحاولة'),
                  ),
                  const SizedBox(width: AppSpacing.s8),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: const Text('إغلاق'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _mb(int bytes) =>
      '${(bytes / (1024 * 1024)).toStringAsFixed(1)} ميجا';
}
