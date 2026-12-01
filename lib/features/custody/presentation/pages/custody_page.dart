// lib/features/custody/presentation/pages/custody_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../data/custody_repository.dart' show translateCustodyError;
import '../../domain/entities/custody_dashboard.dart';
import '../providers/custody_providers.dart';
import '../widgets/custody_ledger_list.dart';
import '../widgets/custody_transfer_dialog.dart';

class CustodyPage extends ConsumerWidget {
  const CustodyPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<CustodyRepSummary>> async =
        ref.watch(custodyRepsProvider);

    return async.when(
      loading: () => const AppLoader(),
      error: (Object e, StackTrace _) => AppErrorView(
        title: 'تعذّر تحميل بيانات العهدة',
        message: translateCustodyError(e),
        retryLabel: 'إعادة المحاولة',
        onRetry: () => ref.read(custodyRepsProvider.notifier).refresh(),
      ),
      data: (List<CustodyRepSummary> all) {
        final List<CustodyRepSummary> reps = all
            .where((CustodyRepSummary r) => r.repType == 'custody')
            .toList(growable: false);

        if (reps.isEmpty) {
          return const AppEmptyView(
            icon: Icons.inventory_2_outlined,
            title: 'لا يوجد مندوبو عهدة',
            message:
                'حدّد نوع أحد المندوبين كـ"عهدة" من تبويب المندوبين لتظهر بياناته هنا.',
          );
        }

        final double totalCash = reps.fold<double>(
          0,
          (double s, CustodyRepSummary r) => s + r.cashBalance,
        );
        final int withCash =
            reps.where((CustodyRepSummary r) => r.hasCash).length;

        return RefreshIndicator(
          onRefresh: () =>
              ref.read(custodyRepsProvider.notifier).refresh(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
            children: <Widget>[
              _KpiRow(
                total: reps.length,
                withCash: withCash,
                totalCash: totalCash,
              ),
              const SizedBox(height: 12),
              for (final CustodyRepSummary r in reps) ...<Widget>[
                _RepCard(rep: r),
                const SizedBox(height: 8),
              ],
            ],
          ),
        );
      },
    );
  }
}

// ═══════════════════════ KPI Row ═══════════════════════

class _KpiRow extends StatelessWidget {
  const _KpiRow({
    required this.total,
    required this.withCash,
    required this.totalCash,
  });

  final int total;
  final int withCash;
  final double totalCash;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: _KpiCard(
            icon: Icons.people_outline,
            label: 'مندوبو العهدة',
            value: AppFormatters.integer(total),
            color: const Color(0xFF0288D1),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _KpiCard(
            icon: Icons.account_balance_wallet_outlined,
            label: 'لديهم رصيد',
            value: AppFormatters.integer(withCash),
            color: const Color(0xFF6A1B9A),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _KpiCard(
            icon: Icons.payments_outlined,
            label: 'إجمالي النقد',
            value: AppFormatters.money(totalCash),
            color: const Color(0xFF0F7B6C),
          ),
        ),
      ],
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          children: <Widget>[
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 16, color: color),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    value,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                    overflow: TextOverflow.ellipsis,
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

// ═══════════════════════ Rep Card ═══════════════════════

class _RepCard extends ConsumerWidget {
  const _RepCard({required this.rep});

  final CustodyRepSummary rep;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: rep.isProvisioned ? () => _openLedger(context) : null,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: scheme.primaryContainer,
                    foregroundColor: scheme.onPrimaryContainer,
                    child: Text(
                      rep.fullName.isEmpty
                          ? '؟'
                          : rep.fullName.characters.first.toUpperCase(),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          rep.fullName,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 3),
                        _StatusBadge(rep: rep),
                      ],
                    ),
                  ),
                  if (!rep.isProvisioned)
                    FilledButton.tonalIcon(
                      onPressed: () => _provision(context, ref),
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('تفعيل العهدة'),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  _Metric(
                    icon: Icons.account_balance_wallet,
                    label: 'الرصيد النقدي',
                    value: AppFormatters.money(rep.cashBalance),
                    color: rep.cashBalance >= 0
                        ? const Color(0xFF0F7B6C)
                        : scheme.error,
                  ),
                  const SizedBox(width: 12),
                  _Metric(
                    icon: Icons.inventory_2_outlined,
                    label: 'البضاعة',
                    value:
                        '${rep.distinctProducts} منتج / ${rep.totalStockQty.toStringAsFixed(1)}',
                    color: scheme.primary,
                  ),
                ],
              ),
              if (rep.isProvisioned) ...<Widget>[
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            _openTransfer(context, 'assign'),
                        icon: const Icon(Icons.send, size: 16),
                        label: const Text('تسليم'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            _openTransfer(context, 'return'),
                        icon: const Icon(Icons.arrow_back, size: 16),
                        label: const Text('استرجاع'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.outlined(
                      tooltip: 'عرض السجل',
                      onPressed: () => _openLedger(context),
                      icon: const Icon(Icons.history, size: 18),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _provision(BuildContext context, WidgetRef ref) async {
    try {
      await ref
          .read(custodyRepsProvider.notifier)
          .grantCustody(rep.salesRepId);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('تم تفعيل العهدة بنجاح')),
        );
    } on Object catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(translateCustodyError(e))),
        );
    }
  }

  Future<void> _openTransfer(
      BuildContext context, String direction) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (_) => CustodyTransferDialog(
        repId: rep.salesRepId,
        repName: rep.fullName,
        direction: direction,
      ),
    );
    if (ok == true && context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              direction == 'assign'
                  ? 'تم تسليم العهدة بنجاح'
                  : 'تم استرجاع العهدة بنجاح',
            ),
          ),
        );
    }
  }

  Future<void> _openLedger(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.85,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (BuildContext ctx, ScrollController _) => Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
              child: Row(
                children: <Widget>[
                  const Icon(Icons.history),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'سجل حركات: ${rep.fullName}',
                      style: Theme.of(ctx)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(child: CustodyLedgerList(repId: rep.salesRepId)),
          ],
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.rep});

  final CustodyRepSummary rep;

  @override
  Widget build(BuildContext context) {
    final (String label, Color bg, Color fg) = rep.isProvisioned
        ? (
            'عهدة مفعّلة',
            const Color(0xFF0F7B6C).withValues(alpha: 0.12),
            const Color(0xFF0F7B6C),
          )
        : (
            'عهدة غير مهيّأة',
            const Color(0xFFEF6C00).withValues(alpha: 0.12),
            const Color(0xFFEF6C00),
          );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: fg,
                fontWeight: FontWeight.w700,
              ),
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Row(
        children: <Widget>[
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  label,
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
                Text(
                  value,
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
