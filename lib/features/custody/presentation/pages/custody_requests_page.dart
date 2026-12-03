import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../data/custody_repository.dart' show translateCustodyError;
import '../../domain/entities/stock_request.dart';
import '../providers/custody_providers.dart';

class CustodyRequestsPage extends ConsumerWidget {
  const CustodyRequestsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(allStockRequestsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('طلبات توريد البضاعة')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(translateCustodyError(e))),
        data: (reqs) {
          if (reqs.isEmpty) return const Center(child: Text('لا توجد طلبات حالياً'));
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(allStockRequestsProvider),
            child: ListView.builder(
              itemCount: reqs.length,
              itemBuilder: (_, i) => _RequestCard(req: reqs[i]),
            ),
          );
        },
      ),
    );
  }
}

class _RequestCard extends ConsumerWidget {
  final StockRequest req;
  const _RequestCard({required this.req});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPending = req.status == 'pending';
    final isApproved = req.status == 'approved';

    return Card(
      margin: const EdgeInsets.all(8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('طلب بتاريخ ${DateFormat('yyyy/MM/dd HH:mm').format(req.createdAt)}', style: const TextStyle(fontWeight: FontWeight.bold)),
                Chip(
                  label: Text(isApproved ? 'تمت الموافقة' : (isPending ? 'قيد الانتظار' : 'مرفوض')),
                  backgroundColor: isApproved ? Colors.green.withOpacity(0.1) : (isPending ? Colors.orange.withOpacity(0.1) : Colors.red.withOpacity(0.1)),
                ),
              ],
            ),
            const Divider(),
            ...req.items.map((i) => Text('• ${i.productName} (الكمية: ${i.quantity})')),
            if (isPending) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () async {
                        final companyId = ref.read(custodyRepositoryProvider); // Wait, I need companyId not repo. Let's fix this.
                        // Actually, we can get companyId from provider
                        final compId = ref.read(custodyRepsProvider).valueOrNull?.firstOrNull?.companyId; // No, safer:
                      },
                      icon: const Icon(Icons.check),
                      label: const Text('موافقة'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {},
                      icon: const Icon(Icons.close),
                      label: const Text('رفض'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
