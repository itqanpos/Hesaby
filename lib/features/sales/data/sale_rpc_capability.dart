// lib/features/sales/data/sale_rpc_capability.dart

/// Whether a failure means the database is missing the sale RPC that takes the
/// payment legs with the invoice.
///
/// The app ships before the SQL runs: between a release and the moment the
/// migration is applied, `create_sale_draft` still has its old ten arguments
/// and `update_sale_draft` does not exist. The caller answers this by falling
/// back to writing the legs as their own request, which is how the app worked
/// before.
bool isMissingRpcCapability({String? code, String? message}) {
  // PGRST202: no function with these parameters in the schema cache.
  // PGRST203: more than one candidate, which the old overload produces.
  if (code == 'PGRST202' || code == 'PGRST203') return true;

  final String text = (message ?? '').toLowerCase();
  if (text.isEmpty) return false;
  if (text.contains('could not find the function')) return true;
  if (text.contains('no function matches')) return true;

  // PostgreSQL's own wording for a function that is not there (42883).
  return text.contains('function') && text.contains('does not exist');
}
