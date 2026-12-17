import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../companies/domain/entities/company_member.dart';
import '../../domain/entities/cash_entities.dart';

/// Builds readable shift labels without exposing internal cashier or shift IDs.
/// Repeated names are disambiguated by opening time and a per-name sequence.
Map<String, String> buildShiftDisplayLabels({
  required List<Shift> shifts,
  required Map<String, String> memberNames,
}) {
  final Map<String, List<Shift>> shiftsByName = <String, List<Shift>>{};

  for (final Shift shift in shifts) {
    final String? knownName = _nameFor(shift, memberNames);
    final String displayName = knownName ?? 'كاشير/مندوب';
    shiftsByName.putIfAbsent(displayName, () => <Shift>[]).add(shift);
  }

  final DateFormat openingTime = DateFormat('yyyy/MM/dd HH:mm');
  final Map<String, String> labels = <String, String>{};
  for (final MapEntry<String, List<Shift>> entry in shiftsByName.entries) {
    final List<Shift> sameName = entry.value
      ..sort((Shift a, Shift b) => a.openedAt.compareTo(b.openedAt));
    for (var i = 0; i < sameName.length; i++) {
      final Shift shift = sameName[i];
      final bool needsDisambiguation = sameName.length > 1 || entry.key == 'كاشير/مندوب';
      labels[shift.id] = needsDisambiguation
          ? '${entry.key} · ${openingTime.format(shift.openedAt.toLocal())} · وردية ${i + 1}'
          : entry.key;
    }
  }
  return labels;
}

String? _nameFor(Shift shift, Map<String, String> memberNames) {
  final String? byUser = shift.userId == null ? null : memberNames[shift.userId];
  final String? byCashier = memberNames[shift.cashierId];
  for (final String? candidate in <String?>[byUser, byCashier]) {
    final String value = (candidate ?? '').trim();
    if (value.isNotEmpty) return value;
  }
  return null;
}

/// دور صاحب الوردية: «مندوب» لو اسمه على عهدة مندوب، وإلا دوره في الشركة
/// («كاشير»، «مدير»، «المالك»…). جدول الورديات مافيهوش حقل دور، فالمصدر
/// الوحيد اللي بيفرّق المندوب هو عهدة المندوبين في الخزائن.
String shiftRoleLabel({
  required String? memberName,
  required String? memberRole,
  required Set<String> repNames,
}) {
  final String name = (memberName ?? '').trim();
  if (name.isNotEmpty && repNames.contains(name)) return 'مندوب';
  final String role = (memberRole ?? '').trim();
  if (role.isEmpty) return 'كاشير';
  return MemberRole.label(role);
}

/// الفرق في الوردية: مطابق، زيادة، ولا عجز. الشكل (✓ ▲ ▼) هو اللي بيفرّق،
/// اللون تاني — عشان اللي مش بيفرّق ألوان يقرا الفرق زي أي حد.
enum ShiftDifferenceKind { match, over, short }

ShiftDifferenceKind? shiftDifferenceKindOf(double? difference) {
  if (difference == null) return null;
  if (difference.abs() < 0.005) return ShiftDifferenceKind.match;
  return difference > 0 ? ShiftDifferenceKind.over : ShiftDifferenceKind.short;
}

/// أيقونة الفرق. مش حرف يونيكود: خط Cairo مافيهوش ✓ ▲ ▼، فكانوا بيطلعوا
/// مربعات فاضية على الشاشة.
IconData shiftDifferenceIcon(ShiftDifferenceKind? kind) => switch (kind) {
      ShiftDifferenceKind.match => Icons.check_rounded,
      ShiftDifferenceKind.over => Icons.arrow_upward_rounded,
      ShiftDifferenceKind.short => Icons.arrow_downward_rounded,
      null => Icons.remove,
    };

/// وقت فتح الوردية بشكل قصير: «فتحت أمس 10:15 م» أو «فتحت 09:05 ص».
/// التاريخ الكامل مش محتاج في الكارت — بيتلخبط السطر ويلف مرتين.
String shiftOpenedLabel(Shift shift, DateTime now) {
  final DateTime opened = shift.openedAt.toLocal();
  final String time = AppFormatters.time(opened);
  return shift.isFromPreviousDay(now) ? 'فتحت أمس $time' : 'فتحت $time';
}

/// وقت قفل الوردية: «قفلت 08:52 ص».
String shiftClosedLabel(Shift shift) {
  final DateTime? closed = shift.closedAt?.toLocal();
  return closed == null ? 'لسه مقفولة' : 'قفلت ${AppFormatters.time(closed)}';
}

String shiftDifferenceLabel(ShiftDifferenceKind? kind) => switch (kind) {
      ShiftDifferenceKind.match => 'مطابق',
      ShiftDifferenceKind.over => 'زيادة',
      ShiftDifferenceKind.short => 'عجز',
      null => '—',
    };

/// لون الفرق من هوية التطبيق: مطابق أخضر، زيادة أزرق (مش مكسب ولا خسارة)،
/// عجز برتقالي زي باقي التنبيهات المالية.
Color shiftDifferenceColor(
  BuildContext context,
  ShiftDifferenceKind? kind,
) {
  final ColorScheme scheme = Theme.of(context).colorScheme;
  return switch (kind) {
    ShiftDifferenceKind.match => DeskColors.success,
    ShiftDifferenceKind.over => DeskColors.info,
    ShiftDifferenceKind.short => DeskColors.warning,
    null => scheme.onSurfaceVariant,
  };
}

Color shiftDifferenceBackground(
  BuildContext context,
  ShiftDifferenceKind? kind,
) {
  return switch (kind) {
    ShiftDifferenceKind.match => DeskColors.successBg,
    ShiftDifferenceKind.over => DeskColors.infoBg,
    ShiftDifferenceKind.short => DeskColors.warningBg,
    null => Theme.of(context).colorScheme.surfaceContainerHighest,
  };
}
