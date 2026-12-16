// lib/features/support/domain/repositories/company_ticket_repository.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

import '../entities/company_ticket.dart';

/// Categories of failures the presentation layer can translate safely.
enum CompanyTicketFailureType {
  network,
  unauthorized,
  notFound,
  invalidResponse,
  unknown,
}

/// Domain-level exception raised by [CompanyTicketRepository] operations.
@immutable
class CompanyTicketException extends Equatable implements Exception {
  const CompanyTicketException({
    required this.type,
    this.cause,
    this.stackTrace,
  });

  final CompanyTicketFailureType type;
  final Object? cause;
  final StackTrace? stackTrace;

  @override
  List<Object?> get props => <Object?>[type];

  @override
  String toString() => 'CompanyTicketException(type: ${type.name})';
}

/// Contract for the company side of the support desk.
///
/// Tenant isolation is enforced by RLS: the data layer never accepts a
/// user id, and `companyId` is only ever used to filter rows.
abstract interface class CompanyTicketRepository {
  /// Tickets of [companyId], newest first.
  Future<List<CompanyTicket>> listTickets(String companyId);

  /// The thread of [ticketId], oldest first.
  Future<List<CompanyTicketReply>> listReplies(String ticketId);

  /// Opens a ticket on behalf of the signed-in user.
  ///
  /// [planId] و[planSnapshot] بيتبعتوا مع تذاكر التجديد عشان المنصة تعرف
  /// الباقة المطلوبة والسعر اللي العميل شافه وقت الطلب.
  Future<void> createTicket({
    required String companyId,
    required String subject,
    required String description,
    required String priority,
    String? planId,
    Map<String, dynamic>? planSnapshot,
  });

  /// Adds the signed-in user's reply to [ticketId].
  Future<void> replyToTicket({
    required String ticketId,
    required String message,
  });
}
