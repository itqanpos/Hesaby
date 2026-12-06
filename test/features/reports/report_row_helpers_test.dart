// test/features/reports/report_row_helpers_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/reports/data/repositories/reports_row_helpers.dart';

/// Reports read columns straight out of PostgREST maps, where a numeric can
/// arrive as a string, an int or a double. These helpers are the only thing
/// between that and a report that silently shows zero.
void main() {
  group('reportAsDouble', () {
    test('accepts the shapes PostgREST returns', () {
      expect(reportAsDouble(12.5), 12.5);
      expect(reportAsDouble(12), 12.0);
      expect(reportAsDouble('12.5'), 12.5);
      expect(reportAsDouble('0'), 0.0);
    });

    test('falls back to zero for missing or unreadable values', () {
      expect(reportAsDouble(null), 0);
      expect(reportAsDouble(''), 0);
      expect(reportAsDouble('not a number'), 0);
      expect(reportAsDouble(<String, dynamic>{}), 0);
    });
  });

  group('reportAsString', () {
    test('keeps strings and stringifies other values', () {
      expect(reportAsString('abc'), 'abc');
      expect(reportAsString(5), '5');
    });

    test('a null becomes an empty string', () {
      expect(reportAsString(null), '');
    });
  });

  group('reportAsNullableString', () {
    test('a blank value is the same as no value', () {
      expect(reportAsNullableString(null), isNull);
      expect(reportAsNullableString(''), isNull);
      expect(reportAsNullableString('   '), isNull);
    });

    test('a real value is trimmed', () {
      expect(reportAsNullableString('  RET-1  '), 'RET-1');
      expect(reportAsNullableString(7), '7');
    });
  });

  group('reportAsDate', () {
    test('a DateTime comes back in UTC', () {
      final DateTime local = DateTime(2026, 2, 3, 12);
      expect(reportAsDate(local), local.toUtc());
    });

    test('an ISO string is parsed', () {
      expect(
        reportAsDate('2026-02-03T10:30:00Z'),
        DateTime.utc(2026, 2, 3, 10, 30),
      );
    });

    test('an unreadable value falls back to now instead of throwing', () {
      final DateTime before = DateTime.now().toUtc();
      final DateTime parsed = reportAsDate('not a date');

      expect(parsed.isUtc, isTrue);
      expect(parsed.isBefore(before), isFalse);
    });
  });

  group('reportShortCashierId', () {
    test('a short id is shown as is', () {
      expect(reportShortCashierId('abc123'), 'abc123');
      expect(reportShortCashierId('ab'), 'ab');
    });

    test('a long id keeps its last six characters', () {
      expect(reportShortCashierId('1234567890abcdef'), 'كاشير abcdef');
    });
  });
}
