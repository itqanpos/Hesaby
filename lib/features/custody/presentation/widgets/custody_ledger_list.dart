// lib/features/custody/presentation/widgets/custody_ledger_list.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../data/custody_repository.dart' show translateCustodyError;
import '../../domain/entities/custody_ledger_entry.dart';
import '../providers/custody_providers.dart';

class CustodyLedgerList extends ConsumerWidget {
  final String repId;

  const CustodyLedgerList({super.key, required this.repId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(custodyRepLedgerProvider(repId));
    return async.when(
      loading: () => const AppLoader(),
      error: (Object e, StackTrace _) => AppErrorView(
        title: 'تعذّر التحميل',
        message: translateCustodyError(e),
        retryLabel: 'إعادة',
        onRetry: () => ref.invalidate(custodyRepLedgerProvider(repId)),
      ),
      data: (List<CustodyLedgerEntry> entries) {
        if (entries.isEmpty) {
          return const AppEmptyView(
            icon: Icons.receipt_long_outlined,
            title: 'لا توجد حركات',
            message: 'لم تُسجَّل أي حركة بعد.',
          );
        }
        return RefreshIndicator(
          onRefresh: () async =>
              ref.invalidate(custodyRepLedgerProvider(repId)),
          child: ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            itemCount: entries.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (BuildContext _, int i) =>
                _LedgerTile(entry: entries[i]),
          ),
        );
      },
    );
  }
}

class _LedgerTile extends StatelessWidget {
  final CustodyLedgerEntry entry;
  const _LedgerTile({required this.entry});

  @override
  Widget build(BuildContext context) {
    final Color color = entry.isIncoming
        ? const Color(0xFF0F7B6C)
        : Theme.of(context).colorScheme.error;
    final String sign = entry.isIncoming ? '+' : '-';
    return ListTile(
      leading: CircleAvatar(
        radius: 18,
        backgroundColor: color.withValues(alpha: 0.12),
        child: Icon(
          entry.isIncoming ? Icons.south_west : Icons.north_east,
          size: 18,
          color: color,
        ),
      ),
      title: Text(
        entry.sourceLabel,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        DateFormat('yyyy/MM/dd HH:mm').format(entry.transactionDate.toLocal()),
        style: const TextStyle(fontSize: AppFontSize.f11),
      ),
      trailing: Text(
        '$sign ${AppFormatters.money(entry.amount)}',
        style: TextStyle(color: color, fontWeight: FontWeight.w800),
      ),
    );
  }
}
