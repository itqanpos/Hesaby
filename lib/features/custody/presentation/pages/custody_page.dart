import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/custody_dashboard.dart';
import '../custody_providers.dart';
import '../widgets/custody_ledger_list.dart';
import '../widgets/custody_transfer_dialog.dart';

class CustodyPage extends ConsumerWidget {
  final String companyId;

  const CustodyPage({super.key, required this.companyId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(custodyRepsProvider(companyId));
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(translateCustodyError(e),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.red)),
        ),
      ),
      data: (reps) {
        if (reps.isEmpty) {
          return const Center(child: Text('لا يوجد مندوبون في هذه الشركة'));
        }
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(custodyRepsProvider(companyId)),
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(12),
            itemCount: reps.length,
            itemBuilder: (context, i) =>
                _RepCard(companyId: companyId, rep: reps[i]),
          ),
        );
      },
    );
  }
}

class _RepCard extends ConsumerWidget {
  final String companyId;
  final CustodyRepSummary rep;

  const _RepCard({required this.companyId, required this.rep});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openManageSheet(context, ref),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor:
                        theme.colorScheme.primary.withValues(alpha: 0.12),
                    child: Icon(Icons.person,
                        color: theme.colorScheme.primary),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(rep.fullName,
                            style: theme.textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold)),
                        Text(
                          rep.isProvisioned
                              ? 'عهدة مفعّلة'
                              : (rep.repType == 'custody'
                                  ? 'عهدة غير مهيّأة'
                                  : 'بدون عهدة'),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: rep.isProvisioned
                                ? Colors.green
                                : Colors.orange.shade700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!rep.isProvisioned)
                    FilledButton.tonalIcon(
                      onPressed: () => _provision(context, ref),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('تفعيل العهدة'),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _Metric(
                    icon: Icons.account_balance_wallet,
                    label: 'الرصيد النقدي',
                    value: rep.cashBalance.toStringAsFixed(2),
                    color: rep.cashBalance >= 0
                        ? Colors.green.shade700
                        : Colors.red.shade700,
                  ),
                  const SizedBox(width: 16),
                  _Metric(
                    icon: Icons.inventory_2,
                    label: 'بضاعة',
                    value:
                        '${rep.distinctProducts} منتج / ${rep.totalStockQty.toStringAsFixed(1)}',
                    color: theme.colorScheme.primary,
                  ),
                ],
              ),
              if (rep.isProvisioned) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _openTransfer(
                            context, ref, 'assign'),
                        icon: const Icon(Icons.send, size: 18),
                        label: const Text('تسليم'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _openTransfer(
                            context, ref, 'return'),
                        icon: const Icon(Icons.arrow_back, size: 18),
                        label: const Text('استرجاع'),
                      ),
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
      await ref.read(custodyRepoProvider).grantCustody(
            companyId: companyId,
            repId: rep.salesRepId,
          );
      ref.invalidate(custodyRepsProvider(companyId));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم تفعيل العهدة بنجاح'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(translateCustodyError(e)),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _openTransfer(
      BuildContext context, WidgetRef ref, String direction) async {
    await showDialog<bool>(
      context: context,
      builder: (_) => CustodyTransferDialog(
        companyId: companyId,
        repId: rep.salesRepId,
        repName: rep.fullName,
        direction: direction,
      ),
    );
  }

  Future<void> _openManageSheet(BuildContext context, WidgetRef ref) async {
    if (!rep.isProvisioned) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.85,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (context, scrollCtrl) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Icon(Icons.history),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'سجل حركات: ${rep.fullName}',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: CustodyLedgerList(
                companyId: companyId,
                repId: rep.salesRepId,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _Metric({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(fontSize: 11, color: Colors.grey)),
                Text(value,
                    style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.bold,
                        fontSize: 13)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
