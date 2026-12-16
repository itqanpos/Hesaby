// lib/features/support/data/repositories/company_ticket_repository_impl.dart

import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../../../../core/utils/logger.dart';
import '../../domain/entities/company_ticket.dart';
import '../../domain/repositories/company_ticket_repository.dart';
import '../datasources/company_ticket_remote_datasource.dart';
import '../models/company_ticket_model.dart';

/// Concrete implementation of [CompanyTicketRepository] backed by Supabase.
///
/// Raw backend messages never leave this layer: every failure becomes a
/// [CompanyTicketException] carrying a safe [CompanyTicketFailureType].
class CompanyTicketRepositoryImpl implements CompanyTicketRepository {
  const CompanyTicketRepositoryImpl(this._remoteDataSource);

  final CompanyTicketRemoteDataSource _remoteDataSource;

  @override
  Future<List<CompanyTicket>> listTickets(String companyId) async {
    try {
      final List<CompanyTicketModel> models = await _remoteDataSource
          .listTickets(companyId);
      return models
          .map((CompanyTicketModel model) => model.toEntity())
          .toList(growable: false);
    } on Object catch (error, stackTrace) {
      throw _map(error, stackTrace, operation: 'listTickets');
    }
  }

  @override
  Future<List<CompanyTicketReply>> listReplies(String ticketId) async {
    try {
      final List<CompanyTicketReplyModel> models = await _remoteDataSource
          .listReplies(ticketId);
      return models
          .map((CompanyTicketReplyModel model) => model.toEntity())
          .toList(growable: false);
    } on Object catch (error, stackTrace) {
      throw _map(error, stackTrace, operation: 'listReplies');
    }
  }

  @override
  Future<void> createTicket({
    required String companyId,
    required String subject,
    required String description,
    required String priority,
    String? planId,
    Map<String, dynamic>? planSnapshot,
  }) async {
    try {
      await _remoteDataSource.createTicket(
        companyId: companyId,
        subject: subject,
        description: description,
        priority: priority,
        planId: planId,
        planSnapshot: planSnapshot,
      );
    } on Object catch (error, stackTrace) {
      throw _map(error, stackTrace, operation: 'createTicket');
    }
  }

  @override
  Future<void> replyToTicket({
    required String ticketId,
    required String message,
  }) async {
    try {
      await _remoteDataSource.replyToTicket(
        ticketId: ticketId,
        message: message,
      );
    } on Object catch (error, stackTrace) {
      throw _map(error, stackTrace, operation: 'replyToTicket');
    }
  }

  CompanyTicketException _map(
    Object error,
    StackTrace stackTrace, {
    required String operation,
  }) {
    if (error is CompanyTicketException) return error;

    if (error is FormatException) {
      return CompanyTicketException(
        type: CompanyTicketFailureType.invalidResponse,
        cause: error,
        stackTrace: stackTrace,
      );
    }

    if (error is supabase.PostgrestException) {
      final String code = error.code ?? '';
      if (code == 'PGRST116') {
        return CompanyTicketException(
          type: CompanyTicketFailureType.notFound,
          cause: error,
          stackTrace: stackTrace,
        );
      }
      if (code.startsWith('42501') || code.startsWith('28')) {
        return CompanyTicketException(
          type: CompanyTicketFailureType.unauthorized,
          cause: error,
          stackTrace: stackTrace,
        );
      }
      if (code.startsWith('42')) {
        return CompanyTicketException(
          type: CompanyTicketFailureType.invalidResponse,
          cause: error,
          stackTrace: stackTrace,
        );
      }
    }

    if (error is supabase.AuthException) {
      return CompanyTicketException(
        type: CompanyTicketFailureType.unauthorized,
        cause: error,
        stackTrace: stackTrace,
      );
    }

    final String description = error.toString().toLowerCase();
    final bool looksLikeNetwork =
        description.contains('socket') ||
        description.contains('network') ||
        description.contains('connection') ||
        description.contains('timeout') ||
        description.contains('timed out') ||
        description.contains('unreachable') ||
        description.contains('failed host lookup') ||
        description.contains('clientexception');

    AppLogger.error(
      'CompanyTicketRepository.$operation failed',
      error,
      stackTrace,
    );

    return CompanyTicketException(
      type: looksLikeNetwork
          ? CompanyTicketFailureType.network
          : CompanyTicketFailureType.unknown,
      cause: error,
      stackTrace: stackTrace,
    );
  }
}
