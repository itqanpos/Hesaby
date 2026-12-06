// lib/features/support/presentation/providers/company_ticket_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/network/supabase_client_provider.dart';
import '../../../../core/utils/logger.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../data/datasources/company_ticket_remote_datasource.dart';
import '../../data/repositories/company_ticket_repository_impl.dart';
import '../../domain/entities/company_ticket.dart';
import '../../domain/repositories/company_ticket_repository.dart';

/// The application's support-ticket repository.
final Provider<CompanyTicketRepository> companyTicketRepositoryProvider =
    Provider<CompanyTicketRepository>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  return CompanyTicketRepositoryImpl(CompanyTicketRemoteDataSource(client));
});

/// The current company's support tickets, newest first.
///
/// A failure is logged and re-thrown so the page keeps showing its error
/// state, exactly as it did when the query lived in the page.
final FutureProvider<List<CompanyTicket>> companyTicketsProvider =
    FutureProvider.autoDispose<List<CompanyTicket>>((ref) async {
  final String? companyId = ref.watch(
    companyContextProvider.select(
      (CompanyContextState state) => state.currentCompany?.id,
    ),
  );
  if (companyId == null) return const <CompanyTicket>[];

  try {
    return await ref
        .read(companyTicketRepositoryProvider)
        .listTickets(companyId);
  } on CompanyTicketException catch (error, stackTrace) {
    AppLogger.error('Failed to load support tickets', error, stackTrace);
    rethrow;
  }
});
