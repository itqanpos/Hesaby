// lib/features/product_import/presentation/pages/contact_import_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../companies/domain/entities/company_member.dart';
import '../../../companies/domain/entities/member_permission.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/members_providers.dart';
import '../../data/services/table_file_reader.dart';
import '../../domain/entities/contact_import.dart';
import '../../domain/entities/import_plan.dart';
import '../../domain/entities/parsed_table.dart';
import '../../domain/services/contact_import_planner.dart';
import '../../domain/services/contact_match_source.dart';
import '../providers/contact_import_providers.dart';
import '../providers/product_import_providers.dart';

/// استيراد عملاء أو موردين من ملف Excel/CSV — نفس خطوات استيراد الأصناف:
/// ربط الأعمدة ← معاينة ← تأكيد. مفيش كتابة قبل التأكيد.
class ContactImportPage extends ConsumerStatefulWidget {
  const ContactImportPage({required this.kind, super.key});

  final ContactImportKind kind;

  @override
  ConsumerState<ContactImportPage> createState() => _ContactImportPageState();
}

enum _Step { pick, mapping, preview, confirm, running, done }

class _ContactImportPageState extends ConsumerState<ContactImportPage> {
  _Step _step = _Step.pick;
  ParsedTable? _table;
  ContactImportMapping _mapping = const ContactImportMapping.empty();
  ContactImportPlan? _plan;
  List<ExistingContact> _matches = const <ExistingContact>[];
  ImportQuantityMode _balanceMode = ImportQuantityMode.setActual;
  int _previousRuns = 0;
  bool _updateExisting = false;
  bool _reading = false;
  bool _matching = false;
  String? _error;
  int _progressDone = 0;
  int _progressTotal = 0;
  ContactImportResult? _result;

  static const ContactImportPlanner _planner = ContactImportPlanner();

  bool get _isCustomer => widget.kind == ContactImportKind.customer;
  String get _noun => _isCustomer ? 'عميل' : 'مورد';
  String get _title => switch (_step) {
        _Step.pick => 'استيراد ${_isCustomer ? 'عملاء' : 'موردين'}',
        _Step.mapping => 'ربط الأعمدة',
        _Step.preview => 'معاينة الاستيراد',
        _Step.confirm => 'تأكيد الاستيراد',
        _Step.running => 'استيراد ${_isCustomer ? 'العملاء' : 'الموردين'}',
        _Step.done => 'نتيجة الاستيراد',
      };

  void _back() {
    switch (_step) {
      case _Step.pick:
        context.goNamed(AppRouter.backupName);
      case _Step.mapping:
        setState(() => _step = _Step.pick);
      case _Step.preview:
        setState(() => _step = _Step.mapping);
      case _Step.confirm:
        setState(() => _step = _Step.preview);
      case _Step.running:
      case _Step.done:
        setState(() => _step = _Step.pick);
    }
  }

  Future<void> _pickFile() async {
    setState(() {
      _reading = true;
      _error = null;
    });
    try {
      final ImportFile? file = await ref.read(importFilePickerProvider).pick();
      if (!mounted) return;
      if (file == null) {
        setState(() => _reading = false);
        return;
      }
      final ParsedTable table = ref.read(tableFileReaderProvider).read(file);
      if (!mounted) return;
      setState(() {
        _table = table;
        _mapping = guessContactMapping(table.headers);
        _plan = null;
        _reading = false;
        _step = _Step.mapping;
      });
    } on ImportException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _reading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'الملف مش مقروء.';
        _reading = false;
      });
    }
  }

  ContactImportPlan _buildPlan() {
    final ParsedTable table = _table!;
    return _planner.buildPlan(
      table: table,
      mapping: _mapping,
      existing: _matches,
      updateExisting: _updateExisting,
      balanceMode: _balanceMode,
      balanceSupported: _isCustomer,
    );
  }

  Future<void> _toPreview() async {
    final ParsedTable? table = _table;
    if (table == null) return;
    final String? companyId =
        ref.read(companyContextProvider).currentCompany?.id;
    if (companyId == null) {
      setState(() => _error = 'اختار شركة الأول');
      return;
    }
    setState(() {
      _matching = true;
      _error = null;
    });
    List<ExistingContact> matches;
    int previousRuns = 0;
    try {
      final ContactMatchSource source = ref.read(contactMatchSourceProvider);
      final Set<String> phones = <String>{};
      final Set<String> names = <String>{};
      for (final List<String> row in table.rows) {
        final String phone =
            table.cell(row, _mapping.columnFor(ContactImportField.phone)).trim();
        final String name =
            table.cell(row, _mapping.columnFor(ContactImportField.name)).trim();
        if (phone.isNotEmpty) phones.add(phone);
        if (name.isNotEmpty) names.add(name);
      }
      matches = await source.findMatches(
        kind: widget.kind,
        companyId: companyId,
        phones: phones,
        names: names,
      );
      previousRuns = await source.countPreviousRuns(
        kind: widget.kind,
        companyId: companyId,
        fileName: table.fileName,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _matching = false;
        _error = 'مش قادر أتأكد من ${_isCustomer ? 'العملاء' : 'الموردين'} '
            'الموجودين.\n${_failureDetail(error)}';
      });
      return;
    }
    if (!mounted) return;
    _matches = matches;
    _previousRuns = previousRuns;
    final ContactImportPlan plan = _buildPlan();
    setState(() {
      _plan = plan;
      _matching = false;
      _error = null;
      _step = _Step.preview;
    });
  }

  void _rebuild() {
    if (_table == null) return;
    setState(() => _plan = _buildPlan());
  }

  /// هل العضو معاه `customers.manage`؟ سياسة إدخال تسوية الرصيد بتشترطها.
  bool get _canWriteBalances {
    final CompanyMember? member =
        ref.read(currentMemberProvider).valueOrNull;
    if (member == null) return true;
    if (member.isOwner) return true;
    return member.hasPermission(MemberPermission.customersManage);
  }

  Future<void> _run() async {
    final ContactImportPlan? plan = _plan;
    final ParsedTable? table = _table;
    final String? companyId =
        ref.read(companyContextProvider).currentCompany?.id;
    if (plan == null || table == null || companyId == null) return;
    setState(() {
      _step = _Step.running;
      _progressDone = 0;
      _progressTotal = plan.writeCount;
      _error = null;
    });
    try {
      final ContactImportResult result =
          await ref.read(contactImportExecutorProvider).execute(
                companyId: companyId,
                kind: widget.kind,
                plan: plan,
                fileName: table.fileName,
                canWriteBalances: _canWriteBalances,
                onProgress: (int done, int total) {
                  if (!mounted) return;
                  setState(() {
                    _progressDone = done;
                    _progressTotal = total;
                  });
                },
              );
      if (!mounted) return;
      setState(() {
        _result = result;
        _step = _Step.done;
      });
    } on ImportException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _step = _Step.confirm;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'الاستيراد وقف. جرّب تاني.';
        _step = _Step.confirm;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool desk = isDeskLayout(context);

    final Widget body = ListView(
      padding: const EdgeInsets.fromLTRB(AppSpacing.s12, AppSpacing.s12, AppSpacing.s12, AppSpacing.s28),
      children: <Widget>[
        if (_error != null) _Banner(message: _error!),
        switch (_step) {
          _Step.pick => _pickStep(theme),
          _Step.mapping => _mappingStep(theme),
          _Step.preview => _previewStep(theme),
          _Step.confirm => _confirmStep(theme),
          _Step.running => _runningStep(theme),
          _Step.done => _doneStep(theme),
        },
      ],
    );

    return AppShell(
      hideAppBar: desk,
      constrainContentWidth: !desk,
      backgroundColor: desk ? theme.scaffoldBackgroundColor : null,
      appBar: AppBar(
        title: Text(_title),
        leading: BackButton(onPressed: _back),
      ),
      body: desk
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpacing.s14, AppSpacing.s12, AppSpacing.s14, AppSpacing.s0),
                  child: Row(
                    children: <Widget>[
                      IconButton(
                        onPressed: _back,
                        icon: const Icon(Icons.arrow_forward),
                        tooltip: 'رجوع',
                      ),
                      const SizedBox(width: AppSpacing.s4),
                      Text(
                        _title,
                        style: theme.textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 820),
                      child: body,
                    ),
                  ),
                ),
              ],
            )
          : body,
    );
  }

  Widget _pickStep(ThemeData theme) {
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'ملف ${_isCustomer ? 'العملاء' : 'الموردين'}',
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: AppSpacing.s6),
          Text(
            _isCustomer
                ? 'الأعمدة: الاسم، التليفون، الرصيد الافتتاحي.'
                : 'الأعمدة: الاسم، التليفون.',
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.s14),
          AppButton(
            label: 'اختيار ملف',
            icon: Icons.upload_file_outlined,
            isLoading: _reading,
            expanded: true,
            onPressed: _reading ? null : _pickFile,
          ),
        ],
      ),
    );
  }

  Widget _mappingStep(ThemeData theme) {
    final ParsedTable table = _table!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('الربط', style: theme.textTheme.labelLarge),
              const SizedBox(height: AppSpacing.s4),
              for (final ContactImportField field in ContactImportField.values)
                _MappingRow(
                  field: field,
                  headers: table.headers,
                  column: _mapping.columnFor(field),
                  onChanged: (int? column) => setState(() {
                    _mapping = _mapping.withColumn(field, column);
                  }),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.s14),
        AppButton(
          label: 'التالي',
          expanded: true,
          isLoading: _matching,
          onPressed: _mapping.isComplete && !_matching ? _toPreview : null,
        ),
      ],
    );
  }

  Widget _previewStep(ThemeData theme) {
    final ContactImportPlan plan = _plan!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _CountsStrip(plan: plan, noun: _noun),
        const SizedBox(height: AppSpacing.s10),
        if (_previousRuns > 0) ...<Widget>[
          _Banner(
            message: 'الملف ده اتستورد قبل كده — فيه $_previousRuns سجل '
                'بنفس اسم الملف. لو كملت، السجلات هتتكرر.',
          ),
          const SizedBox(height: AppSpacing.s10),
        ],
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'تحديث الموجود',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  Switch(
                    value: _updateExisting,
                    onChanged: (bool value) {
                      _updateExisting = value;
                      _rebuild();
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.s10),
        if (_isCustomer) _balanceCard(theme, plan),
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('أول ${plan.rows.length < 5 ? plan.rows.length : 5} صفوف',
                  style: theme.textTheme.labelLarge),
              const SizedBox(height: AppSpacing.s8),
              for (final ContactImportRow row in plan.rows.take(5))
                _PreviewRow(row: row, noun: _noun),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.s14),
        AppButton(
          label: 'التالي',
          expanded: true,
          onPressed: plan.canImport ? () => setState(() => _step = _Step.confirm) : null,
        ),
      ],
    );
  }

  Widget _balanceCard(ThemeData theme, ContactImportPlan plan) {
    final int count = plan.existingWithBalanceCount;
    final bool hasNewBalances = plan.newBalanceTotal != 0;
    if (count == 0 && !hasNewBalances) return const SizedBox.shrink();
    final double current = plan.existingCurrentTotal;
    final double target = plan.existingTargetTotal;
    final double delta = plan.existingDeltaTotal;
    void choose(ImportQuantityMode mode) {
      setState(() {
        _balanceMode = mode;
        _updateExisting = true;
        _plan = _buildPlan();
      });
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s10),
      child: _Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('رصيد الموجود', style: theme.textTheme.labelLarge),
            const SizedBox(height: AppSpacing.s4),
            Text(
              count == 0
                  ? 'كل الصفوف جديدة — أرصدتها هتتسجل زي ما هي في الملف.'
                  : '$count موجود في الملف ومعاه رصيد. اختار يتعمل فيه إيه:',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            if (count > 0) ...<Widget>[
              const SizedBox(height: AppSpacing.s8),
              _Option(
                label: 'أضف الرصيد',
                detail: '+${_num(target)} على الرصيد الحالي',
                selected: _balanceMode == ImportQuantityMode.addToStock,
                onTap: () => choose(ImportQuantityMode.addToStock),
              ),
              _Option(
                label: 'سجّله كرصيد فعلي',
                detail: 'الرصيد دلوقتي ${_num(current)}، والملف بيقول '
                    '${_num(target)}، الفرق ${_signed(delta)}',
                selected: _balanceMode == ImportQuantityMode.setActual,
                onTap: () => choose(ImportQuantityMode.setActual),
              ),
              _Option(
                label: 'تجاهل الأرصدة',
                detail: 'السجلات تتحدث من غير رصيد',
                selected: _balanceMode == ImportQuantityMode.ignore,
                onTap: () => choose(ImportQuantityMode.ignore),
              ),
              if (!_updateExisting)
                Text(
                  'دوس على أي اختيار وهو بيشغّل «تحديث الموجود» لوحده.',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _confirmStep(ThemeData theme) {
    final ContactImportPlan plan = _plan!;
    final String twoLabel = _isCustomer ? 'عميلين جداد' : 'موردين جداد';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (_previousRuns > 0) ...<Widget>[
          _Banner(
            message: 'الملف ده اتستورد قبل كده — فيه $_previousRuns سجل '
                'بنفس اسم الملف. لو كملت، السجلات هتتكرر.',
          ),
          const SizedBox(height: AppSpacing.s10),
        ],
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'اللي هيحصل',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: AppSpacing.s10),
              _Summary(
                icon: Icons.add_circle_outline,
                color: AppColors.success,
                text: _plural(
                  plan.addCount,
                  one: '$_noun واحد جديد',
                  two: twoLabel,
                  few: 'جداد',
                  many: 'جديد',
                ),
              ),
              if (plan.updateCount > 0)
                _Summary(
                  icon: Icons.edit_outlined,
                  color: AppColors.info,
                  text: _plural(
                    plan.updateCount,
                    one: '$_noun موجود هيتحدّث',
                    two: 'موجودين هيتحدّثوا',
                    few: 'موجودين هيتحدّثوا',
                    many: 'موجود هيتحدّث',
                  ),
                ),
              if (plan.newBalanceTotal != 0)
                _Summary(
                  icon: Icons.account_balance_wallet_outlined,
                  color: AppColors.tealAction,
                  text: 'أرصدة افتتاحية: ${_num(plan.newBalanceTotal)}',
                ),
              if (_isCustomer && plan.existingWithBalanceCount > 0 && _updateExisting)
                _Summary(
                  icon: Icons.tune,
                  color: AppColors.info,
                  text: switch (_balanceMode) {
                    ImportQuantityMode.addToStock =>
                      '+${_num(plan.existingTargetTotal)} هتتضاف لرصيد '
                          '${plan.existingWithBalanceCount} موجود',
                    ImportQuantityMode.setActual =>
                      'رصيد ${plan.existingWithBalanceCount} موجود هيتسجل: '
                          '${_num(plan.existingTargetTotal)} '
                          '(دلوقتي ${_num(plan.existingCurrentTotal)}، '
                          'الفرق ${_signed(plan.existingDeltaTotal)})',
                    ImportQuantityMode.ignore =>
                      'أرصدة ${plan.existingWithBalanceCount} موجود مش هتتسجل',
                  },
                ),
              if (plan.duplicateCount > 0)
                _Summary(
                  icon: Icons.copy_all_outlined,
                  color: AppColors.meta,
                  text: '${_plural(
                    plan.duplicateCount,
                    one: '$_noun موجود هيتخطى',
                    two: 'موجودين هيتخطوا',
                    few: 'موجودين هتتخطى',
                    many: 'موجود هيتخطى',
                  )}'
                      '${plan.existingWithBalanceCount > 0 ? ' — ورصيدهم مش هيتسجل. شغّل «تحديث الموجود» لو عايز تسجله' : ''}',
                ),
              if (plan.errorCount > 0)
                _Summary(
                  icon: Icons.error_outline,
                  color: AppColors.danger,
                  text: _plural(
                    plan.errorCount,
                    one: 'صف فيه أخطاء ومش هيتسجل',
                    two: 'صفوف فيها أخطاء ومش هتتسجل',
                    few: 'صفوف فيها أخطاء ومش هتتسجل',
                    many: 'صف فيه أخطاء ومش هيتسجل',
                  ),
                ),
            ],
          ),
        ),
        if (plan.errorRows.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.s10),
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('أخطاء (${plan.errorRows.length})',
                    style: theme.textTheme.labelLarge
                        ?.copyWith(color: AppColors.danger)),
                const SizedBox(height: AppSpacing.s6),
                for (final ContactImportRow row in plan.errorRows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.s4),
                    child: Text(
                      'سطر ${row.rowNumber}  ${row.problems.join('، ')}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.s14),
        AppButton(
          label: 'استيراد ${plan.writeCount} سجل',
          icon: Icons.check,
          expanded: true,
          onPressed: plan.canImport ? _run : null,
        ),
      ],
    );
  }

  Widget _runningStep(ThemeData theme) {
    final int total = _progressTotal == 0 ? 1 : _progressTotal;
    return _Card(
      child: Column(
        children: <Widget>[
          const SizedBox(height: AppSpacing.s12),
          LinearProgressIndicator(value: _progressDone / total),
          const SizedBox(height: AppSpacing.s12),
          Text('$_progressDone من $_progressTotal'),
          const SizedBox(height: AppSpacing.s12),
        ],
      ),
    );
  }

  Widget _doneStep(ThemeData theme) {
    final ContactImportResult? result = _result;
    if (result == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'خلص',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: AppSpacing.s10),
              _Summary(
                icon: Icons.add_circle_outline,
                color: AppColors.success,
                text: '${result.added} سجل جديد',
              ),
              if (result.updated > 0)
                _Summary(
                  icon: Icons.edit_outlined,
                  color: AppColors.info,
                  text: '${result.updated} سجل اتحدّث',
                ),
              if (result.balancesSkipped > 0)
                _Summary(
                  icon: Icons.warning_amber_outlined,
                  color: AppColors.warning,
                  text: '${result.balancesSkipped} رصيد ماتسجلش — مش عندك '
                      'صلاحية تعديل أرصدة العملاء. السجلات اتكتبت، والأرصدة '
                      'محتاجة حد معاه الصلاحية.',
                ),
              if (result.balances > 0)
                _Summary(
                  icon: Icons.account_balance_wallet_outlined,
                  color: AppColors.tealAction,
                  text: '${result.balances} رصيد اتسجل',
                ),
              if (result.failed > 0)
                _Summary(
                  icon: Icons.error_outline,
                  color: AppColors.danger,
                  text: '${result.failed} صف فشل',
                ),
            ],
          ),
        ),
        if (result.failures.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.s10),
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('اللي فشل', style: theme.textTheme.labelLarge),
                const SizedBox(height: AppSpacing.s6),
                for (final ImportFailure failure in result.failures)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.s4),
                    child: Text(
                      'سطر ${failure.rowNumber}  ${failure.message}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.s14),
        AppButton(
          label: 'رجوع',
          expanded: true,
          variant: AppButtonVariant.outline,
          onPressed: () => context.goNamed(AppRouter.backupName),
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// عناصر صغيرة
// -----------------------------------------------------------------------------

String _num(double value) {
  if (value == value.roundToDouble()) return value.toInt().toString();
  return value.toStringAsFixed(2);
}

String _signed(double value) => value > 0 ? '+${_num(value)}' : _num(value);

String _plural(
  int count, {
  required String one,
  required String two,
  required String few,
  required String many,
}) {
  if (count == 1) return one;
  if (count == 2) return two;
  if (count >= 3 && count <= 10) return '$count $few';
  return '$count $many';
}

String _failureDetail(Object? error) {
  if (error == null) return '';
  String text = error.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  const String prefix = 'Exception: ';
  if (text.startsWith(prefix)) text = text.substring(prefix.length);
  if (text.length > 180) text = '${text.substring(0, 180)}…';
  return text;
}

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.s14),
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
  const _Banner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: AppSpacing.s10),
      padding: const EdgeInsets.all(AppSpacing.s10),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        message,
        style: TextStyle(color: scheme.onErrorContainer),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s8),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 18, color: color),
          const SizedBox(width: AppSpacing.s8),
          Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}

class _CountsStrip extends StatelessWidget {
  const _CountsStrip({required this.plan, required this.noun});

  final ContactImportPlan plan;
  final String noun;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        _Count(label: 'هيضاف', value: plan.addCount, color: AppColors.success),
        const SizedBox(width: AppSpacing.s8),
        _Count(label: 'موجود', value: plan.duplicateCount, color: AppColors.info),
        const SizedBox(width: AppSpacing.s8),
        _Count(label: 'خطأ', value: plan.errorCount, color: AppColors.danger),
        const SizedBox(width: AppSpacing.s8),
        _Count(label: 'فاضي', value: plan.emptyCount, color: AppColors.meta),
      ],
    );
  }
}

class _Count extends StatelessWidget {
  const _Count({required this.label, required this.value, required this.color});

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.s8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: <Widget>[
            Text('$value',
                style: theme.textTheme.titleMedium
                    ?.copyWith(color: color, fontWeight: FontWeight.w700)),
            Text(label,
                style: theme.textTheme.labelSmall
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}

class _MappingRow extends StatelessWidget {
  const _MappingRow({
    required this.field,
    required this.headers,
    required this.column,
    required this.onChanged,
  });

  final ContactImportField field;
  final List<String> headers;
  final int? column;
  final ValueChanged<int?> onChanged;

  String get _label => switch (field) {
        ContactImportField.name => 'الاسم',
        ContactImportField.phone => 'التليفون',
        ContactImportField.openingBalance => 'الرصيد الافتتاحي',
      };

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s8),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 110,
            child: Text(
              _label,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: field.isRequired ? FontWeight.w700 : null,
              ),
            ),
          ),
          Expanded(
            child: DropdownButtonFormField<int?>(
              initialValue: column,
              isExpanded: true,
              decoration: const InputDecoration(isDense: true),
              items: <DropdownMenuItem<int?>>[
                const DropdownMenuItem<int?>(
                  value: null,
                  child: Text('مش مربوط'),
                ),
                for (int i = 0; i < headers.length; i++)
                  DropdownMenuItem<int?>(
                    value: i,
                    child: Text(
                      headers[i],
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({
    required this.label,
    required this.detail,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String detail;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: AppSpacing.s6),
        padding: const EdgeInsets.all(AppSpacing.s10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? scheme.primary : scheme.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          children: <Widget>[
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              size: 20,
              color: selected ? scheme.primary : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: AppSpacing.s8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    label,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: AppSpacing.s2),
                  Text(
                    detail,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PreviewRow extends StatelessWidget {
  const _PreviewRow({required this.row, required this.noun});

  final ContactImportRow row;
  final String noun;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String state = switch (row.status) {
      ImportRowStatus.add => 'جديد',
      ImportRowStatus.update => 'موجود — هيتحدث',
      ImportRowStatus.duplicate => row.fileDuplicate
          ? 'مكرر في الملف — هيتخطى'
          : 'موجود عندك — هيتخطى',
      ImportRowStatus.error => 'خطأ',
      ImportRowStatus.empty => 'فاضي',
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  row.name.isEmpty ? 'سطر ${row.rowNumber}' : row.name,
                  style: theme.textTheme.bodyMedium,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: AppSpacing.s8),
              Text(
                row.phone,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(width: AppSpacing.s8),
              Text(
                row.openingBalance == 0 ? '' : _num(row.openingBalance),
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(width: AppSpacing.s8),
              Text(
                state,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: row.fileDuplicate
                      ? AppColors.warning
                      : theme.colorScheme.onSurfaceVariant,
                  fontWeight:
                      row.fileDuplicate ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
            ],
          ),
          if (row.problems.isNotEmpty)
            Text(
              row.problems.join('، '),
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: AppColors.danger),
            )
          else if (row.notes.isNotEmpty)
            Text(
              row.notes.join('، '),
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
        ],
      ),
    );
  }
}
