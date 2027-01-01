// lib/core/update/windows_update_service.dart
//
// التحديث الذاتي لنسخة الويندوز: يقرا آخر إصدار منشور، ينزّل الـzip،
// ويتأكد إنه سليم، وبعدين يسلّمه لسكربت بيكمّل الشغل بعد ما التطبيق يقفل.
//
// ليه سكربت؟ لأن `hesabi.exe` وهو شغال مش بيتستبدل على ويندوز (ملف مقفول).
// فالتطبيق بينزّل ويفك في مجلد مؤقت، ويكتب `apply_update.cmd`، ويشغّله
// **مفصول** (detached) وبعدها يقفل نفسه فورًا. السكربت بيستنى العملية تخرج،
// بينسخ ملفات التطبيق فوق مجلد التثبيت، بيفتح التطبيق تاني، وبينضّف المؤقت.
//
// بيانات المستخدم مش هنا: مسارها `%APPDATA%` / `%LOCALAPPDATA%` (path_provider)
// بره مجلد التثبيت، والسكربت مش بيمسح ولا بيكتب هناك. وكمان بيستثني
// `data\` و`*.db` و`*.log` لو وُجدوا في مجلد التثبيت بالغلط.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import 'app_release.dart';

/// فشل التحديث بنوع معروف، عشان الواجهة تترجمه لرسالة مفهومة.
class WindowsUpdateException implements Exception {
  const WindowsUpdateException(this.kind, [this.detail]);

  final WindowsUpdateFailure kind;
  final String? detail;

  @override
  String toString() => 'WindowsUpdateException($kind, $detail)';
}

enum WindowsUpdateFailure {
  /// مفيش اتصال أو الرد مش 200.
  network,

  /// GitHub رفض الطلب (rate limit أو release مش موجود).
  unavailable,

  /// الرد وصل بس مش مفهوم.
  badResponse,

  /// التحميل فشل في النص.
  download,

  /// الملف المنزّل مش مطابق للـsha256 المنشور.
  corrupt,

  /// فك الضغط فشل.
  extract,

  /// مش قادر يشغّل سكربت التحديث.
  install,
}

/// تقدّم التحميل — بيتعرض في شريط التقدم.
@immutable
class UpdateDownloadProgress {
  const UpdateDownloadProgress(this.received, this.total);

  final int received;
  final int total;

  double? get fraction =>
      total > 0 ? (received / total).clamp(0.0, 1.0) : null;
}

/// خدمة التحديث. كل حاجة قابلة للحقن (client + رابط + نسخة) عشان تتست.
class WindowsUpdateService {
  WindowsUpdateService({
    http.Client? client,
    Uri? releaseApi,
    Future<PackageInfo> Function()? packageInfo,
    bool? useHelperProcess,
  })  : _useHelperProcess = useHelperProcess ?? (client == null),
        _client = client ?? http.Client(),
        _releaseApi = releaseApi ?? Uri.parse(defaultReleaseApi),
        _packageInfo = packageInfo ?? PackageInfo.fromPlatform;

  /// الـrelease العام اللي العملاء بينزّلوا منه (itqanpos/releases).
  ///
  /// ليه مش ريبو الكود؟ لأن `itqanpos/Hesaby` خاص، وطلبات الـAPI عليه من
  /// غير توكن بترجع 404. الـrelease العام مقروء للكل.
  static const String defaultReleaseApi =
      'https://api.github.com/repos/itqanpos/releases/releases/tags/windows-latest';

  static const String _zipAssetName = 'hesabi-windows.zip';
  static const String _versionAssetName = 'version.json';

  final http.Client _client;
  final Uri _releaseApi;
  final Future<PackageInfo> Function() _packageInfo;

  /// هل التنزيل يتم في عملية مساعدة (curl.exe) بدل نفس العملية؟
  ///
  /// الافتراضي: أيوه في التطبيق الحقيقي، ولأ في الاختبارات اللي بتحقن عميل
  /// HTTP وهمي. الفرق مهم: عملية مساعدة مستقلة بتكمّل لو المستخدم قفل
  /// النافذة، والتنزيل في نفس العملية بيقف معاها.
  final bool _useHelperProcess;

  /// هل التنزيل بيتم في عملية مساعدة؟ (للعرض في الاختبارات والتشخيص.)
  bool get usesHelperProcess => _useHelperProcess;

  /// عملية التنزيل الحالية — بنقتلها للإلغاء.
  Process? _helper;

  /// ملف التنزيل الحالي — بيتحذف لو المستخدم ألغى.
  File? _currentZip;

  /// رقم بناء النسخة الشغالة دلوقتي.
  Future<int> currentBuild() async {
    final PackageInfo info = await _packageInfo();
    final int? fromBuildNumber = int.tryParse(info.buildNumber.trim());
    if (fromBuildNumber != null && fromBuildNumber > 0) return fromBuildNumber;
    return buildFromVersionText(info.version) ?? 0;
  }

  /// آخر إصدار منشور، أو `null` لو النسخة الشغالة هي الأحدث.
  ///
  /// بترمي [WindowsUpdateException] لو الشبكة أو الـAPI رفضوا — الواجهة
  /// بتعرض «تعذّر التحقق» بدل ما تدّعي إن مفيش تحديث.
  Future<AppRelease?> checkForUpdate() async {
    final int installed = await currentBuild();

    final http.Response response;
    try {
      response = await _client.get(
        _releaseApi,
        headers: const <String, String>{
          'Accept': 'application/vnd.github+json',
        },
      ).timeout(const Duration(seconds: 20));
    } on Object catch (error) {
      throw WindowsUpdateException(WindowsUpdateFailure.network, '$error');
    }

    if (response.statusCode == 404 || response.statusCode == 403) {
      throw WindowsUpdateException(
        WindowsUpdateFailure.unavailable,
        'HTTP ${response.statusCode}',
      );
    }
    if (response.statusCode != 200) {
      throw WindowsUpdateException(
        WindowsUpdateFailure.network,
        'HTTP ${response.statusCode}',
      );
    }

    final Object? decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map<String, dynamic>) {
      throw const WindowsUpdateException(WindowsUpdateFailure.badResponse);
    }

    final AppRelease? release = await _releaseFrom(decoded);
    if (release == null) {
      throw const WindowsUpdateException(WindowsUpdateFailure.badResponse);
    }
    return release.isNewerThan(installed) ? release : null;
  }

  /// بناء [AppRelease] من رد الـAPI: بنفضّل `version.json` وبعدها نص الـrelease.
  Future<AppRelease?> _releaseFrom(Map<String, dynamic> json) async {
    final List<Map<String, dynamic>> assets = <Map<String, dynamic>>[
      for (final Object? raw in (json['assets'] as List<Object?>? ?? const <Object?>[]))
        if (raw is Map<String, dynamic>) raw,
    ];

    Map<String, dynamic>? zipAsset;
    for (final Map<String, dynamic> asset in assets) {
      if (asset['name'] == _zipAssetName) {
        zipAsset = asset;
        break;
      }
    }
    zipAsset ??= assets.cast<Map<String, dynamic>?>().firstWhere(
          (Map<String, dynamic>? a) => '${a?['name'] ?? ''}'.endsWith('.zip'),
          orElse: () => null,
        );
    final String? zipUrl = zipAsset?['browser_download_url'] as String?;
    if (zipUrl == null || zipUrl.isEmpty) return null;
    final int? zipSize = (zipAsset?['size'] as num?)?.toInt();

    final DateTime? publishedAt =
        DateTime.tryParse('${json['published_at'] ?? ''}')?.toUtc();
    final String? body = json['body'] as String?;

    // 1) version.json لو موجود — أدق مصدر.
    Map<String, dynamic>? versionAsset;
    for (final Map<String, dynamic> asset in assets) {
      if (asset['name'] == _versionAssetName) {
        versionAsset = asset;
        break;
      }
    }
    final String? versionUrl = versionAsset?['browser_download_url'] as String?;
    if (versionUrl != null && versionUrl.isNotEmpty) {
      try {
        final http.Response res = await _client
            .get(Uri.parse(versionUrl))
            .timeout(const Duration(seconds: 20));
        if (res.statusCode == 200) {
          final Object? parsed = jsonDecode(utf8.decode(res.bodyBytes));
          final AppRelease? release = releaseFromVersionJson(
            parsed,
            zipUrl: zipUrl,
            zipSize: zipSize,
            publishedAt: publishedAt,
          );
          if (release != null) return release;
        }
      } on Object {
        // نسقط للخطة ب — نص الـrelease — بدل ما نفشل التحقق كله.
      }
    }

    // 2) نص الـrelease: `**Build #812**`.
    final int? build = buildFromReleaseBody(body);
    if (build == null) return null;
    return AppRelease(
      build: build,
      zipUrl: zipUrl,
      notes: notesFromReleaseBody(body),
      zipSize: zipSize,
      publishedAt: publishedAt,
    );
  }

  /// تنزيل الـzip لمجلد مؤقت، والتحقق من الـsha256 لو الإصدار بيوفّره.
  Future<File> download(
    AppRelease release, {
    void Function(UpdateDownloadProgress progress)? onProgress,
    Directory? into,
  }) async {
    final Directory root = into ??
        Directory(
          '${Directory.systemTemp.path}${Platform.pathSeparator}'
          'hesaby-update${Platform.pathSeparator}${release.build}',
        );
    if (root.existsSync()) {
      root.deleteSync(recursive: true);
    }
    root.createSync(recursive: true);
    final File zipFile =
        File('${root.path}${Platform.pathSeparator}$_zipAssetName');

    if (_useHelperProcess) {
      await _downloadWithHelper(release, zipFile, total: release.zipSize ?? 0, onProgress: onProgress);
    } else {
      try {
        final http.StreamedResponse response =
            await _client.send(http.Request('GET', Uri.parse(release.zipUrl)))
                .timeout(const Duration(seconds: 30));
        if (response.statusCode != 200) {
          throw WindowsUpdateException(
            WindowsUpdateFailure.download,
            'HTTP ${response.statusCode}',
          );
        }
        final int total = response.contentLength ?? release.zipSize ?? 0;
        final IOSink sink = zipFile.openWrite();
        int received = 0;
        try {
          await for (final List<int> chunk in response.stream) {
            sink.add(chunk);
            received += chunk.length;
            onProgress?.call(UpdateDownloadProgress(received, total));
          }
        } finally {
          await sink.flush();
          await sink.close();
        }
      } on WindowsUpdateException {
        rethrow;
      } on Object catch (error) {
        throw WindowsUpdateException(WindowsUpdateFailure.download, '$error');
      }
    }

    if (release.sha256 != null) {
      final String actual = sha256.convert(await zipFile.readAsBytes()).toString();
      if (actual != release.sha256) {
        throw WindowsUpdateException(
          WindowsUpdateFailure.corrupt,
          'expected ${release.sha256}, got $actual',
        );
      }
    }
    return zipFile;
  }

  /// تنزيل في عملية مساعدة مستقلة (`curl.exe`).
  ///
  /// ليه عملية مساعدة؟ لأن ويندوز بيقتل التنزيل اللي في نفس العملية أول ما
  /// المستخدم يقفل النافذة. العملية المساعدة بتفضل شغالة، والتطبيق بيراقب
  /// حجم الملف على القرص — فشريط التقدم شغال وهو مفتوح، والتنزيل بيكمّل
  /// وهو مقفول. ولو المستخدم فتح التطبيق تاني والملف ناقص، بنكمّل من حيث
  /// وقف (`curl -C -`) بدل ما نبدأ من الأول.
  Future<void> _downloadWithHelper(
    AppRelease release,
    File zipFile, {
    required int total,
    void Function(UpdateDownloadProgress progress)? onProgress,
  }) async {
    _currentZip = zipFile;
    final bool resume = zipFile.existsSync() && zipFile.lengthSync() > 0;

    final Process helper;
    try {
      helper = await Process.start(
        'curl.exe',
        <String>[
          '--location',
          '--fail',
          '--silent',
          '--show-error',
          if (resume) ...<String>['--continue-at', '-'],
          '--output',
          zipFile.path,
          release.zipUrl,
        ],
        runInShell: false,
      );
    } on Object catch (error) {
      throw WindowsUpdateException(WindowsUpdateFailure.download, '$error');
    }
    _helper = helper;

    // قراءة الحجم من القرص هي مصدر التقدم: مستقلة عن العملية، وبتفضل صح
    // لو التطبيق اتقفل واتفتح تاني.
    final Timer poll = Timer.periodic(const Duration(milliseconds: 400), (_) {
      if (!zipFile.existsSync()) return;
      onProgress?.call(
        UpdateDownloadProgress(zipFile.lengthSync(), total),
      );
    });

    try {
      final int code = await helper.exitCode;
      if (_cancelled) {
        throw const WindowsUpdateException(WindowsUpdateFailure.download, 'cancelled');
      }
      if (code != 0) {
        throw WindowsUpdateException(
          WindowsUpdateFailure.download,
          'curl exit $code',
        );
      }
    } finally {
      poll.cancel();
      _helper = null;
    }

    if (zipFile.existsSync()) {
      onProgress?.call(UpdateDownloadProgress(zipFile.lengthSync(), total));
    }
  }

  /// إلغاء من المستخدم: بيوقف العملية المساعدة والملف الناقص بيتشال.
  bool _cancelled = false;

  void cancel() {
    _cancelled = true;
    _helper?.kill();
    _helper = null;
    // الملف الناقص بيتشال: إلغاء المستخدم معناه «مش عايز التحديث»، مش
    // «كمّل من هنا بعدين».
    final File? partial = _currentZip;
    _currentZip = null;
    if (partial != null && partial.existsSync()) {
      try {
        partial.deleteSync();
      } on Object {
        // ملف مقفول لسه بيتقفل من العملية: مش هيوقف الإلغاء.
      }
    }
  }

  /// فك الضغط في مجلد مؤقت جنب الـzip.
  Future<Directory> extract(File zipFile, {Directory? into}) async {
    final Directory target = into ??
        Directory(
          '${zipFile.parent.path}${Platform.pathSeparator}app',
        );
    if (target.existsSync()) {
      target.deleteSync(recursive: true);
    }
    target.createSync(recursive: true);
    try {
      final Archive archive = ZipDecoder().decodeBytes(
        await zipFile.readAsBytes(),
      );
      for (final ArchiveFile entry in archive) {
        if (!entry.isFile) continue;
        final String name = entry.name.replaceAll('\\', '/');
        if (name.contains('..')) continue; // حماية من مسارات غريبة
        final File out =
            File('${target.path}${Platform.pathSeparator}'
                '${name.replaceAll('/', Platform.pathSeparator)}');
        out.parent.createSync(recursive: true);
        out.writeAsBytesSync(
          Uint8List.fromList(entry.content as List<int>),
          flush: true,
        );
      }
    } on Object catch (error) {
      throw WindowsUpdateException(WindowsUpdateFailure.extract, '$error');
    }
    return target;
  }

  /// يشغّل سكربت الاستبدال وبيقفل التطبيق. اللي بيتنادى بعدها `exit`.
  Future<void> launchInstaller({
    required Directory payload,
    required Directory installDir,
    required String executableName,
    int? processId,
  }) async {
    final File script = File(
      '${payload.parent.path}${Platform.pathSeparator}apply_update.cmd',
    );
    script.writeAsStringSync(
      buildUpdateScript(
        sourceDir: payload.path,
        targetDir: installDir.path,
        executableName: executableName,
        processId: processId ?? pid,
        cleanupDir: payload.parent.path,
      ),
      flush: true,
    );
    try {
      await Process.start(
        'cmd.exe',
        <String>['/c', script.path],
        mode: ProcessStartMode.detached,
        runInShell: true,
      );
    } on Object catch (error) {
      throw WindowsUpdateException(WindowsUpdateFailure.install, '$error');
    }
  }
}

/// نص سكربت الاستبدال — دالة نقية عشان تتست من غير ويندوز.
///
/// الخطوات: استنى خروج العملية (بالـPID) ← انسخ الملفات الجديدة فوق القديمة
/// ← افتح التطبيق تاني ← نضّف المؤقت في عملية منفصلة.
String buildUpdateScript({
  required String sourceDir,
  required String targetDir,
  required String executableName,
  required int processId,
  required String cleanupDir,
}) {
  return '''
@echo off
setlocal enableextensions
rem set "X=..." بيحط علامات التنصيص بنفسه، فمفيش تنصيص جوّاه.
set "SRC=$sourceDir"
set "DST=$targetDir"
set "EXE=$executableName"
set "PID=$processId"
set "CLEAN=$cleanupDir"

rem استنى التطبيق يقفل: وهو شغال، hesabi.exe مقفول ومش بيتستبدل.
:wait
tasklist /FI "PID eq %PID%" 2>nul | find "%PID%" >nul
if not errorlevel 1 (
  ping -n 2 127.0.0.1 >nul
  goto wait
)

rem نسخ ملفات التطبيق فقط (نسخ عادي مش مرآة): أي ملف مش في الحزمة
rem بيفضل زي ما هو، وأي بيانات محلية في مجلد التثبيت مستثناة صريحة.
robocopy "%SRC%" "%DST%" /E /R:2 /W:2 /NFL /NDL /NJH /NJS /XF *.db *.log /XD data

rem افتح التطبيق تاني.
start "" "%DST%\\%EXE%"

rem نضّف المؤقت من عملية تانية عشان مينفعش نمسح ملف السكربت الشغال.
start "" /min cmd /c "ping -n 6 127.0.0.1 >nul & rmdir /s /q %CLEAN%"
exit /b 0
''';
}
