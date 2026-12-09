import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/presentation/pages/shift_display_labels.dart';

Shift _shift({
  required String id,
  required String cashierId,
  String? userId,
  required DateTime openedAt,
}) => Shift(
      id: id,
      companyId: 'company',
      cashierId: cashierId,
      userId: userId,
      openedAt: openedAt,
      openingBalance: 0,
      status: 'closed',
    );

void main() {
  group('buildShiftDisplayLabels', () {
    test('uses the member full name for user or cashier IDs', () {
      final Map<String, String> labels = buildShiftDisplayLabels(
        shifts: <Shift>[
          _shift(
            id: 'shift-1',
            cashierId: 'member-1',
            userId: 'user-1',
            openedAt: DateTime.utc(2026, 12, 9, 7),
          ),
        ],
        memberNames: <String, String>{'user-1': 'أحمد علي'},
      );

      expect(labels['shift-1'], 'أحمد علي');
    });

    test('disambiguates repeated names with local opening time and sequence', () {
      final Map<String, String> labels = buildShiftDisplayLabels(
        shifts: <Shift>[
          _shift(
            id: 'later',
            cashierId: 'member-1',
            openedAt: DateTime.utc(2026, 12, 9, 9),
          ),
          _shift(
            id: 'earlier',
            cashierId: 'member-1',
            openedAt: DateTime.utc(2026, 12, 9, 7),
          ),
        ],
        memberNames: <String, String>{'member-1': 'أحمد علي'},
      );

      expect(labels['earlier'], contains('أحمد علي'));
      expect(labels['later'], contains('أحمد علي'));
      expect(labels['earlier'], contains('وردية 1'));
      expect(labels['later'], contains('وردية 2'));
      expect(labels['earlier'], isNot(labels['later']));
    });

    test('uses a non-ID fallback and distinguishes unnamed shifts', () {
      final Map<String, String> labels = buildShiftDisplayLabels(
        shifts: <Shift>[
          _shift(
            id: 'shift-1',
            cashierId: 'member-1',
            openedAt: DateTime.utc(2026, 12, 9, 7),
          ),
          _shift(
            id: 'shift-2',
            cashierId: 'member-2',
            openedAt: DateTime.utc(2026, 12, 9, 8),
          ),
        ],
        memberNames: const <String, String>{},
      );

      expect(labels.values.every((String label) => label.startsWith('كاشير/مندوب')), isTrue);
      expect(labels['shift-1'], isNot(labels['shift-2']));
    });
  });
}
