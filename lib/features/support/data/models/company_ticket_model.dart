// lib/features/support/data/models/company_ticket_model.dart

import '../../domain/entities/company_ticket.dart';

/// Data-layer representation of a `support_tickets` row.
///
/// `timestamptz` arrives as an ISO-8601 string and is normalised to a local
/// [DateTime]; an unparseable value falls back to "now", which is what the
/// page showed before.
class CompanyTicketModel {
  const CompanyTicketModel({
    required this.id,
    required this.subject,
    required this.description,
    required this.status,
    required this.createdAt,
  });

  factory CompanyTicketModel.fromMap(Map<String, dynamic> map) {
    return CompanyTicketModel(
      id: map['id'] as String,
      subject: map['subject'] as String,
      description: map['description'] as String,
      status: map['status'] as String? ?? 'new',
      createdAt:
          DateTime.tryParse(map['created_at']?.toString() ?? '')?.toLocal() ??
              DateTime.now(),
    );
  }

  final String id;
  final String subject;
  final String description;
  final String status;
  final DateTime createdAt;

  CompanyTicket toEntity() => CompanyTicket(
        id: id,
        subject: subject,
        description: description,
        status: status,
        createdAt: createdAt,
      );
}

/// Data-layer representation of a `ticket_replies` row.
class CompanyTicketReplyModel {
  const CompanyTicketReplyModel({
    required this.id,
    required this.message,
    required this.isAdminReply,
    required this.createdAt,
  });

  factory CompanyTicketReplyModel.fromMap(Map<String, dynamic> map) {
    return CompanyTicketReplyModel(
      id: map['id'] as String,
      message: map['message'] as String,
      isAdminReply: map['is_admin_reply'] as bool? ?? false,
      createdAt:
          DateTime.tryParse(map['created_at']?.toString() ?? '')?.toLocal() ??
              DateTime.now(),
    );
  }

  final String id;
  final String message;
  final bool isAdminReply;
  final DateTime createdAt;

  CompanyTicketReply toEntity() => CompanyTicketReply(
        id: id,
        message: message,
        isAdminReply: isAdminReply,
        createdAt: createdAt,
      );
}
