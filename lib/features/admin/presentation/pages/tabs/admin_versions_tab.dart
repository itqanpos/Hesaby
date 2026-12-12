// lib/features/admin/presentation/pages/tabs/admin_versions_tab.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../../../shared/widgets/app_button.dart';
import '../../../../../shared/widgets/app_empty.dart';
import '../../../../../shared/widgets/app_error.dart';
import '../../../../../shared/widgets/app_loader.dart';
import '../../../../../shared/widgets/app_text_field.dart';

import '../../../data/models/app_release.dart';
import '../../../data/repositories/admin_releases_repository.dart';
import '../../providers/app_release_providers.dart';

// ============================================================================
// Provider
// ============================================================================

final appReleasesProvider = FutureProvider.autoDispose<List<AppRelease>>((ref) {
  final AdminReleasesRepository? repository =
      ref.watch(adminReleasesRepositoryProvider);
  if (repository == null) {
    throw StateError('Supabase client is not initialised.');
  }
  return repository.listReleases();
});

// ============================================================================
// UI
// ============================================================================

class AdminVersionsTab extends ConsumerWidget {
  const AdminVersionsTab({super.key});

  Future<void> _showAddReleaseDialog(BuildContext context, WidgetRef ref) async {
    final bool? added = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _AddReleaseDialog(),
    );
    if (added == true) {
      ref.invalidate(appReleasesProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تسجيل الإصدار الجديد بنجاح.')));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncReleases = ref.watch(appReleasesProvider);

    return asyncReleases.when(
      loading: () => const AppLoader(),
      error: (Object error, StackTrace _) => AppErrorView(
        title: 'تعذّر تحميل الإصدارات',
        message: 'حدث خطأ: $error',
        retryLabel: 'إعادة المحاولة',
        onRetry: () => ref.invalidate(appReleasesProvider),
      ),
      data: (List<AppRelease> releases) {
        return Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(16),
              child: AppButton(
                label: 'تسجيل إصدار جديد (Release)',
                icon: Icons.new_releases,
                onPressed: () => _showAddReleaseDialog(context, ref),
              ),
            ),
            Expanded(
              child: releases.isEmpty
                  ? const AppEmptyView(
                      icon: Icons.system_update,
                      title: 'لا توجد إصدارات',
                      message: 'قم بتسجيل أول إصدار لك لتتمكن من تتبع التحديثات.',
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: releases.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        return _ReleaseCard(release: releases[index]);
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _ReleaseCard extends StatelessWidget {
  const _ReleaseCard({required this.release});
  final AppRelease release;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: release.isMandatory ? scheme.error : scheme.outlineVariant),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              CircleAvatar(
                backgroundColor: release.isMandatory ? scheme.errorContainer : scheme.primaryContainer,
                child: Icon(Icons.rocket_launch, color: release.isMandatory ? scheme.onErrorContainer : scheme.onPrimaryContainer),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'الإصدار ${release.versionName}',
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '(بناء ${release.buildNumber})',
                          style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      DateFormat('yyyy/MM/dd HH:mm').format(release.createdAt),
                      style: theme.textTheme.labelSmall?.copyWith(color: scheme.outline),
                    ),
                  ],
                ),
              ),
              if (release.isMandatory)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: scheme.error, borderRadius: BorderRadius.circular(6)),
                  child: const Text('إجباري', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                ),
            ],
          ),
          if (release.releaseNotes != null && release.releaseNotes!.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 8),
            Text('ملاحظات التحديث:', style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(release.releaseNotes!, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
          ],
          if (release.hasDownloadUrl) ...[
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Icon(Icons.link, size: 16, color: scheme.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    release.downloadUrl!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.ltr,
                    textAlign: TextAlign.left,
                    style: theme.textTheme.labelSmall?.copyWith(color: scheme.primary),
                  ),
                ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Icon(Icons.link_off, size: 16, color: scheme.outline),
                const SizedBox(width: 6),
                Text(
                  'بدون رابط تحميل',
                  style: theme.textTheme.labelSmall?.copyWith(color: scheme.outline),
                ),
              ],
            ),
          ]
        ],
      ),
    );
  }
}

// ============================================================================
// Add Release Dialog
// ============================================================================

class _AddReleaseDialog extends ConsumerStatefulWidget {
  const _AddReleaseDialog();
  @override
  ConsumerState<_AddReleaseDialog> createState() => _AddReleaseDialogState();
}

class _AddReleaseDialogState extends ConsumerState<_AddReleaseDialog> {
  final _versionCtrl = TextEditingController();
  final _buildCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _urlCtrl = TextEditingController();
  bool _isMandatory = false;
  bool _isLoading = false;
  String? _error;

  @override
  void dispose() {
    _versionCtrl.dispose(); _buildCtrl.dispose(); _notesCtrl.dispose(); _urlCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final version = _versionCtrl.text.trim();
    final buildNum = int.tryParse(_buildCtrl.text.trim()) ?? 0;

    if (version.isEmpty || buildNum <= 0) {
      setState(() => _error = 'الرجاء إدخال رقم إصدار وبناء صحيح');
      return;
    }

    final String url = _urlCtrl.text.trim();
    if (url.isNotEmpty && !url.startsWith('http')) {
      setState(() => _error = 'رابط التحميل لازم يبدأ بـ http أو https');
      return;
    }

    setState(() { _isLoading = true; _error = null; });

    try {
      final AdminReleasesRepository? repository =
          ref.read(adminReleasesRepositoryProvider);
      if (repository == null) {
        throw StateError('Supabase client is not initialised.');
      }
      await repository.createRelease(
        versionName: version,
        buildNumber: buildNum,
        isMandatory: _isMandatory,
        releaseNotes:
            _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
        downloadUrl: url.isEmpty ? null : url,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() { _isLoading = false; _error = 'خطأ: $e'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('تسجيل إصدار جديد'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppTextField(controller: _versionCtrl, label: 'رقم الإصدار', hint: 'مثال: 1.0.5'),
            const SizedBox(height: 12),
            AppTextField(
              controller: _buildCtrl,
              label: 'رقم البناء (Build Number)',
              hint: 'مثال: 6',
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 12),
            AppTextField(controller: _notesCtrl, label: 'ملاحظات التحديث (Release Notes)', maxLines: 3),
            const SizedBox(height: 12),
            AppTextField(
              controller: _urlCtrl,
              label: 'رابط التحميل المباشر (اختياري)',
              hint: 'https://github.com/itqanpos/Hesaby/releases/download/apk-latest/hesabi.apk',
            ),
            const SizedBox(height: 6),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                'الرابط نفسه كل بناء، والملف بيتبدّل مكانه. سيب الحقل فاضي لو مش عايز زر تحميل.',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ),
            const SizedBox(height: 16),
            SwitchListTile(
              title: const Text('تحديث إجباري'),
              subtitle: const Text('لن يتمكن المستخدم من استخدام التطبيق إلا بعد التحديث'),
              value: _isMandatory,
              onChanged: (v) => setState(() => _isMandatory = v),
              contentPadding: EdgeInsets.zero,
              activeThumbColor: Theme.of(context).colorScheme.error,
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ]
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _isLoading ? null : () => Navigator.pop(context), child: const Text('إلغاء')),
        AppButton(label: 'حفظ', isLoading: _isLoading, onPressed: _isLoading ? null : _submit),
      ],
    );
  }
}
