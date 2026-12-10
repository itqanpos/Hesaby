// lib/features/backup/domain/entities/company_backup.dart

import 'package:equatable/equatable.dart';

import 'backup_manifest.dart';

/// A company backup: the manifest plus every table's rows.
///
/// Rows stay as plain maps because a backup has to survive schema additions
/// without losing what it does not understand.
class CompanyBackup extends Equatable {
  const CompanyBackup({
    required this.manifest,
    required this.tables,
  });

  final BackupManifest manifest;

  /// Table name to rows. Order inside the file is the order the server sent.
  final Map<String, List<Map<String, dynamic>>> tables;

  String get companyId => manifest.companyId;
  String get companyName => manifest.companyName;
  DateTime get createdAt => manifest.createdAt;

  /// Equality is the manifest alone: it carries the payload checksum, and
  /// comparing every row would cost more than it tells us.
  @override
  List<Object?> get props => <Object?>[manifest];
}
