// test/core/update/windows_update_service_test.dart
//
// اختبار الخدمة نفسها بحقن HTTP وهمي: التحقق من الإصدار، تفضيل
// `version.json` على نص الـrelease، رفض الـsha256 الغلط، وفك الضغط.
// الجزء اللي بيحتاج ويندوز فعلي (تشغيل السكربت واستبدال الملفات) مش هنا —
// ده بيتأكد على runner ويندوز.

import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/core/update/app_release.dart';
import 'package:hesabi/core/update/windows_update_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';

PackageInfo _info(String version, String buildNumber) => PackageInfo(
      appName: 'hesabi',
      packageName: 'com.itqan.hesabi',
      version: version,
      buildNumber: buildNumber,
      buildSignature: '',
    );

Uri get _api => Uri.parse(WindowsUpdateService.defaultReleaseApi);

Map<String, dynamic> _releaseJson({
  required int? bodyBuild,
  int? versionJsonBuild,
  String? zipUrl = 'https://example.com/hesabi-windows.zip',
}) {
  return <String, dynamic>{
    'published_at': '2026-12-30T09:00:00Z',
    'body': bodyBuild == null
        ? 'تحميل مباشر'
        : '**Build #$bodyBuild**\n- Commit: `abc123`\nتحسينات التقارير',
    'assets': <Map<String, dynamic>>[
      <String, dynamic>{
        'name': 'hesabi-windows.zip',
        'browser_download_url': zipUrl,
        'size': 3,
      },
      if (versionJsonBuild != null)
        <String, dynamic>{
          'name': 'version.json',
          'browser_download_url': 'https://example.com/version.json',
        },
    ],
  };
}

void main() {
  _helperTests();
  test('بيقرا رقم البناء الشغال من package_info', () async {
    final WindowsUpdateService service = WindowsUpdateService(
      client: MockClient((http.Request _) async => http.Response('{}', 200)),
      releaseApi: _api,
      packageInfo: () async => _info('1.2.0', '811'),
    );
    expect(await service.currentBuild(), 811);
  });

  test('بيرجع الإصدار الأحدث لما البناء المنشور أعلى', () async {
    final WindowsUpdateService service = WindowsUpdateService(
      client: MockClient((http.Request request) async {
        if (request.url.path.endsWith('/version.json')) {
          return http.Response.bytes(
            utf8.encode(jsonEncode(<String, dynamic>{
              'build': 812,
              'version': '1.2.0+812',
              'sha256': 'b' * 64,
              'notes': 'تحديث ذاتي',
            })),
            200,
          );
        }
        return http.Response.bytes(
            utf8.encode(jsonEncode(_releaseJson(bodyBuild: 812, versionJsonBuild: 812))), 200);
      }),
      releaseApi: _api,
      packageInfo: () async => _info('1.2.0', '811'),
    );

    final AppRelease? release = await service.checkForUpdate();
    expect(release, isNotNull);
    expect(release!.build, 812);
    expect(release.version, '1.2.0+812');
    expect(release.sha256, 'b' * 64);
    expect(release.notes, 'تحديث ذاتي');
    expect(release.zipUrl, 'https://example.com/hesabi-windows.zip');
  });

  test('بيرجع null لو النسخة الشغالة هي الأحدث', () async {
    final WindowsUpdateService service = WindowsUpdateService(
      client: MockClient((http.Request _) async => http.Response.bytes(
          utf8.encode(jsonEncode(_releaseJson(bodyBuild: 811))), 200)),
      releaseApi: _api,
      packageInfo: () async => _info('1.2.0', '811'),
    );
    expect(await service.checkForUpdate(), isNull);
  });

  test('بيسقط لنص الـrelease لو version.json مش موجود', () async {
    final WindowsUpdateService service = WindowsUpdateService(
      client: MockClient((http.Request _) async => http.Response.bytes(
          utf8.encode(jsonEncode(_releaseJson(bodyBuild: 900))), 200)),
      releaseApi: _api,
      packageInfo: () async => _info('1.2.0', '811'),
    );
    final AppRelease? release = await service.checkForUpdate();
    expect(release?.build, 900);
    expect(release?.version, isNull);
    expect(release?.notes, 'تحسينات التقارير');
  });

  test('بيرمي unavailable على 403/404 بدل ما يدّعي إن مفيش تحديث', () async {
    for (final int code in <int>[403, 404]) {
      final WindowsUpdateService service = WindowsUpdateService(
        client: MockClient((http.Request _) async => http.Response('{}', code)),
        releaseApi: _api,
        packageInfo: () async => _info('1.2.0', '811'),
      );
      await expectLater(
        service.checkForUpdate(),
        throwsA(isA<WindowsUpdateException>().having(
          (WindowsUpdateException e) => e.kind,
          'kind',
          WindowsUpdateFailure.unavailable,
        )),
      );
    }
  });

  test('بيرفض الـzip لو الـsha256 مختلف', () async {
    final Directory tmp = Directory.systemTemp.createTempSync('hesaby-update-test');
    addTearDown(() {
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });

    final WindowsUpdateService service = WindowsUpdateService(
      client: MockClient((http.Request _) async => http.Response('zip-bytes', 200)),
      releaseApi: _api,
      packageInfo: () async => _info('1.2.0', '811'),
    );

    await expectLater(
      service.download(
        AppRelease(
          build: 812,
          zipUrl: 'https://example.com/hesabi-windows.zip',
          sha256: 'c' * 64,
        ),
        into: tmp,
      ),
      throwsA(isA<WindowsUpdateException>().having(
        (WindowsUpdateException e) => e.kind,
        'kind',
        WindowsUpdateFailure.corrupt,
      )),
    );
  });

  test('بينزّل ويقبل الـsha256 الصح ويفك الضغط', () async {
    final Directory tmp = Directory.systemTemp.createTempSync('hesaby-update-ok');
    addTearDown(() {
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });

    final Archive archive = Archive()
      ..addFile(ArchiveFile('hesabi.exe', 3, <int>[1, 2, 3]))
      ..addFile(ArchiveFile('data/flutter_assets/AssetManifest.json', 2,
          utf8.encode('{}')));
    final List<int> zipBytes =
        ZipEncoder().encode(archive) ?? <int>[];
    final String digest = sha256.convert(zipBytes).toString();

    final WindowsUpdateService service = WindowsUpdateService(
      client: MockClient((http.Request _) async =>
          http.Response.bytes(zipBytes, 200)),
      releaseApi: _api,
      packageInfo: () async => _info('1.2.0', '811'),
    );

    final File zip = await service.download(
      AppRelease(
        build: 812,
        zipUrl: 'https://example.com/hesabi-windows.zip',
        sha256: digest,
      ),
      into: tmp,
    );
    expect(zip.existsSync(), isTrue);

    final Directory payload = await service.extract(zip);
    expect(File('${payload.path}${Platform.pathSeparator}hesabi.exe').existsSync(), isTrue);
    expect(
      File('${payload.path}${Platform.pathSeparator}data'
              '${Platform.pathSeparator}flutter_assets'
              '${Platform.pathSeparator}AssetManifest.json')
          .existsSync(),
      isTrue,
    );
  });

  test('سكربت الاستبدال: بيستنى الـPID، بينسخ من غير /MIR، وبيفتح التطبيق', () {
    final String script = buildUpdateScript(
      sourceDir: r'C:\Temp\hesaby-update\812\app',
      targetDir: r'C:\Users\m\Hesabi',
      executableName: 'hesabi.exe',
      processId: 4321,
      cleanupDir: r'C:\Temp\hesaby-update\812',
    );

    expect(script, contains('set "PID=4321"'));
    expect(script, contains('tasklist /FI "PID eq %PID%"'));
    expect(script, contains('robocopy'));
    expect(script, contains('/E'), reason: 'لازم ينسخ المجلدات الفرعية');
    expect(script, isNot(contains('/MIR')),
        reason: '/MIR بيمسح ملفات مش في الحزمة — ممنوع');
    expect(script, contains('/XD data'),
        reason: 'مجلد بيانات محلي مايتلمسش');
    expect(script, contains('/XF *.db *.log'));
    expect(script, contains(r'start "" "%DST%\%EXE%"'));
    expect(script, contains('rmdir /s /q'));
  });
}

// ─── التنزيل بعملية مساعدة (curl) ───
//
// الاختبارات دي بتتأكد إن الوضع الافتراضي في التطبيق الحقيقي هو العملية
// المساعدة (اللي بتكمّل بعد ما النافذة تقفل)، وإن الحقن الوهمي بيفضل على
// مسار HTTP العادي عشان باقي الاختبارات تفضل بلا شبكة.

void _helperTests() {
  test('التطبيق الحقيقي بينزّل بعملية مساعدة، والحقن الوهمي على HTTP', () {
    // مفيش عميل محقون = التطبيق الحقيقي.
    final WindowsUpdateService real = WindowsUpdateService();
    expect(real.usesHelperProcess, isTrue);

    // عميل محقون = اختبار: نفس مسار HTTP القديم.
    final WindowsUpdateService test = WindowsUpdateService(
      client: MockClient((http.Request _) async => http.Response('', 200)),
    );
    expect(test.usesHelperProcess, isFalse);
  });
}
