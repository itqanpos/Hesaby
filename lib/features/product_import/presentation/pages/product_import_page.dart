// lib/features/product_import/presentation/pages/product_import_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../companies/domain/entities/branch.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/domain/entities/unit.dart';
import '../../../warehouse_transfer/domain/entities/warehouse_option.dart';
import '../../data/services/table_file_reader.dart';
import '../../domain/entities/import_field.dart';
import '../../domain/entities/import_mapping.dart';
import '../../domain/entities/import_plan.dart';
import '../../domain/entities/parsed_table.dart';
import '../../domain/services/import_match_source.dart';
import '../../domain/services/product_import_planner.dart';
import '../providers/product_import_providers.dart';

/// استيراد أصناف من ملف Excel أو CSV.
///
/// ثلاث خطوات: ربط الأعمدة ← معاينة الخطة ← تأكيد. مفيش كتابة على القاعدة
/// قبل التأكيد: الخطوتين الأولانيين قراءة وحساب بس.
class ProductImportPage extends ConsumerStatefulWidget {
  const ProductImportPage({super.key});

  @override
  ConsumerState<ProductImportPage> createState() => _ProductImportPageState();
}

enum _Step { pick, mapping, preview, confirm, running, done }

class _ProductImportPageState extends ConsumerState<ProductImportPage> {
  _Step _step = _Step.pick;
  ParsedTable? _table;
  ImportMapping _mapping = const ImportMapping.empty();
  ImportPlan? _plan;
  List<Product> _matches = const <Product>[];
  Map<String, double> _existingQuantities = const <String, double>{};
  ImportQuantityMode _quantityMode = ImportQuantityMode.setActual;
  int _previousRuns = 0;
  bool _updateExisting = false;
  String? _branchId;
  String? _warehouseId;
  String? _error;
  bool _reading = false;
  bool _matching = false;
  int _progressDone = 0;
  int _progressTotal = 0;
  ImportExecutionResult? _result;

  static const ProductImportPlanner _planner = ProductImportPlanner();

  /// الفرع اللي الكمية هتتسجل فيه — نفس اللي الشاشة بتختاره.
  String? _activeBranchId() {
    final CompanyContextState ctx = ref.read(companyContextProvider);
    return _branchId ??
        ctx.currentBranch?.id ??
        (ctx.branches.isEmpty ? null : ctx.branches.first.id);
  }

  String get _title => switch (_step) {
        _Step.pick => 'استيراد أصناف',
        _Step.mapping => 'ربط الأعمدة',
        _Step.preview => 'معاينة الاستيراد',
        _Step.confirm => 'تأكيد الاستيراد',
        _Step.running => 'استيراد الأصناف',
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
      final ParsedTable table =
          ref.read(tableFileReaderProvider).read(file);
      if (!mounted) return;
      setState(() {
        _table = table;
        _mapping = guessMapping(table.headers);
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

  /// بتبني المعاينة: بتسأل عن أصناف الملف بس (باركود/اسم) وبعد كده بتحكم
  /// على كل صف. مفيش سحب لكتالوج الشركة كله.
  Future<void> _toPreview({required List<Unit> units}) async {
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
    List<Product> matches;
    Map<String, double> quantities = const <String, double>{};
    int previousRuns = 0;
    try {
      final ImportMatchSource source = ref.read(importMatchSourceProvider);
      final ({List<String> barcodes, List<String> names}) keys =
          collectMatchKeys(table: table, mapping: _mapping);
      matches = await source.findMatches(
        companyId: companyId,
        barcodes: keys.barcodes,
        names: keys.names,
      );
      final String? branchId = _activeBranchId();
      if (matches.isNotEmpty && branchId != null) {
        quantities = await source.findStockQuantities(
          companyId: companyId,
          branchId: branchId,
          productIds: matches.map((Product p) => p.id),
        );
      }
      previousRuns = await source.countPreviousRuns(
        companyId: companyId,
        fileName: table.fileName,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _matching = false;
        _error = 'مش قادر أتأكد من أصناف الشركة.\n${_failureDetail(error)}';
      });
      return;
    }
    if (!mounted) return;
    _matches = matches;
    _existingQuantities = quantities;
    _previousRuns = previousRuns;
    final ImportPlan plan = _planner.buildPlan(
      table: table,
      mapping: _mapping,
      existingProducts: matches,
      existingUnits: units,
      updateExisting: _updateExisting,
      existingQuantities: quantities,
      quantityMode: _quantityMode,
    );
    setState(() {
      _plan = plan;
      _matching = false;
      _error = null;
      _step = _Step.preview;
    });
  }

  void _rebuildPlan({required List<Unit> units}) {
    final ParsedTable? table = _table;
    if (table == null) return;
    setState(() {
      _plan = _planner.buildPlan(
        table: table,
        mapping: _mapping,
        existingProducts: _matches,
        existingUnits: units,
        updateExisting: _updateExisting,
        existingQuantities: _existingQuantities,
        quantityMode: _quantityMode,
      );
    });
  }

  /// لو رفض السيرفر بسبب سقف الباقة من غير ما يبعت النص العربي، بنكمّل
  /// الرسالة بالأرقام اللي عندنا من الفحص المسبق بدل «وصلت للحد».
  String _withLimitNumbers(String message, String companyId) {
    if (!message.contains('باقة')) return message;
    if (RegExp(r'\d').hasMatch(message)) return message;
    final PlanLimitSnapshot? limits =
        ref.read(importPlanLimitProvider(companyId)).valueOrNull;
    final int? limit = limits?.limit;
    if (limit == null) return message;
    return 'باقتك تسمح بـ$limit صنف، وعندك ${limits!.usage} بالفعل. $message';
  }

  Future<void> _run({
    required String companyId,
    required String branchId,
    required List<Unit> units,
  }) async {
    final ImportPlan? plan = _plan;
    final ParsedTable? table = _table;
    if (plan == null || table == null) return;
    setState(() {
      _step = _Step.running;
      _progressDone = 0;
      _progressTotal = plan.writeCount;
      _error = null;
    });
    try {
      final ImportExecutionResult result =
          await ref.read(productImportExecutorProvider).execute(
                companyId: companyId,
                branchId: branchId,
                warehouseId: _warehouseId,
                plan: plan,
                existingUnits: units,
                fileName: table.fileName,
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
        _error = _withLimitNumbers(error.message, companyId);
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
    final CompanyContextState ctx = ref.watch(companyContextProvider);
    final String? companyId = ctx.currentCompany?.id;
    final List<Branch> branches = ctx.branches;
    final bool desk = isDeskLayout(context);

    final AsyncValue<List<Unit>>? unitsAsync =
        companyId == null ? null : ref.watch(importUnitsProvider(companyId));
    final AsyncValue<List<WarehouseOption>>? warehousesAsync = companyId == null
        ? null
        : ref.watch(importWarehousesProvider(companyId));

    final List<Unit> units = unitsAsync?.valueOrNull ?? const <Unit>[];
    final List<WarehouseOption> warehouses =
        warehousesAsync?.valueOrNull ?? const <WarehouseOption>[];

    final String? branchId = _branchId ??
        (ctx.currentBranch?.id ??
            (branches.isEmpty ? null : branches.first.id));
    final List<WarehouseOption> branchWarehouses = warehouses
        .where((WarehouseOption w) =>
            w.isMain && (w.branchId == null || w.branchId == branchId))
        .toList(growable: false);
    final String? warehouseId = _warehouseId ??
        (branchWarehouses.isEmpty ? null : branchWarehouses.first.id);
    String warehouseName = 'المخزن الرئيسي';
    for (final WarehouseOption warehouse in branchWarehouses) {
      if (warehouse.id == warehouseId) {
        warehouseName = warehouse.name;
        break;
      }
    }

    final bool companyReady = unitsAsync != null &&
        unitsAsync.hasValue &&
        warehousesAsync != null &&
        warehousesAsync.hasValue;
    // كل قراءة ليها رسالتها، وبنعرض نص الخطأ نفسه — عشان لو حصل في الإنتاج
    // نعرف أنهي قراءة وقفت وليه بدل رسالة عامة تخفي السبب.
    final Object? companyError = (unitsAsync?.hasError ?? false)
        ? unitsAsync?.error
        : ((warehousesAsync?.hasError ?? false)
            ? warehousesAsync?.error
            : null);
    final String companyFailureMessage = (unitsAsync?.hasError ?? false)
        ? 'مش قادر أقرا وحدات الشركة.'
        : 'مش قادر أقرا مخازن الفرع.';

    final Widget body = ListView(
      padding: const EdgeInsets.fromLTRB(AppSpacing.s12, AppSpacing.s12, AppSpacing.s12, AppSpacing.s28),
      children: <Widget>[
        if (_error != null) _ErrorBanner(message: _error!),
        if (companyId == null)
          const _ErrorBanner(message: 'اختار شركة الأول')
        else if (companyError != null)
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _ErrorBanner(message: companyFailureMessage),
                _FailureDetail(error: companyError),
                const SizedBox(height: AppSpacing.s8),
                AppButton(
                  label: 'إعادة المحاولة',
                  icon: Icons.refresh,
                  variant: AppButtonVariant.outline,
                  onPressed: () {
                    ref.invalidate(importUnitsProvider(companyId));
                    ref.invalidate(importWarehousesProvider(companyId));
                  },
                ),
              ],
            ),
          )
        else if (!companyReady)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.s32),
            child: Center(child: CircularProgressIndicator()),
          )
        else ...<Widget>[
          switch (_step) {
            _Step.pick => _pickStep(theme),
            _Step.mapping => _mappingStep(
                theme: theme,
                units: units,
              ),
            _Step.preview => _previewStep(
                theme: theme,
                units: units,
                branchId: branchId,
                branches: branches,
                warehouses: branchWarehouses,
                warehouseId: warehouseId,
                warehouseName: warehouseName,
              ),
            _Step.confirm => _confirmStep(
                theme: theme,
                units: units,
                branchId: branchId,
                warehouseName: warehouseName,
                hasWarehouse: branchWarehouses.isNotEmpty,
              ),
            _Step.running => _runningStep(theme),
            _Step.done => _doneStep(theme),
          },
        ],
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
                _deskHeader(theme),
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

  Widget _deskHeader(ThemeData theme) {
    return Padding(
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
          const SizedBox(width: AppSpacing.s10),
          if (_table != null)
            Expanded(
              child: Text(
                _table!.fileName,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                overflow: TextOverflow.ellipsis,
              ),
            )
          else
            const Spacer(),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 1) اختيار الملف
  // ---------------------------------------------------------------------------

  Widget _pickStep(ThemeData theme) {
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'ملف الأصناف',
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: AppSpacing.s6),
          Row(
            children: <Widget>[
              _Tag(text: 'Excel'),
              const SizedBox(width: AppSpacing.s6),
              _Tag(text: 'CSV'),
            ],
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

  // ---------------------------------------------------------------------------
  // 2) ربط الأعمدة
  // ---------------------------------------------------------------------------

  Widget _mappingStep({
    required ThemeData theme,
    required List<Unit> units,
  }) {
    final ParsedTable table = _table!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _FileLine(fileName: table.fileName, rowCount: table.rowCount),
        const SizedBox(height: AppSpacing.s10),
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'أعمدة الملف (${table.headers.length})',
                style: theme.textTheme.labelLarge,
              ),
              const SizedBox(height: AppSpacing.s8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  for (final String header in table.headers)
                    _Tag(text: header),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.s10),
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'الربط',
                style: theme.textTheme.labelLarge,
              ),
              const SizedBox(height: AppSpacing.s4),
              for (final ImportField field in ImportField.values)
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
          onPressed: _mapping.isComplete && !_matching
              ? () => _toPreview(units: units)
              : null,
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 3) المعاينة
  // ---------------------------------------------------------------------------

  /// قرار كمية الأصناف الموجودة: إضافة، رصيد فعلي، أو تجاهل — بالأرقام.
  Widget _quantityCard({
    required ThemeData theme,
    required ImportPlan plan,
    required List<Unit> units,
  }) {
    final int count = plan.existingWithQuantityCount;
    if (count == 0) return const SizedBox.shrink();
    final double target = plan.existingTargetTotal;
    final double current = plan.existingCurrentTotal;
    final double delta = plan.existingDeltaTotal;
    void choose(ImportQuantityMode mode) {
      setState(() {
        _quantityMode = mode;
        // اختيار الكمية معناه إن الأصناف الموجودة هتتلمس — فالبرنامج بيشغّل
        // مفتاح التحديث معاه بدل ما الاختيار يضيع على مفتاح مقفول.
        _updateExisting = true;
        _rebuildPlan(units: units);
      });
    }

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('كمية الأصناف الموجودة', style: theme.textTheme.labelLarge),
          const SizedBox(height: AppSpacing.s4),
          Text(
            '${_plural(count, one: 'صنف واحد موجود', two: 'صنفين موجودين', few: 'أصناف موجودة', many: 'صنف موجود')}'
            ' في الملف ومعاهم كمية. اختار يتعمل فيهم إيه:',
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.s8),
          _QuantityOption(
            label: 'أضف الكمية للمخزون',
            detail: '+${_qty(target)} وحدة تتحرك داخل المخزن',
            selected: _quantityMode == ImportQuantityMode.addToStock,
            onTap: () => choose(ImportQuantityMode.addToStock),
          ),
          _QuantityOption(
            label: 'سجّلها كرصيد فعلي',
            detail: 'الرصيد دلوقتي ${_qty(current)}، والملف بيقول '
                '${_qty(target)}، الحركة ${_qtySigned(delta)} وحدة',
            selected: _quantityMode == ImportQuantityMode.setActual,
            onTap: () => choose(ImportQuantityMode.setActual),
          ),
          _QuantityOption(
            label: 'تجاهل الكميات',
            detail: 'الأصناف تتحدث من غير كمية (0 وحدة)',
            selected: _quantityMode == ImportQuantityMode.ignore,
            onTap: () => choose(ImportQuantityMode.ignore),
          ),
          if (!_updateExisting) ...<Widget>[
            const SizedBox(height: AppSpacing.s4),
            Text(
              'دوس على أي اختيار وهو بيشغّل «تحديث الأصناف الموجودة» لوحده.',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }

  Widget _previewStep({
    required ThemeData theme,
    required List<Unit> units,
    required String? branchId,
    required List<Branch> branches,
    required List<WarehouseOption> warehouses,
    required String? warehouseId,
    required String warehouseName,
  }) {
    final ImportPlan? plan = _plan;
    if (plan == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _CountsStrip(plan: plan),
        const SizedBox(height: AppSpacing.s10),
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('مكان الكمية الافتتاحية', style: theme.textTheme.labelLarge),
              const SizedBox(height: AppSpacing.s8),
              _PickerRow<Branch>(
                label: 'الفرع',
                value: _firstOrNull(
                  branches.where((Branch b) => b.id == branchId),
                ),
                items: branches,
                itemLabel: (Branch b) => b.name,
                onChanged: (Branch? b) => setState(() {
                  _branchId = b?.id;
                  _warehouseId = null;
                }),
              ),
              const SizedBox(height: AppSpacing.s8),
              _PickerRow<WarehouseOption>(
                label: 'المخزن',
                value: _firstOrNull(
                  warehouses.where((WarehouseOption w) => w.id == warehouseId),
                ),
                items: warehouses,
                itemLabel: (WarehouseOption w) => w.name,
                onChanged: (WarehouseOption? w) =>
                    setState(() => _warehouseId = w?.id),
              ),
              const SizedBox(height: AppSpacing.s4),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'تحديث الأصناف الموجودة',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  Switch(
                    value: _updateExisting,
                    onChanged: (bool value) {
                      _updateExisting = value;
                      _rebuildPlan(units: units);
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
        if (_previousRuns > 0) ...<Widget>[
          const SizedBox(height: AppSpacing.s10),
          _ErrorBanner(
            message: 'الملف ده اتستورد قبل كده — فيه '
                '${_plural(_previousRuns, one: 'حركة مخزون واحدة', two: 'حركتين مخزون', few: 'حركات مخزون', many: 'حركة مخزون')} '
                'بنفس اسم الملف. لو كملت، الكميات هتتضاعف.',
          ),
        ],
        const SizedBox(height: AppSpacing.s10),
        _quantityCard(theme: theme, plan: plan, units: units),
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'أول ${_plural(plan.rows.length < 5 ? plan.rows.length : 5, one: 'صف واحد', two: 'صفين', few: 'صفوف', many: 'صف')}',
                style: theme.textTheme.labelLarge,
              ),
              const SizedBox(height: AppSpacing.s6),
              _PreviewTable(rows: _firstRows(plan, 5)),
            ],
          ),
        ),
        if (plan.errorRows.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.s10),
          _ProblemsCard(
            title: 'أخطاء (${plan.errorCount})',
            rows: plan.errorRows,
            limit: 4,
          ),
        ],
        if (plan.noteRows.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.s10),
          _NotesCard(rows: plan.noteRows, limit: 3),
        ],
        const SizedBox(height: AppSpacing.s14),
        AppButton(
          label: 'التالي',
          expanded: true,
          onPressed: plan.canImport
              ? () => setState(() => _step = _Step.confirm)
              : null,
        ),
      ],
    );
  }

  List<ImportRow> _firstRows(ImportPlan plan, int limit) {
    final List<ImportRow> rows = plan.rows
        .where((ImportRow row) => row.status != ImportRowStatus.empty)
        .toList(growable: false);
    return rows.take(limit).toList(growable: false);
  }

  // ---------------------------------------------------------------------------
  // 4) التأكيد
  // ---------------------------------------------------------------------------

  Widget _confirmStep({
    required ThemeData theme,
    required List<Unit> units,
    required String? branchId,
    required String warehouseName,
    required bool hasWarehouse,
  }) {
    final ImportPlan? plan = _plan;
    if (plan == null) return const SizedBox.shrink();

    // الفحص المسبق لسقف الباقة: (الموجود + اللي هيتضاف) عدّى السقف؟
    final String companyId =
        ref.read(companyContextProvider).currentCompany?.id ?? '';
    final PlanLimitSnapshot? limits =
        ref.watch(importPlanLimitProvider(companyId)).valueOrNull;
    final int? limit = limits?.limit;
    // لسه بنقرا سقف الباقة: الزرار مايتفتحش قبل ما نعرف، وإلا الضغط بيوصل
    // للسيرفر والرفض بيبان كأنه «مفيش حاجة بتحصل».
    final bool limitKnown = limits != null;
    final bool limitBlocked = limitKnown &&
        limit != null &&
        limit > 0 &&
        (limits.usage + plan.addCount) > limit;
    final String? blockReason = limitBlocked
        ? 'باقتك تسمح بـ$limit صنف، وعندك ${limits.usage} بالفعل، '
            'والملف بيضيف ${plan.addCount} — مش هينفع تستورد.'
        : (!limitKnown ? 'بنتأكد من سقف الباقة…' : null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (limitBlocked) ...<Widget>[
          _ErrorBanner(
            message: 'باقتك تسمح بـ$limit صنف، وعندك ${limits.usage} بالفعل، '
                'والملف بيضيف ${plan.addCount}. مش هينفع نستورد — احذف أصناف '
                'أو رقّي الباقة.',
          ),
          const SizedBox(height: AppSpacing.s10),
        ],
        if (_previousRuns > 0) ...<Widget>[
          _ErrorBanner(
            message: 'الملف ده اتستورد قبل كده — فيه '
                '${_plural(_previousRuns, one: 'حركة مخزون واحدة', two: 'حركتين مخزون', few: 'حركات مخزون', many: 'حركة مخزون')} '
                'بنفس اسم الملف. لو كملت، الكميات هتتضاعف.',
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
              _SummaryLine(
                icon: Icons.add_circle_outline,
                color: AppColors.success,
                text: _plural(
                  plan.addCount,
                  one: 'صنف واحد جديد',
                  two: 'صنفين جدد',
                  few: 'أصناف جديدة',
                  many: 'صنف جديد',
                ),
              ),
              if (plan.updateCount > 0)
                _SummaryLine(
                  icon: Icons.edit_outlined,
                  color: AppColors.info,
                  text: _plural(
                    plan.updateCount,
                    one: 'صنف موجود هيتحدّث',
                    two: 'صنفين موجودين هيتحدّثوا',
                    few: 'أصناف موجودة هتتحدّث',
                    many: 'صنف موجود هيتحدّث',
                  ),
                ),
              _SummaryLine(
                icon: Icons.inventory_2_outlined,
                color: AppColors.tealAction,
                text: '${_plural(
                  plan.movementCount,
                  one: 'حركة مخزون افتتاحية واحدة',
                  two: 'حركتين مخزون افتتاحيتين',
                  few: 'حركات مخزون افتتاحية',
                  many: 'حركة مخزون افتتاحية',
                )} في $warehouseName',
              ),
              if (plan.existingWithQuantityCount > 0 && _updateExisting)
                _SummaryLine(
                  icon: Icons.tune,
                  color: AppColors.info,
                  text: switch (_quantityMode) {
                    ImportQuantityMode.addToStock =>
                      '+${_qty(plan.existingTargetTotal)} وحدة هتتضاف لـ '
                          '${_plural(plan.existingWithQuantityCount, one: 'صنف موجود واحد', two: 'صنفين موجودين', few: 'أصناف موجودة', many: 'صنف موجود')}',
                    ImportQuantityMode.setActual =>
                      'رصيد ${_plural(plan.existingWithQuantityCount, one: 'صنف موجود واحد', two: 'صنفين موجودين', few: 'أصناف موجودة', many: 'صنف موجود')} '
                          'هيتسجل: ${_qty(plan.existingTargetTotal)} '
                          '(دلوقتي ${_qty(plan.existingCurrentTotal)}، '
                          'الفرق ${_qtySigned(plan.existingDeltaTotal)})',
                    ImportQuantityMode.ignore =>
                      'كمية ${_plural(plan.existingWithQuantityCount, one: 'صنف موجود واحد', two: 'صنفين موجودين', few: 'أصناف موجودة', many: 'صنف موجود')} مش هتتسجل',
                  },
                ),
              if (plan.newUnits.isNotEmpty)
                _SummaryLine(
                  icon: Icons.straighten,
                  color: AppColors.info,
                  text: '${_plural(
                    plan.newUnits.length,
                    one: 'وحدة جديدة',
                    two: 'وحدتين جديدتين',
                    few: 'وحدات جديدة',
                    many: 'وحدة جديدة',
                  )}: ${plan.newUnits.join('، ')}',
                ),
              if (plan.duplicateCount > 0)
                _SummaryLine(
                  icon: Icons.copy_all_outlined,
                  color: AppColors.meta,
                  text: '${_plural(
                    plan.duplicateCount,
                    one: 'صنف موجود هيتخطى',
                    two: 'صنفين موجودين هيتخطوا',
                    few: 'أصناف موجودة هتتخطى',
                    many: 'صنف موجود هيتخطى',
                  )}'
                      '${plan.existingWithQuantityCount > 0 ? ' — وكميتهم مش هتتسجل. شغّل «تحديث الأصناف الموجودة» لو عايز تسجلها' : ''}',
                ),
              if (plan.errorCount > 0)
                _SummaryLine(
                  icon: Icons.error_outline,
                  color: AppColors.danger,
                  text: _plural(
                    plan.errorCount,
                    one: 'صف فيه أخطاء ومش هيتسجل',
                    two: 'صفين فيهم أخطاء ومش هيتسجلوا',
                    few: 'صفوف فيها أخطاء ومش هتتسجل',
                    many: 'صف فيه أخطاء ومش هيتسجل',
                  ),
                ),
              if (plan.noteCount > 0)
                _SummaryLine(
                  icon: Icons.info_outline,
                  color: AppColors.warning,
                  text: _plural(
                    plan.noteCount,
                    one: 'ملاحظة واحدة',
                    two: 'ملاحظتين',
                    few: 'ملاحظات',
                    many: 'ملاحظة',
                  ),
                ),
              if (!hasWarehouse)
                _SummaryLine(
                  icon: Icons.error_outline,
                  color: AppColors.danger,
                  text: 'مفيش مخزن في الفرع — اعمل مخزن الأول',
                ),
            ],
          ),
        ),
        if (plan.errorRows.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.s10),
          _ProblemsCard(
            title: 'أخطاء (${plan.errorCount})',
            rows: plan.errorRows,
            limit: 6,
          ),
        ],
        if (plan.noteRows.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.s10),
          _NotesCard(rows: plan.noteRows, limit: 4),
        ],
        const SizedBox(height: AppSpacing.s14),
        AppButton(
          label: 'استيراد ${_plural(
            plan.writeCount,
            one: 'صنف واحد',
            two: 'صنفين',
            few: 'أصناف',
            many: 'صنف',
          )}',
          icon: Icons.check,
          expanded: true,
          onPressed: (plan.canImport &&
                  branchId != null &&
                  hasWarehouse &&
                  limitKnown &&
                  !limitBlocked)
              ? () => _run(
                    companyId: ref
                            .read(companyContextProvider)
                            .currentCompany
                            ?.id ??
                        '',
                    branchId: branchId,
                    units: units,
                  )
              : null,
        ),
        // السبب جنب الزرار نفسه: البانر فوق الصفحة بعيد عن الإبهام.
        if (blockReason != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.s6),
            child: Text(
              blockReason,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.danger,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        const SizedBox(height: AppSpacing.s6),
        AppButton(
          label: 'رجوع',
          variant: AppButtonVariant.text,
          expanded: true,
          onPressed: () => setState(() => _step = _Step.preview),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 5) التنفيذ والنتيجة
  // ---------------------------------------------------------------------------

  Widget _runningStep(ThemeData theme) {
    final int total = _progressTotal == 0 ? 1 : _progressTotal;
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'بنستورد $_progressDone من $total',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.s10),
          LinearProgressIndicator(value: (_progressDone / total).clamp(0, 1)),
        ],
      ),
    );
  }

  Widget _doneStep(ThemeData theme) {
    final ImportExecutionResult? result = _result;
    if (result == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'خلص الاستيراد',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: AppSpacing.s10),
              _SummaryLine(
                icon: Icons.check_circle_outline,
                color: AppColors.success,
                text: _plural(
                  result.added,
                  one: 'صنف اتضاف',
                  two: 'صنفين اتضافوا',
                  few: 'أصناف اتضافت',
                  many: 'صنف اتضاف',
                ),
              ),
              if (result.updated > 0)
                _SummaryLine(
                  icon: Icons.edit_outlined,
                  color: AppColors.info,
                  text: _plural(
                    result.updated,
                    one: 'صنف اتحدّث',
                    two: 'صنفين اتحدّثوا',
                    few: 'أصناف اتحدّثت',
                    many: 'صنف اتحدّث',
                  ),
                ),
              if (result.failed > 0)
                _SummaryLine(
                  icon: Icons.error_outline,
                  color: AppColors.danger,
                  text: _plural(
                    result.failed,
                    one: 'صف فشل',
                    two: 'صفين فشلوا',
                    few: 'صفوف فشلت',
                    many: 'صف فشل',
                  ),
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
                Text('صفوف فشلت', style: theme.textTheme.labelLarge),
                const SizedBox(height: AppSpacing.s6),
                for (final ImportFailure failure in result.failures)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.s6),
                    child: Text(
                      'سطر ${failure.rowNumber} — ${failure.message}',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: AppColors.danger),
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.s14),
        AppButton(
          label: 'رجوع للنسخ الاحتياطي',
          expanded: true,
          onPressed: () => context.goNamed(AppRouter.backupName),
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// عناصر مشتركة
// -----------------------------------------------------------------------------

T? _firstOrNull<T>(Iterable<T> items) {
  for (final T item in items) {
    return item;
  }
  return null;
}

/// جمع عربي: 1 و2 ليهم صيغة، و3–10 جمع، و11+ مفرد.
///
/// الشاشات بتعدّ أصناف وصفوف وحركات، و«4 صنف» و«3 حركة» غلط في العربي.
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

class _Tag extends StatelessWidget {
  const _Tag({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8, vertical: AppSpacing.s3),
      decoration: BoxDecoration(
        color: AppColors.tealActionSurface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: AppColors.tealAction,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _FileLine extends StatelessWidget {
  const _FileLine({required this.fileName, required this.rowCount});

  final String fileName;
  final int rowCount;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Row(
      children: <Widget>[
        const Icon(Icons.description_outlined, size: 18),
        const SizedBox(width: AppSpacing.s6),
        Expanded(
          child: Text(
            fileName,
            style: theme.textTheme.bodyMedium,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Text(
          '$rowCount صف',
          style: theme.textTheme.bodySmall
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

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

/// رقم كمية من غير كسور زايدة: 12 بدل 12.0.
String _qty(double value) {
  if (value == value.roundToDouble()) return value.toInt().toString();
  return value.toStringAsFixed(2);
}

/// رقم بإشارة: +5 / -3 / 0.
String _qtySigned(double value) => value > 0 ? '+${_qty(value)}' : _qty(value);

/// خيار واحد في قرار كمية الأصناف الموجودة.
class _QuantityOption extends StatelessWidget {
  const _QuantityOption({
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

/// وصف قصير للخطأ نفسه (كود + رسالة) عشان الشاشة تقول السبب.
String _failureDetail(Object? error) {
  if (error == null) return '';
  String text = error.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  const String prefix = 'Exception: ';
  if (text.startsWith(prefix)) text = text.substring(prefix.length);
  if (text.length > 180) text = '${text.substring(0, 180)}…';
  return text;
}

/// سطر صغير تحت البانر: نص الخطأ زي ما رجع من الطبقة اللي فشلت.
class _FailureDetail extends StatelessWidget {
  const _FailureDetail({required this.error});

  final Object? error;

  @override
  Widget build(BuildContext context) {
    final String text = _failureDetail(error);
    if (text.isEmpty) return const SizedBox.shrink();
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s4),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Text(
          text,
          style: theme.textTheme.bodySmall
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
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

  final ImportField field;
  final List<String> headers;
  final int? column;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool missing = field.isRequired && column == null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s4),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 118,
            child: Row(
              children: <Widget>[
                Flexible(
                  child: Text(
                    field.label,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: missing ? AppColors.danger : null,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (field.isRequired)
                  Text(
                    ' *',
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: AppColors.danger),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.s6),
          Expanded(
            child: DropdownButtonFormField<int?>(
              initialValue: column,
              isDense: true,
              isExpanded: true,
              decoration: const InputDecoration(
                isDense: true,
                border: OutlineInputBorder(),
                contentPadding:
                    EdgeInsets.symmetric(horizontal: AppSpacing.s10, vertical: AppSpacing.s10),
              ),
              hint: const Text('مش مربوط'),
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

class _PickerRow<T> extends StatelessWidget {
  const _PickerRow({
    required this.label,
    required this.value,
    required this.items,
    required this.itemLabel,
    required this.onChanged,
  });

  final String label;
  final T? value;
  final List<T> items;
  final String Function(T item) itemLabel;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Row(
      children: <Widget>[
        SizedBox(
          width: 70,
          child: Text(label, style: theme.textTheme.bodyMedium),
        ),
        Expanded(
          child: DropdownButtonFormField<T>(
            initialValue: items.contains(value) ? value : null,
            isDense: true,
            isExpanded: true,
            decoration: const InputDecoration(
              isDense: true,
              border: OutlineInputBorder(),
              contentPadding:
                  EdgeInsets.symmetric(horizontal: AppSpacing.s10, vertical: AppSpacing.s10),
            ),
            items: <DropdownMenuItem<T>>[
              for (final T item in items)
                DropdownMenuItem<T>(
                  value: item,
                  child: Text(itemLabel(item), overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

class _CountsStrip extends StatelessWidget {
  const _CountsStrip({required this.plan});

  final ImportPlan plan;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: _CountCell(
            label: 'هيتضاف',
            value: plan.addCount,
            color: AppColors.success,
          ),
        ),
        const SizedBox(width: AppSpacing.s8),
        Expanded(
          child: _CountCell(
            label: 'موجود',
            value: plan.duplicateCount,
            color: AppColors.meta,
          ),
        ),
        const SizedBox(width: AppSpacing.s8),
        Expanded(
          child: _CountCell(
            label: 'خطأ',
            value: plan.errorCount,
            color: AppColors.danger,
          ),
        ),
        const SizedBox(width: AppSpacing.s8),
        Expanded(
          child: _CountCell(
            label: 'فاضي',
            value: plan.emptyCount,
            color: AppColors.meta,
          ),
        ),
      ],
    );
  }
}

class _CountCell extends StatelessWidget {
  const _CountCell({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s8, horizontal: AppSpacing.s6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: <Widget>[
          Text(
            '$value',
            style: theme.textTheme.titleLarge
                ?.copyWith(color: color, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: AppSpacing.s2),
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}

class _PreviewTable extends StatelessWidget {
  const _PreviewTable({required this.rows});

  final List<ImportRow> rows;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TextStyle? head = theme.textTheme.bodySmall
        ?.copyWith(color: AppColors.label, fontWeight: FontWeight.w600);
    final TextStyle? cell = theme.textTheme.bodySmall;
    return Column(
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(flex: 4, child: Text('الصنف', style: head)),
            Expanded(flex: 2, child: Text('الوحدة', style: head)),
            SizedBox(width: 58, child: Text('السعر', style: head)),
            SizedBox(width: 44, child: Text('الكمية', style: head)),
            SizedBox(width: 58, child: Text('الحالة', style: head)),
          ],
        ),
        const Divider(height: 12),
        for (final ImportRow row in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.s6),
            child: Row(
              children: <Widget>[
                Expanded(
                  flex: 4,
                  child: Text(
                    row.name.isEmpty ? '—' : row.name,
                    style: cell,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        row.unitName,
                        style: cell,
                        overflow: TextOverflow.ellipsis,
                      ),
                      // الوحدات الإضافية بتظهر تحت الوحدة الأساسية في نفس
                      // صف الصنف: «+ كرتونة ×12 · شيكارة ×24».
                      if (row.extraUnits.isNotEmpty)
                        Text(
                          '+ ${row.extraUnits.map((ImportUnitLine u) => u.isValid ? '${u.unitName} ×${_amount(u.conversionFactor)}' : '${u.unitName} ✗').join(' · ')}',
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: AppColors.meta),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
                SizedBox(
                  width: 58,
                  child: Text(_amount(row.salePrice), style: cell),
                ),
                SizedBox(
                  width: 44,
                  child: Text(
                    row.openingQuantity == 0
                        ? '—'
                        : _amount(row.openingQuantity),
                    style: cell,
                  ),
                ),
                SizedBox(
                  width: 58,
                  child: _StatusChip(status: row.status),
                ),
              ],
            ),
          ),
      ],
    );
  }

  String _amount(double value) {
    if (value == value.roundToDouble()) return value.toStringAsFixed(0);
    return value.toStringAsFixed(2);
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final ImportRowStatus status;

  @override
  Widget build(BuildContext context) {
    final (String text, Color color) = switch (status) {
      ImportRowStatus.add => ('هيتضاف', AppColors.success),
      ImportRowStatus.update => ('هيتحدّث', AppColors.info),
      ImportRowStatus.duplicate => ('موجود', AppColors.meta),
      ImportRowStatus.error => ('خطأ', AppColors.danger),
      ImportRowStatus.empty => ('فاضي', AppColors.meta),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s6, vertical: AppSpacing.s2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: AppFontSize.f11, color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _ProblemsCard extends StatelessWidget {
  const _ProblemsCard({
    required this.title,
    required this.rows,
    required this.limit,
  });

  final String title;
  final List<ImportRow> rows;
  final int limit;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final List<ImportRow> shown = rows.take(limit).toList(growable: false);
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            title,
            style: theme.textTheme.labelLarge
                ?.copyWith(color: AppColors.danger),
          ),
          const SizedBox(height: AppSpacing.s6),
          for (final ImportRow row in shown)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.s6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  SizedBox(
                    width: 56,
                    child: Text(
                      'سطر ${row.rowNumber}',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: AppColors.danger),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      row.problems.join(' · '),
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          if (rows.length > shown.length)
            Text(
              'و ${rows.length - shown.length} كمان',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: AppColors.meta),
            ),
        ],
      ),
    );
  }
}

class _NotesCard extends StatelessWidget {
  const _NotesCard({required this.rows, required this.limit});

  final List<ImportRow> rows;
  final int limit;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final List<ImportRow> shown = rows.take(limit).toList(growable: false);
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'ملاحظات (${rows.length})',
            style:
                theme.textTheme.labelLarge?.copyWith(color: AppColors.warning),
          ),
          const SizedBox(height: AppSpacing.s6),
          for (final ImportRow row in shown)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.s6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  SizedBox(
                    width: 56,
                    child: Text(
                      'سطر ${row.rowNumber}',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: AppColors.warning),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      row.notes.join(' · '),
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          if (rows.length > shown.length)
            Text(
              'و ${rows.length - shown.length} كمان',
              style: theme.textTheme.bodySmall?.copyWith(color: AppColors.meta),
            ),
        ],
      ),
    );
  }
}

class _SummaryLine extends StatelessWidget {
  const _SummaryLine({
    required this.icon,
    required this.color,
    required this.text,
  });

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
