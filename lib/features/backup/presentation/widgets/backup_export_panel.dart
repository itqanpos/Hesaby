// lib/features/backup/presentation/widgets/backup_export_panel.dart

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../data/services/backup_file_service_base.dart';
import '../../data/services/drive/drive_config.dart';
import '../../domain/entities/backup_manifest.dart';
import '../../domain/entities/company_backup.dart';
import '../../domain/repositories/backup_export_repository.dart';
import '../../domain/services/backup_codec.dart';
import '../../domain/services/backup_exception.dart';
import '../../domain/services/drive_link_service.dart';
import '../../../product_import/presentation/widgets/product_import_section.dart';
import '../providers/backup_providers.dart';
import '../../../../../shared/widgets/app_feedback.dart';

/// Arabic names for the tables a backup carries, used when the page has to
/// tell the user what the file does not contain. Unknown tables fall back to
/// their raw name so nothing disappears from the message.
const Map<String, String> kBackupTableLabels = <String, String>{
  'branches': 'الفروع',
  'categories': 'التصنيفات',
  'units': 'وحدات القياس',
  'products': 'الأصناف',
  'product_units': 'وحدات الأصناف',
  'customers': 'العملاء',
  'suppliers': 'الموردون',
  'sales': 'فواتير البيع',
  'sale_items': 'بنود فواتير البيع',
  'sale_payments': 'مدفوعات الفواتير',
  'sale_returns': 'المرتجعات',
  'sale_return_items': 'بنود المرتجعات',
  'purchases': 'فواتير الشراء',
  'purchase_items': 'بنود فواتير الشراء',
  'stock_movements': 'حركات المخزون',
  'stock_count_sessions': 'جلسات الجرد',
  'stock_count_items': 'بنود الجرد',
  'cash_shifts': 'الورديات',
  'cash_transactions': 'حركات الخزنة',
  'branch_members': 'موظفو الفروع',
  'customer_payments': 'مدفوعات العملاء',
  'employees': 'الموظفون',
  'advances': 'السلف',
  'salaries': 'الرواتب',
  'expenses': 'المصروفات',
  'company_settings': 'إعدادات الشركة',
  'inventory_balances': 'أرصدة المخزون',
};

/// Settings, then البيانات, then النسخ الاحتياطي: manual export to the device.
class BackupExportPanel extends ConsumerStatefulWidget {
  const BackupExportPanel({
    super.key,
    required this.companyId,
    required this.companyName,
  });

  final String companyId;
  final String companyName;

  @override
  ConsumerState<BackupExportPanel> createState() => _BackupExportPanelState();
}

class _BackupExportPanelState extends ConsumerState<BackupExportPanel> {
  List<SavedBackupFile> _files = const <SavedBackupFile>[];
  Map<String, BackupDriveRecord> _driveRecords =
      const <String, BackupDriveRecord>{};
  DriveLinkState? _drive;
  BackupManifest? _lastManifest;
  bool _loadingFiles = true;
  bool _busy = false;
  bool _linking = false;
  int _uploadSent = 0;
  int _uploadTotal = 0;
  String? _busyLabel;
  String? _error;
  String? _driveError;
  Uint8List? _retryBytes;
  String? _retryFileName;

  @override
  void initState() {
    super.initState();
    _loadFiles();
  }

  Future<void> _loadFiles() async {
    try {
      final BackupFileService fileService =
          ref.read(backupFileServiceProvider);
      final List<SavedBackupFile> files = await fileService.listLocalFiles();
      final Map<String, BackupDriveRecord> records =
          await fileService.driveRecords();
      final DriveLinkState drive =
          await ref.read(driveLinkServiceProvider).state();
      if (!mounted) return;
      setState(() {
        _files = files;
        _driveRecords = records;
        _drive = drive;
        _loadingFiles = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingFiles = false;
        _error = 'مش قادر أقرا النسخ على الجهاز: $error';
      });
    }
  }

  Future<void> _createBackup() async {
    setState(() {
      _busy = true;
      _busyLabel = 'بنجهز النسخة من السيرفر...';
      _error = null;
    });
    try {
      final String appVersion =
          await ref.read(backupAppVersionProvider.future);
      final BackupExportRepository repository =
          ref.read(backupExportRepositoryProvider);
      final CompanyBackup backup = await repository.export(
        companyId: widget.companyId,
        appVersion: appVersion,
      );

      if (!mounted) return;
      setState(() => _busyLabel = 'بنكتب الملف على جهازك...');

      final Uint8List bytes = BackupCodec.encode(
        manifest: backup.manifest,
        tables: backup.tables,
      );
      final SavedBackupFile saved = await ref
          .read(backupFileServiceProvider)
          .save(
            fileName: BackupCodec.suggestedFileName(backup.manifest),
            bytes: bytes,
          );

      if (!mounted) return;
      setState(() => _lastManifest = backup.manifest);

      final DriveLinkState drive = _drive ??
          await ref.read(driveLinkServiceProvider).state();
      bool uploaded = false;
      if (drive.canUpload) {
        uploaded = await _uploadToDrive(
          bytes: bytes,
          fileName: saved.fileName,
        );
      }
      await _loadFiles();
      if (!mounted) return;

      // The path is Latin text inside an Arabic sentence: without the
      // embedding marks the bidi algorithm reorders its slashes and the user
      // cannot read where the file went.
      _showMessage(
        uploaded
            ? 'اتعملت النسخة: ${backup.manifest.totalRows} صف\n'
                'على جهازك و Google Drive'
            : 'اتعملت النسخة: ${backup.manifest.totalRows} صف\n'
                'في \u202A${saved.location}\u202C',
      );
    } on BackupException catch (error) {
      if (mounted) {
        setState(() => _error = error.message);
        // البانر فوق في أول الـListView، والزرار تحت: المستخدم اللي داس
        // «إنشاء نسخة الآن» ما بيشوفش الخطأ خالص، فالزرار يبان كأنه مش شغال.
        _showMessage(error.message);
      }
    } catch (error) {
      if (mounted) {
        final String text = 'النسخة ما اتعملتش: $error';
        setState(() => _error = text);
        _showMessage(text);
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _busyLabel = null;
        });
      }
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    showAppMessage(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 16, 32, 32),
      children: <Widget>[
        if (_busy) ...<Widget>[
          const LinearProgressIndicator(minHeight: 2),
          const SizedBox(height: AppSpacing.s8),
          Text(_busyLabel ?? '...', style: theme.textTheme.bodySmall),
          if (_uploadTotal > 0 && _busyLabel != null &&
              _busyLabel!.contains('Drive'))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '${((_uploadSent / _uploadTotal) * 100).clamp(0, 100).toStringAsFixed(0)}%'
                ' · ${_formatSize(_uploadSent)} من ${_formatSize(_uploadTotal)}',
                style: theme.textTheme.bodySmall,
              ),
            ),
          const SizedBox(height: AppSpacing.s12),
        ],
        if (_error != null) ...<Widget>[
          _Banner(
            icon: Icons.error_outline,
            color: theme.colorScheme.error,
            text: _error!,
          ),
          const SizedBox(height: AppSpacing.s12),
        ],
        if (_driveError != null) ...<Widget>[
          _Banner(
            icon: Icons.cloud_off,
            color: theme.colorScheme.error,
            text: _driveError!,
          ),
          if (_retryBytes != null && _retryFileName != null) ...<Widget>[
            const SizedBox(height: AppSpacing.s8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton(
                label: 'جرّب الرفع على Drive تاني',
                icon: Icons.refresh,
                variant: AppButtonVariant.outline,
                isLoading: _busy,
                onPressed: _busy
                    ? null
                    : () async {
                        final Uint8List? bytes = _retryBytes;
                        final String? name = _retryFileName;
                        if (bytes == null || name == null) return;
                        setState(() {
                          _busy = true;
                          _busyLabel = 'بنرفع النسخة على Google Drive...';
                        });
                        final bool ok = await _uploadToDrive(
                          bytes: bytes,
                          fileName: name,
                        );
                        if (!mounted) return;
                        setState(() {
                          _busy = false;
                          _busyLabel = null;
                        });
                        if (ok) {
                          _showMessage(
                            'النسخة بقت على جهازك وعلى Google Drive.',
                          );
                        }
                      },
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.s12),
        ],
        _Card(child: _exportCard(theme)),
        if (_lastManifest != null && _lastManifest!.isPartial) ...<Widget>[
          const SizedBox(height: AppSpacing.s12),
          _Banner(
            icon: Icons.info_outline,
            color: theme.colorScheme.tertiary,
            text: _gapsText(_lastManifest!),
          ),
        ],
        const SizedBox(height: AppSpacing.s12),
        _Card(child: _driveCard(theme)),
        const SizedBox(height: AppSpacing.s12),
        _Card(child: _filesCard(theme)),
        const SizedBox(height: AppSpacing.s12),
        const ProductImportSection(),
        const SizedBox(height: AppSpacing.s12),
        _Card(child: _includedCard(theme)),
      ],
    );
  }

  String _gapsText(BackupManifest manifest) {
    final List<String> lines = <String>[
      'النسخة دي ناقصها حاجات، والملف بيقول ده بنفسه:',
    ];
    if (manifest.gapTables.isNotEmpty) {
      final List<String> names = manifest.gapTables.keys
          .map((String table) => kBackupTableLabels[table] ?? table)
          .toList()
        ..sort();
      lines.add('جداول مش موجودة في النسخة: ${names.join('، ')}');
      if (manifest.gapTables.values.any((String r) => r == 'owner only')) {
        lines.add('الجداول دي مالك الشركة بس اللي يقدر يصدّرها.');
      }
    }
    if (manifest.unregisteredTables.isNotEmpty) {
      lines.add(
        'جداول عليها بيانات شركة ولسه مش معروفة للنسخ: '
        '${manifest.unregisteredTables.join('، ')}',
      );
    }
    return lines.join('\n');
  }

  Widget _exportCard(ThemeData theme) {
    final ColorScheme scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'نسخة على الجهاز',
          style: theme.textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: AppSpacing.s4),
        Text(
          _files.isEmpty
              ? 'مفيش نسخة على الجهاز لحد الآن.'
              : 'آخر نسخة: ${_files.first.fileName}',
          style: theme.textTheme.bodySmall
              ?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: AppSpacing.s12),
        AppButton(
          label: 'إنشاء نسخة الآن',
          icon: Icons.save_outlined,
          isLoading: _busy,
          onPressed: _busy ? null : _createBackup,
        ),
      ],
    );
  }

  Future<bool> _uploadToDrive({
    required Uint8List bytes,
    required String fileName,
  }) async {
    setState(() {
      _busyLabel = 'بنرفع النسخة على Google Drive...';
      _uploadSent = 0;
      _uploadTotal = bytes.length;
      _driveError = null;
    });
    try {
      final DriveUploadResult result =
          await ref.read(driveLinkServiceProvider).upload(
                bytes: bytes,
                fileName: fileName,
                onProgress: (int sent, int total) {
                  if (!mounted) return;
                  setState(() {
                    _uploadSent = sent;
                    _uploadTotal = total;
                  });
                },
              );
      final BackupDriveRecord record = BackupDriveRecord(
        driveFileId: result.fileId,
        uploadedAt: DateTime.now(),
        webViewLink: result.webViewLink,
      );
      await ref
          .read(backupFileServiceProvider)
          .saveDriveRecord(fileName, record);
      if (!mounted) return true;
      setState(() {
        _driveRecords = <String, BackupDriveRecord>{
          ..._driveRecords,
          fileName: record,
        };
        _retryBytes = null;
        _retryFileName = null;
      });
      return true;
    } on DriveLinkException catch (error) {
      _markDriveFailure(error.message, bytes, fileName);
      return false;
    } catch (error) {
      _markDriveFailure('$error', bytes, fileName);
      return false;
    }
  }

  void _markDriveFailure(String message, Uint8List bytes, String fileName) {
    if (!mounted) return;
    setState(() {
      // The local file is untouched; the message says so before it says what
      // went wrong, because that is the fact that matters.
      _driveError = 'النسخة اتحفظت على جهازك، والرفع على Google Drive '
          'ماحصلش: $message';
      _retryBytes = bytes;
      _retryFileName = fileName;
    });
  }

  Future<void> _connectDrive() async {
    setState(() {
      _linking = true;
      _driveError = null;
    });
    final DriveLinkState next = await ref.read(driveLinkServiceProvider).link();
    if (!mounted) return;
    setState(() {
      _linking = false;
      _drive = next;
    });
    if (next.status != DriveLinkStatus.linked &&
        (next.message ?? '').isNotEmpty) {
      _showMessage(next.message!);
    }
  }

  Future<void> _disconnectDrive() async {
    await ref.read(driveLinkServiceProvider).unlink();
    if (!mounted) return;
    setState(() {
      _drive = const DriveLinkState(status: DriveLinkStatus.notLinked);
    });
  }

  /// Uploads a file that is already on the device, for a retry after the app
  /// was closed. The bytes are read, never rewritten.
  Future<void> _uploadExisting(SavedBackupFile file) async {
    final Uint8List? bytes =
        await ref.read(backupFileServiceProvider).read(file.fileName);
    if (bytes == null) {
      _showMessage('مش قادر أقرا الملف من الجهاز عشان أرفعه.');
      return;
    }
    setState(() {
      _busy = true;
      _busyLabel = 'بنرفع النسخة على Google Drive...';
    });
    final bool ok = await _uploadToDrive(bytes: bytes, fileName: file.fileName);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _busyLabel = null;
    });
    if (ok) _showMessage('النسخة بقت على جهازك وعلى Google Drive.');
  }

  Widget _driveCard(ThemeData theme) {
    final ColorScheme scheme = theme.colorScheme;
    final DriveLinkState drive =
        _drive ?? const DriveLinkState(status: DriveLinkStatus.notConfigured);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Icon(Icons.cloud_outlined, color: scheme.primary),
            const SizedBox(width: AppSpacing.s8),
            Expanded(
              child: Text(
                'Google Drive',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            if (drive.status == DriveLinkStatus.linked)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'متصل',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.s6),
        Text(
          _driveText(drive),
          style: theme.textTheme.bodySmall
              ?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: AppSpacing.s12),
        if (drive.canConnect)
          // While waiting for Google there is nothing to tap, and a spinner on
          // its own says nothing: the wait is shown as words with a small
          // spinner beside them.
          if (_linking)
            Row(
              children: <Widget>[
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: AppSpacing.s10),
                Flexible(
                  child: Text(
                    'بنستنى موافقتك في Google...',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            )
          else
            AppButton(
              label: 'ربط Google Drive',
              icon: Icons.link,
              variant: AppButtonVariant.outline,
              onPressed: _busy ? null : _connectDrive,
            )
        else if (drive.status == DriveLinkStatus.linked)
          AppButton(
            label: 'فصل الربط',
            icon: Icons.link_off,
            variant: AppButtonVariant.outline,
            onPressed: _busy ? null : _disconnectDrive,
          )
        else
          AppButton(
            label: 'مش متاح دلوقتي',
            icon: Icons.link,
            variant: AppButtonVariant.outline,
            onPressed: null,
          ),
      ],
    );
  }

  String _driveText(DriveLinkState drive) {
    if (_linking) {
      return 'المتصفح فتح على صفحة موافقة Google. وافق على الإذن وارجع هنا؛ '
          'الصفحة هتتحدّث لوحدها أول ما الربط يخلص.';
    }
    switch (drive.status) {
      case DriveLinkStatus.linked:
        return 'متصل. أي نسخة جديدة بتتحفظ على جهازك وبتترفع على Drive في '
            'فولدر "${drive.folderName ?? kDriveFolderName}".';
      case DriveLinkStatus.notLinked:
      case DriveLinkStatus.expired:
        return drive.message ??
            'النسخ على Drive إذن منفصل عن تسجيل الدخول، ومش بيغيّر المستخدم '
                'اللي داخل بيه. التطبيق بيشوف الملفات اللي بيعملها هو بس.';
      case DriveLinkStatus.notConfigured:
        return drive.message ?? 'النسخ على Google Drive مش متنفذ في النسخة دي.';
    }
  }

  Widget _filesCard(ThemeData theme) {
    final ColorScheme scheme = theme.colorScheme;
    final bool canUpload = _drive?.canUpload ?? false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'النسخ المحفوظة على الجهاز',
          style: theme.textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: AppSpacing.s4),
        Text(
          'الملفات دي ملكك: Hesaby بيكتبها وبس، ومش بيمسحها ولا بيعدلها.',
          style: theme.textTheme.bodySmall
              ?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: AppSpacing.s8),
        if (!_loadingFiles && _files.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'مفيش ملفات لسه.',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        for (final SavedBackupFile file in _files)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.description_outlined, color: scheme.primary),
            // A long Latin file name in an Arabic list: kept on one line and
            // scaled down to fit, because a name broken mid-word reads like two
            // different files when the owner checks it on his phone.
            title: Align(
              alignment: AlignmentDirectional.centerStart,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  file.fileName,
                  textDirection: TextDirection.ltr,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ),
            subtitle: Text(
              '${_formatSize(file.byteSize)} · '
              '${_destinationLabel(file.fileName)}',
            ),
            trailing: canUpload && !_driveRecords.containsKey(file.fileName)
                ? IconButton(
                    tooltip: 'ارفع على Google Drive',
                    icon: const Icon(Icons.cloud_upload_outlined),
                    onPressed: _busy ? null : () => _uploadExisting(file),
                  )
                : null,
          ),
      ],
    );
  }

  /// Where this file is, as far as the app knows. Says "على الجهاز" until a
  /// Drive upload for it actually finished, never before.
  String _destinationLabel(String fileName) {
    final BackupDriveRecord? record = _driveRecords[fileName];
    if (record == null) return 'على الجهاز';
    return 'على الجهاز و Drive';
  }

  /// What the file carries, in the owner's terms. Each group names the tables
  /// behind it so the card can tell the truth about a partial export instead of
  /// claiming a group the file does not have.
  static const Map<String, List<String>> _includedGroups = <String, List<String>>{
    'الأصناف والتصنيفات والوحدات': <String>[
      'products',
      'product_units',
      'categories',
      'units',
    ],
    'العملاء والموردون ومدفوعاتهم': <String>[
      'customers',
      'suppliers',
      'customer_payments',
    ],
    'فواتير البيع والشراء والمرتجعات ومدفوعاتها': <String>[
      'sales',
      'sale_items',
      'sale_payments',
      'purchases',
      'purchase_items',
      'sale_returns',
      'sale_return_items',
    ],
    'حركات المخزون والجرد': <String>[
      'stock_movements',
      'stock_count_sessions',
      'stock_count_items',
    ],
    'الخزنة والورديات': <String>['cash_transactions', 'cash_shifts'],
    'الموظفون والسلف والرواتب والمصروفات': <String>[
      'employees',
      'advances',
      'salaries',
      'expenses',
    ],
    'الفروع وإعدادات الشركة': <String>['branches', 'company_settings'],
  };

  Widget _includedCard(ThemeData theme) {
    final ColorScheme scheme = theme.colorScheme;
    final BackupManifest? manifest = _lastManifest;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'النسخة بتشمل إيه',
          style: theme.textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: AppSpacing.s8),
        for (final MapEntry<String, List<String>> group
            in _includedGroups.entries)
          if (_groupLine(group, manifest) case final String line)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: <Widget>[
                  Icon(Icons.check, size: 16, color: scheme.primary),
                  const SizedBox(width: AppSpacing.s8),
                  Expanded(
                    child: Text(line, style: theme.textTheme.bodySmall),
                  ),
                ],
              ),
            ),
        const SizedBox(height: AppSpacing.s8),
        Text(
          'أرصدة المخزون مش بتتنسخ في الملف: بتتبني من حركات المخزون، فمش '
          'ممكن تختلف عن الحركات.',
          style: theme.textTheme.bodySmall
              ?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: AppSpacing.s8),
        Text(
          'النسخة اليدوية بس دلوقتي، وبتتحفظ على جهازك.',
          style: theme.textTheme.bodySmall
              ?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: AppSpacing.s8),
        // تحذير مقصود: الاسترجاع **حقيقي** وبيستبدل بيانات الشركة. النص القديم
        // كان بيقول «لسه مش متنفذ» وده بيكذب على المستخدم في أخطر مكان.
        Text(
          'الاسترجاع بيستبدل بيانات الشركة الحالية بالنسخة اللي هتختارها. '
          'اعمل نسخة احتياطية قبل ما تبدأ، وشوف المعاينة الأول — مفيش أي '
          'كتابة قبل تأكيدك.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.error,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  /// The group as it should read for this file: the tables this export left
  /// out are named in the line, and a group with nothing left in it is dropped.
  String? _groupLine(
    MapEntry<String, List<String>> group,
    BackupManifest? manifest,
  ) {
    if (manifest == null) return group.key;

    final List<String> missing = group.value
        .where(manifest.gapTables.containsKey)
        .map((String table) => kBackupTableLabels[table] ?? table)
        .toList();
    if (missing.isEmpty) return group.key;
    if (missing.length == group.value.length) return null;
    return '${group.key} (ناقص: ${missing.join('، ')})';
  }

  static String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes بايت';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} كيلوبايت';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} ميجابايت';
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: child,
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: 18, color: color),
          const SizedBox(width: AppSpacing.s8),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}
