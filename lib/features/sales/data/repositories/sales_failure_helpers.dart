// lib/features/sales/data/repositories/sales_failure_helpers.dart

/// Text-based failure classification shared by the customer, sale and
/// return error mappers.
library;

// ============================================================================
// Shared helpers
// ============================================================================

bool looksLikeNetworkFailure(Object error) {
  final String description = error.toString().toLowerCase();
  return messageLooksLikeNetwork(description);
}

bool messageLooksLikeNetwork(String value) {
  return value.contains('socket') ||
      value.contains('network') ||
      value.contains('connection') ||
      value.contains('timeout') ||
      value.contains('timed out') ||
      value.contains('unreachable') ||
      value.contains('failed host lookup') ||
      value.contains('clientexception');
}
