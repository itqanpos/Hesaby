// lib/core/update/app_release.dart
//
// نموذج «إصدار منشور» وقراءته من رد GitHub Releases.
//
// مصدر الحقيقة إتنين، بنجرّب الأول وبعدين التاني:
// 1. `version.json` كـasset على الـrelease — بيحمل رقم البناء والـsha256
//    وملاحظات مختصرة. ده اللي الـCI بيكتبه، ومفيش فيه أي تخمين.
// 2. لو الـasset مش موجود (إصدار قديم اتنشر قبل الميزة دي): بنقرا رقم
//    البناء من نص الـrelease نفسه (`**Build #812**`).
//
// الملف ده Dart عادي من غير Flutter عشان يتست بنفسه.

/// إصدار منشور على الـrelease.
class AppRelease {
  const AppRelease({
    required this.build,
    required this.zipUrl,
    this.version,
    this.notes,
    this.sha256,
    this.zipSize,
    this.publishedAt,
  });

  /// رقم البناء — الرقم الوحيد اللي بنقارن بيه. لازم يزيد مع كل نشر.
  final int build;

  /// رابط تحميل الـzip مباشرة (من الـasset).
  final String zipUrl;

  /// `1.2.0+812` لو الـversion.json حمّله.
  final String? version;

  /// ملاحظات مختصرة تتعرض للمستخدم.
  final String? notes;

  /// sha256 للـzip — بنتحقق منه بعد التحميل قبل ما نلمس ملفات التطبيق.
  final String? sha256;

  /// حجم الـzip بالبايت لو معروف — بنستخدمه في شريط التقدم.
  final int? zipSize;

  final DateTime? publishedAt;

  bool isNewerThan(int currentBuild) => build > currentBuild;

  @override
  String toString() => 'AppRelease(build: $build, version: $version)';
}

/// رقم البناء من نص إصدار زي `1.2.0+812` أو `1.1.161` أو `812`.
///
/// الفلتر بياخد آخر مقطع رقمي، لأن CI بيسمّي البناء `major.minor.<build>`.
int? buildFromVersionText(String? text) {
  if (text == null) return null;
  final String trimmed = text.trim();
  if (trimmed.isEmpty) return null;
  final RegExpMatch? direct = RegExp(r'^\+?(\d+)$').firstMatch(trimmed);
  if (direct != null) return int.tryParse(direct.group(1)!);
  final Iterable<RegExpMatch> all = RegExp(r'\d+').allMatches(trimmed);
  if (all.isEmpty) return null;
  return int.tryParse(all.last.group(0)!);
}

/// رقم البناء من نص الـrelease: `**Build #812**`.
int? buildFromReleaseBody(String? body) {
  if (body == null) return null;
  final RegExpMatch? match =
      RegExp(r'Build\s*#\s*(\d+)', caseSensitive: false).firstMatch(body);
  if (match == null) return null;
  return int.tryParse(match.group(1)!);
}

/// ملاحظات مختصرة من نص الـrelease: بنشيل العناوين والروابط وناخد سطرين.
String? notesFromReleaseBody(String? body) {
  if (body == null) return null;
  final List<String> lines = <String>[
    for (final String raw in body.split('\n'))
      if (raw.trim().isNotEmpty &&
          !raw.contains('http') &&
          !raw.trim().startsWith('**Build') &&
          !raw.trim().startsWith('**تحميل') &&
          !raw.trim().startsWith('- Commit') &&
          !raw.trim().startsWith('- Built from') &&
          !raw.trim().startsWith('- Target'))
        raw.trim(),
  ];
  if (lines.isEmpty) return null;
  return lines.take(2).join(' · ');
}

/// قراءة `version.json` اللي الـCI بيكتبه جوّه حزمة الـrelease.
///
/// الشكل المتوقع:
/// `{"build": 812, "version": "1.2.0+812", "sha256": "…", "notes": "…"}`
AppRelease? releaseFromVersionJson(
  Object? json, {
  required String zipUrl,
  int? zipSize,
  DateTime? publishedAt,
}) {
  if (json is! Map) return null;
  final Object? rawBuild = json['build'];
  final int? build = rawBuild is int
      ? rawBuild
      : int.tryParse('${rawBuild ?? ''}'.trim());
  if (build == null || build <= 0) return null;
  final Object? rawSha = json['sha256'];
  final Object? rawVersion = json['version'];
  final Object? rawNotes = json['notes'];
  return AppRelease(
    build: build,
    zipUrl: zipUrl,
    version: rawVersion is String && rawVersion.trim().isNotEmpty
        ? rawVersion.trim()
        : null,
    notes: rawNotes is String && rawNotes.trim().isNotEmpty
        ? rawNotes.trim()
        : null,
    sha256: rawSha is String && rawSha.trim().length == 64
        ? rawSha.trim().toLowerCase()
        : null,
    zipSize: zipSize,
    publishedAt: publishedAt,
  );
}
