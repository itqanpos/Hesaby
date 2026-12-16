// lib/features/support/data/datasources/company_ticket_remote_datasource.dart

import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../domain/repositories/company_ticket_repository.dart';
import '../models/company_ticket_model.dart';

/// Thin wrapper around the `support_tickets` and `ticket_replies` queries.
///
/// The signed-in user is read from the client's session so callers never
/// pass a user id; RLS decides what the session may read or write.
class CompanyTicketRemoteDataSource {
  const CompanyTicketRemoteDataSource(this._client);

  final SupabaseClient? _client;

  bool get isAvailable => _client != null;

  Future<List<CompanyTicketModel>> listTickets(String companyId) async {
    final SupabaseClient client = _requireClient();

    final List<Map<String, dynamic>> rows = await client
        .from('support_tickets')
        .select()
        .eq('company_id', companyId)
        .order('created_at', ascending: false);

    return rows.map(CompanyTicketModel.fromMap).toList(growable: false);
  }

  Future<List<CompanyTicketReplyModel>> listReplies(String ticketId) async {
    final SupabaseClient client = _requireClient();

    final List<Map<String, dynamic>> rows = await client
        .from('ticket_replies')
        .select()
        .eq('ticket_id', ticketId)
        .order('created_at', ascending: true);

    return rows.map(CompanyTicketReplyModel.fromMap).toList(growable: false);
  }

  Future<void> createTicket({
    required String companyId,
    required String subject,
    required String description,
    required String priority,
    String? planId,
    Map<String, dynamic>? planSnapshot,
  }) async {
    final SupabaseClient client = _requireClient();

    await client.from('support_tickets').insert(<String, dynamic>{
      'company_id': companyId,
      'user_id': client.auth.currentUser?.id,
      'subject': subject,
      'description': description,
      'status': 'new',
      'priority': priority,
      if (planId != null) 'plan_id': planId,
      if (planSnapshot != null) 'plan_snapshot': planSnapshot,
    });
  }

  Future<void> replyToTicket({
    required String ticketId,
    required String message,
  }) async {
    final SupabaseClient client = _requireClient();

    await client.from('ticket_replies').insert(<String, dynamic>{
      'ticket_id': ticketId,
      'sender_id': client.auth.currentUser?.id,
      'message': message,
      'is_admin_reply': false,
    });
  }

  SupabaseClient _requireClient() {
    final SupabaseClient? client = _client;
    if (client == null) {
      throw const CompanyTicketException(
        type: CompanyTicketFailureType.unknown,
        cause: 'Supabase client is not initialised.',
      );
    }
    return client;
  }
}
