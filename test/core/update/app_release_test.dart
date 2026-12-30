// test/core/update/app_release_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/core/update/app_release.dart';

void main() {
  group('buildFromVersionText', () {
    test('ياخد رقم البناء من نص الإصدار الكامل', () {
      expect(buildFromVersionText('1.2.0+812'), 812);
      expect(buildFromVersionText('1.1.161'), 161);
      expect(buildFromVersionText('812'), 812);
      expect(buildFromVersionText('+812'), 812);
    });

    test('بيرجع null على الفراغ أو نص مش رقمي', () {
      expect(buildFromVersionText(null), isNull);
      expect(buildFromVersionText('  '), isNull);
      expect(buildFromVersionText('v'), isNull);
    });
  });

  group('buildFromReleaseBody', () {
    test('بيقرا Build # من نص الـrelease', () {
      expect(buildFromReleaseBody('**Build #812**\n- Commit: abc'), 812);
      expect(buildFromReleaseBody('build # 7'), 7);
    });

    test('بيرجع null لو مفيش رقم بناء', () {
      expect(buildFromReleaseBody('تحميل مباشر فقط'), isNull);
      expect(buildFromReleaseBody(null), isNull);
    });
  });

  group('notesFromReleaseBody', () {
    test('بيشيل العناوين والروابط ويسيب سطرين', () {
      final String? notes = notesFromReleaseBody(
        '**Build #812**\n'
        '**تحميل مباشر:** https://example.com/x.zip\n'
        '- Commit: `abc`\n'
        'تحسينات التقارير\n'
        'إصلاح الطابعة\n'
        'سطر تالت مش هيظهر\n',
      );
      expect(notes, 'تحسينات التقارير · إصلاح الطابعة');
    });
  });

  group('releaseFromVersionJson', () {
    test('بيقرا build/version/sha256/notes', () {
      final AppRelease? release = releaseFromVersionJson(
        <String, dynamic>{
          'build': 812,
          'version': '1.2.0+812',
          'sha256': 'a' * 64,
          'notes': 'أول إصدار بتحديث ذاتي',
        },
        zipUrl: 'https://example.com/hesabi-windows.zip',
        zipSize: 22649241,
      );
      expect(release, isNotNull);
      expect(release!.build, 812);
      expect(release.version, '1.2.0+812');
      expect(release.sha256, 'a' * 64);
      expect(release.notes, 'أول إصدار بتحديث ذاتي');
      expect(release.zipSize, 22649241);
    });

    test('بيقرا build كنص، وبيرفض اللي ملوش رقم بناء', () {
      expect(
        releaseFromVersionJson(
          <String, dynamic>{'build': '813'},
          zipUrl: 'https://example.com/x.zip',
        )?.build,
        813,
      );
      expect(
        releaseFromVersionJson(
          <String, dynamic>{'version': '1.2.0'},
          zipUrl: 'https://example.com/x.zip',
        ),
        isNull,
      );
      expect(releaseFromVersionJson('نص', zipUrl: 'x'), isNull);
    });

    test('بيتجاهل sha256 مش 64 حرف', () {
      final AppRelease? release = releaseFromVersionJson(
        <String, dynamic>{'build': 5, 'sha256': 'abc'},
        zipUrl: 'https://example.com/x.zip',
      );
      expect(release?.sha256, isNull);
    });
  });

  test('isNewerThan بيقارن أرقام البناء', () {
    const AppRelease release =
        AppRelease(build: 812, zipUrl: 'https://example.com/x.zip');
    expect(release.isNewerThan(811), isTrue);
    expect(release.isNewerThan(812), isFalse);
    expect(release.isNewerThan(813), isFalse);
  });
}
