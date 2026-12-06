// lib/features/admin/data/repositories/admin_support_repository.dart

import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestException, SupabaseClient;

import '../../../../core/errors/app_exception.dart';
import '../../../../core/utils/logger.dart';
import '../models/support_ticket.dart';

/// Reads and answers the support tickets companies open.
class AdminSupportRepository {
  const AdminSupportRepository(this._client);

  final SupabaseClient _client;

  /// Every ticket, newest first, with the company name joined in.
  Future<List<AdminSupportTicket>> fetchTickets() async {
    final List<dynamic> rows;
    try {
      rows = await _client
          .from('support_tickets')
          .select('*, companies(name)')
          .order('created_at', ascending: false);
    } catch (error, stackTrace) {
      AppLogger.error('تعذّر تحميل تذاكر الدعم', error, stackTrace);
      throw NetworkException(
        message: 'تعذّر تحميل تذاكر الدعم.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
    return <AdminSupportTicket>[
      for (final dynamic row in rows)
        if (row is Map<String, dynamic>) AdminSupportTicket.fromMap(row),
    ];
  }

  /// The thread of one ticket, oldest message first.
  Future<List<AdminTicketReply>> fetchReplies(String ticketId) async {
    final List<dynamic> rows;
    try {
      rows = await _client
          .from('ticket_replies')
          .select()
          .eq('ticket_id', ticketId)
          .order('created_at', ascending: true);
    } catch (error, stackTrace) {
      AppLogger.error('تعذّر تحميل ردود التذكرة $ticketId', error, stackTrace);
      throw NetworkException(
        message: 'تعذّر تحميل ردود التذكرة.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
    return <AdminTicketReply>[
      for (final dynamic row in rows)
        if (row is Map<String, dynamic>) AdminTicketReply.fromMap(row),
    ];
  }

  /// Adds an admin reply to the thread.
  Future<void> addReply({
    required String ticketId,
    required String message,
  }) async {
    try {
      await _client.from('ticket_replies').insert(<String, dynamic>{
        'ticket_id': ticketId,
        'sender_id': _client.auth.currentUser?.id,
        'message': message,
        'is_admin_reply': true,
      });
    } catch (error, stackTrace) {
      AppLogger.error('تعذّر إرسال رد على التذكرة $ticketId', error, stackTrace);
      throw StorageException(
        message: _storageMessage(error, 'تعذّر إرسال الرد.'),
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Moves a ticket to another status.
  Future<void> updateStatus({
    required String ticketId,
    required String status,
  }) async {
    try {
      await _client
          .from('support_tickets')
          .update(<String, dynamic>{'status': status}).eq('id', ticketId);
    } catch (error, stackTrace) {
      AppLogger.error('تعذّر تحديث حالة التذكرة $ticketId', error, stackTrace);
      throw StorageException(
        message: _storageMessage(error, 'تعذّر تحديث حالة التذكرة.'),
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Postgres has something specific to say (a policy, a constraint); keep it
  /// so the admin can act on it instead of a generic failure.
  static String _storageMessage(Object error, String fallback) =>
      error is PostgrestException ? '$fallback ${error.message}' : fallback;
}
