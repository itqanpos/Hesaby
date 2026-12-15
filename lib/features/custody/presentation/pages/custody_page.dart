// lib/features/custody/presentation/pages/custody_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/money/money.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../data/custody_repository.dart' show translateCustodyError;
import '../../domain/entities/custody_dashboard.dart';
import '../providers/custody_providers.dart';
import '../widgets/custody_ledger_list.dart';
import '../widgets/custody_transfer_dialog.dart';
import 'custody_delivery_page.dart';
import 'admin_rep_reports_page.dart'; // ⬅️ جديد
import 'custody_requests_page.dart';    // ⬅️ موجود

class CustodyPage extends ConsumerWidget {
  const CustodyPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
        final reps = all
            .where((CustodyRepSummary r) => r.repType == 'custody')
            .toList(growable: false);
        if (reps.isEmpty) {
          return const AppEmptyView(
            icon: Icons.inventory_2_outlined,
            title: 'لا يوجد مندوبو عهدة',
            message:
                'حدّد نوع أحد المندوبين كـ"عهدة" من تبويب المندوبين.',
          );
        }
        final double totalCash = Money.sum(
          reps.map((CustodyRepSummary r) => r.cashBalance),
        ).toDouble();
        final int withCash =
            reps.where((CustodyRepSummary r) => r.hasCash).length;

        return RefreshIndicator(
          onRefresh: () => ref.read(custodyRepsProvider.notifier).refresh(),
          child: isDeskLayout(context)
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
                  children: <Widget>[
                    const _MainTreasuryCard(),
                    const SizedBox(height: 10),
                    const _PendingRequestsBanner(),
                    const SizedBox(height: 10),
                    _KpiRow(
                      total: reps.length,
                      withCash: withCash,
                      totalCash: totalCash,
                    ),
                    const SizedBox(height: 10),
                    LayoutBuilder(
                      builder: (BuildContext context, BoxConstraints c) {
                        // 900 مش 1080: على 1366 الشاشة بتفقد عرض السايد
                        // بار والحواف، فالشبكة كانت بتقع لعمود واحد.
                        final int columns = c.maxWidth >= 900 ? 2 : 1;
                        const double gap = 10;
                        final double width =
                            (c.maxWidth - gap * (columns - 1)) / columns;
                        return Wrap(
                          spacing: gap,
                          runSpacing: gap,
                          children: <Widget>[
                            for (final CustodyRepSummary r in reps)
                              SizedBox(width: width, child: _RepCard(rep: r)),
                          ],
                        );
                      },
                    ),
                  ],
                )
              : ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
                  children: <Widget>[
                    const _MainTreasuryCard(),
                    const SizedBox(height: 12),
                    const _PendingRequestsBanner(),
                    const SizedBox(height: 12),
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

// ═══════════════════════ Pending Requests Banner ═══════════════════════

class _PendingRequestsBanner extends ConsumerWidget {
  const _PendingRequestsBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(allStockRequestsProvider);
    final pendingCount =
        async.valueOrNull?.where((r) => r.status == 'pending').length ?? 0;

    if (pendingCount == 0) return const SizedBox.shrink();

    return Material(
      color: const Color(0xFFEF6C00),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const CustodyRequestsPage()),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: <Widget>[
              const Icon(Icons.notifications_active, color: Colors.white),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'لديك $pendingCount طلب توريد بضاعة جديد',
                  style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold),
                ),
              ),
              const Icon(Icons.chevron_left, color: Colors.white),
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
            low ? const Color(0xFFE65100) : const Color(0xFF0F7B6C);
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
              const SizedBox(width: 12),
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
                        fontSize: 12,
                        color: Colors.grey.shade700,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      AppFormatters.money(balance),
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: color,
                      ),
                    ),
                    if (low)
                      Text(
                        'أضف رصيداً قبل التسليم',
                        style: TextStyle(fontSize: 11, color: color),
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
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('تم الإيداع')),
                        );
                      } on Object catch (e) {
                        setSt(() => loading = false);
                        if (!ctx.mounted) return;
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(content: Text(translateCustodyError(e))),
                        );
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
            label: 'المندوبون',
            value: '$total',
            color: const Color(0xFF0288D1),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _KpiCard(
            icon: Icons.wallet_outlined,
            label: 'لديهم رصيد',
            value: '$withCash',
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
    final ColorScheme scheme = Theme.of(context).colorScheme;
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
                    style: const TextStyle(fontSize: 10, color: Colors.grey),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    value,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: color,
                      fontSize: 12,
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
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(14),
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
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        rep.fullName,
                        style: const TextStyle(fontWeight: FontWeight.w800),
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
                    label: const Text('تفعيل'),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Expanded(
                  child: _Metric(
                    icon: Icons.account_balance_wallet,
                    label: 'رصيد',
                    value: AppFormatters.money(rep.cashBalance),
                    color: rep.cashBalance >= 0
                        ? const Color(0xFF0F7B6C)
                        : scheme.error,
                  ),
                ),
                Expanded(
                  child: _Metric(
                    icon: Icons.inventory_2_outlined,
                    label: 'بضاعة',
                    value:
                        '${rep.distinctProducts} منتج / ${rep.totalStockQty.toStringAsFixed(1)}',
                    color: scheme.primary,
                  ),
                ),
              ],
            ),
            if (rep.isProvisioned) ...<Widget>[
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _openCash(context, 'assign'),
                      icon: const Icon(Icons.send, size: 14),
                      label: const Text('تسليم نقد'),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _openCash(context, 'return'),
                      icon: const Icon(Icons.arrow_back, size: 14),
                      label: const Text('استرجاع نقد'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _openStock(context, ref, 'assign'),
                      icon: const Icon(Icons.inventory_2, size: 14),
                      label: const Text('تسليم بضاعة'),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _openStock(context, ref, 'return'),
                      icon: const Icon(Icons.inventory, size: 14),
                      label: const Text('استرجاع بضاعة'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              // ⬇️ جديد: زر تقرير أداء المندوب
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => AdminRepReportsPage(
                        repId: rep.salesRepId,
                        repName: rep.fullName,
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.bar_chart, size: 16),
                  label: const Text('تقرير أداء المندوب'),
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  onPressed: () => _openLedger(context),
                  icon: const Icon(Icons.history, size: 16),
                  label: const Text('عرض السجل'),
                ),
              ),
            ],
          ],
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تفعيل العهدة')),
      );
    } on Object catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(translateCustodyError(e))),
      );
    }
  }

  Future<void> _openCash(BuildContext context, String dir) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (_) => CustodyTransferDialog(
        repId: rep.salesRepId,
        repName: rep.fullName,
        direction: dir,
      ),
    );
    if (ok == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(dir == 'assign' ? 'تم التسليم' : 'تم الاسترجاع')),
      );
    }
  }

  Future<void> _openStock(
    BuildContext context,
    WidgetRef ref,
    String dir,
  ) async {
    String? src;
    String srcName = 'مخزن المندوب';
    final String? companyId =
        ref.read(companyContextProvider).currentCompany?.id;
    if (companyId == null) return;

    if (dir == 'assign') {
      final List<Map<String, dynamic>> whs =
          await ref.read(custodyRepositoryProvider).listWarehouses(companyId);
      for (final Map<String, dynamic> w in whs) {
        if (w['kind'] == 'main') {
          src = w['id'] as String;
          srcName = (w['name'] as String?) ?? srcName;
          break;
        }
      }
    } else {
      src = rep.warehouseId;
    }
    if (src == null || !context.mounted) return;

    // صفحة كاملة بدل الديالوج: المدير بيختار أصناف وكميات وبيشوف المتاح
    // جنب كل صنف، والديالوج كان بيحشر ده في 450 بكسل.
    final bool? ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => CustodyDeliveryPage(
          repId: rep.salesRepId,
          repName: rep.fullName,
          direction: dir,
          sourceWarehouseId: src!,
          sourceWarehouseName: srcName,
        ),
      ),
    );
    if (ok == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            dir == 'assign' ? 'تم تسليم البضاعة' : 'تم استرجاع البضاعة',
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
                      'سجل: ${rep.fullName}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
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
            'غير مهيّأة',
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
          style: TextStyle(
            fontSize: 10,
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
    return Row(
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
    );
  }
}
