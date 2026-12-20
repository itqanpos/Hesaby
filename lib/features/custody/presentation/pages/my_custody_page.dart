// lib/features/custody/presentation/pages/my_custody_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/pull_to_refresh.dart';
import '../../data/custody_repository.dart' show translateCustodyError;
import '../../domain/entities/custody_dashboard.dart';
import '../../domain/entities/custody_ledger_entry.dart';
import '../providers/custody_providers.dart';

/// صفحة المندوب: يعرض فيها عهدته النقدية وسجل حركاته.
class MyCustodyPage extends ConsumerWidget {
  const MyCustodyPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<CustodyDashboard?> async =
        ref.watch(ownCustodyDashboardProvider);

    return AppShell(
      appBar: isDeskLayout(context)
          ? null
          : AppBar(
              title: const Text('عهدتي'),
            ),
      hideAppBar: isDeskLayout(context),
      constrainContentWidth: !isDeskLayout(context),
      applyHorizontalPadding: !isDeskLayout(context),
      body: PullToRefresh(
        onRefresh: () async {
          ref.invalidate(ownCustodyDashboardProvider);
          ref.invalidate(ownCustodyLedgerProvider);
        },
        child: async.when(
        loading: () => const AppLoader(),
        error: (Object e, StackTrace _) => AppErrorView(
          title: 'تعذّر تحميل عهدتك',
          message: translateCustodyError(e),
          retryLabel: 'إعادة المحاولة',
          onRetry: () => ref.invalidate(ownCustodyDashboardProvider),
        ),
        data: (CustodyDashboard? d) {
          if (d == null) {
            return const AppEmptyView(
              icon: Icons.info_outline,
              title: 'هذه الصفحة للمندوبين',
              message: 'حسابك الحالي ليس حساب مندوب نشط في هذه الشركة.',
            );
          }
          if (d.repType != 'custody' || d.treasuryId == null) {
            return const AppEmptyView(
              icon: Icons.inventory_2_outlined,
              title: 'لا توجد عهدة مفعّلة',
              message:
                  'لم تُفعَّل لك عهدة بعد. تواصل مع الإدارة لتفعيلها من شاشة الفريق.',
            );
          }
          return _MyCustodyView(dashboard: d);
        },
      ),
      ),
    );
  }
}

class _MyCustodyView extends ConsumerWidget {
  final CustodyDashboard dashboard;
  const _MyCustodyView({required this.dashboard});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(ownCustodyDashboardProvider);
        ref.invalidate(ownCustodyLedgerProvider);
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(12),
        children: <Widget>[
          if (isDeskLayout(context))
            // IntrinsicHeight + stretch: الكارتين بنفس الارتفاع، وإلا كارت
            // الرصيد بيطول لوحده واللي جنبه بيبان ناقص.
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Expanded(
                    child: _CashBalanceCard(balance: dashboard.cashBalance),
                  ),
                  const SizedBox(width: AppSpacing.s12),
                  Expanded(
                    child: _StockSummaryCard(
                      distinctProducts: dashboard.distinctProducts,
                      totalQty: dashboard.totalStockQty,
                    ),
                  ),
                ],
              ),
            )
          else ...<Widget>[
            _CashBalanceCard(balance: dashboard.cashBalance),
            const SizedBox(height: AppSpacing.s12),
            _StockSummaryCard(
              distinctProducts: dashboard.distinctProducts,
              totalQty: dashboard.totalStockQty,
            ),
          ],
          const SizedBox(height: AppSpacing.s16),
          Row(
            children: <Widget>[
              const Icon(Icons.history, size: 20),
              const SizedBox(width: AppSpacing.s8),
              Text(
                'آخر الحركات',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s8),
          const _OwnLedgerList(),
        ],
      ),
    );
  }
}

// ═══════════════════════ Cash Balance Card ═══════════════════════

class _CashBalanceCard extends StatelessWidget {
  final double balance;
  const _CashBalanceCard({required this.balance});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool positive = balance >= 0;
    final Color color =
        positive ? const Color(0xFF0F7B6C) : theme.colorScheme.error;

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: <Color>[
            color.withValues(alpha: 0.18),
            color.withValues(alpha: 0.05),
          ],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.account_balance_wallet, color: color),
                const SizedBox(width: AppSpacing.s8),
                Text(
                  'الرصيد النقدي',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s12),
            Text(
              AppFormatters.money(balance),
              style: theme.textTheme.displaySmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w900,
              ),
            ),
            if (!positive) ...<Widget>[
              const SizedBox(height: AppSpacing.s8),
              Text(
                'رصيد سالب — عليك توريد هذا المبلغ للخزينة.',
                style: theme.textTheme.bodySmall?.copyWith(color: color),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════ Stock Summary Card ═══════════════════════

class _StockSummaryCard extends StatelessWidget {
  final int distinctProducts;
  final double totalQty;
  const _StockSummaryCard({
    required this.distinctProducts,
    required this.totalQty,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: <Widget>[
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.inventory_2_outlined,
                  color: scheme.onPrimaryContainer),
            ),
            const SizedBox(width: AppSpacing.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'البضاعة في عهدتك',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s4),
                  Text(
                    distinctProducts == 0
                        ? 'لا توجد بضاعة مسجّلة'
                        : '$distinctProducts منتج / ${totalQty.toStringAsFixed(2)} وحدة',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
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

// ═══════════════════════ Ledger List (Self) ═══════════════════════

class _OwnLedgerList extends ConsumerWidget {
  const _OwnLedgerList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<CustodyLedgerEntry>> async =
        ref.watch(ownCustodyLedgerProvider);

    return async.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (Object e, StackTrace _) => Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          translateCustodyError(e),
          textAlign: TextAlign.center,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ),
      data: (List<CustodyLedgerEntry> entries) {
        if (entries.isEmpty) {
          return const AppEmptyView(
            icon: Icons.receipt_long_outlined,
            title: 'لا توجد حركات',
            message: 'لم تُسجَّل أي حركة على عهدتك بعد.',
          );
        }
        return ListView.separated(
          physics: const NeverScrollableScrollPhysics(),
          shrinkWrap: true,
          itemCount: entries.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (BuildContext _, int i) =>
              _OwnLedgerTile(entry: entries[i]),
        );
      },
    );
  }
}

class _OwnLedgerTile extends StatelessWidget {
  final CustodyLedgerEntry entry;
  const _OwnLedgerTile({required this.entry});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color color =
        entry.isIncoming ? const Color(0xFF0F7B6C) : scheme.error;
    final String sign = entry.isIncoming ? '+' : '-';
    final String dateStr =
        DateFormat('yyyy/MM/dd HH:mm').format(entry.transactionDate.toLocal());

    return ListTile(
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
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
