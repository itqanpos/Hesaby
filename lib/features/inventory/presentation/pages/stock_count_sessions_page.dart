// lib/features/inventory/presentation/pages/stock_count_sessions_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../app/router.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/pull_to_refresh.dart';
import 'stock_count_sessions_desktop_layout.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../warehouse_transfer/domain/entities/warehouse_option.dart';
import '../../domain/entities/stock_count.dart';
import '../../domain/repositories/inventory_repository.dart';
import '../providers/inventory_providers.dart';
import '../../../warehouses/presentation/providers/pos_warehouse_provider.dart';
import '../../../warehouses/presentation/providers/warehouse_providers.dart';
import '../../../warehouses/presentation/widgets/pos_warehouse_picker.dart';
import '../../../../shared/widgets/app_search_field.dart';
import '../../../../shared/widgets/simple_filter_sheet.dart';
import '../../../../shared/utils/server_error_message.dart';
import '../../../../../shared/widgets/app_feedback.dart';

/// Lists the stock-count sessions of the current company.
///
/// The page can be filtered by branch and by status. Tapping a session
/// opens the detail page (items + counting). The "new session" action
/// creates a draft and immediately navigates to the detail page.
class StockCountSessionsPage extends ConsumerStatefulWidget {
  const StockCountSessionsPage({super.key});

  @override
  ConsumerState<StockCountSessionsPage> createState() =>
      _StockCountSessionsPageState();
}

class _StockCountSessionsPageState
    extends ConsumerState<StockCountSessionsPage> {
  String? _statusFilter;

  @override
  Widget build(BuildContext context) {
    final CompanyContextState contextState =
        ref.watch(companyContextProvider);
    final String? branchId = contextState.currentBranch?.id;

    if (branchId == null) {
      return AppShell(
        appBar: AppBar(title: const Text('جلسات الجرد')),
        body: const AppEmptyView(
          icon: Icons.store_mall_directory_outlined,
          title: 'لم يتم اختيار فرع',
          message: 'اختر فرعًا من الصفحة الرئيسية لعرض جلسات الجرد.',
        ),
      );
    }

    final StockCountSessionsArgs args = StockCountSessionsArgs(
      branchId: branchId,
      status: _statusFilter,
    );
    final AsyncValue<List<StockCountSession>> sessionsAsync =
        ref.watch(stockCountSessionsProvider(args));

    // أسماء المخازن: الجلسة لازم تقول بوضوح بتجرد أنهي مخزن.
    final String? companyIdForNames = contextState.currentCompany?.id;
    final Map<String, String> warehouseNames = <String, String>{
      if (companyIdForNames != null)
        for (final WarehouseOption w
            in ref.watch(companyWarehousesProvider(companyIdForNames)).valueOrNull ??
                const <WarehouseOption>[])
          w.id: w.name,
    };

    final bool desktop = isDeskLayout(context);

    return AppShell(
      hideAppBar: desktop,
      constrainContentWidth: !desktop,
      backgroundColor: desktop ? Theme.of(context).scaffoldBackgroundColor : null,
      appBar: AppBar(
        title: const Text('جلسات الجرد'),
      ),
      body: desktop
          ? _buildDesktopBody(
              context,
              branchId: branchId,
              sessionsAsync: sessionsAsync,
              args: args,
            )
          : PullToRefresh(
        onRefresh: () async {
          await ref
              .read(stockCountSessionsProvider(args).notifier)
              .refresh();
        },
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // صف الـchips اتشال: زرار فلتر واحد بيفتح شيت فيه حالة الجلسة.
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.s16, AppSpacing.s12, AppSpacing.s16, AppSpacing.s8),
            child: Row(
              children: <Widget>[
                AppFilterButton(
                  count: _statusFilter == null ? 0 : 1,
                  onPressed: () => _openStatusFilter(context),
                ),
              ],
            ),
          ),
          // الإجراء الأساسي في صف لوحده فوق القايمة مباشرة — مش في صف
          // الفلتر ومش عائم. ظاهر دايماً، ومعطّل وقت التحميل عشان مايرقصش،
          // والحالة الفاضية مابتعيدش نفس الزرار.
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.s16, AppSpacing.s0, AppSpacing.s16, AppSpacing.s8),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.icon(
                onPressed: sessionsAsync.isLoading
                    ? null
                    : () => _createSession(context, branchId),
                icon: const Icon(Icons.add, size: AppSpacing.s18),
                label: const Text('جرد جديد'),
              ),
            ),
          ),
          Expanded(
            child: sessionsAsync.when(
              loading: () => const AppLoader(),
              error: (Object error, StackTrace _) => AppErrorView(
                title: 'تعذّر تحميل الجلسات',
                message: _errorMessage(error),
                retryLabel: 'إعادة المحاولة',
                onRetry: () => ref.invalidate(
                  stockCountSessionsProvider(args),
                ),
              ),
              data: (List<StockCountSession> sessions) {
                if (sessions.isEmpty) {
                  return AppEmptyView(
                    icon: Icons.fact_check_outlined,
                    title: 'لا توجد جلسات جرد',
                    message: _statusFilter == null
                        ? 'ابدأ بإنشاء جلسة جرد جديدة لفرعك الحالي.'
                        : 'لا توجد جلسات بالحالة المختارة.',
                    // الزرار فوق القايمة في كل الحالات — مفيش نسخة تانية هنا.
                  );
                }

                return ListView.separated(physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  itemCount: sessions.length,
                  separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.s8),
                  itemBuilder: (BuildContext context, int index) {
                    final StockCountSession session = sessions[index];
                    return _SessionCard(
                      session: session,
                      warehouseName: warehouseNames[session.warehouseId],
                      onTap: () => _openSession(context, session),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      ),
    );
  }

  /// نسخة الديسكتوب: جدول الجلسات + لوحة تفاصيل. مفيش طباعة هنا.
  Widget _buildDesktopBody(
    BuildContext context, {
    required String branchId,
    required AsyncValue<List<StockCountSession>> sessionsAsync,
    required StockCountSessionsArgs args,
  }) {
    if (sessionsAsync.isLoading) {
      return const DeskLoading();
    }
    final Object? error = sessionsAsync.error;
    if (error != null) {
      return DeskErrorState(
        icon: Icons.cloud_off_outlined,
        title: 'تعذّر تحميل الجلسات',
        message: _errorMessage(error),
        danger: true,
        action: DeskIconAction(
          icon: Icons.refresh,
          tooltip: 'إعادة المحاولة',
          label: 'إعادة المحاولة',
          onPressed: () => ref.invalidate(stockCountSessionsProvider(args)),
        ),
      );
    }

    return StockCountSessionsDesktopLayout(
      branchName: ref.watch(companyContextProvider).currentBranch?.name ?? '—',
      sessions: sessionsAsync.value ?? const <StockCountSession>[],
      statusFilter: _statusFilter,
      onStatusChanged: (String? status) =>
          setState(() => _statusFilter = status),
      onRefresh: () async {
        await ref.read(stockCountSessionsProvider(args).notifier).refresh();
      },
      onCreate: () => _createSession(context, branchId),
      onOpen: (StockCountSession session) => _openSession(context, session),
    );
  }

  // ---------------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------------

  Future<void> _createSession(
    BuildContext context,
    String branchId,
  ) async {
    final String? notes = await showDialog<String?>(
      context: context,
      builder: (BuildContext dialogContext) => const _NewSessionDialog(),
    );
    if (!context.mounted) return;

    // `null` from the dialog means cancelled.
    if (notes == null) return;

    // الجرد بقى لمخزن واحد: لو الفرع فيه أكتر من مخزن بنسأل على أنهي واحد
    // قبل ما نعمل الجلسة — جلسة على رصيد الفرع كانت بتعيد جرد المخازن
    // التانية بالغلط.
    final String? companyId = ref.read(
      companyContextProvider.select(
        (CompanyContextState s) => s.currentCompany?.id,
      ),
    );
    String? warehouseId;
    if (companyId != null) {
      final PosWarehouseScope scope =
          PosWarehouseScope(companyId: companyId, branchId: branchId);
      final PosWarehouseState? warehouseState =
          await ref.read(posWarehouseProvider(scope).future);
      if (!context.mounted) return;

      if (warehouseState != null && warehouseState.warehouses.isNotEmpty) {
        final WarehouseOption? picked = warehouseState.showSelector
            ? await showPosWarehousePicker(
                context,
                warehouses: warehouseState.warehouses,
                selected: warehouseState.selected,
                title: 'المخزن اللي بيتجرد',
              )
            : warehouseState.selected;
        if (!context.mounted) return;
        if (picked == null) return;
        warehouseId = picked.id;
      }
    }

    // جلسة مفتوحة بالفعل على نفس المخزن؟ ما بنفتحش تانية — بنقول له ونديله
    // طريق مباشر للجلسة القائمة. الجردين المتوازيين على نفس البضاعة بيتخانقوا
    // على نفس الرصيد، والتاني بيمسح شغل الأول.
    if (warehouseId != null) {
      final StockCountSession? open =
          _openSessionFor(branchId, warehouseId);
      if (open != null) {
        if (!context.mounted) return;
        final bool? go = await showDialog<bool>(
          context: context,
          builder: (BuildContext dialogContext) => AlertDialog(
            title: const Text('في جلسة جرد مفتوحة'),
            content: Text(
              'المخزن ده عليه جلسة جرد مفتوحة من '
              '${AppFormatters.dateTime(open.startedAt.toLocal())}. '
              'تقفلها الأول، أو تكمّل فيها؟',
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('افتح الجلسة'),
              ),
            ],
          ),
        );
        if (!context.mounted) return;
        if (go == true) _openSession(context, open);
        return;
      }
    }

    final StockCountSessionsArgs args = StockCountSessionsArgs(
      branchId: branchId,
      status: _statusFilter,
    );

    try {
      final String sessionId = await ref
          .read(stockCountSessionsProvider(args).notifier)
          .createSession(
            branchId: branchId,
            notes: notes.isEmpty ? null : notes,
            warehouseId: warehouseId,
          );

      if (!context.mounted) return;
      _openSessionById(context, sessionId);
    } on InventoryException catch (error) {
      if (!context.mounted) return;
      showAppMessage(context, _failureMessage(error.type), kind: AppMessageKind.error);
    }
  }

  /// جلسة مسودة على [warehouseId] في الفرع الحالي، لو موجودة.
  StockCountSession? _openSessionFor(String branchId, String warehouseId) {
    final StockCountSessionsArgs args = StockCountSessionsArgs(
      branchId: branchId,
      status: null,
    );
    final List<StockCountSession> sessions =
        ref.read(stockCountSessionsProvider(args)).valueOrNull ??
            const <StockCountSession>[];
    for (final StockCountSession session in sessions) {
      if (session.isDraft && session.warehouseId == warehouseId) {
        return session;
      }
    }
    return null;
  }

  void _openSession(
    BuildContext context,
    StockCountSession session,
  ) {
    _openSessionById(context, session.id);
  }

  Future<void> _openStatusFilter(BuildContext context) async {
    final SimpleFilterResult<String>? picked =
        await showSimpleFilterSheet<String>(
      context: context,
      sectionTitle: 'حالة الجلسة',
      current: _statusFilter,
      options: const <(String?, String)>[
        (null, 'الكل'),
        (StockCountStatus.draft, 'مسودة'),
        (StockCountStatus.confirmed, 'معتمدة'),
        (StockCountStatus.cancelled, 'ملغاة'),
      ],
    );
    if (picked == null) return;
    setState(() => _statusFilter = picked.$1);
  }

  void _openSessionById(BuildContext context, String sessionId) {
    context.goNamed(
      AppRouter.stockCountDetailName,
      pathParameters: <String, String>{'id': sessionId},
    );
  }
}

// ============================================================================
// Status filter row
// ============================================================================


// ============================================================================
// Session card
// ============================================================================

class _SessionCard extends StatelessWidget {
  const _SessionCard({
    required this.session,
    required this.onTap,
    this.warehouseName,
  });

  final StockCountSession session;
  final String? warehouseName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final _StatusAppearance appearance =
        _statusAppearance(session.status, scheme);

    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: appearance.background,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      appearance.icon,
                      color: appearance.foreground,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          AppFormatters.dateTime(session.startedAt.toLocal()),
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.s2),
                        Text(
                          appearance.label,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: appearance.foreground,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (warehouseName != null) ...<Widget>[
                          const SizedBox(height: AppSpacing.s2),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(
                                Icons.warehouse_outlined,
                                size: 12,
                                color: scheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: AppSpacing.s4),
                              Flexible(
                                child: Text(
                                  warehouseName!,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_left,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
              if (session.hasNotes) ...<Widget>[
                const SizedBox(height: AppSpacing.s8),
                Text(
                  session.notes!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// New session dialog
// ============================================================================

class _NewSessionDialog extends StatefulWidget {
  const _NewSessionDialog();

  @override
  State<_NewSessionDialog> createState() => _NewSessionDialogState();
}

class _NewSessionDialogState extends State<_NewSessionDialog> {
  final TextEditingController _notesController = TextEditingController();

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('جرد جديد'),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'سيتم إنشاء جلسة جرد جديدة تحتوي على كل منتجات الفرع '
              'مع أرصدتها الحالية. أدخل الكميات الفعلية بعد ذلك.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.s12),
            TextField(
              controller: _notesController,
              maxLines: 2,
              enabled: true,
              decoration: const InputDecoration(
                labelText: 'ملاحظات — اختياري',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        AppButton(
          label: 'إلغاء',
          variant: AppButtonVariant.text,
          onPressed: () => Navigator.of(context).pop(null),
        ),
        AppButton(
          label: 'إنشاء',
          onPressed: () => Navigator.of(context).pop(
            _notesController.text.trim(),
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// Status appearance
// ============================================================================

class _StatusAppearance {
  const _StatusAppearance({
    required this.label,
    required this.icon,
    required this.background,
    required this.foreground,
  });

  final String label;
  final IconData icon;
  final Color background;
  final Color foreground;
}

_StatusAppearance _statusAppearance(String status, ColorScheme scheme) {
  switch (status) {
    case StockCountStatus.draft:
      return _StatusAppearance(
        label: 'مسودة — قابلة للتعديل',
        icon: Icons.edit_note_outlined,
        background: AppColors.warningFgStrong.withValues(alpha: 0.12),
        foreground: AppColors.warningFgStrong,
      );
    case StockCountStatus.confirmed:
      return _StatusAppearance(
        label: 'معتمدة',
        icon: Icons.check_circle_outline,
        background: DeskColors.success.withValues(alpha: 0.12),
        foreground: DeskColors.success,
      );
    case StockCountStatus.cancelled:
      return _StatusAppearance(
        label: 'ملغاة',
        icon: Icons.cancel_outlined,
        background: scheme.errorContainer,
        foreground: scheme.error,
      );
    default:
      return _StatusAppearance(
        label: 'غير معروفة',
        icon: Icons.help_outline,
        background: scheme.surfaceContainerHighest,
        foreground: scheme.onSurfaceVariant,
      );
  }
}

// ============================================================================
// Localization helpers
// ============================================================================

String _errorMessage(Object error) {
  // رسالة السيرفر الحقيقية الأول (حد الباقة، قيود البيانات…)
  final String? server = serverMessageOf(error);
  if (server != null) return server;
  if (error is InventoryException) {
    return _failureMessage(error.type);
  }
  return 'حدث خطأ غير متوقع. يرجى المحاولة مرة أخرى.';
}

String _failureMessage(InventoryFailureType type) => switch (type) {
      InventoryFailureType.network =>
        'تعذّر الاتصال بالخادم. يرجى التحقق من اتصالك بالإنترنت.',
      InventoryFailureType.unauthorized =>
        'انتهت صلاحية الجلسة أو لا تملك صلاحية inventory.adjust.',
      InventoryFailureType.notFound => 'الجلسة المطلوبة غير موجودة.',
      InventoryFailureType.insufficientStock => 'الرصيد غير كافٍ.',
      InventoryFailureType.productNotFound => 'المنتج غير متاح.',
      InventoryFailureType.branchNotFound => 'الفرع غير متاح.',
      InventoryFailureType.invalidMovementType => 'نوع الحركة غير معروف.',
      InventoryFailureType.invalidMovement =>
        'بيانات غير صحيحة. تحقق من القيم.',
      InventoryFailureType.invalidResponse =>
        'تعذّر قراءة البيانات. يرجى المحاولة لاحقًا.',
      InventoryFailureType.unknown =>
        'تعذّر إتمام العملية. يرجى المحاولة مرة أخرى.',
    };
