// مواقع الزيارات: دبوس لكل زيارة عندها إحداثيات، في نطاق تاريخ مختار.
//
// القاعدة المتّفق عليها: **موقع عند الزيارة فقط** — مفيش تتبع مستمر ولا
// التقاط في الخلفية. فالنصوص هنا بتتكلم عن «وقت الزيارة» بس، ومفيش أي
// ادعاء بموقع مباشر أو حالة اتصال للمندوب.

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/role_gate.dart';
import '../../../employees/domain/entities/sales_rep.dart';
import '../../../employees/presentation/providers/sales_rep_providers.dart';
import '../../../sales/presentation/widgets/customer_location_fields.dart'
    show CustomerLocationFields;
import '../../domain/entities/visit_entities.dart';
import '../providers/visits_providers.dart';

class RepsMapPage extends ConsumerStatefulWidget {
  const RepsMapPage({super.key});

  static Route<void> route() => MaterialPageRoute<void>(
        builder: (_) => const RepsMapPage(),
      );

  @override
  ConsumerState<RepsMapPage> createState() => _RepsMapPageState();
}

class _RepsMapPageState extends ConsumerState<RepsMapPage> {
  String? _repId;
  VisitRangePeriod _period = VisitRangePeriod.today;

  @override
  Widget build(BuildContext context) {
    final VisitRangeQuery query =
        VisitRangeQuery(repId: _repId, period: _period);
    final AsyncValue<List<VisitPoint>> visits =
        ref.watch(visitPointsProvider(query));
    final List<SalesRep> reps =
        ref.watch(salesRepsProvider).valueOrNull ?? const <SalesRep>[];

    return Scaffold(
      appBar: AppBar(title: const Text('مواقع الزيارات')),
      // مالك/أدمن بس — مش مندوب ولا كاشير.
      body: RoleGate(
        roles: const <String>['owner', 'admin'],
        // على الشاشات العريضة المحتوى بيتوسّط بعرض أقصى، بدل ما يتمدد
        // على ١٣٦٦ بكسل ويبان مفكوك.
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Column(
        children: <Widget>[
          _filters(reps),
          _RepsLastVisits(
            selectedRepId: _repId,
            onSelect: (String? id) => setState(() => _repId = id),
          ),
          Expanded(
            child: visits.when(
              loading: () => const AppLoader(),
              error: (Object error, StackTrace _) => AppErrorView(
                title: 'تعذّر تحميل زيارات المناديب',
                message: '$error',
                onRetry: () => ref.invalidate(visitPointsProvider(query)),
              ),
              data: (List<VisitPoint> rows) => _body(context, rows),
            ),
          ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _filters(List<SalesRep> reps) {
    final List<SalesRep> active =
        reps.where((SalesRep r) => r.isActive).toList(growable: false);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.s12, AppSpacing.s12, AppSpacing.s12, AppSpacing.s4),
      child: Row(
        children: <Widget>[
          Expanded(
            flex: 3,
            child: DropdownButtonFormField<String?>(
              initialValue: _repId,
              isDense: true,
              // على الموبايل (٣٩٠) القائمة ضيقة جدًا، فالعنصر الطويل كان
              // بيتزحلق تحت الليبل «المندوب» ويتراكب عليه.
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'المندوب',
                border: OutlineInputBorder(),
                floatingLabelBehavior: FloatingLabelBehavior.never,
                contentPadding:
                    EdgeInsets.symmetric(horizontal: AppSpacing.s12, vertical: AppSpacing.s8),
              ),
              items: <DropdownMenuItem<String?>>[
                const DropdownMenuItem<String?>(
                    value: null, child: Text('كل المناديب')),
                for (final SalesRep rep in active)
                  DropdownMenuItem<String?>(
                      value: rep.id, child: Text(rep.fullName)),
              ],
              onChanged: (String? value) => setState(() => _repId = value),
            ),
          ),
          const SizedBox(width: AppSpacing.s8),
          Expanded(
            flex: 4,
            child: Row(
              children: <Widget>[
                for (final VisitRangePeriod p in VisitRangePeriod.values)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(
                          end: AppSpacing.s4),
                      child: _PeriodChip(
                        label: switch (p) {
                          VisitRangePeriod.today => 'اليوم',
                          VisitRangePeriod.week => 'الأسبوع',
                          VisitRangePeriod.month => 'الشهر',
                        },
                        selected: _period == p,
                        onTap: () => setState(() => _period = p),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, List<VisitPoint> rows) {
    final ThemeData theme = Theme.of(context);
    final List<VisitPoint> withLocation =
        rows.where((VisitPoint v) => v.hasLocation).toList(growable: false);
    final List<VisitPoint> withoutLocation =
        rows.where((VisitPoint v) => !v.hasLocation).toList(growable: false);

    if (rows.isEmpty) {
      return const AppEmptyView(
        title: 'مفيش زيارات في الفترة دي',
        message: 'غيّر الفترة أو المندوب. الزيارة بتظهر هنا بعد ما تتسجل من '
            'تطبيق المندوب.',
      );
    }

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(
              AppSpacing.s12, AppSpacing.s4, AppSpacing.s12, AppSpacing.s4),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              '${withLocation.length} زيارة بموقع · '
              '${withoutLocation.length} من غير موقع مسجّل',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: AppColors.label),
            ),
          ),
        ),
        Expanded(
          flex: 3,
          child: withLocation.isEmpty
              ? const AppEmptyView(
                  title: 'مفيش زيارات بإحداثيات في الفترة دي',
                  message: 'الزيارات اللي من غير موقع ظاهرة تحت بالقايمة.',
                )
              : ClipRRect(child: _map(withLocation)),
        ),
        const Divider(height: 1),
        Expanded(flex: 2, child: _noLocationList(withoutLocation)),
      ],
    );
  }

  Widget _map(List<VisitPoint> rows) {
    final List<LatLng> points = rows
        .map((VisitPoint v) => LatLng(v.latitude!, v.longitude!))
        .toList(growable: false);
    return FlutterMap(
      options: MapOptions(
        initialCenter: points.first,
        initialZoom: points.length == 1 ? 15 : 11,
        initialCameraFit: points.length == 1
            ? null
            : CameraFit.coordinates(
                coordinates: points,
                padding: const EdgeInsets.all(AppSpacing.s32),
              ),
      ),
      children: <Widget>[
        TileLayer(
          urlTemplate: CustomerLocationFields.kOsmTileUrlTemplate,
          userAgentPackageName: 'com.itqan.hesaby',
          tileProvider: NetworkTileProvider(
            cachingProvider: const DisabledMapCachingProvider(),
            silenceExceptions: true,
          ),
        ),
        MarkerLayer(
          markers: <Marker>[
            for (final VisitPoint v in rows)
              Marker(
                point: LatLng(v.latitude!, v.longitude!),
                width: AppSpacing.s32 * 4,
                height: AppSpacing.s32 * 2,
                alignment: Alignment.topCenter,
                child: _VisitPin(
                  visit: v,
                  onTap: () => _showDetails(v),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _noLocationList(List<VisitPoint> rows) {
    final ThemeData theme = Theme.of(context);
    if (rows.isEmpty) {
      return const AppEmptyView(
        title: 'كل الزيارات في الفترة دي ليها موقع',
        message: 'مفيش زيارة اتسجلت من غير إحداثيات.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.s12),
      itemCount: rows.length,
      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.s8),
      itemBuilder: (BuildContext context, int index) {
        final VisitPoint row = rows[index];
        return Container(
          padding: const EdgeInsets.all(AppSpacing.s12),
          decoration: BoxDecoration(
            border: Border.all(color: theme.colorScheme.outlineVariant),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: <Widget>[
              const Icon(Icons.location_off_outlined,
                  size: 18, color: AppColors.label),
              const SizedBox(width: AppSpacing.s8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('${row.customerName} · ${row.repName}',
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: AppSpacing.s4),
                    Text(
                      '${AppFormatters.dateTime(row.at)} — الموقع مش متسجل',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: AppColors.label),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showDetails(VisitPoint v) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext context) {
        final ThemeData theme = Theme.of(context);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
                AppSpacing.s16, AppSpacing.s4, AppSpacing.s16, AppSpacing.s16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(v.customerName,
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: AppSpacing.s8),
                _line('المندوب', v.repName),
                _line('وقت الزيارة', AppFormatters.dateTime(v.at)),
                _line('النتيجة', visitOutcomeLabel(v.outcome)),
                _line(
                  'الموقع',
                  'العرض ${v.latitude!.toStringAsFixed(5)} · '
                      'الطول ${v.longitude!.toStringAsFixed(5)}',
                ),
                const SizedBox(height: AppSpacing.s8),
                Text(
                  // الفرق بين وقت الزيارة ووقت الوصول للسيرفر — الزيارة ممكن
                  // تتسجل أوفلاين وتتزامن بعدين، والوقت المعروض هو وقت الزيارة.
                  'الوقت المعروض هو وقت تسجيل الزيارة على الجهاز. الزيارة '
                  'اللي اتسجلت أوفلاين بتوصل بعد كده، فمش شرط تكون اتبعتت '
                  'للسيرفر في نفس اللحظة.',
                  style: theme.textTheme.labelSmall
                      ?.copyWith(color: AppColors.label),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _line(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.s4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              width: AppSpacing.s32 * 2,
              child: Text(label,
                  style: const TextStyle(
                      fontSize: AppFontSize.f12, color: AppColors.label)),
            ),
            Expanded(
              child: Text(value,
                  style: const TextStyle(
                      fontSize: AppFontSize.f12, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      );
}

/// «آخر زيارة لكل مندوب» فوق الخريطة.
///
/// مفيش تتبع لحظي (قرار محمد ٢٤/١٢): المكان اللي بيظهر هنا هو مكان آخر زيارة
/// اتسجلت، مش مكان المندوب دلوقتي. الضغط على مندوب بيظبط فلتر الخريطة عليه.
/// ارتفاع شريط «آخر زيارة لكل مندوب» — كارت واحد في السطر.
const double _stripHeight = 68;

class _RepsLastVisits extends ConsumerWidget {
  const _RepsLastVisits({required this.selectedRepId, required this.onSelect});

  final String? selectedRepId;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final AsyncValue<List<RepLastVisit>> visits =
        ref.watch(repLastVisitsProvider);

    return visits.when(
      loading: () => const SizedBox(height: _stripHeight, child: Center(child: AppLoader())),
      error: (Object _, StackTrace __) => Padding(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.s12, AppSpacing.s4, AppSpacing.s12, AppSpacing.s8),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            'تعذّر تحميل آخر زيارة لكل مندوب',
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
      ),
      data: (List<RepLastVisit> rows) => RepsLastVisitsStrip(
        rows: rows,
        selectedRepId: selectedRepId,
        onSelect: onSelect,
      ),
    );
  }
}

/// الشريط نفسه — عرض خالص، عشان يتعاين ويتست من غير شبكة.
class RepsLastVisitsStrip extends StatelessWidget {
  const RepsLastVisitsStrip({
    required this.rows,
    required this.selectedRepId,
    required this.onSelect,
    super.key,
  });

  final List<RepLastVisit> rows;
  final String? selectedRepId;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    if (rows.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.s12, AppSpacing.s4, AppSpacing.s12, AppSpacing.s8),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            'مفيش مناديب ليهم زيارة بموقع',
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.s12, AppSpacing.s4, AppSpacing.s12, AppSpacing.s8),
      child: SizedBox(
        height: _stripHeight,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: rows.length,
          separatorBuilder: (BuildContext _, int __) =>
              const SizedBox(width: AppSpacing.s8),
          itemBuilder: (BuildContext context, int index) {
            final RepLastVisit row = rows[index];
            final bool selected = selectedRepId == row.repId;
            return InkWell(
              onTap: () => onSelect(selected ? null : row.repId),
              borderRadius: BorderRadius.circular(AppRadius.r12),
              child: Container(
                width: 196,
                padding: const EdgeInsets.all(AppSpacing.s8),
                decoration: BoxDecoration(
                  color: selected
                      ? theme.colorScheme.primaryContainer
                      : theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(AppRadius.r12),
                  border: Border.all(
                    color: selected
                        ? theme.colorScheme.primary
                        : theme.colorScheme.outlineVariant,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Text(
                      row.repName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: AppSpacing.s2),
                    Text(
                      '${row.customerName} · ${AppFormatters.dateTime(row.at)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: AppFontSize.f10,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _PeriodChip extends StatelessWidget {
  const _PeriodChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.s8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.tealActionSurface : AppColors.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
              color: selected ? AppColors.tealAction : AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: AppFontSize.f12,
            fontWeight: FontWeight.w700,
            color: selected ? AppColors.tealAction : AppColors.label,
          ),
        ),
      ),
    );
  }
}

class _VisitPin extends StatelessWidget {
  const _VisitPin({required this.visit, required this.onTap});

  final VisitPoint visit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(AppSpacing.s4),
            decoration: const BoxDecoration(
              color: AppColors.tealAction,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.person_pin_circle,
                size: 16, color: AppColors.surface),
          ),
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s4, vertical: 1),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppColors.border),
            ),
            child: Text(
              visit.customerName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: AppFontSize.f10, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
