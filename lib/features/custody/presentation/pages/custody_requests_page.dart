import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../data/custody_repository.dart' show translateCustodyError;
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../warehouse_transfer/domain/entities/warehouse_option.dart';
import '../../../warehouse_transfer/presentation/providers/warehouse_transfer_providers.dart';
import '../../domain/entities/stock_item.dart';
import '../../domain/entities/stock_request.dart';
import '../providers/custody_providers.dart';

class CustodyRequestsPage extends ConsumerWidget {
  const CustodyRequestsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(allStockRequestsProvider);
    // AppShell مش Scaffold مباشرة: هو اللي بيحوّل الـAppBar لشريط التطبيق
    // الموحّد (زرار القايمة على الموبايل، وسهم رجوع لو الصفحة متدفوعة).
    // الشاشة دي كانت Scaffold لوحدها، فكانت بتطلع عنوان من غير زرار القايمة
    // خالص — بخلاف باقي شاشات التطبيق.
    // الصفحة دي للموافقة على طلبات المندوبين بس. إنشاء طلب من حسابي اتشال:
    // المدير بيسلّم البضاعة من «تسليم عهدة» في شاشة العهد.
    return AppShell(
      appBar: isDeskLayout(context)
          ? null
          : AppBar(
              title: const Text('طلبات توريد البضاعة'),
            ),
      hideAppBar: isDeskLayout(context),
      constrainContentWidth: !isDeskLayout(context),
      applyHorizontalPadding: !isDeskLayout(context),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(translateCustodyError(e))),
        data: (reqs) {
          if (reqs.isEmpty) {
            return const AppEmptyView(
              icon: Icons.request_page_outlined,
              title: 'مفيش طلبات توريد حالية',
              message: 'لما مندوب يطلب بضاعة من المخزن الرئيسي، الطلب هيظهر هنا '
                  'وتقدر توافق عليه أو ترفضه.',
            );
          }
          if (isDeskLayout(context)) {
            return RefreshIndicator(
              onRefresh: () async => ref.invalidate(allStockRequestsProvider),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Text(
                        'طلبات توريد البضاعة',
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(width: 10),
                      DeskChip(
                        label: '${reqs.length} طلب',
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  LayoutBuilder(
                    builder: (BuildContext context, BoxConstraints c) {
                      // 900 مش 1080: عرض المحتوى على 1366 بعد السايد بار
                      // والحواف أقل من 1080، فالشبكة كانت بتقع لعمود واحد.
                      final int columns = c.maxWidth >= 900 ? 2 : 1;
                      const double gap = 10;
                      final double width =
                          (c.maxWidth - gap * (columns - 1)) / columns;
                      return Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: <Widget>[
                          for (final StockRequest req in reqs)
                            SizedBox(width: width, child: _RequestCard(req: req)),
                        ],
                      );
                    },
                  ),
                ],
              ),
            );
          }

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

  /// بيرجّع رسالة نقص مخزون لو الطلب أكبر من المتاح في المخزن الرئيسي.
  ///
  /// الموافقة بتنادي `custody_transfer_stock` اللي بيسحب من أول مخزن رئيسي
  /// ويقارن بـ`inventory_balances`. من غير الفحص ده المدير بيدوس «موافقة»
  /// وياخد خطأ إنجليزي فيه UUID منتج بدل اسمه.
  ///
  /// لو الأرصدة نفسها مش جاية، بيرجع `null` والسيرفر يبقى هو الحكم — الفحص
  /// ده تحسين رسالة، مش بديل عن التحقق اللي في القاعدة.
  Future<String?> _shortageMessage(WidgetRef ref, String companyId) async {
    try {
      final List<WarehouseOption> mains =
          await ref.read(mainWarehousesProvider(companyId).future);
      final WarehouseOption? main =
          mains.where((WarehouseOption w) => w.isMain).firstOrNull;
      if (main == null) return null;

      final List<WarehouseStockItem> stock =
          await ref.read(warehouseStockProvider(main.id).future);
      final Map<String, double> available = <String, double>{
        for (final WarehouseStockItem item in stock)
          item.productId: item.quantityOnHand,
      };

      final List<String> short = <String>[
        for (final StockRequestItem item in req.items)
          if (item.quantity > (available[item.productId] ?? 0))
            '«${item.productName}» مطلوب ${_fmtQty(item.quantity)} '
                'والمتاح ${_fmtQty(available[item.productId] ?? 0)}',
      ];
      if (short.isEmpty) return null;
      return 'مش ممكن الموافقة، مخزون «${main.name}» مش كافي: ${short.join('، ')}.';
    } on Object {
      return null;
    }
  }

  /// رسالة واضحة لأشهر رفض: السيرفر بيرجّع رسالة `Insufficient stock` مع
  /// معرّف المنتج وأرقام إنجليزية، وده مش مفهوم للمدير. الباقي بيمشي على
  /// المترجم الموحّد.
  String _approvalError(Object error) {
    final String raw = error.toString();
    if (raw.toLowerCase().contains('insufficient stock')) {
      final List<String> names =
          req.items.map((StockRequestItem i) => '«${i.productName}»').toList();
      return 'الموافقة اترفضت: مخزون المخزن الرئيسي مش كافي '
          '(${names.join('، ')}). قلّل الكميات أو ارفض الطلب.';
    }
    return translateCustodyError(error);
  }

  Future<void> _updateRequestStatus(
    BuildContext context,
    WidgetRef ref, {
    required bool approve,
  }) async {
    final companyId = ref.read(companyContextProvider).currentCompany?.id;
    if (companyId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لم يتم اختيار شركة.')),
      );
      return;
    }

    try {
      final repository = ref.read(custodyRepositoryProvider);
      if (approve) {
        final String? shortage = await _shortageMessage(ref, companyId);
        if (shortage != null) {
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(shortage)),
          );
          return;
        }
        await repository.adminApproveStockRequest(
          companyId: companyId,
          requestId: req.id,
        );
      } else {
        await repository.adminRejectStockRequest(
          companyId: companyId,
          requestId: req.id,
        );
      }
      ref.invalidate(allStockRequestsProvider);
      ref.invalidate(custodyRepsProvider);
    } on Object catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_approvalError(error))),
      );
    }
  }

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
                Text(
                  'طلب بتاريخ '
                  '${DateFormat('yyyy/MM/dd HH:mm').format(req.createdAt.toLocal())}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                Chip(
                  label: Text(isApproved ? 'تمت الموافقة' : (isPending ? 'قيد الانتظار' : 'مرفوض')),
                  backgroundColor: isApproved
                      ? Colors.green.withValues(alpha: 0.1)
                      : (isPending ? Colors.orange.withValues(alpha: 0.1) : Colors.red.withValues(alpha: 0.1)),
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
                      onPressed: () => _updateRequestStatus(
                        context,
                        ref,
                        approve: true,
                      ),
                      icon: const Icon(Icons.check),
                      label: const Text('موافقة'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _updateRequestStatus(
                        context,
                        ref,
                        approve: false,
                      ),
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

/// رقم الكمية بشكل مقروء: 49 مش 49.0، و2.5 زي ما هي.
String _fmtQty(double value) =>
    value == value.roundToDouble() ? value.toInt().toString() : value.toString();
