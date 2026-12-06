// lib/features/admin/data/models/admin_app_config.dart

import 'package:flutter/foundation.dart';

/// The single `app_config` row: maintenance mode, the announcement banner and
/// the feature flags the admin control tab edits.
///
/// Named `AdminAppConfig` (not `AppConfig`) because `lib/app/config/app_config.dart`
/// already owns that name for the build-time environment configuration.
@immutable
class AdminAppConfig {
  const AdminAppConfig({
    required this.maintenanceMode,
    required this.maintenanceMessage,
    required this.announcementVisible,
    required this.announcementText,
    required this.announcementSeverity,
    required this.featureFlags,
  });

  final bool maintenanceMode;
  final String maintenanceMessage;
  final bool announcementVisible;
  final String announcementText;
  final String announcementSeverity; // 'info', 'warning', 'critical'
  final Map<String, dynamic> featureFlags;

  /// Safe defaults — used when the config cannot be fetched.
  /// Everything is off, no announcement, all features enabled.
  factory AdminAppConfig.defaults() {
    return const AdminAppConfig(
      maintenanceMode: false,
      maintenanceMessage: '',
      announcementVisible: false,
      announcementText: '',
      announcementSeverity: 'info',
      featureFlags: <String, dynamic>{},
    );
  }

  factory AdminAppConfig.fromMap(Map<String, dynamic> map) {
    return AdminAppConfig(
      maintenanceMode: map['maintenance_mode'] as bool? ?? false,
      maintenanceMessage: map['maintenance_message'] as String? ?? '',
      announcementVisible: map['announcement_visible'] as bool? ?? false,
      announcementText: map['announcement_text'] as String? ?? '',
      announcementSeverity: map['announcement_severity'] as String? ?? 'info',
      featureFlags: (map['feature_flags'] as Map<String, dynamic>?) ?? {},
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'maintenance_mode': maintenanceMode,
      'maintenance_message': maintenanceMessage,
      'announcement_visible': announcementVisible,
      'announcement_text': announcementText,
      'announcement_severity': announcementSeverity,
      'feature_flags': featureFlags,
    };
  }
}
