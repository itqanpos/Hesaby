// lib/core/network/supabase_client_provider.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The one place the app reaches for the Supabase client.
///
/// Presentation code used to call `Supabase.instance.client` itself, which
/// hid the dependency inside widgets and made the client impossible to
/// replace in tests. Repositories take their client from here instead, so a
/// test or a future multi-tenant switch can override a single provider.
///
/// Returns `null` while Supabase is not configured, which is the state the
/// app boots in before `Supabase.initialize` runs.
final Provider<SupabaseClient?> supabaseClientProvider =
    Provider<SupabaseClient?>((ref) {
  try {
    return Supabase.instance.client;
  } on Object {
    return null;
  }
});

/// The active client, or a [StateError] when Supabase is not configured.
///
/// Call it as `requireSupabaseClient(ref.read(supabaseClientProvider))` so it
/// works from both a provider body and a widget.
SupabaseClient requireSupabaseClient(SupabaseClient? client) {
  if (client == null) {
    throw StateError('Supabase client is not initialised.');
  }
  return client;
}
