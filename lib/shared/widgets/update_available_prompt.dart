// lib/shared/widgets/update_available_prompt.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/utils/logger.dart';
import '../../features/admin/data/models/app_release.dart';
import '../../features/admin/presentation/providers/app_release_providers.dart';
import 'app_button.dart';

/// Prompts the user when a newer build has been published.
///
/// The current build comes from `pubspec.yaml` (through [currentAppInfoProvider])
/// and the newest release from `app_releases`. When that release's
/// `build_number` is higher than the installed one, a dialog opens with the
/// release notes and a "تحميل التحديث" button.
///
/// The button opens `download_url`: the direct link the platform admin enters
/// with the release. A release without a link still prompts, but shows the
/// support line instead of a button that goes nowhere.
///
/// "لاحقًا" closes the prompt for this run only, so the next launch asks again
/// until the update is installed. A mandatory release that has a link cannot be
/// dismissed, and one without a link can always be dismissed, so a broken link
/// can never lock someone out of the app.
class UpdateAvailablePrompt extends ConsumerStatefulWidget {
  const UpdateAvailablePrompt({super.key});

  @override
  ConsumerState<UpdateAvailablePrompt> createState() =>
      _UpdateAvailablePromptState();
}

class _UpdateAvailablePromptState extends ConsumerState<UpdateAvailablePrompt> {
  /// The dialog opens from a post-frame callback, so this flag is what keeps a
  /// rebuild from opening a second copy of it.
  bool _prompted = false;

  /// Set when the user chooses "لاحقًا": the prompt stays closed for this run.
  bool _postponed = false;

  @override
  Widget build(BuildContext context) {
    final AsyncValue<UpdateInfo> async = ref.watch(updateAvailableProvider);
    final UpdateInfo? info = async.valueOrNull;

    if (info == null || !info.isAvailable || info.latest == null) {
      return const SizedBox.shrink();
    }
    if (_prompted || _postponed) {
      return const SizedBox.shrink();
    }

    final AppRelease release = info.latest!;
    _prompted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _show(release);
    });

    return const SizedBox.shrink();
  }

  Future<void> _show(AppRelease release) async {
    final bool hasUrl = release.hasDownloadUrl;
    final bool canDismiss = !release.isMandatory || !hasUrl;

    await showDialog<void>(
      context: context,
      barrierDismissible: canDismiss,
      builder: (BuildContext dialogContext) => _UpdateDialog(
        release: release,
        onDownload: () => _openDownload(dialogContext, release.downloadUrl!),
        onPostpone: canDismiss
            ? () {
                Navigator.of(dialogContext).pop();
                if (mounted) setState(() => _postponed = true);
              }
            : null,
      ),
    );
  }

  Future<void> _openDownload(BuildContext context, String url) async {
    final Uri? uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme) {
      _snack(context, 'رابط التحميل غير صالح. يرجى التواصل مع الدعم.');
      return;
    }
    try {
      final bool launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) _snack(context, 'تعذّر فتح رابط التحميل.');
    } on Object catch (error) {
      AppLogger.warning('Launch error: $error');
      _snack(context, 'تعذّر فتح رابط التحميل.');
    }
  }

  void _snack(BuildContext context, String message) {
    final ScaffoldMessengerState? messenger =
        ScaffoldMessenger.maybeOf(context);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

/// The dialog itself: version, notes, the direct link, and the two buttons.
class _UpdateDialog extends StatelessWidget {
  const _UpdateDialog({
    required this.release,
    required this.onDownload,
    this.onPostpone,
  });

  final AppRelease release;
  final VoidCallback onDownload;
  final VoidCallback? onPostpone;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color accent = release.isMandatory ? scheme.error : scheme.primary;
    final String notes = release.releaseNotes?.trim() ?? '';
    final List<String> lines = notes.isEmpty
        ? const <String>[]
        : notes
            .split(RegExp(r'\r?\n'))
            .where((String line) => line.trim().isNotEmpty)
            .toList(growable: false);

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      contentPadding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  CircleAvatar(
                    radius: 23,
                    backgroundColor: accent.withValues(alpha: 0.12),
                    child: Icon(Icons.system_update, color: accent),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          release.isMandatory
                              ? 'تحديث إجباري متوفر'
                              : 'تحديث جديد متوفر',
                          style: theme.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'الإصدار ${release.versionName} · بناء ${release.buildNumber}',
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (lines.isNotEmpty) ...<Widget>[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'ما الجديد في هذا الإصدار',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 6),
                      for (final String line in lines)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Padding(
                                padding: const EdgeInsets.only(top: 7),
                                child: Icon(Icons.circle, size: 6, color: accent),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  line.trim(),
                                  style: theme.textTheme.bodySmall
                                      ?.copyWith(height: 1.5),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              if (release.hasDownloadUrl)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'رابط التحميل المباشر',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      SelectableText(
                        release.downloadUrl!,
                        maxLines: 2,
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.left,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.primary,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                )
              else
                Text(
                  'تواصل مع الدعم للحصول على التحديث.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              const SizedBox(height: 16),
              if (release.hasDownloadUrl)
                AppButton(
                  label: 'تحميل التحديث',
                  icon: Icons.download,
                  expanded: true,
                  onPressed: onDownload,
                ),
              if (onPostpone != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: AppButton(
                    label: 'لاحقًا',
                    variant: AppButtonVariant.text,
                    expanded: true,
                    onPressed: onPostpone,
                  ),
                ),
              const SizedBox(height: 6),
              Text(
                release.hasDownloadUrl
                    ? 'يفتح الرابط في المتصفح ويحمّل الملف مباشرة.'
                    : 'لن يظهر زر التحميل قبل أن يُسجَّل للإصدار رابط.',
                textAlign: TextAlign.center,
                style: theme.textTheme.labelSmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
