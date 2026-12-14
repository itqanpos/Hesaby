// lib/features/accounting/domain/entities/posting_error.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

/// A document that was saved but whose journal entry could not be posted.
///
/// The document itself went through (since 073 a posting failure never blocks
/// it), so this row is the only sign that the accounts are missing it.
@immutable
class PostingError extends Equatable {
  const PostingError({
    required this.id,
    required this.sourceType,
    required this.sourceId,
    required this.message,
    required this.createdAt,
  });

  factory PostingError.fromJson(Map<String, dynamic> json) => PostingError(
        id: json['id'] as String? ?? '',
        sourceType: json['source_type'] as String? ?? '',
        sourceId: json['source_id'] as String?,
        message: json['message'] as String? ?? '',
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
            DateTime.now(),
      );

  final String id;
  final String sourceType;
  final String? sourceId;
  final String message;
  final DateTime createdAt;

  @override
  List<Object?> get props => <Object?>[id, sourceType, sourceId, message];
}
