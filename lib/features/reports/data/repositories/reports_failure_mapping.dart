// lib/features/reports/data/repositories/reports_failure_mapping.dart

import 'package:supabase_flutter/supabase_flutter.dart' as supabase;
import '../../../../core/utils/logger.dart';
import '../../domain/repositories/reports_repository.dart';

// ============================================================================
// Error mapping
// ============================================================================

ReportException mapReportPostgrest(
  supabase.PostgrestException error,
  StackTrace stackTrace, {
  required String operation,
}) {
  final ReportFailureType type = classifyReportPostgrest(error);
  AppLogger.warning(
    'Report PostgREST error during "$operation" mapped to ${type.name} '
    '(code: ${error.code ?? 'n/a'}).',
  );
  return ReportException(
    type: type,
    cause: error,
    stackTrace: stackTrace,
  );
}

ReportException mapReportAuth(
  supabase.AuthException error,
  StackTrace stackTrace, {
  required String operation,
}) {
  AppLogger.warning(
    'Report auth error during "$operation" mapped to unauthorized.',
  );
  return ReportException(
    type: ReportFailureType.unauthorized,
    cause: error,
    stackTrace: stackTrace,
  );
}

ReportException mapReportUnknown(
  Object error,
  StackTrace stackTrace, {
  required String operation,
}) {
  final ReportFailureType type = looksLikeNetworkError(error)
      ? ReportFailureType.network
      : ReportFailureType.unknown;
  AppLogger.error(
    'Unhandled report error during "$operation" '
    '(runtimeType: ${error.runtimeType}, mapped: ${type.name}).',
    error,
    stackTrace,
  );
  return ReportException(
    type: type,
    cause: error,
    stackTrace: stackTrace,
  );
}

ReportFailureType classifyReportPostgrest(supabase.PostgrestException error) {
  final String code = (error.code ?? '').toUpperCase();
  final String message = error.message.toLowerCase();

  if (code == 'PGRST116') {
    return ReportFailureType.notFound;
  }
  if (code.startsWith('42501') || code.startsWith('28')) {
    return ReportFailureType.unauthorized;
  }
  if (code.startsWith('42')) {
    return ReportFailureType.invalidResponse;
  }
  if (message.contains('permission denied') ||
      message.contains('row level security') ||
      message.contains('jwt')) {
    return ReportFailureType.unauthorized;
  }
  if (looksLikeNetworkError(message)) {
    return ReportFailureType.network;
  }
  return ReportFailureType.unknown;
}

bool looksLikeNetworkError(Object error) {
  final String s = error.toString().toLowerCase();
  return s.contains('socket') ||
      s.contains('network') ||
      s.contains('connection') ||
      s.contains('timeout') ||
      s.contains('timed out') ||
      s.contains('unreachable') ||
      s.contains('failed host lookup') ||
      s.contains('clientexception');
}
