// lib/features/dashboard/presentation/widgets/dashboard_widgets.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../companies/domain/entities/branch.dart';
import '../../../companies/domain/entities/company_member.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/domain/entities/member_permission.dart';
import '../../../companies/presentation/providers/members_providers.dart';
import '../../../../shared/permissions/route_access.dart';
import '../../../notifications/presentation/widgets/notifications_bell.dart';
import '../../domain/entities/dashboard_models.dart';
import '../providers/dashboard_providers.dart';

/// ألوان وحدود الشاشة — مطابقة لمتغيّرات التصميم.
abstract final class DashColors {
  static const Color border = Color(0xFFE2E8E7);
  static const Color lineSoft = Color(0xFFEEF2F1);
  static const Color muted = Color(0xFF5F716E);
  static const Color mutedSoft = Color(0xFF8A9A97);
  static const Color text = Color(0xFF12211F);
  static const Color softBackground = Color(0xFFF5F7F7);
  static const Color brandSoft = Color(0xFFE8F3F1);
  static const Color greenSoft = Color(0xFFE9F4EA);
  static const Color amberSoft = Color(0xFFFFF4E5);
  static const Color redSoft = Color(0xFFFBEAEA);
  static const Color purple = Color(0xFF6D5BD0);
  static const Color instapay = Color(0xFFED6C02);
}

/// نص مبلغ بدون رمز العملة.
String dashMoney(double value) => AppFormatters.money(value);

/// كارت أبيض بحد رفيع — الوحدة الأساسية في الشاشة.
class DashCard extends StatelessWidget {
  const DashCard(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(10)});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.onBrand,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: DashColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: padding, child: child),
    );
  }
}

/// ترويسة كارت: عنوان + اختياري عنصر على الشمال.
class DashCardHeader extends StatelessWidget {
  const DashCardHeader(
      {super.key, required this.title, this.sub, this.trailing});

  final String title;
  final String? sub;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 33,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: DashColors.lineSoft)),
      ),
      child: Row(
        children: <Widget>[
          Text(
            title,
            style: const TextStyle(
              fontSize: AppFontSize.f12_5,
              fontWeight: FontWeight.w700,
              color: DashColors.text,
            ),
          ),
          if (sub != null) ...<Widget>[
            const SizedBox(width: AppSpacing.s6),
            Text(sub!,
                style:
                    const TextStyle(fontSize: AppFontSize.f10, color: DashColors.mutedSoft)),
          ],
          const Spacer(),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// شريحة صغيرة للفرق (أخضر/أحمر/رمادي).
class DashDelta extends StatelessWidget {
  const DashDelta({super.key, required this.text, required this.tone});

  final String text;
  final String tone; // up | down | flat

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg) = switch (tone) {
      'up' => (DashColors.greenSoft, AppColors.success),
      'down' => (DashColors.redSoft, AppColors.danger),
      _ => (const Color(0xFFF0F3F2), DashColors.muted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(5)),
      child: Text(
        text,
        style: TextStyle(
          fontSize: AppFontSize.f10,
          fontWeight: FontWeight.w700,
          color: fg,
          fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// بادج حالة الفاتورة.
class DashPill extends StatelessWidget {
  const DashPill({super.key, required this.text, required this.tone});

  final String text;
  final String tone; // ok | warn | bad | info | flat

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg) = switch (tone) {
      'ok' => (DashColors.greenSoft, AppColors.success),
      'warn' => (DashColors.amberSoft, const Color(0xFFB35C00)),
      'bad' => (DashColors.redSoft, AppColors.dangerRich),
      'info' => (DashColors.brandSoft, AppColors.tealInk),
      _ => (const Color(0xFFF0F3F2), DashColors.muted),
    };
    return Container(
      height: 18,
      padding: const EdgeInsets.symmetric(horizontal: 7),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
          ),
          const SizedBox(width: AppSpacing.s4),
          Text(
            text,
            style:
                TextStyle(fontSize: AppFontSize.f10, fontWeight: FontWeight.w700, color: fg),
          ),
        ],
      ),
    );
  }
}

/// سباركلاين صغير جوه كارت المؤشر.
class DashSparkline extends StatelessWidget {
  const DashSparkline(
      {super.key, required this.values, this.color = AppColors.brandPrimary});

  final List<double> values;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 54,
      height: 20,
      child: CustomPaint(painter: _SparkPainter(values: values, color: color)),
    );
  }
}

class _SparkPainter extends CustomPainter {
  const _SparkPainter({required this.values, required this.color});

  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    double min = values.first;
    double max = values.first;
    for (final double v in values) {
      if (v < min) min = v;
      if (v > max) max = v;
    }
    final double span = (max - min) == 0 ? 1 : (max - min);
    final Path path = Path();
    for (int i = 0; i < values.length; i++) {
      final double x = size.width * (i / (values.length - 1));
      final double y =
          size.height - ((values[i] - min) / span) * (size.height - 3) - 1.5;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _SparkPainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.color != color;
}

/// مؤشر واحد في شريط المؤشرات.
class DashKpiTile extends StatelessWidget {
  const DashKpiTile({
    super.key,
    required this.label,
    required this.value,
    required this.unit,
    required this.delta,
    required this.deltaTone,
    required this.vs,
    this.spark,
  });

  final String label;
  final String value;
  final String unit;
  final String delta;
  final String deltaTone;
  final String vs;
  final List<double>? spark;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(11, 7, 11, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: const Color(0xFFD3E8E4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      const TextStyle(fontSize: AppFontSize.f10_5, color: DashColors.muted),
                ),
              ),
              if (spark != null) DashSparkline(values: spark!),
            ],
          ),
          const SizedBox(height: 1),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: <Widget>[
              Flexible(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: AppFontSize.f19,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    color: DashColors.text,
                    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.s3),
              Text(
                unit,
                style: const TextStyle(
                    fontSize: AppFontSize.f10,
                    fontWeight: FontWeight.w600,
                    color: DashColors.mutedSoft),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s2),
          Row(
            children: <Widget>[
              DashDelta(text: delta, tone: deltaTone),
              const SizedBox(width: AppSpacing.s6),
              Expanded(
                child: Text(
                  vs,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: AppFontSize.f10, color: DashColors.mutedSoft),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// الشريط العلوي: العنوان والفرع والكاشير وآخر تحديث والأزرار.
class DashboardTopBar extends ConsumerWidget {
  const DashboardTopBar({
    super.key,
    required this.snapshot,
    required this.onExport,
    required this.onRefresh,
    this.exporting = false,
  });

  final DashboardSnapshot snapshot;
  final Future<void> Function() onExport;
  final Future<void> Function() onRefresh;
  final bool exporting;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DashboardFilter filter = ref.watch(dashboardFilterProvider);
    final List<Branch> branches = ref.watch(companyContextProvider).branches;
    final List<CompanyMember> members =
        ref.watch(membersProvider).valueOrNull ?? const <CompanyMember>[];

    // أزرار الشريط العلوي بتخضع لنفس الصلاحيات: إعدادات الشركة للشاشة
    // نفسها، وتصدير PDF لصلاحية تصدير التقارير.
    final CompanyMember? member = ref.watch(currentMemberProvider).valueOrNull;
    final bool canOpenSettings =
        ref.watch(canOpenPathProvider(AppRouter.settingsPath));
    final bool canExport = member == null ||
        member.isOwner ||
        member.hasPermission(MemberPermission.reportsExport);

    String branchLabel = 'كل الفروع';
    for (final Branch b in branches) {
      if (b.id == filter.branchId) {
        branchLabel = b.name;
        break;
      }
    }
    String cashierLabel = 'الكل';
    for (final CompanyMember m in members) {
      if (m.userId == filter.cashierUserId) {
        cashierLabel = m.displayName ?? m.email ?? 'مستخدم';
        break;
      }
    }

    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: AppColors.onBrand,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: DashColors.border),
      ),
      child: Row(
        children: <Widget>[
          const Text(
            'لوحة التحكم',
            style: TextStyle(
                fontSize: AppFontSize.f14_5,
                fontWeight: FontWeight.w800,
                color: DashColors.text),
          ),
          const SizedBox(width: AppSpacing.s10),
          Container(width: 1, height: 22, color: DashColors.border),
          const SizedBox(width: AppSpacing.s10),
          _TopBarChip(
            icon: Icons.storefront_outlined,
            label: 'الفرع',
            value: branchLabel,
            onTap: (BuildContext context) =>
                _pickBranch(context, ref, branches, filter),
          ),
          const SizedBox(width: AppSpacing.s8),
          _TopBarChip(
            icon: Icons.person_outline,
            label: 'الكاشير',
            value: cashierLabel,
            onTap: (BuildContext context) =>
                _pickCashier(context, ref, members, filter),
          ),
          const Spacer(),
          Text(
            snapshot.updatedAt == null
                ? ''
                : 'آخر تحديث ${AppFormatters.time(snapshot.updatedAt!)}',
            style: const TextStyle(fontSize: AppFontSize.f11, color: DashColors.mutedSoft),
          ),
          const SizedBox(width: AppSpacing.s8),
          const NotificationsBell(),
          if (canOpenSettings)
            IconButton(
              tooltip: 'الإعدادات',
              iconSize: 17,
              visualDensity: VisualDensity.compact,
              icon:
                  const Icon(Icons.settings_outlined, color: Color(0xFF41534F)),
              onPressed: () => context.goNamed(AppRouter.settingsName),
            ),
          IconButton(
            tooltip: 'تحديث',
            iconSize: 17,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.refresh, color: Color(0xFF41534F)),
            onPressed: () => onRefresh(),
          ),
          const SizedBox(width: AppSpacing.s4),
          if (canExport)
            OutlinedButton.icon(
              onPressed: exporting ? null : () => onExport(),
              icon: exporting
                  ? const SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.ios_share, size: 14),
              label: const Text('تصدير'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.inkDeep,
                side: const BorderSide(color: DashColors.border),
                minimumSize: const Size(0, 29),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                textStyle:
                    const TextStyle(fontSize: AppFontSize.f11_5, fontWeight: FontWeight.w600),
              ),
            ),
          const SizedBox(width: AppSpacing.s6),
          if (ref.watch(canOpenPathProvider(AppRouter.posPath)))
            FilledButton.icon(
              onPressed: () => context.goNamed(AppRouter.posName),
              icon: const Icon(Icons.point_of_sale, size: 14),
              label: const Text('نقطة البيع'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.brandPrimary,
                minimumSize: const Size(0, 29),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                textStyle:
                    const TextStyle(fontSize: AppFontSize.f11_5, fontWeight: FontWeight.w600),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _pickBranch(
    BuildContext context,
    WidgetRef ref,
    List<Branch> branches,
    DashboardFilter filter,
  ) async {
    final String? picked = await showMenu<String?>(
      context: context,
      position: RelativeRect.fromLTRB(40, 90, 40, 0),
      items: <PopupMenuEntry<String?>>[
        const PopupMenuItem<String?>(value: null, child: Text('كل الفروع')),
        for (final Branch b in branches)
          PopupMenuItem<String?>(value: b.id, child: Text(b.name)),
      ],
    );
    // «كل الفروع» فلتر تجميع للوحة بس: مش بيمسح فرع الشغل المختار، عشان
    // شاشات المخزون/المشتريات/البيع تفضل شغالة على الفرع اللي اتختار.
    if (picked == null) {
      if (filter.branchId != null) {
        ref.read(dashboardFilterProvider.notifier).setBranch(null);
      }
      return;
    }

    // اختيار فرع من هنا هو اختيار الفرع للتطبيق كله: بيتحفظ في السياق العام
    // (ومن هنا بيوصل لكل الشاشات ويفضل بعد التنقل والريفريش).
    Branch? branch;
    for (final Branch b in branches) {
      if (b.id == picked) {
        branch = b;
        break;
      }
    }
    if (branch == null) return;

    if (ref.read(companyContextProvider).currentBranch?.id != branch.id) {
      await ref.read(companyContextProvider.notifier).selectBranch(branch);
    }
    if (filter.branchId != branch.id) {
      ref.read(dashboardFilterProvider.notifier).setBranch(branch.id);
    }
  }

  Future<void> _pickCashier(
    BuildContext context,
    WidgetRef ref,
    List<CompanyMember> members,
    DashboardFilter filter,
  ) async {
    final String? picked = await showMenu<String?>(
      context: context,
      position: RelativeRect.fromLTRB(40, 90, 40, 0),
      items: <PopupMenuEntry<String?>>[
        const PopupMenuItem<String?>(value: null, child: Text('كل الكاشيرين')),
        for (final CompanyMember m in members)
          if (m.isActive)
            PopupMenuItem<String?>(
              value: m.userId,
              child: Text(m.displayName ?? m.email ?? 'مستخدم'),
            ),
      ],
    );
    if (picked == filter.cashierUserId) return;
    ref.read(dashboardFilterProvider.notifier).setCashier(picked);
  }
}

class _TopBarChip extends StatelessWidget {
  const _TopBarChip({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final void Function(BuildContext) onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onTap(context),
      borderRadius: BorderRadius.circular(7),
      child: Container(
        height: 27,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: DashColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 14, color: AppColors.inkDeep),
            const SizedBox(width: AppSpacing.s6),
            Text(label,
                style:
                    const TextStyle(fontSize: AppFontSize.f10, color: DashColors.mutedSoft)),
            const SizedBox(width: AppSpacing.s4),
            Text(
              value,
              style: const TextStyle(
                  fontSize: AppFontSize.f11_5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.inkDeep),
            ),
            const SizedBox(width: AppSpacing.s4),
            const Icon(Icons.expand_more,
                size: 13, color: DashColors.mutedSoft),
          ],
        ),
      ),
    );
  }
}

/// شريط الفترة: اليوم/أمس/الأسبوع/الشهر + التاريخ + تنبيه المخزون.
class DashboardPeriodBar extends ConsumerWidget {
  const DashboardPeriodBar({super.key, required this.snapshot});

  final DashboardSnapshot snapshot;

  static const List<(DashboardPeriodType, String)> _periods =
      <(DashboardPeriodType, String)>[
    (DashboardPeriodType.today, 'اليوم'),
    (DashboardPeriodType.yesterday, 'أمس'),
    (DashboardPeriodType.thisWeek, 'هذا الأسبوع'),
    (DashboardPeriodType.thisMonth, 'هذا الشهر'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DashboardFilter filter = ref.watch(dashboardFilterProvider);
    return SizedBox(
      height: 32,
      child: Row(
        children: <Widget>[
          const Text('الفترة',
              style: TextStyle(fontSize: AppFontSize.f11, color: DashColors.mutedSoft)),
          const SizedBox(width: AppSpacing.s8),
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: AppColors.onBrand,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: DashColors.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (final (DashboardPeriodType type, String label) in _periods)
                  _PeriodChip(
                    label: label,
                    selected: filter.period.type == type,
                    onTap: () => ref
                        .read(dashboardFilterProvider.notifier)
                        .setPeriod(type),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.s10),
          Text(
            _dateLabel(snapshot.period),
            style: const TextStyle(fontSize: AppFontSize.f11, color: DashColors.mutedSoft),
          ),
          const Spacer(),
          if (snapshot.lowStockKnown && snapshot.lowStockCount > 0)
            Row(
              children: <Widget>[
                const Icon(Icons.warning_amber_rounded,
                    size: 13, color: Color(0xFFB35C00)),
                const SizedBox(width: 5),
                Text(
                  '${snapshot.lowStockCount} صنف تحت الحد الأدنى',
                  style: const TextStyle(
                      fontSize: AppFontSize.f11, color: DashColors.mutedSoft),
                ),
              ],
            ),
        ],
      ),
    );
  }

  String _dateLabel(DashboardPeriod period) {
    const List<String> months = <String>[
      'يناير',
      'فبراير',
      'مارس',
      'أبريل',
      'مايو',
      'يونيو',
      'يوليو',
      'أغسطس',
      'سبتمبر',
      'أكتوبر',
      'نوفمبر',
      'ديسمبر',
    ];
    final DateTime now = DateTime.now();
    return '${now.day} ${months[now.month - 1]} ${now.year}';
  }
}

class _PeriodChip extends StatelessWidget {
  const _PeriodChip(
      {required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        height: 23,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.brandPrimary : AppColors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: AppFontSize.f11_5,
            fontWeight: FontWeight.w600,
            color: selected ? AppColors.onBrand : DashColors.muted,
          ),
        ),
      ),
    );
  }
}

/// كارت ملخص الوردية.
class DashShiftCard extends StatelessWidget {
  const DashShiftCard({super.key, required this.drawer, required this.compact});

  final DrawerSummary? drawer;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final DrawerSummary? d = drawer;
    if (d == null) {
      return const DashCard(
        padding: EdgeInsets.zero,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            DashCardHeader(title: 'ملخص الوردية'),
            Flexible(
              child: Align(
                alignment: AlignmentDirectional.topCenter,
                child: Padding(
                  padding: const EdgeInsets.only(top: 18),
                  child: Text(
                    'مفيش وردية مفتوحة دلوقتي',
                    style: TextStyle(fontSize: AppFontSize.f11_5, color: DashColors.muted),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return DashCard(
      padding: EdgeInsets.zero,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DashCardHeader(
            title: 'ملخص الوردية',
            trailing: DashPill(
              text: d.isOpen ? 'مفتوحة' : 'مقفولة',
              tone: d.isOpen ? 'ok' : 'flat',
            ),
          ),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _ShiftRow(label: 'بدأت', value: AppFormatters.time(d.openedAt)),
                _ShiftRow(label: 'الكاشير', value: d.cashierName),
                _ShiftRow(
                    label: 'نقدية افتتاحية',
                    value: dashMoney(d.openingBalance)),
                _ShiftRow(label: 'مبيعات نقدية', value: dashMoney(d.cashIn)),
                _ShiftRow(
                  // الرقم ده **كل** النقدية الخارجة من الوردية (دفعات موردين،
                  // مصروفات، عهد، مرتجعات)، مش المرتجعات بس. الاسم القديم
                  // «مرتجعات نقدية» كان بيسمّي دفعة مورد 400 مرتجع
                  // (طارق، ٢٥ ديسمبر).
                  label: 'نقدية خارجة',
                  value: '-${dashMoney(d.cashOut)}',
                  color: AppColors.dangerRich,
                ),
                _ShiftRow(
                  label: 'المتوقع في الدرج',
                  value: dashMoney(d.expected),
                  highlight: true,
                ),
                if (!compact)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: _Tile(
                            value: '${d.invoiceCount}',
                            label: 'فواتير الوردية',
                          ),
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: _Tile(
                            value: dashMoney(d.averageInvoice),
                            label: 'متوسط الفاتورة',
                          ),
                        ),
                      ],
                    ),
                  ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: DashColors.lineSoft)),
                  ),
                  child: Row(
                    children: <Widget>[
                      _MiniButton(
                        label: 'تقرير الخزنة',
                        onTap: () => context.go(AppRouter.cashRegisterPath),
                      ),
                      const SizedBox(width: AppSpacing.s6),
                      _MiniButton(
                        label: 'شاشة الخزنة',
                        onTap: () => context.go(AppRouter.cashRegisterPath),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ShiftRow extends StatelessWidget {
  const _ShiftRow({
    required this.label,
    required this.value,
    this.color,
    this.highlight = false,
  });

  final String label;
  final String value;
  final Color? color;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: highlight ? DashColors.brandSoft : null,
          border: const Border(bottom: BorderSide(color: DashColors.lineSoft)),
        ),
        child: Row(
          children: <Widget>[
            Text(
              label,
              style: TextStyle(
                fontSize: AppFontSize.f11_5,
                color: highlight ? AppColors.tealInk : DashColors.muted,
                fontWeight: highlight ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
            const Spacer(),
            Text(
              value,
              style: TextStyle(
                fontSize: highlight ? 13 : 11.5,
                fontWeight: FontWeight.w700,
                color: color ??
                    (highlight ? AppColors.tealInk : DashColors.text),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFFBFCFC),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: DashColors.lineSoft),
      ),
      child: Column(
        children: <Widget>[
          Text(
            value,
            style: const TextStyle(
                fontSize: AppFontSize.f13_5,
                fontWeight: FontWeight.w800,
                color: DashColors.text),
          ),
          Text(label,
              style:
                  const TextStyle(fontSize: AppFontSize.f9_5, color: DashColors.mutedSoft)),
        ],
      ),
    );
  }
}

class _MiniButton extends StatelessWidget {
  const _MiniButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          height: 23,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: DashColors.border),
          ),
          child: Text(
            label,
            style: const TextStyle(
                fontSize: AppFontSize.f10_5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF3A4B48)),
          ),
        ),
      ),
    );
  }
}

/// كارت «أفضل 5 أصناف».
class DashTopProducts extends StatelessWidget {
  const DashTopProducts(
      {super.key, required this.products, required this.totalRevenue});

  final List<TopProductRow> products;
  final double totalRevenue;

  @override
  Widget build(BuildContext context) {
    if (products.isEmpty) {
      return const DashCard(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            DashCardHeader(title: 'أفضل 5 أصناف', sub: 'بالإيراد'),
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.topCenter,
                child: Padding(
                  padding: const EdgeInsets.only(top: 18),
                  child: Text(
                    'مفيش أصناف مبيعة في الفترة',
                    style: TextStyle(fontSize: AppFontSize.f11_5, color: DashColors.muted),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }
    final double top = products.first.revenue;
    return DashCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const DashCardHeader(title: 'أفضل 5 أصناف', sub: 'بالإيراد'),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.start,
                children: <Widget>[
                  for (final TopProductRow p in products)
                    SizedBox(
                      height: 46,
                      child: _ProductBar(
                        row: p,
                        ratio: top <= 0 ? 0 : p.revenue / top,
                        share: totalRevenue <= 0 ? 0 : p.revenue / totalRevenue,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductBar extends StatelessWidget {
  const _ProductBar(
      {required this.row, required this.ratio, required this.share});

  final TopProductRow row;
  final double ratio;
  final double share;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  row.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      const TextStyle(fontSize: AppFontSize.f11, color: Color(0xFF2A3A37)),
                ),
              ),
              Text(
                AppFormatters.moneyPlain(row.revenue),
                style: const TextStyle(
                  fontSize: AppFontSize.f11,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1B2B28),
                ),
              ),
              const SizedBox(width: AppSpacing.s6),
              Text(
                '${AppFormatters.integer(row.quantity.round())} · ${(share * 100).round()}%',
                style:
                    const TextStyle(fontSize: AppFontSize.f9_5, color: DashColors.mutedSoft),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s3),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: ratio.isFinite ? ratio.clamp(0.0, 1.0) : 0,
              minHeight: 6,
              backgroundColor: DashColors.lineSoft,
              valueColor:
                  const AlwaysStoppedAnimation<Color>(AppColors.brandPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

/// كارت «مخزون منخفض».
class DashLowStockList extends StatelessWidget {
  const DashLowStockList({
    super.key,
    required this.items,
    required this.total,
    this.known = true,
  });

  final List<LowStockRow> items;
  final int total;

  /// `false` = التقرير لسه بيحمّل أو فشل. ساعتها مفيش «كل الأصناف فوق الحد».
  final bool known;

  @override
  Widget build(BuildContext context) {
    if (!known) {
      return const DashCard(
        padding: EdgeInsets.zero,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            DashCardHeader(title: 'مخزون منخفض'),
            Flexible(
              child: Align(
                alignment: AlignmentDirectional.topCenter,
                child: Padding(
                  padding: EdgeInsets.only(top: 18),
                  child: Text(
                    'مش متاح دلوقتي',
                    style: TextStyle(fontSize: AppFontSize.f11_5, color: DashColors.muted),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }
    if (items.isEmpty) {
      return const DashCard(
        padding: EdgeInsets.zero,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            DashCardHeader(title: 'مخزون منخفض'),
            Flexible(
              child: Align(
                alignment: AlignmentDirectional.topCenter,
                child: Padding(
                  padding: const EdgeInsets.only(top: 18),
                  child: Text(
                    'كل الأصناف فوق الحد الأدنى',
                    style: TextStyle(fontSize: AppFontSize.f11_5, color: DashColors.muted),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }
    return DashCard(
      padding: EdgeInsets.zero,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DashCardHeader(
            title: 'مخزون منخفض',
            trailing: Text(
              '$total صنف',
              style:
                  const TextStyle(fontSize: AppFontSize.f10_5, color: DashColors.mutedSoft),
            ),
          ),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: items.length > 6 ? 6 : items.length,
              itemBuilder: (BuildContext context, int i) =>
                  _LowStockRowView(row: items[i]),
            ),
          ),
        ],
      ),
    );
  }
}

class _LowStockRowView extends StatelessWidget {
  const _LowStockRowView({required this.row});

  final LowStockRow row;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  row.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      const TextStyle(fontSize: AppFontSize.f11_5, color: DashColors.text),
                ),
              ),
              Text(
                '${AppFormatters.integer(row.quantity.round())} / ${AppFormatters.integer(row.minStock.round())}',
                style: const TextStyle(fontSize: AppFontSize.f10_5, color: DashColors.muted),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s3),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: row.ratio.clamp(0.0, 1.0),
              minHeight: 3,
              backgroundColor: DashColors.lineSoft,
              valueColor:
                  const AlwaysStoppedAnimation<Color>(AppColors.warning),
            ),
          ),
        ],
      ),
    );
  }
}
