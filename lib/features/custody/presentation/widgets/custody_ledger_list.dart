// lib/features/custody/presentation/widgets/custody_ledger_list.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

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
    final AsyncValue<List<CustodyLedgerEntry>> async =
        ref.watch(custodyRepLedgerProvider(repId));

    return async.when(
      loading: () => const AppLoader(),
      error: (Object e, StackTrace _) => AppErrorView(
        title: 'تعذّر تحميل السجل',
        message: translateCustodyError(e),
        retryLabel: 'إعادة المحاولة',
        onRetry: () => ref.invalidate(custodyRepLedgerProvider(repId)),
      ),
      data: (List<CustodyLedgerEntry> entries) {
        if (entries.isEmpty) {
          return const AppEmptyView(
            icon: Icons.receipt_long_outlined,
            title: 'لا توجد حركات',
            message: 'لم تُسجَّل أي حركات على عهدة هذا المندوب بعد.',
          );
        }
        return RefreshIndicator(
          onRefresh: () async =>
              ref.invalidate(custodyRepLedgerProvider(repId)),
          child: ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(vertical: 4),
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
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color color =
        entry.isIncoming ? const Color(0xFF0F7B6C) : scheme.error;
    final String sign = entry.isIncoming ? '+' : '-';
    final String dateStr =
        DateFormat('yyyy/MM/dd HH:mm').format(entry.transactionDate);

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
        style: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Text(
        dateStr,
        style: theme.textTheme.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      trailing: Text(
        '$sign ${AppFormatters.money(entry.amount)}',
        style: theme.textTheme.titleSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
