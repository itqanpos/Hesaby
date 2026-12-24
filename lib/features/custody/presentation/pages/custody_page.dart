// lib/features/custody/presentation/pages/custody_page.dart

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/money/money.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../data/custody_repository.dart' show translateCustodyError;
import '../../domain/entities/custody_dashboard.dart';
import '../providers/custody_providers.dart';

class CustodyPage extends ConsumerStatefulWidget {
  const CustodyPage({super.key, this.onAddRep});

  /// فتح فورم «مندوب جديد» — جاي من صفحة «الفريق» عشان الحالة الفاضية
  /// تبقى قابلة للتنفيذ في نفس المكان.
  final VoidCallback? onAddRep;

  @override
  ConsumerState<CustodyPage> createState() => _CustodyPageState();
}

class _CustodyPageState extends ConsumerState<CustodyPage> {
  @override
  void initState() {
    super.initState();
    // القايمة بتتبني من admin_list_rep_custody مرة واحدة وقت أول قراءة.
    // الشاشة بتتفتح من تاب «العهدة» بعد ما المستخدم يضيف مندوب من «الفريق»،
    // وساعتها البيانات المتخزنة قديمة والمندوب الجديد مش بيظهر غير بعد
    // refresh كامل للصفحة. فبنعيد التحميل كل مرة الشاشة تتفتح.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.invalidate(custodyRepsProvider);
    });
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(custodyRepsProvider);
    return async.when(
      loading: () => const AppLoader(),
      error: (Object e, StackTrace _) => AppErrorView(
        title: 'تعذّر التحميل',
        message: translateCustodyError(e),
        retryLabel: 'إعادة المحاولة',
        onRetry: () => ref.read(custodyRepsProvider.notifier).refresh(),
      ),
      data: (List<CustodyRepSummary> all) {
        if (all.isEmpty) {
          return AppEmptyView(
            icon: Icons.inventory_2_outlined,
            title: 'لا يوجد مندوبين',
            message: 'ضيف مندوبين من صفحة الفريق الأول.',
            action: widget.onAddRep == null
                ? null
                : AppButton(
                    label: 'إضافة مندوب',
                    icon: Icons.person_add_alt,
                    onPressed: widget.onAddRep!,
                  ),
          );
        }

        // الأعلى عهدة الأول — زي ما الموك أب المعتمد بيقول.
        final List<CustodyRepSummary> sorted = <CustodyRepSummary>[...all]
          ..sort((CustodyRepSummary a, CustodyRepSummary b) =>
              b.cashBalance.compareTo(a.cashBalance));

        final double totalCash =
            Money.sum(sorted.map((CustodyRepSummary r) => r.cashBalance))
                .toDouble();
        final int withCash =
            sorted.where((CustodyRepSummary r) => r.hasCash).length;
        final int notClosed = sorted
            .where((CustodyRepSummary r) => !r.isProvisioned || !r.isCustody)
            .length;

        DateTime? lastUpdate;
        for (final CustodyRepSummary r in sorted) {
          final DateTime? at = r.cashLastMovement;
          if (at != null && (lastUpdate == null || at.isAfter(lastUpdate))) {
            lastUpdate = at;
          }
        }

        return RefreshIndicator(
          onRefresh: () => ref.read(custodyRepsProvider.notifier).refresh(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
            children: <Widget>[
              _TotalCustodyCard(total: totalCash, lastUpdate: lastUpdate),
              const SizedBox(height: AppSpacing.s10),
              _SummaryChips(withCash: withCash, notClosed: notClosed),
              const SizedBox(height: AppSpacing.s14),
              const _ListHeader(title: 'المندوبين', trailing: 'الأعلى عهدة الأول'),
              const SizedBox(height: AppSpacing.s8),
              for (final CustodyRepSummary r in sorted) ...<Widget>[
                _RepRow(rep: r),
                const SizedBox(height: AppSpacing.s8),
              ],
              const SizedBox(height: AppSpacing.s8),
              // أدوات موجودة قبل التصميم ده: الخزنة الرئيسية وطلبات البضاعة.
              // الموك أب مافيهاش، فمكانها تحت القائمة لحد ما محمد يقرر.
              const _MainTreasuryCard(),
              const SizedBox(height: AppSpacing.s10),
              const _PendingRequestsBanner(),
            ],
          ),
        );
      },
    );
  }
}

// ═══════════════════════════ القائمة ═══════════════════════════

class _TotalCustodyCard extends StatelessWidget {
  const _TotalCustodyCard({required this.total, this.lastUpdate});

  final double total;
  final DateTime? lastUpdate;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    lastUpdate == null
                        ? 'مفيش تحديث'
                        : 'آخر تحديث ${AppFormatters.time(lastUpdate!)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onPrimaryContainer.withValues(alpha: 0.75),
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.storage_outlined,
                          size: 18,
                          color: scheme.primary,
                        ),
                        const SizedBox(width: AppSpacing.s6),
                        Text(
                          'إجمالي العهود',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s10),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Text(
                AppFormatters.balanceWithCurrency(total),
                style: theme.textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryChips extends StatelessWidget {
  const _SummaryChips({required this.withCash, required this.notClosed});

  final int withCash;
  final int notClosed;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    Widget chip(IconData icon, String label, Color fg, Color bg) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 15, color: fg),
              const SizedBox(width: AppSpacing.s6),
              Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        chip(
          Icons.groups_outlined,
          '$withCash مندوبين عليهم عهدة',
          scheme.onSurfaceVariant,
          scheme.surfaceContainerHighest,
        ),
        if (notClosed > 0)
          chip(
            Icons.warning_amber_rounded,
            '$notClosed لسه ماتقفّلش',
            AppColors.warning,
            scheme.surfaceContainerHighest,
          ),
      ],
    );
  }
}

class _ListHeader extends StatelessWidget {
  const _ListHeader({required this.title, required this.trailing});

  final String title;
  final String trailing;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Row(
      children: <Widget>[
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const Spacer(),
        Text(
          trailing,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _RepRow extends StatelessWidget {
  const _RepRow({required this.rep});

  final CustodyRepSummary rep;

  bool get _active => rep.isProvisioned && rep.isCustody;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final DateTime? last = rep.cashLastMovement;

    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        // راوت حقيقي بالمعرّف: لينك يتشارك، والتحديث بيفضل على نفس المندوب.
        onTap: () => context.goNamed(
          AppRouter.repCustodyDetailName,
          pathParameters: <String, String>{'id': rep.salesRepId},
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 12, 12),
          child: Row(
            children: <Widget>[
              DecoratedBox(
                decoration: BoxDecoration(
                  color: _active
                      ? scheme.primaryContainer
                      : AppColors.warning.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Icon(
                    _active
                        ? Icons.groups_outlined
                        : Icons.warning_amber_rounded,
                    size: 20,
                    color: _active ? scheme.onPrimaryContainer : AppColors.warning,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.s10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            rep.fullName,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.s6),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: (_active ? AppColors.success : AppColors.warning)
                                .withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            child: Text(
                              _active ? 'نشط' : 'لسه ماتقفّلش',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: _active
                                    ? AppColors.success
                                    : AppColors.warning,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.s3),
                    Text(
                      last == null
                          ? 'مفيش حركات'
                          : 'آخر حركة ${AppFormatters.time(last)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.s4),
                    // نفس الأرقام بس في خانتين مسمّيتين زي جدول التقسيم
                    // في تقييم المخزون: أصناف | كمية.
                    if (rep.distinctProducts == 0)
                      Row(
                        children: <Widget>[
                          Icon(
                            Icons.inventory_2_outlined,
                            size: 13,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: AppSpacing.s4),
                          Flexible(
                            child: Text(
                              'مفيش بضاعة مسجّلة',
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      )
                    else
                      Row(
                        children: <Widget>[
                          _RepStatCell(
                            label: 'أصناف',
                            value: AppFormatters.integer(rep.distinctProducts),
                          ),
                          const SizedBox(width: AppSpacing.s6),
                          _RepStatCell(
                            label: 'كمية',
                            value: _qty(rep.totalStockQty),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.s8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  // «نقدية» صريحة: الرقم ده فلوس في خزنة المندوب، مش قيمة
                  // البضاعة اللي في عهدته — عشان مفيش لبس بين الرقمين.
                  Text(
                    'نقدية',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.brownSoft,
                    ),
                  ),
                  Text(
                    _active
                        ? AppFormatters.money(rep.cashBalance)
                        : '—',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: _active ? scheme.onSurface : scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s2),
                  Text(
                    _active
                        ? AppFormatters.amountSymbol
                        : 'مفيش خزنة',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              Icon(
                Icons.chevron_left,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _qty(double value) => value == value.roundToDouble()
    ? value.toStringAsFixed(0)
    : value.toStringAsFixed(1);

// ═══════════════════════ Pending Requests Banner ═══════════════════════

/// خانة صغيرة مسمّاة جوه صف المندوب (أصناف / كمية) — نفس نمط أعمدة
/// التقسيم في تقييم المخزون.
class _RepStatCell extends StatelessWidget {
  const _RepStatCell({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s6,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.brownSoft,
            ),
          ),
          const SizedBox(width: AppSpacing.s4),
          Text(
            value,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}

class _PendingRequestsBanner extends ConsumerWidget {
  const _PendingRequestsBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(allStockRequestsProvider);
    final pendingCount =
        async.valueOrNull?.where((r) => r.status == 'pending').length ?? 0;

    if (pendingCount == 0) return const SizedBox.shrink();

    return Material(
      color: AppColors.pending,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => context.goNamed(AppRouter.custodyRequestsName),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: <Widget>[
              const Icon(Icons.notifications_active, color: AppColors.onBrand),
              const SizedBox(width: AppSpacing.s8),
              Expanded(
                child: Text(
                  'لديك $pendingCount طلب توريد بضاعة جديد',
                  style: const TextStyle(
                      color: AppColors.onBrand, fontWeight: FontWeight.bold),
                ),
              ),
              const Icon(Icons.chevron_left, color: AppColors.onBrand),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════ Main Treasury Card ═══════════════════════

class _MainTreasuryCard extends ConsumerWidget {
  const _MainTreasuryCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(mainTreasuryBalanceProvider);
    return async.when(
      loading: () => const SizedBox(
        height: 80,
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (Object e, StackTrace _) => Text(translateCustodyError(e)),
      data: (double balance) {
        final bool low = balance < 100;
        final Color color =
            low ? AppColors.warningFgStrong : AppColors.tealAction;
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: <Color>[
                color.withValues(alpha: 0.15),
                color.withValues(alpha: 0.05),
              ],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: color.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: <Widget>[
              Icon(Icons.account_balance, color: color, size: 28),
              const SizedBox(width: AppSpacing.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    // الرقم ده خزنة الفرع الرئيسي لوحدها، مش إجمالي النقد:
                    // الخزنة فيها كمان خزنة المندوب، وتقرير الخزنة بيجمع
                    // الحساب كله. الاسم لازم يقول كده عشان الرقم ما يضلّلش.
                    Text(
                      'خزنة الفرع الرئيسي',
                      style: TextStyle(
                        fontSize: AppFontSize.f12,
                        color: Colors.grey.shade700,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      AppFormatters.money(balance),
                      style: TextStyle(
                        fontSize: AppFontSize.f20,
                        fontWeight: FontWeight.w900,
                        color: color,
                      ),
                    ),
                    if (low)
                      Text(
                        'أضف رصيداً قبل التسليم',
                        style: TextStyle(fontSize: AppFontSize.f11, color: color),
                      ),
                  ],
                ),
              ),
              FilledButton.tonalIcon(
                onPressed: () => _seedDialog(context, ref),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('إيداع'),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _seedDialog(BuildContext context, WidgetRef ref) async {
    final TextEditingController ctrl = TextEditingController();
    bool loading = false;
    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setSt) => AlertDialog(
          title: const Text('إيداع رصيد افتتاحي'),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'المبلغ',
              prefixIcon: Icon(Icons.attach_money),
              border: OutlineInputBorder(),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: loading ? null : () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton.icon(
              onPressed: loading
                  ? null
                  : () async {
                      final double? d = double.tryParse(ctrl.text.trim());
                      if (d == null || d <= 0) return;
                      setSt(() => loading = true);
                      try {
                        await ref
                            .read(custodyRepsProvider.notifier)
                            .seedMainTreasury(d);
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        if (!context.mounted) return;
                        showAppMessage(context, 'تم الإيداع');
                      } on Object catch (e) {
                        setSt(() => loading = false);
                        if (!ctx.mounted) return;
                        showAppMessage(ctx, translateCustodyError(e),
                            kind: AppMessageKind.error);
                      }
                    },
              icon: loading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check),
              label: const Text('إيداع'),
            ),
          ],
        ),
      ),
    );
  }
}
