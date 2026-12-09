// lib/features/sales/presentation/providers/customers_live_provider.dart

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/network/supabase_client_provider.dart';
import '../../../../core/utils/logger.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import 'sales_providers.dart';

/// Keeps every customer balance on screen current without a reload.
///
/// `public.customers.balance` is the single denormalised column that all money
/// movements land in — a confirmed sale, a return, a payment, a manual
/// adjustment — so one Realtime channel on that table covers every way a
/// balance can move, including from another device (a cashier at the shop
/// while the rep is on the road).
///
/// Realtime honours RLS: only rows of the selected company reach this client.
/// The callbacks are debounced, because a busy shop can move several balances
/// within the same second and one reload is enough for all of them.
final Provider<void> customersLiveProvider = Provider<void>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  final String? companyId = ref.watch(
    companyContextProvider.select(
      (CompanyContextState state) => state.currentCompany?.id,
    ),
  );

  if (client == null || companyId == null) return;

  Timer? pending;
  bool disposed = false;

  void scheduleRefresh() {
    pending?.cancel();
    pending = Timer(const Duration(milliseconds: 600), () {
      if (disposed) return;
      ref.invalidate(customersProvider);
      ref.invalidate(customerStatementProvider);
    });
  }

  final RealtimeChannel channel = client
      .channel('company-customers:$companyId')
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'customers',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'company_id',
          value: companyId,
        ),
        callback: (PostgresChangePayload payload) => scheduleRefresh(),
      )
      .subscribe();

  AppLogger.info('Customers realtime channel opened for $companyId');

  ref.onDispose(() {
    disposed = true;
    pending?.cancel();
    AppLogger.info('Customers realtime channel closed for $companyId');
    client.removeChannel(channel);
  });
});
