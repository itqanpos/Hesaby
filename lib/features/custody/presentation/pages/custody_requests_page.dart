import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../data/custody_repository.dart' show translateCustodyError;
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/theme/report_palette.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../warehouse_transfer/domain/entities/warehouse_option.dart';
import '../../../warehouse_transfer/presentation/providers/warehouse_transfer_providers.dart';
import '../../domain/entities/stock_item.dart';
import '../../domain/entities/stock_request.dart';
import '../providers/custody_providers.dart';

/// بيرجّع رسالة نقص مخزون لو الطلب أكبر من المتاح في المخزن الرئيسي.
///
/// الموافقة بتنادي `custody_transfer_stock` اللي بيسحب من أول مخزن رئيسي
/// ويقارن بـ`inventory_balances`. من غير الفحص ده المدير بيدوس «موافقة»
/// وياخد خطأ إنجليزي فيه UUID منتج بدل اسمه.
///
/// لو الأرصدة نفسها مش جاية، بيرجع `null` والسيرفر يبقى هو الحكم — الفحص
/// ده تحسين رسالة، مش بديل عن التحقق اللي في القاعدة.
Future<String?> _shortageMessage(
WidgetRef ref,
StockRequest req,
String companyId,
) async {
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
String _approvalError(StockRequest req, Object error) {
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
WidgetRef ref,
StockRequest req, {
required bool approve,
}) async {
  final companyId = ref.read(companyContextProvider).currentCompany?.id;
  if (companyId == null) {
    showAppMessage(context, 'لم يتم اختيار شركة.', kind: AppMessageKind.error);
    return;
  }

  try {
    final repository = ref.read(custodyRepositoryProvider);
    if (approve) {
      final String? shortage = await _shortageMessage(ref, req, companyId);
      if (shortage != null) {
        if (!context.mounted) return;
        showAppMessage(context, shortage, kind: AppMessageKind.error);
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
    showAppMessage(context, _approvalError(req, error),
        kind: AppMessageKind.error);
  }
}


class CustodyRequestsPage extends ConsumerStatefulWidget {
  const CustodyRequestsPage({super.key});

  @override
  ConsumerState<CustodyRequestsPage> createState() =>
      _CustodyRequestsPageState();
}

class _CustodyRequestsPageState extends ConsumerState<CustodyRequestsPage> {
  /// فلتر الحالة: قيد الانتظار (الافتراضي) / الكل / تمت الموافقة / مرفوض.
  ///
  /// البادج اللي في القايمة بيعدّ «قيد الانتظار» بس، والصفحة كانت بتفتح على
  /// «الكل» فبتعرض صفّين مقابل بادج ١ — تناقض ظاهري مش باج في العدّاد
  /// (الطلب المعتمد 2026/12/14 كان لسه ظاهر مع المعلّق). الفلتر بقى بيفتح
  /// على المعلّق، والأرقام على كل شيب بتفسّر الفرق.
  String _filter = _filterAll;
  String? _expandedId;

  static const String _filterPending = 'pending';
  static const String _filterAll = 'all';
  static const String _filterApproved = 'approved';
  static const String _filterRejected = 'rejected';

  List<StockRequest> _visible(List<StockRequest> reqs) {
    switch (_filter) {
      case _filterPending:
        return reqs.where((StockRequest r) => r.status == 'pending').toList();
      case _filterApproved:
        return reqs.where((StockRequest r) => r.status == 'approved').toList();
      case _filterRejected:
        return reqs.where((StockRequest r) => r.status == 'rejected').toList();
      default:
        return reqs;
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(allStockRequestsProvider);
    // AppShell مش Scaffold مباشرة: هو اللي بيحوّل الـAppBar لشريط التطبيق
    // الموحّد (زرار القايمة على الموبايل، وسهم رجوع لو الصفحة متدفوعة).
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
                      const SizedBox(width: AppSpacing.s10),
                      // العدد هنا = **قيد الانتظار** مش إجمالي الطلبات.
                      // طارق على 804 قارن الشيب ببادج السايدبار ولقى 2 مقابل 1:
                      // الاتنين كانوا صح بس بيعدّوا حاجتين مختلفين. الشيب بقى
                      // بنفس رقم البادج (الشغل المتبقي)، والتفصيل الكامل
                      // (الطلبات/تمت الموافقة/مرفوض) في شريط الملخص تحت.
                      DeskChip(
                        label: '${reqs.where((StockRequest r) => r.status == 'pending').length} قيد الانتظار',
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.s10),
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

          final List<StockRequest> visible = _visible(reqs);
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(allStockRequestsProvider),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 16),
              children: <Widget>[
                _SummaryBar(reqs: reqs),
                const SizedBox(height: AppSpacing.s10),
                _StatusFilters(
                  value: _filter,
                  counts: <String, int>{
                    _filterPending: reqs
                        .where((StockRequest r) => r.status == 'pending')
                        .length,
                    _filterAll: reqs.length,
                    _filterApproved: reqs
                        .where((StockRequest r) => r.status == 'approved')
                        .length,
                    _filterRejected: reqs
                        .where((StockRequest r) => r.status == 'rejected')
                        .length,
                  },
                  onChanged: (String value) =>
                      setState(() => _filter = value),
                ),
                const SizedBox(height: AppSpacing.s10),
                for (final StockRequest req in visible)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _RequestTile(
                      req: req,
                      expanded: _expandedId == req.id,
                      onTap: () => setState(
                        () => _expandedId = _expandedId == req.id ? null : req.id,
                      ),
                    ),
                  ),
                if (visible.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 32),
                    child: Center(
                      child: Text(
                        'مفيش طلبات في الحالة دي',
                        style: TextStyle(color: ReportPalette.gray),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// شريط الملخص: الطلبات · تمت الموافقة · مرفوض.
class _SummaryBar extends StatelessWidget {
  const _SummaryBar({required this.reqs});

  final List<StockRequest> reqs;

  @override
  Widget build(BuildContext context) {
    int count(String status) =>
        reqs.where((StockRequest r) => r.status == status).length;

    return _Tile(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: <Widget>[
            Expanded(
              child: _SummaryCell(
                label: 'الطلبات',
                value: '${reqs.length}',
                color: ReportPalette.ink,
              ),
            ),
            const _SummaryDivider(),
            Expanded(
              child: _SummaryCell(
                label: 'مستنية موافقتك',
                value: '${count('pending')}',
                color: ReportPalette.orange,
              ),
            ),
            const _SummaryDivider(),
            Expanded(
              child: _SummaryCell(
                label: 'تمت الموافقة',
                value: '${count('approved')}',
                color: ReportPalette.green,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryCell extends StatelessWidget {
  const _SummaryCell({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: ReportPalette.labelSize,
            color: ReportPalette.gray,
          ),
        ),
        const SizedBox(height: AppSpacing.s6),
        Text(
          value,
          style: TextStyle(
            fontSize: AppFontSize.f16,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _SummaryDivider extends StatelessWidget {
  const _SummaryDivider();

  @override
  Widget build(BuildContext context) {
    return Container(width: 0.5, height: 34, color: ReportPalette.divider);
  }
}

/// فلاتر الحالة: الكل / تمت الموافقة / مرفوض.
class _StatusFilters extends StatelessWidget {
  const _StatusFilters({
    required this.value,
    required this.counts,
    required this.onChanged,
  });

  final String value;

  /// عدد الطلبات في كل حالة — الرقم اللي جنب الشيب هو اللي بيطابق البادج.
  final Map<String, int> counts;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    const List<(String, String)> options = <(String, String)>[
      ('all', 'الكل'),
      ('pending', 'مستنية'),
      ('approved', 'تمت الموافقة'),
      ('rejected', 'مرفوض'),
    ];

    // أربع شيبان ما بيسعهمش سطر واحد على ٣٩٠. السكرول الأفقي كان بيخفي
    // شيب «مرفوض» بره الشاشة، فطارق شافه ناقص وهو موجود. اللف بيعرض
    // الأربعة كاملين، ولو المساحة ضاقت بينزلوا سطر تاني.
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 8, end: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: <Widget>[
          for (final (String key, String label) in options)
            _FilterChip(
              label: '$label (${counts[key] ?? 0})',
              selected: value == key,
              onTap: () => onChanged(key),
            ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? ReportPalette.teal.withValues(alpha: 0.08)
          : ReportPalette.surface,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: selected ? ReportPalette.teal : ReportPalette.divider,
              width: selected ? 1.2 : 0.8,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: ReportPalette.labelSize,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected ? ReportPalette.teal : ReportPalette.gray,
            ),
          ),
        ),
      ),
    );
  }
}

/// سطر الطلب: 56px، والأصناف بتفتح جوّه الكارت لما تدوس.
class _RequestTile extends ConsumerWidget {
  const _RequestTile({
    required this.req,
    required this.expanded,
    required this.onTap,
  });

  final StockRequest req;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DateTime local = req.createdAt.toLocal();
    final bool pending = req.status == 'pending';

    return _Tile(
      selected: expanded,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // السطر الأول: اسم المندوب يمين، والمبلغ شمال.
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: Text(
                      req.repName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: AppFontSize.f15,
                        fontWeight: FontWeight.w800,
                        color: ReportPalette.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s8),
                  Text(
                    // «—» لما المبلغ مش معروف، مش 0.00.
                    req.hasAmount
                        // من غير «ج.م» في الكارت (ملاحظة طارق ٢٤ ديسمبر):
                        // تكرار العملة في كل كارت بيزحم السطر ويقصّر الاسم.
                        // ملاحظة: مفيش عملة مكتوبة في أي مكان تاني على الشاشة
                        // دلوقتي — لو المطلوب تظهر مرة واحدة في الهيدر، ده
                        // تعديل منفصل.
                        ? AppFormatters.moneyPlain(req.amount!)
                        : '—',
                    textDirection: ui.TextDirection.ltr,
                    style: const TextStyle(
                      fontSize: AppFontSize.f15,
                      fontWeight: FontWeight.w800,
                      color: ReportPalette.ink,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.s6),
              Row(
                children: <Widget>[
                  _StatusBadge(status: req.status),
                  const SizedBox(width: AppSpacing.s6),
                  Expanded(
                    child: Text(
                      _contextLine(req, local),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: AppFontSize.f11_5,
                        color: ReportPalette.gray,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.s6),
              Text(
                _itemsSummary(req),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: AppFontSize.f11_5,
                  color: ReportPalette.gray,
                ),
              ),
              if (expanded) ...<Widget>[
                const SizedBox(height: AppSpacing.s8),
                for (int i = 0; i < req.items.length; i++)
                  _ItemRow(
                    item: req.items[i],
                    showDivider: i != req.items.length - 1,
                  ),
                if (req.adminNotes != null && req.adminNotes!.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.s6),
                    child: Text(
                      'ملاحظات: ${req.adminNotes}',
                      style: const TextStyle(
                        fontSize: AppFontSize.f11_5,
                        color: ReportPalette.gray,
                      ),
                    ),
                  ),
              ],
              // الأزرار ظاهرة على الطلب المستني بس — المعتمد ملهاش زرار.
              if (pending) ...<Widget>[
                const SizedBox(height: AppSpacing.s10),
                Row(
                  children: <Widget>[
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        onPressed: () => _updateRequestStatus(
                          context,
                          ref,
                          req,
                          approve: true,
                        ),
                        icon: const Icon(Icons.check, size: AppSpacing.s18),
                        label: const Text('موافقة'),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.s8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _updateRequestStatus(
                          context,
                          ref,
                          req,
                          approve: false,
                        ),
                        icon: const Icon(Icons.close, size: AppSpacing.s18),
                        label: const Text('رفض'),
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
}

/// «فرع المنصورة · مندوب · منذ ساعتين» — الفرع بيختفي لو مش موجود.
String _contextLine(StockRequest req, DateTime local) {
  final List<String> parts = <String>[
    // اسم الفرع مخزّن كده: «الرئيسي»، «المنصورة». زيادة «فرع» قبله كانت
    // بتطلع «فرع الرئيسي» — ناقصة «ال» — بينما هيدر الشاشة بيكتب
    // «الفرع الرئيسي». الاسم بيتعرض زي ما هو، والغلط كان في الكود مش في
    // البيانات.
    if (req.branchName != null && req.branchName!.trim().isNotEmpty)
      req.branchName!.trim(),
    'مندوب',
    _agoLabel(local),
  ];
  return parts.join(' · ');
}

String _agoLabel(DateTime local) {
  final Duration diff = DateTime.now().difference(local);
  if (diff.inMinutes < 1) {
    return 'الآن';
  }
  if (diff.inMinutes < 60) {
    return 'منذ ${diff.inMinutes} دقيقة';
  }
  if (diff.inHours < 24) {
    return 'منذ ${diff.inHours} ${diff.inHours == 1 ? 'ساعة' : 'ساعات'}';
  }
  if (diff.inDays == 1) {
    return 'منذ يوم';
  }
  return DateFormat('d MMMM').format(local);
}

/// «3 أصناف · أرز 40× · سكر 1ك 24× …» — أول تلاتة وبعدها «…».
String _itemsSummary(StockRequest req) {
  final String head = '${req.items.length} ${_itemsWord(req.items.length)}';
  final Iterable<String> shown = req.items.take(3).map((StockRequestItem i) {
    final String unit = i.unitName == null || i.unitName!.isEmpty
        ? ''
        : ' ${i.unitName}';
    return '${i.productName}$unit ${_fmtQty(i.quantity)}×';
  });
  final String tail = req.items.length > 3 ? ' …' : '';
  return '$head · ${shown.join(' · ')}$tail';
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item, required this.showDivider});

  final StockRequestItem item;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    item.productName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: ReportPalette.valueSize,
                      color: ReportPalette.ink,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                Text(
                  _fmtQty(item.quantity),
                  textDirection: ui.TextDirection.ltr,
                  style: const TextStyle(
                    fontSize: ReportPalette.valueSize,
                    fontWeight: FontWeight.w800,
                    color: ReportPalette.ink,
                  ),
                ),
              ],
            ),
          ),
          if (showDivider)
            const Divider(height: 0.5, thickness: 0.5, color: ReportPalette.divider),
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (String label, Color color, Color bg) = switch (status) {
      'approved' => ('تمت الموافقة', ReportPalette.green, const Color(0xFFE8F3EC)),
      'rejected' => ('مرفوض', ReportPalette.red, AppColors.dangerSurface),
      _ => ('قيد الانتظار', ReportPalette.orange, const Color(0xFFFDF3E6)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: ReportPalette.labelSize,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}

/// كارت أبيض بحد hairline — نفس شكل كروت الميزانية.
class _Tile extends StatelessWidget {
  const _Tile({required this.child, this.selected = false});

  final Widget child;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: ReportPalette.surface,
        borderRadius: BorderRadius.circular(ReportPalette.radius),
        border: Border.all(
          color: selected ? ReportPalette.teal : ReportPalette.divider,
          width: selected ? 1.2 : 0.5,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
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
              const SizedBox(height: AppSpacing.s12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => _updateRequestStatus(
                        context,
                        ref,
                        req,
                        approve: true,
                      ),
                      icon: const Icon(Icons.check),
                      label: const Text('موافقة'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _updateRequestStatus(
                        context,
                        ref,
                        req,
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

/// عدد الأصناف بالعربي: 1 صنف، وأي عدد تاني أصناف.
String _itemsWord(int count) => count == 1 ? 'صنف' : 'أصناف';

/// عدد القطع: 1 قطعة، 2 قطعتان، 3-10 قطع، وأكتر قطعة.
/// رقم الكمية بشكل مقروء: 49 مش 49.0، و2.5 زي ما هي — **بأرقام لاتينية**.
///
/// كان `toInt().toString()` محلي؛ بقى `AppFormatters.quantity` عشان كل
/// الأرقام في التطبيق تطلع من مكان واحد (اللاتينية مفروضة هناك على `en_US`)،
/// وما يطلعش رقم عربي-هندي وسط أرقام لاتينية.
String _fmtQty(double value) => AppFormatters.quantity(value);
