// lib/features/app_update/domain/app_release.dart

/// إصدار تطبيق منشور من لوحة المنصة (`public.app_releases`).
///
/// اللوحة هي المصدر الوحيد: صف بعلامة `is_published` و`is_latest` هو اللي
/// التطبيق بيقارنه برقم بنائه. مفيش رقم إصدار مكتوب في الكود.
class AppRelease {
  const AppRelease({
    required this.id,
    required this.app,
    required this.versionName,
    required this.buildNumber,
    this.notes,
    this.downloadUrl,
    this.isMandatory = false,
    this.fileSizeBytes,
  });

  final String id;
  final String app;
  final String versionName;
  final int buildNumber;
  final String? notes;
  final String? downloadUrl;
  final bool isMandatory;
  final int? fileSizeBytes;

  /// رابط تحميل مباشر صالح — من غيره البانر مالوش لازمة.
  bool get hasDownloadUrl => (downloadUrl ?? '').trim().isNotEmpty;

  /// هل الإصدار ده أحدث من اللي متثبّت على الجهاز؟
  bool isNewerThan(int installedBuildNumber) =>
      buildNumber > installedBuildNumber;

  /// «77.0 ميجا» — بتظهر جنب شريط التقدم.
  String get sizeText {
    final int? bytes = fileSizeBytes;
    if (bytes == null || bytes <= 0) return '';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} ميجا';
  }

  factory AppRelease.fromMap(Map<String, dynamic> map) {
    return AppRelease(
      id: map['id'] as String,
      app: (map['app'] as String?) ?? 'hesaby',
      versionName: (map['version_name'] as String?) ?? '',
      buildNumber: (map['build_number'] as num?)?.toInt() ?? 0,
      notes: map['release_notes'] as String?,
      downloadUrl: map['download_url'] as String?,
      isMandatory: (map['is_mandatory'] as bool?) ?? false,
      fileSizeBytes: (map['file_size_bytes'] as num?)?.toInt(),
    );
  }
}
