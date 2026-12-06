// test/features/reports/report_failure_mapping_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import 'package:hesabi/features/reports/data/repositories/reports_failure_mapping.dart';
import 'package:hesabi/features/reports/domain/entities/aging_reports.dart';
import 'package:hesabi/features/reports/domain/repositories/reports_repository.dart';

/// A report that fails silently shows a zero total, and a zero total looks
/// exactly like a quiet day. These tests pin the translation from database and
/// network failures to the type the screen reacts to.
void main() {
  supabase.PostgrestException dbError(String message, {String? code}) {
    return supabase.PostgrestException(message: message, code: code);
  }

  test('a missing row is not found', () {
    expect(
      classifyReportPostgrest(dbError('no rows returned', code: 'PGRST116')),
      ReportFailureType.notFound,
    );
  });

  test('a row level security rejection is unauthorized', () {
    expect(
      classifyReportPostgrest(dbError('denied', code: '42501')),
      ReportFailureType.unauthorized,
    );
  });

  test('an auth failure code is unauthorized', () {
    expect(
      classifyReportPostgrest(dbError('not authenticated', code: '28000')),
      ReportFailureType.unauthorized,
    );
  });

  test('a broken query is an invalid response, not an empty report', () {
    expect(
      classifyReportPostgrest(
        dbError('relation "sales" does not exist', code: '42P01'),
      ),
      ReportFailureType.invalidResponse,
    );
  });

  test('a permission message without a code is unauthorized', () {
    expect(
      classifyReportPostgrest(dbError('permission denied for table sales')),
      ReportFailureType.unauthorized,
    );
  });

  test('an expired token is unauthorized', () {
    expect(
      classifyReportPostgrest(dbError('JWT expired')),
      ReportFailureType.unauthorized,
    );
  });

  test('a dropped connection is a network failure', () {
    expect(
      classifyReportPostgrest(
        dbError('SocketException: connection closed before full header'),
      ),
      ReportFailureType.network,
    );
  });

  test('anything else stays unknown', () {
    expect(
      classifyReportPostgrest(dbError('something nobody expected')),
      ReportFailureType.unknown,
    );
  });

  group('aging buckets', () {
    test('split the balance into current and overdue', () {
      const AgingBuckets buckets = AgingBuckets(
        days0to30: 100.5,
        days31to60: 200,
        days61to90: 50,
        days90plus: 25.25,
      );

      expect(buckets.current, 300.5);
      expect(buckets.overdue, 75.25);
      expect(buckets.total, 375.75);
    });

    test('an empty report is all zeros', () {
      const AgingBuckets buckets = AgingBuckets.zero();
      expect(buckets.total, 0);
      expect(buckets.current, 0);
      expect(buckets.overdue, 0);
    });
  });
}
