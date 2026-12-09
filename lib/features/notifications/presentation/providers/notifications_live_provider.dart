// lib/features/notifications/presentation/providers/notifications_live_provider.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/network/supabase_client_provider.dart';
import '../../../../core/utils/logger.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import 'notifications_providers.dart';

/// Keeps the notification inbox and the app-bar bell current without a reload.
///
/// Opens one Realtime channel on `public.notifications` for the selected
/// company and reloads the list and the unread badge whenever a row lands.
/// Before this, the badge was a one-shot FutureProvider: a new alert only
/// showed up after the user opened the inbox and came back.
///
/// Realtime honours RLS, so a personal notification addressed to another
/// member of the company never reaches this client. Watch it once from the
/// shell so it stays alive for the whole session, and let the provider
/// re-subscribe when the company changes.
final Provider<void> notificationsLiveProvider = Provider<void>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  final String? companyId = ref.watch(
    companyContextProvider.select(
      (CompanyContextState state) => state.currentCompany?.id,
    ),
  );

  if (client == null || companyId == null) return;

  final RealtimeChannel channel = client
      .channel('company-notifications:$companyId')
      .onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'notifications',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'company_id',
          value: companyId,
        ),
        callback: (PostgresChangePayload payload) {
          ref.invalidate(notificationsProvider);
          ref.invalidate(unreadNotificationsCountProvider);
        },
      )
      .subscribe();

  AppLogger.info('Notifications realtime channel opened for $companyId');

  ref.onDispose(() {
    AppLogger.info('Notifications realtime channel closed for $companyId');
    client.removeChannel(channel);
  });
});
