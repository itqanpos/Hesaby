// lib/features/admin/data/models/app_release.dart

/// يمثل إصداراً من التطبيق تم نشره.
///
/// يُقرأ من جدول `app_releases` في قاعدة البيانات، ويستخدمه إشعار التحديث
/// (`app_update`) وصفحة الإصدارات في لوحة المنصة.
class AppRelease {
  const AppRelease({
    required this.id,
    required this.versionName,
    required this.buildNumber,
    required this.isMandatory,
    required this.createdAt,
    this.app = AppRelease.hesaby,
    this.releaseNotes,
    this.downloadUrl,
  });

  /// المعرّف الفريد (UUID).
  final String id;

  /// الاسم الظاهر للإصدار، مثال: "1.0.5".
  final String versionName;

  /// رقم البناء الفريد، يجب أن يزداد مع كل إصدار، مثال: 6, 7, 8.
  ///
  /// المقارنة بين إصدار المستخدم والـ build_number هي الأساس.
  final int buildNumber;

  /// هل هذا الإصدار إجباري؟ (للتنبيهات الحرجة)
  final bool isMandatory;

  /// ملاحظات التحديث (Release Notes).
  final String? releaseNotes;

  /// رابط التحميل المخصص (APK / EXE / ...).
  ///
  /// عند `null` أو نص فارغ: لا يوجد رابط، ويجب توجيه المستخدم للتواصل
  /// مع الدعم بدلاً من فتح GitHub. هذا هو الفرق الأساسي عن v14 حيث
  /// كان الرابط ثابتًا على `github.com/itqanpos/Hesaby/releases/latest`.
  final String? downloadUrl;

  final DateTime createdAt;

  /// أي تطبيق بيخصه الإصدار: حسابي (`hesaby`) أو تطبيق المندوب (`rep`).
  ///
  /// الجدول كان بيخدم تطبيق واحد، فأي صف قديم مالوش عمود `app` بيتقرا
  /// `hesaby` زي ما كان.
  final String app;

  static const String hesaby = 'hesaby';
  static const String rep = 'rep';

  static const List<String> apps = <String>[hesaby, rep];

  static String appLabel(String value) => switch (value) {
        rep => 'تطبيق المندوب',
        _ => 'حسابي',
      };

  bool get isRepApp => app == rep;

  /// هل يوجد رابط تحميل صالح؟ (غير null وغير فارغ)
  bool get hasDownloadUrl =>
      downloadUrl != null && downloadUrl!.trim().isNotEmpty;

  factory AppRelease.fromMap(Map<String, dynamic> map) {
    return AppRelease(
      id: map['id'] as String,
      versionName: map['version_name'] as String? ?? '0.0.0',
      buildNumber: (map['build_number'] as num?)?.toInt() ?? 0,
      isMandatory: map['is_mandatory'] as bool? ?? false,
      releaseNotes: map['release_notes'] as String?,
      // trim() يحوّل "   " إلى "" — و getter `hasDownloadUrl` يعالجها.
      downloadUrl: (map['download_url'] as String?)?.trim(),
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? '')
              ?.toLocal() ??
          DateTime.now(),
      app: (map['app'] as String?)?.trim().isNotEmpty == true
          ? (map['app'] as String).trim()
          : AppRelease.hesaby,
    );
  }

  @override
  String toString() =>
      'AppRelease(version: $versionName, build: $buildNumber, '
      'mandatory: $isMandatory, hasUrl: $hasDownloadUrl)';
}
