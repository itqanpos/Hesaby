// lib/features/support/domain/entities/company_ticket.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

/// A support ticket opened by the company, as the company sees it.
@immutable
class CompanyTicket extends Equatable {
  const CompanyTicket({
    required this.id,
    required this.subject,
    required this.description,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final String subject;
  final String description;
  final String status;
  final DateTime createdAt;

  /// Arabic label for [status].
  String get statusLabel {
    switch (status) {
      case 'new':
        return 'جديدة';
      case 'in_progress':
        return 'قيد المعالجة';
      case 'resolved':
        return 'تم الحل';
      default:
        return status;
    }
  }

  @override
  List<Object?> get props =>
      <Object?>[id, subject, description, status, createdAt];
}

/// One message in a ticket's thread.
@immutable
class CompanyTicketReply extends Equatable {
  const CompanyTicketReply({
    required this.id,
    required this.message,
    required this.isAdminReply,
    required this.createdAt,
  });

  final String id;
  final String message;
  final bool isAdminReply;
  final DateTime createdAt;

  @override
  List<Object?> get props => <Object?>[id, message, isAdminReply, createdAt];
}
