// lib/features/backup/presentation/pages/restore_page.dart

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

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
/// الخطوات: اختيار ملف من نسخ الجهاز ← معاينة من السيرفر (عدد الصفوف في
/// الملف وفي القاعدة، والأرصدة اللي هتتبني، والتحذيرات) ← تأكيد بكتابة اسم
/// الشركة ← الاسترجاع في معاملة واحدة على السيرفر.
///
/// مفيش كتابة على القاعدة قبل التأكيد: المعاينة دالة قراءة بس.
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
      _selected = file;
      _backup = null;
      _preview = null;
      _error = null;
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
      final CompanyBackup backup = BackupCodec.decode(bytes);
      if (backup.companyId != companyId) {
        throw BackupException(
          BackupFailureType.corrupt,
          'النسخة دي لشركة تانية: ${backup.companyName}',
        );
      }
      final RestorePreview preview =
          await ref.read(backupRestoreRepositoryProvider).preview(
                companyId: companyId,
                payload: _payload(backup),
              );
      if (!mounted) return;
      setState(() {
        _backup = backup;
        _preview = preview;
        _busy = false;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _message(e);
        _busy = false;
      });
    }
  }

  Map<String, dynamic> _payload(CompanyBackup backup) => <String, dynamic>{
        'manifest': backup.manifest.toJson(),
        'tables': backup.tables,
      };

  Future<void> _confirmAndRestore() async {
    final CompanyBackup? backup = _backup;
    final String? companyId =
        ref.read(companyContextProvider).currentCompany?.id;
    if (backup == null || companyId == null) return;

    final bool ok = await _askTypedConfirmation(backup.companyName);
    if (!ok || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(backupRestoreRepositoryProvider).restore(
            companyId: companyId,
            payload: _payload(backup),
          );
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم الاسترجاع')),
      );
      Navigator.of(context).pop(true);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _message(e);
      });
    }
  }

  Future<bool> _askTypedConfirmation(String companyName) async {
    final TextEditingController ctrl = TextEditingController();
    final bool? result = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('استرجاع النسخة؟'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Text('هيتم استبدال بيانات الشركة باللي في الملف.'),
            const SizedBox(height: 12),
            Text('اكتب اسم الشركة للتأكيد: $companyName',
                style: const TextStyle(fontSize: 12.5)),
            const SizedBox(height: 8),
            TextField(
              controller: ctrl,
              autofocus: true,
              decoration: const InputDecoration(
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx)
                .pop(ctrl.text.trim() == companyName.trim()),
            child: const Text('استرجاع'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    return result ?? false;
  }

  String _message(Object error) => error is BackupException
      ? error.message
      : 'حصل خطأ غير متوقع. جرّب تاني.';

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final CompanyContextState ctx = ref.watch(companyContextProvider);
    final String? companyName = ctx.currentCompany?.name;
    final List<SavedBackupFile>? files = _files;

    final bool desk = isDeskLayout(context);

    return AppShell(
      hideAppBar: desk,
      constrainContentWidth: !desk,
      backgroundColor: desk ? theme.scaffoldBackgroundColor : null,
      appBar: AppBar(
        title: const Text('استرجاع نسخة'),
        // راوت حقيقي: رجوع صريح لصفحة النسخ الاحتياطي.
        leading: BackButton(
          onPressed: () => context.goNamed(AppRouter.backupName),
        ),
      ),
      body: desk
          ? _buildDeskBody(context, theme, files, companyName)
          : files == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
              children: <Widget>[
                if (_error != null)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: theme.colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                if (files.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 48),
                    child: AppEmptyView(
                      icon: Icons.folder_off_outlined,
                      message: 'مفيش نسخة محفوظة على الجهاز',
                    ),
                  )
                else ...<Widget>[
                  Text(
                    'نسخ على الجهاز',
                    style: theme.textTheme.labelLarge,
                  ),
                  const SizedBox(height: 6),
                  for (final SavedBackupFile f in files)
                    _FileTile(
                      file: f,
                      selected: f.fileName == _selected?.fileName,
                      onTap: _busy ? null : () => _pick(f),
                    ),
                ],
                if (_busy)
                  const Padding(
                    padding: EdgeInsets.only(top: 24),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                if (_preview != null && _backup != null) ...<Widget>[
                  const SizedBox(height: 16),
                  _PreviewCard(
                    preview: _preview!,
                    companyName: _backup!.companyName,
                    exportedAt: _backup!.createdAt,
                    companyLabel: companyName,
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _busy ? null : _confirmAndRestore,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF0F7B6C),
                      minimumSize: const Size(0, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'استرجاع',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ],
            ),
    );
  }
  /// الويندوز: قايمة النسخ في عمود، ومعاينة النسخة المختارة والتأكيد في
  /// عمود جنبها — بدل ما المعاينة تنزل تحت القايمة وتخرج من الشاشة.
  Widget _buildDeskBody(
    BuildContext context,
    ThemeData theme,
    List<SavedBackupFile>? files,
    String? companyName,
  ) {
    if (files == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
      children: <Widget>[
        Row(
          children: <Widget>[
            IconButton(
              onPressed: () {
                if (context.mounted) {
                  Navigator.of(context).maybePop();
                }
              },
              icon: const Icon(Icons.arrow_forward),
              tooltip: 'رجوع',
            ),
            const SizedBox(width: 4),
            Text(
              'استرجاع نسخة',
              style: theme.textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'اختار نسخة من الجهاز، راجع المعاينة، وبعدها أكّد الاسترجاع.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              width: 440,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (_error != null)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _error!,
                        style: TextStyle(
                          color: theme.colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  if (files.isEmpty)
                    const AppEmptyView(
                      icon: Icons.folder_off_outlined,
                      message: 'مفيش نسخة محفوظة على الجهاز',
                    )
                  else ...<Widget>[
                    Text(
                      'نسخ على الجهاز',
                      style: theme.textTheme.labelLarge,
                    ),
                    const SizedBox(height: 6),
                    for (final SavedBackupFile f in files)
                      _FileTile(
                        file: f,
                        selected: f.fileName == _selected?.fileName,
                        onTap: _busy ? null : () => _pick(f),
                      ),
                  ],
                  if (_busy)
                    const Padding(
                      padding: EdgeInsets.only(top: 24),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _preview != null && _backup != null
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        _PreviewCard(
                          preview: _preview!,
                          companyName: _backup!.companyName,
                          exportedAt: _backup!.createdAt,
                          companyLabel: companyName,
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: _busy ? null : _confirmAndRestore,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text(
                            'استرجاع',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    )
                  : Container(
                      padding: const EdgeInsets.all(16),
                      decoration: deskPanelDecoration(context),
                      child: Text(
                        'اختار نسخة من القايمة عشان تشوف معاينتها هنا قبل '
                        'ما تأكّد الاسترجاع.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ],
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
      color: selected ? const Color(0xFFE6F2EF) : theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected
              ? const Color(0xFF0F7B6C)
              : theme.colorScheme.outlineVariant,
        ),
      ),
      child: ListTile(
        dense: true,
        onTap: onTap,
        leading: const Icon(Icons.inventory_2_outlined, size: 20),
        title: Text(
          file.fileName,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          '$when · $size',
          style: const TextStyle(fontSize: 11.5),
        ),
      ),
    );
  }
}

class _PreviewCard extends StatelessWidget {
  const _PreviewCard({
    required this.preview,
    required this.companyName,
    required this.exportedAt,
    this.companyLabel,
  });

  final RestorePreview preview;
  final String companyName;
  final DateTime exportedAt;
  final String? companyLabel;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            companyName,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 2),
          Text(
            'نسخة ${DateFormat('yyyy/MM/dd  HH:mm', 'en_US').format(exportedAt.toLocal())}',
            style: const TextStyle(fontSize: 11.5),
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              _Metric(label: 'صفوف في الملف', value: '${preview.rowsInFile}'),
              const SizedBox(width: 8),
              _Metric(label: 'صفوف في القاعدة', value: '${preview.rowsInDb}'),
            ],
          ),
          if (preview.warnings.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            for (final String w in preview.warnings)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Icon(Icons.warning_amber_rounded,
                        size: 15, color: Color(0xFFE65100)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        w,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF8A4B00),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 8),
          for (final RestoreTableCount t in preview.tables)
            if (t.inFile > 0 || t.inDb > 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 1),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        _tableLabels[t.table] ?? t.table,
                        style: const TextStyle(fontSize: 11.5),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      '${t.inFile} / ${t.inDb}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

/// أسماء الجداول بالعربي، عشان المعاينة تتقرا من غير ما تعرف أسماء القاعدة.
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
  'stock_movements': 'حركات المخزون',
  'stock_count_sessions': 'جلسات الجرد',
  'stock_count_items': 'بنود الجرد',
  'cash_shifts': 'الورديات',
  'cash_transactions': 'حركة الخزنة',
  'branch_members': 'أعضاء الفروع',
  'customer_payments': 'مدفوعات العملاء',
  'employees': 'الموظفين',
  'advances': 'السلف',
  'salaries': 'المرتبات',
  'expenses': 'المصروفات',
  'company_settings': 'إعدادات الشركة',
  'inventory_balances': 'أرصدة المخزون',
};

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFF5F7F7),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(label, style: const TextStyle(fontSize: 10.5)),
            const SizedBox(height: 2),
            Text(
              value,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
