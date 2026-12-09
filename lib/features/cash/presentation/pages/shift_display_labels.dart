import 'package:intl/intl.dart';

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
