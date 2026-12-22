// lib/features/backup/presentation/pages/restore_page.dart

import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../data/services/backup_file_service_base.dart';
import '../../domain/entities/company_backup.dart';
import '../../domain/repositories/backup_restore_repository.dart';
import '../../domain/services/backup_codec.dart';
import '../../domain/services/backup_exception.dart';
import '../providers/backup_providers.dart';

/// استرجاع نسخة احتياطية على نفس الشركة.
///
/// ثلاث حالات: اختيار ملف من نسخ الجهاز ← شاشة مراجعة (كل جدول: صفوف في
/// الملف مقابل صفوف في القاعدة، والتحذير إن البيانات هتتستبدل) ← تأكيد بكتابة
/// اسم الشركة. الملف الناقص جدول بيوقف الاسترجاع قبل ما يبدأ.
///
/// مفيش كتابة على القاعدة قبل التأكيد، وقبل الاسترجاع بيتاخد نسخة أمان على
/// الجهاز تلقائيًا.
class RestorePage extends ConsumerStatefulWidget {
  const RestorePage({super.key});

  @override
  ConsumerState<RestorePage> createState() => _RestorePageState();
}

class _RestorePageState extends ConsumerState<RestorePage> {
  List<SavedBackupFile>? _files;
  SavedBackupFile? _selected;
  CompanyBackup? _backup;
  RestorePreview? _preview;
  String? _error;
  bool _busy = false;
  String? _busyLabel;

  /// 0..1 وقت الاسترجاع، عشان الشريط يتحرك فعلاً.
  double? _progress;
  bool _showAllTables = false;

  @override
  void initState() {
    super.initState();
    _loadFiles();
  }

  Future<void> _loadFiles() async {
    try {
      final List<SavedBackupFile> files =
          await ref.read(backupFileServiceProvider).listLocalFiles();
      if (!mounted) return;
      setState(() => _files = files);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _files = const <SavedBackupFile>[];
        _error = _message(e);
      });
    }
  }

  Future<void> _pick(SavedBackupFile file) async {
    final String? companyId =
        ref.read(companyContextProvider).currentCompany?.id;
    if (companyId == null) {
      setState(() => _error = 'اختار شركة الأول.');
      return;
    }

    setState(() {
      _busy = true;
      _busyLabel = 'بنقرا الملف...';
      _selected = file;
      _backup = null;
      _preview = null;
      _error = null;
      _showAllTables = false;
    });

    try {
      final Uint8List? bytes =
          await ref.read(backupFileServiceProvider).read(file.fileName);
      if (bytes == null) {
        throw const BackupException(
          BackupFailureType.unreadable,
          'مش قادر أقرا الملف ده على الجهاز.',
        );
      }
      await _review(bytes, file, companyId);
    } on Object catch (e) {
      _fail(e);
    }
  }

  /// على الويب الملف بينزل في تنزيلات المتصفح، والشاشة مش بتقدر تقرا منها.
  /// فالزرار ده بيفتح ملف من جهاز المستخدم ويمشي على نفس مسار المراجعة.
  Future<void> _pickFromDevice() async {
    final String? companyId =
        ref.read(companyContextProvider).currentCompany?.id;
    if (companyId == null) {
      setState(() => _error = 'اختار شركة الأول.');
      return;
    }

    setState(() {
      _busy = true;
      _busyLabel = 'بنفتح الملف...';
      _error = null;
    });

    try {
      final FilePickerResult? picked = await FilePicker.pickFiles(
        withData: true,
        type: FileType.any,
      );
      if (picked == null || picked.files.isEmpty) {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _busyLabel = null;
        });
        return;
      }
      final PlatformFile pickedFile = picked.files.single;
      final Uint8List? bytes = pickedFile.bytes;
      if (bytes == null) {
        throw const BackupException(
          BackupFailureType.unreadable,
          'مش قادر أقرا الملف ده.',
        );
      }
      if (!pickedFile.name.toLowerCase().endsWith('.hesaby')) {
        throw const BackupException(
          BackupFailureType.corrupt,
          'الملف ده مش نسخة احتياطية (.hesaby).',
        );
      }
      final SavedBackupFile file = SavedBackupFile(
        fileName: pickedFile.name,
        location: pickedFile.name,
        byteSize: bytes.length,
      );
      if (!mounted) return;
      setState(() {
        _selected = file;
        _backup = null;
        _preview = null;
        _showAllTables = false;
        _busyLabel = 'بنراجع النسخة...';
      });
      await _review(bytes, file, companyId);
    } on Object catch (e) {
      _fail(e);
    }
  }

  Future<void> _review(
    Uint8List bytes,
    SavedBackupFile file,
    String companyId,
  ) async {
    final CompanyBackup backup = await BackupCodec.decodeOffThread(bytes);
    if (backup.companyId != companyId) {
      throw BackupException(
        BackupFailureType.corrupt,
        'النسخة دي لشركة تانية: ${backup.companyName}',
      );
    }
    if (mounted) setState(() => _busyLabel = 'بنراجع النسخة...');
    final RestorePreview preview = await ref
        .read(backupRestoreRepositoryProvider)
        .preview(
          companyId: companyId,
          manifest: backup.manifest.toJson(),
        )
        .timeout(_previewTimeout);
    if (!mounted) return;
    setState(() {
      _backup = backup;
      _preview = preview;
      _busy = false;
      _busyLabel = null;
    });
  }

  void _fail(Object e) {
    if (!mounted) return;
    setState(() {
      _error = _message(e);
      _busy = false;
      _busyLabel = null;
      _selected = null;
      _backup = null;
      _preview = null;
    });
  }

  void _backToList() {
    if (_busy) return;
    setState(() {
      _selected = null;
      _backup = null;
      _preview = null;
      _error = null;
    });
  }

  Map<String, dynamic> _payload(CompanyBackup backup) => <String, dynamic>{
        'manifest': backup.manifest.toJson(),
        'tables': backup.tables,
      };

  Future<void> _confirmAndRestore() async {
    final CompanyBackup? backup = _backup;
    final RestorePreview? preview = _preview;
    final String? companyId =
        ref.read(companyContextProvider).currentCompany?.id;
    if (backup == null || preview == null || companyId == null) return;
    if (preview.blocked) return;

    final bool ok = await showModalBottomSheet<bool>(
          context: context,
          isScrollControlled: true,
          backgroundColor: AppColors.surface,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          builder: (BuildContext ctx) => _ConfirmSheet(
            companyName: backup.companyName,
            rowsInFile: preview.rowsInFileTotal,
            rowsInDb: preview.rowsInDbTotal,
          ),
        ) ??
        false;
    if (!ok || !mounted) return;

    setState(() {
      _busy = true;
      _progress = null;
      _busyLabel = 'بنجهّز نسخة أمان...';
      _error = null;
    });

    try {
      // نسخة أمان على الجهاز قبل أي استرجاع: لو الملف اللي معاه مش اللي
      // بيظن، بياناته الحالية محفوظة في ملف تاني.
      final String appVersion =
          await ref.read(backupAppVersionProvider.future);
      final CompanyBackup safety = await ref
          .read(backupExportRepositoryProvider)
          .export(companyId: companyId, appVersion: appVersion)
          .timeout(_exportTimeout);
      final Uint8List safetyBytes = await BackupCodec.encodeOffThread(
        manifest: safety.manifest,
        tables: safety.tables,
      );
      await ref.read(backupFileServiceProvider).save(
            fileName: BackupCodec.suggestedFileName(safety.manifest),
            bytes: safetyBytes,
          );

      if (!mounted) return;
      setState(() => _busyLabel = 'بنرجّع البيانات...');

      final RestoreResult result = await ref
          .read(backupRestoreRepositoryProvider)
          .restore(
            companyId: companyId,
            payload: _payload(backup),
            onProgress: (RestoreProgress progress) {
              if (!mounted) return;
              setState(() {
                _progress = progress.fraction;
                _busyLabel = progress.phase == RestorePhase.uploading
                    ? 'بنرفع الملف... ${(progress.fraction * 100).round()}%'
                    : progress.phase == RestorePhase.applying
                        ? 'بنرجّع البيانات... الشركة مقفولة لحد ما يخلص'
                        : 'خلص';
              });
            },
          )
          .timeout(_restoreTimeout);

      if (!mounted) return;
      setState(() {
        _busy = false;
        _busyLabel = null;
        _progress = null;
      });

      // كل الشاشات كانت شايلة بيانات قبل الاسترجاع: بنصفّر مزوّدات الشركة
      // والنسخ، والرجوع للرئيسية يبني الشاشات من جديد فتقرا الأرقام الجديدة.
      _invalidateCompanyData();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم الاسترجاع: ${NumberFormat.decimalPattern('en_US').format(result.rowsInserted)} صف',
          ),
        ),
      );
      context.goNamed(AppRouter.homeName);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _busyLabel = null;
        _progress = null;
        _error = _message(e);
      });
      // الاسترجاع ممكن يتقطع في النص والشركة ناقصة بيانات: زرار واحد
      // واضح يعيد المحاولة بنفس الملف.
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_message(e)),
          duration: const Duration(seconds: 12),
          action: SnackBarAction(
            label: 'استرجاع تاني',
            onPressed: _confirmAndRestore,
          ),
        ),
      );
    }
  }

  /// المعاينة قراءة بس: لو اتأخرت أكتر من كده السيرفر مشغول.
  static const Duration _previewTimeout = Duration(minutes: 5);

  /// التصدير لشركة كبيرة بياخد ثواني، والاسترجاع أطول: المهل واسعة عن قصد.
  static const Duration _exportTimeout = Duration(minutes: 10);
  static const Duration _restoreTimeout = Duration(minutes: 20);

  void _invalidateCompanyData() {
    ref.invalidate(companyContextProvider);
    ref.invalidate(backupExportRepositoryProvider);
    ref.invalidate(backupRestoreRepositoryProvider);
    ref.invalidate(backupAppVersionProvider);
  }

  String _message(Object error) {
    if (error is TimeoutException) {
      return 'العملية خدت وقت أطول من المتوقع. ممكن تكون لسه شغالة على '
          'السيرفر: استنى دقيقة، حدّث، وبعدها جرّب تاني.';
    }
    if (error is BackupException) return error.message;
    return 'حصل خطأ غير متوقع. جرّب تاني.';
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final CompanyContextState ctx = ref.watch(companyContextProvider);
    final String? companyName = ctx.currentCompany?.name;
    final bool desk = isDeskLayout(context);

    return AppShell(
      hideAppBar: desk,
      constrainContentWidth: !desk,
      backgroundColor: desk ? theme.scaffoldBackgroundColor : null,
      appBar: AppBar(
        title: const Text('استرجاع نسخة'),
        leading: BackButton(
          onPressed: _selected != null && !desk
              ? _backToList
              : () => context.goNamed(AppRouter.backupName),
        ),
      ),
      body: desk
          ? _buildDeskBody(context, theme, companyName)
          : _buildMobileBody(context, theme, companyName),
    );
  }

  // ---------------------------------------------------------------------------
  // موبايل: قايمة النسخ، ولما تختار نسخة الشاشة بتبقى شاشة المراجعة.
  // ---------------------------------------------------------------------------
  Widget _buildMobileBody(
    BuildContext context,
    ThemeData theme,
    String? companyName,
  ) {
    if (_files == null) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_selected == null) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(AppSpacing.s14, AppSpacing.s12, AppSpacing.s14, AppSpacing.s24),
        children: <Widget>[
          if (_error != null) _ErrorBanner(message: _error!),
          if (kIsWeb) ...<Widget>[
            SizedBox(
              height: 46,
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _pickFromDevice,
                icon: const Icon(Icons.folder_open_outlined, size: 18),
                label: const Text(
                  'اختار ملف من الجهاز',
                  style: TextStyle(fontSize: AppFontSize.f13, fontWeight: FontWeight.w700),
                ),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: AppColors.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.s14),
          ],
          if (_files!.isEmpty) ...<Widget>[
            const Padding(
              padding: EdgeInsets.only(top: 48),
              child: AppEmptyView(
                icon: Icons.folder_off_outlined,
                message: 'مفيش نسخة محفوظة على الجهاز',
              ),
            ),
            Center(
              child: TextButton(
                onPressed: _busy ? null : _loadFiles,
                child: const Text('جرّب تاني'),
              ),
            ),
          ]
          else ...<Widget>[
            Text('نسخ على الجهاز', style: theme.textTheme.labelLarge),
            const SizedBox(height: AppSpacing.s8),
            for (final SavedBackupFile f in _files!)
              _FileTile(
                file: f,
                selected: false,
                onTap: _busy ? null : () => _pick(f),
              ),
          ],
          if (_busy) ...<Widget>[
            const SizedBox(height: AppSpacing.s20),
            Center(child: Text(_busyLabel ?? '')),
            if (_progress != null) ...<Widget>[
              const SizedBox(height: AppSpacing.s10),
              Center(
                child: SizedBox(
                  width: 220,
                  child: LinearProgressIndicator(
                    value: _progress,
                    minHeight: 6,
                  ),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.s8),
            const Center(child: CircularProgressIndicator()),
          ],
        ],
      );
    }

    return _reviewScaffold(context, theme, companyName, compact: true);
  }

  // ---------------------------------------------------------------------------
  // ويندوز: القايمة في عمود والمراجعة في عمود جنبها.
  // ---------------------------------------------------------------------------
  Widget _buildDeskBody(
    BuildContext context,
    ThemeData theme,
    String? companyName,
  ) {
    if (_files == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.s14, AppSpacing.s12, AppSpacing.s14, AppSpacing.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              IconButton(
                onPressed: () {
                  if (context.mounted) Navigator.of(context).maybePop();
                },
                icon: const Icon(Icons.arrow_forward),
                tooltip: 'رجوع',
              ),
              const SizedBox(width: AppSpacing.s4),
              Text(
                'استرجاع نسخة',
                style: theme.textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s12),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox(
                  width: 380,
                  child: ListView(
                    children: <Widget>[
                      if (_error != null) _ErrorBanner(message: _error!),
                      if (kIsWeb) ...<Widget>[
                        SizedBox(
                          height: 46,
                          child: OutlinedButton.icon(
                            onPressed: _busy ? null : _pickFromDevice,
                            icon: const Icon(Icons.folder_open_outlined, size: 18),
                            label: const Text(
                              'اختار ملف من الجهاز',
                              style: TextStyle(
                                  fontSize: AppFontSize.f13, fontWeight: FontWeight.w700),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: AppColors.border),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.s14),
                      ],
                      if (_files!.isEmpty) ...<Widget>[
                        const AppEmptyView(
                          icon: Icons.folder_off_outlined,
                          message: 'مفيش نسخة محفوظة على الجهاز',
                        ),
                        Center(
                          child: TextButton(
                            onPressed: _busy ? null : _loadFiles,
                            child: const Text('جرّب تاني'),
                          ),
                        ),
                      ]
                      else ...<Widget>[
                        Text('نسخ على الجهاز',
                            style: theme.textTheme.labelLarge),
                        const SizedBox(height: AppSpacing.s8),
                        for (final SavedBackupFile f in _files!)
                          _FileTile(
                            file: f,
                            selected: f.fileName == _selected?.fileName,
                            onTap: _busy ? null : () => _pick(f),
                          ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.s12),
                Expanded(
                  child: _selected == null
                      ? Container(
                          padding: const EdgeInsets.all(AppSpacing.s16),
                          decoration: deskPanelDecoration(context),
                          child: Text(
                            'اختار نسخة من القايمة عشان تراجعها هنا قبل '
                            'الاسترجاع.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        )
                      : _reviewScaffold(context, theme, companyName,
                          compact: false),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // شاشة المراجعة (الموبايل والعمود اليمين في الويندوز)
  // ---------------------------------------------------------------------------
  Widget _reviewScaffold(
    BuildContext context,
    ThemeData theme,
    String? companyName, {
    required bool compact,
  }) {
    final CompanyBackup? backup = _backup;
    final RestorePreview? preview = _preview;
    final bool blocked = preview?.blocked ?? false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(compact ? 14 : 0, 12, compact ? 14 : 0, 16),
            children: <Widget>[
              if (_error != null) _ErrorBanner(message: _error!),
              if (_busy && backup == null) ...<Widget>[
                const SizedBox(height: 40),
                Center(child: Text(_busyLabel ?? '')),
                const SizedBox(height: AppSpacing.s12),
                const Center(child: CircularProgressIndicator()),
              ],
              if (backup != null && preview != null) ...<Widget>[
                _FileCard(
                  file: _selected,
                  companyName: backup.companyName,
                  currentCompanyName: companyName,
                  exportedAt: backup.createdAt,
                ),
                const SizedBox(height: AppSpacing.s12),
                _WarningBanner(
                  title: 'هيتم استبدال بيانات الشركة الحالية ببيانات الملف.',
                  note: 'نسخة أمان تلقائية قبل الاسترجاع.',
                ),
                const SizedBox(height: AppSpacing.s12),
                if (blocked)
                  _BlockedCard(preview: preview)
                else
                  _TablesCard(
                    preview: preview,
                    showAll: _showAllTables,
                    onToggle: () =>
                        setState(() => _showAllTables = !_showAllTables),
                  ),
                const SizedBox(height: AppSpacing.s12),
                const _NoteLine(
                  text: 'أرصدة المخزون والعملاء تتحسب من المستندات.',
                ),
              ],
            ],
          ),
        ),
        if (backup != null && preview != null)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.s14, AppSpacing.s8, AppSpacing.s14, AppSpacing.s12),
              child: SizedBox(
                height: 48,
                child: FilledButton(
                  onPressed: _busy || blocked ? null : _confirmAndRestore,
                  style: FilledButton.styleFrom(
                    backgroundColor:
                        blocked ? AppColors.disabledFill : AppColors.danger,
                    disabledBackgroundColor: AppColors.disabledFill,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppColors.radiusActionButton),
                    ),
                  ),
                  child: Text(
                    blocked ? 'الاسترجاع متوقف' : 'استرجاع النسخة',
                    style: const TextStyle(
                      fontSize: AppFontSize.f15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// أجزاء الشاشة
// -----------------------------------------------------------------------------

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(AppSpacing.s10),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        message,
        style: TextStyle(color: theme.colorScheme.onErrorContainer),
      ),
    );
  }
}

class _FileTile extends StatelessWidget {
  const _FileTile({
    required this.file,
    required this.selected,
    required this.onTap,
  });

  final SavedBackupFile file;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DateTime? at = file.modifiedAt?.toLocal();
    final String when =
        at == null ? '' : DateFormat('yyyy/MM/dd  HH:mm', 'en_US').format(at);
    final String size = '${(file.byteSize / 1024).toStringAsFixed(0)} كيلوبايت';

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      color: selected ? AppColors.tealActionSurface : theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected
              ? AppColors.tealAction
              : theme.colorScheme.outlineVariant,
        ),
      ),
      child: ListTile(
        dense: true,
        onTap: onTap,
        leading: const Icon(Icons.inventory_2_outlined, size: 20),
        title: Text(
          file.fileName,
          style: const TextStyle(fontSize: AppFontSize.f13, fontWeight: FontWeight.w700),
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text('$when · $size', style: const TextStyle(fontSize: AppFontSize.f11_5)),
      ),
    );
  }
}

/// كارت الملف: اسمه وتاريخه وحجمه، وإنه لنفس الشركة.
class _FileCard extends StatelessWidget {
  const _FileCard({
    required this.file,
    required this.companyName,
    required this.currentCompanyName,
    required this.exportedAt,
  });

  final SavedBackupFile? file;
  final String companyName;
  final String? currentCompanyName;
  final DateTime exportedAt;

  @override
  Widget build(BuildContext context) {
    final DateTime at = exportedAt.toLocal();
    final String stamp = DateFormat('yyyy/MM/dd  HH:mm', 'en_US').format(at);
    final int size = file?.byteSize ?? 0;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.s14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppColors.radiusCard),
        border: Border.all(color: AppColors.cardBorder),
        boxShadow: AppColors.shadowItemCard,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.tealActionSurface,
                  borderRadius: BorderRadius.circular(AppColors.radiusIconBox),
                ),
                child: const Icon(Icons.description_outlined,
                    size: 20, color: AppColors.tealAction),
              ),
              const SizedBox(width: AppSpacing.s10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      file?.fileName ?? 'نسخة',
                      textDirection: TextDirection.ltr,
                      textAlign: TextAlign.right,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: AppFontSize.f12_5, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: AppSpacing.s2),
                    Text(
                      size > 0
                          ? '$stamp · ${(size / 1024).toStringAsFixed(0)} كيلوبايت'
                          : stamp,
                      style: const TextStyle(
                          fontSize: AppFontSize.f11, color: AppColors.meta),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s12),
          Container(height: 1, color: AppColors.line),
          const SizedBox(height: AppSpacing.s10),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  companyName,
                  style: const TextStyle(
                      fontSize: AppFontSize.f12, fontWeight: FontWeight.w700),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.chipOkBg,
                  borderRadius: BorderRadius.circular(AppColors.radiusChip),
                ),
                child: const Text(
                  'نفس الشركة',
                  style: TextStyle(
                    fontSize: AppFontSize.f10_5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.chipOkFg,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WarningBanner extends StatelessWidget {
  const _WarningBanner({required this.title, required this.note});

  final String title;
  final String note;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: AppColors.dangerBg,
        borderRadius: BorderRadius.circular(AppColors.radiusActionButton),
        border: Border.all(color: AppColors.dangerBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            title,
            style: const TextStyle(
              fontSize: AppFontSize.f12_5,
              fontWeight: FontWeight.w700,
              color: AppColors.chipBadFg,
              height: 1.5,
            ),
          ),
          const SizedBox(height: AppSpacing.s3),
          Row(
            children: <Widget>[
              const Icon(Icons.verified_user_outlined,
                  size: 13, color: AppColors.chipBadFg),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  note,
                  style: const TextStyle(
                      fontSize: AppFontSize.f11_5, color: AppColors.chipBadFg),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// جدول المراجعة: لكل جدول، اللي هيرجع من الملف واللي هيت مسح من القاعدة.
class _TablesCard extends StatelessWidget {
  const _TablesCard({
    required this.preview,
    required this.showAll,
    required this.onToggle,
  });

  final RestorePreview preview;
  final bool showAll;
  final VoidCallback onToggle;

  static const int _collapsed = 7;

  @override
  Widget build(BuildContext context) {
    final List<RestoreTableCount> visible = preview.tables
        .where((RestoreTableCount t) => t.inFile > 0 || t.inDb > 0)
        .toList(growable: false);
    final List<RestoreTableCount> shown =
        showAll ? visible : visible.take(_collapsed).toList(growable: false);

    return Container(
      padding: const EdgeInsets.fromLTRB(AppSpacing.s14, AppSpacing.s12, AppSpacing.s14, AppSpacing.s6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppColors.radiusCard),
        border: Border.all(color: AppColors.cardBorder),
        boxShadow: AppColors.shadowItemCard,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text('الجدول', style: _headerStyle),
              ),
              _TotalCell(value: preview.rowsInFileTotal, header: 'هيرجع'),
              _TotalCell(value: preview.rowsInDbTotal, header: 'هيتمسح'),
            ],
          ),
          Container(height: 1, color: AppColors.line),
          for (final RestoreTableCount t in shown)
            Container(
              height: 34,
              decoration: const BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: AppColors.lineSoft),
                ),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      _tableLabels[t.table] ?? t.table,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: AppFontSize.f12_5),
                    ),
                  ),
                  _Cell(
                    value: t.inFile,
                    color: t.inFile == t.inDb ? AppColors.ink : AppColors.green,
                  ),
                  _Cell(
                    value: t.inDb,
                    color: t.inDb == t.inFile
                        ? AppColors.ink
                        : AppColors.dangerStrong,
                  ),
                ],
              ),
            ),
          if (visible.length > _collapsed)
            TextButton(
              onPressed: onToggle,
              child: Text(
                showAll ? 'أقل' : 'كل الجداول (${preview.tableCount})',
                style: const TextStyle(
                    fontSize: AppFontSize.f11_5, fontWeight: FontWeight.w700),
              ),
            ),
        ],
      ),
    );
  }

  static const TextStyle _headerStyle = TextStyle(
    fontSize: AppFontSize.f10_5,
    fontWeight: FontWeight.w700,
    color: AppColors.label,
  );
}

class _Cell extends StatelessWidget {
  const _Cell({required this.value, required this.color});

  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 64,
      child: Text(
        NumberFormat.decimalPattern('en_US').format(value),
        textAlign: TextAlign.center,
        style: TextStyle(
            fontSize: AppFontSize.f12_5, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }
}

class _TotalCell extends StatelessWidget {
  const _TotalCell({required this.value, required this.header});

  final int value;
  final String header;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 64,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Text(header, style: _TablesCard._headerStyle),
        ],
      ),
    );
  }
}

/// الملف ناقص: بنقول إيه الناقص ومنع الاسترجاع.
class _BlockedCard extends StatelessWidget {
  const _BlockedCard({required this.preview});

  final RestorePreview preview;

  @override
  Widget build(BuildContext context) {
    final int count = preview.missingTables.length;
    final Map<String, int> dbCounts = <String, int>{
      for (final RestoreTableCount t in preview.tables) t.table: t.inDb,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            color: AppColors.dangerBg,
            borderRadius: BorderRadius.circular(AppColors.radiusActionButton),
            border: Border.all(color: AppColors.dangerBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'النسخة ناقصة $count جداول — الاسترجاع متوقف.',
                style: const TextStyle(
                  fontSize: AppFontSize.f12_5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.chipBadFg,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: AppSpacing.s3),
              const Text(
                'خد نسخة جديدة بعد التحديث.',
                style: TextStyle(
                    fontSize: AppFontSize.f11_5, color: AppColors.chipBadFg),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.s12),
        Container(
          padding: const EdgeInsets.fromLTRB(AppSpacing.s14, AppSpacing.s12, AppSpacing.s14, AppSpacing.s6),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppColors.radiusCard),
            border: Border.all(color: AppColors.cardBorder),
            boxShadow: AppColors.shadowItemCard,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const Row(
                children: <Widget>[
                  Expanded(
                    child: Text('جدول ناقص',
                        style: TextStyle(
                            fontSize: AppFontSize.f10_5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.label)),
                  ),
                  SizedBox(
                    width: 64,
                    child: Text('هيتمسح',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: AppFontSize.f10_5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.label)),
                  ),
                ],
              ),
              Container(height: 1, color: AppColors.line),
              for (final String t in preview.missingTables)
                Container(
                  constraints: const BoxConstraints(minHeight: 46),
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: AppColors.lineSoft),
                    ),
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              _tableLabels[t] ?? t,
                              style: const TextStyle(fontSize: AppFontSize.f12_5),
                            ),
                            Text(
                              t,
                              textDirection: TextDirection.ltr,
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                  fontSize: AppFontSize.f10, color: AppColors.meta),
                            ),
                          ],
                        ),
                      ),
                      _Cell(
                        value: dbCounts[t] ?? 0,
                        color: AppColors.dangerStrong,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _NoteLine extends StatelessWidget {
  const _NoteLine({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        const Icon(Icons.refresh, size: 15, color: AppColors.tealAction),
        const SizedBox(width: AppSpacing.s6),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontSize: AppFontSize.f11_5, color: AppColors.meta),
          ),
        ),
      ],
    );
  }
}

/// شيت التأكيد: كتابة اسم الشركة حرفيًا، والزرار ما يشتغلش غير لما يطابق.
class _ConfirmSheet extends StatefulWidget {
  const _ConfirmSheet({
    required this.companyName,
    required this.rowsInFile,
    required this.rowsInDb,
  });

  final String companyName;
  final int rowsInFile;
  final int rowsInDb;

  @override
  State<_ConfirmSheet> createState() => _ConfirmSheetState();
}

class _ConfirmSheetState extends State<_ConfirmSheet> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _matches =>
      _controller.text.trim() == widget.companyName.trim() &&
      widget.companyName.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final NumberFormat fmt = NumberFormat.decimalPattern('en_US');

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: 16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Text(
            'تأكيد الاسترجاع',
            style: TextStyle(fontSize: AppFontSize.f15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: AppSpacing.s6),
          Text(
            'هيتمسح ${fmt.format(widget.rowsInDb)} صف · '
            'هيرجع ${fmt.format(widget.rowsInFile)} صف',
            style: const TextStyle(fontSize: AppFontSize.f12, color: AppColors.meta),
          ),
          const SizedBox(height: AppSpacing.s6),
          const Text(
            'الشركة هتتقفل دقايق لحد ما الاسترجاع يخلص',
            style: TextStyle(
              fontSize: AppFontSize.f12,
              fontWeight: FontWeight.w700,
              color: AppColors.danger,
            ),
          ),
          const SizedBox(height: AppSpacing.s12),
          const Text(
            'اكتب اسم الشركة للتأكيد',
            style: TextStyle(fontSize: AppFontSize.f11_5, color: AppColors.meta),
          ),
          const SizedBox(height: AppSpacing.s6),
          TextField(
            controller: _controller,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              isDense: true,
              suffixIcon: _matches
                  ? const Icon(Icons.check, size: 18, color: AppColors.green)
                  : null,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: AppSpacing.s14),
          Row(
            children: <Widget>[
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: FilledButton(
                    onPressed:
                        _matches ? () => Navigator.of(context).pop(true) : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.danger,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'تأكيد',
                      style: TextStyle(
                          fontSize: AppFontSize.f13_5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.s10),
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppColors.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'إلغاء',
                      style: TextStyle(
                          fontSize: AppFontSize.f13_5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// أسماء الجداول بالعربي، عشان المراجعة تتقرا من غير ما تعرف أسماء القاعدة.
const Map<String, String> _tableLabels = <String, String>{
  'branches': 'الفروع',
  'categories': 'التصنيفات',
  'units': 'الوحدات',
  'products': 'الأصناف',
  'product_units': 'وحدات الأصناف',
  'customers': 'العملاء',
  'suppliers': 'الموردين',
  'sales': 'الفواتير',
  'sale_items': 'بنود الفواتير',
  'sale_payments': 'دفعات الفواتير',
  'sale_returns': 'المرتجعات',
  'sale_return_items': 'بنود المرتجعات',
  'purchases': 'المشتريات',
  'purchase_items': 'بنود المشتريات',
  'purchase_returns': 'مرتجع المشتريات',
  'purchase_return_items': 'بنود مرتجع المشتريات',
  'stock_movements': 'حركات المخزون',
  'stock_count_sessions': 'جلسات الجرد',
  'stock_count_items': 'بنود الجرد',
  'stock_negative_review': 'مراجعة النواقص',
  'shifts': 'الورديات',
  'cash_transactions': 'حركة الخزنة',
  'cash_accounts': 'الخزائن',
  'cash_categories': 'تصنيفات الخزنة',
  'treasuries': 'الخزائن الفرعية',
  'branch_members': 'أعضاء الفروع',
  'company_members': 'أعضاء الشركة',
  'company_settings': 'إعدادات الشركة',
  'company_invoice_counters': 'عدادات الفواتير',
  'company_devices': 'أجهزة الشركة',
  'company_support_grants': 'صلاحيات الدعم',
  'customer_payments': 'مدفوعات العملاء',
  'customer_balance_adjustments': 'تسويات أرصدة العملاء',
  'supplier_payments': 'مدفوعات الموردين',
  'employees': 'الموظفين',
  'employee_advances': 'السلف',
  'employee_salaries': 'المرتبات',
  'attendance_records': 'الحضور',
  'expenses': 'المصروفات',
  'subscription_payments': 'مدفوعات الاشتراك',
  'warehouses': 'المخازن',
  'sales_reps': 'المندوبين',
  'sales_rep_visits': 'زيارات المندوبين',
  'rep_target_settings': 'أهداف المندوبين',
  'rep_visit_plan': 'خطط الزيارات',
  'custody_stock_requests': 'طلبات عهدة',
  'notifications': 'الإشعارات',
  'notification_reads': 'قراءات الإشعارات',
  'support_tickets': 'تذاكر الدعم',
  'ticket_replies': 'ردود التذاكر',
  'offline_review_items': 'مراجعة العمليات أوفلاين',
  'gl_accounts': 'دليل الحسابات',
  'gl_journal_entries': 'القيود المحاسبية',
  'gl_journal_lines': 'بنود القيود',
  'gl_posting_errors': 'أخطاء الترحيل',
  'gl_unpaired_cash_movements': 'حركات خزنة غير مطابقة',
  'inventory_balances': 'أرصدة المخزون',
  'companies': 'بيانات الشركة',
};
