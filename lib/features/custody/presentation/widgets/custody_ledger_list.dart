import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../domain/custody_ledger_entry.dart';
import '../custody_providers.dart';

class CustodyLedgerList extends ConsumerWidget {
  final String companyId;
  final String repId;

  const CustodyLedgerList({
    super.key,
    required this.companyId,
    required this.repId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final args = (companyId: companyId, repId: repId);
    final async = ref.watch(custodyRepLedgerProvider(args));

    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(translateCustodyError(e),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.red)),
        ),
      ),
      data: (entries) {
        if (entries.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.receipt_long, size: 48, color: Colors.grey),
                  SizedBox(height: 8),
                  Text('لا توجد حركات بعد', style: TextStyle(color: Colors.grey)),
                ],
              ),
            ),
          );
        }
        final fmt = DateFormat('yyyy/MM/dd HH:mm');
        return RefreshIndicator(
          onRefresh: () async =>
              ref.invalidate(custodyRepLedgerProvider(args)),
          child: ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: entries.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) =>
                _LedgerTile(entry: entries[i], fmt: fmt),
          ),
        );
      },
    );
  }
}

class _LedgerTile extends StatelessWidget {
  final CustodyLedgerEntry entry;
  final DateFormat fmt;
  const _LedgerTile({required this.entry, required this.fmt});

  @override
  Widget build(BuildContext context) {
    final color = entry.isIncoming ? Colors.green.shade700 : Colors.red.shade700;
    final sign = entry.isIncoming ? '+' : '-';
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.12),
        child: Icon(
          entry.isIncoming ? Icons.south_west : Icons.north_east,
          color: color,
        ),
      ),
      title: Text(entry.sourceLabel),
      subtitle: Text(fmt.format(entry.transactionDate.toLocal())),
      trailing: Text(
        '$sign ${entry.amount.toStringAsFixed(2)}',
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.bold,
          fontSize: 15,
        ),
      ),
    );
  }
}
