// test/tool/build_web_service_worker_test.dart

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/build_web_service_worker.dart';

const String _template = '''
const SW_VERSION = '__SW_VERSION__';
const SW_LABEL = '__SW_LABEL__';
const SW_PRECACHE = __SW_PRECACHE__;
''';

WebAsset _asset(String path, [String content = 'x']) => WebAsset(
      path: path,
      bytes: utf8.encode(content).length,
      sha256: sha256.convert(utf8.encode(content)).toString(),
    );

List<WebAsset> _productionAssets() => <WebAsset>[
      _asset('index.html', '<html></html>'),
      _asset('flutter_bootstrap.js', 'bootstrap'),
      _asset('main.abc123def456.dart.js', 'bundle'),
      _asset('assets/AssetManifest.bin.json', '{}'),
      _asset('ck/engine123/chromium/canvaskit.wasm', 'wasm'),
      _asset('ck/engine123/chromium/canvaskit.js', 'js'),
      // ملفات مالهاش لازمة في الكاش.
      _asset('canvaskit/canvaskit.wasm', 'dup'),
      _asset('_headers', 'rules'),
      _asset('_redirects', 'rules'),
      _asset('404.html', 'not found'),
      _asset('version.json', '{}'),
      _asset('privacy.html', 'privacy'),
      _asset('terms.html', 'terms'),
      _asset('push-worker.js', 'push'),
      _asset('firebase-messaging-sw.js', 'sw'),
      _asset('flutter_service_worker.js', 'sw'),
      _asset('main.abc123def456.dart.js.map', '{}'),
    ];

void main() {
  group('isPrecached', () {
    test('بيشيل ملفات الاستضافة والـSW والنسخة', () {
      expect(isPrecached('_headers'), isFalse);
      expect(isPrecached('_redirects'), isFalse);
      expect(isPrecached('404.html'), isFalse);
      expect(isPrecached('version.json'), isFalse);
      expect(isPrecached('firebase-messaging-sw.js'), isFalse);
      expect(isPrecached('flutter_service_worker.js'), isFalse);
      expect(isPrecached('push-worker.js'), isFalse);
      expect(isPrecached('main.abc123.dart.js.map'), isFalse);
    });

    test('بيشيل canvaskit المكرر بس مش ck/', () {
      expect(isPrecached('canvaskit/chromium/canvaskit.wasm'), isFalse);
      expect(isPrecached('ck/engine123/chromium/canvaskit.wasm'), isTrue);
    });

    test('بيحتفظ بالأصول والباندل', () {
      expect(isPrecached('index.html'), isTrue);
      expect(isPrecached('main.abc123.dart.js'), isTrue);
      expect(isPrecached('assets/assets/fonts/Cairo-Regular.ttf'), isTrue);
    });
  });

  group('renderServiceWorker', () {
    test('بيحط النسخة وقائمة الملفات في القالب', () {
      final ServiceWorkerBuild build = renderServiceWorker(
        template: _template,
        assets: _productionAssets(),
        label: 'abc123',
      );

      expect(build.version, hasLength(12));
      expect(build.output, contains("const SW_VERSION = '${build.version}';"));
      expect(build.output, contains("const SW_LABEL = 'abc123';"));
      expect(build.output, isNot(contains('__SW_')));

      final List<String> urls = build.urls;
      expect(urls, contains('index.html'));
      expect(urls, contains('main.abc123def456.dart.js'));
      expect(urls, contains('ck/engine123/chromium/canvaskit.wasm'));
      expect(urls, isNot(contains('version.json')));
      expect(urls, isNot(contains('canvaskit/canvaskit.wasm')));
    });

    test('القائمة مرتبة عشان المقارنة بين بناءين تبقى مستقرة', () {
      final ServiceWorkerBuild build = renderServiceWorker(
        template: _template,
        assets: _productionAssets(),
      );
      final List<String> sorted = <String>[...build.urls]..sort();
      expect(build.urls, sorted);
    });

    test('نفس المحتوى = نفس النسخة، وأي تغيير في ملف = نسخة جديدة', () {
      final ServiceWorkerBuild first = renderServiceWorker(
        template: _template,
        assets: _productionAssets(),
      );
      final ServiceWorkerBuild second = renderServiceWorker(
        template: _template,
        assets: _productionAssets(),
      );
      expect(second.version, first.version);

      final List<WebAsset> changed = _productionAssets();
      changed[2] = _asset('main.abc123def456.dart.js', 'bundle v2');
      final ServiceWorkerBuild third = renderServiceWorker(
        template: _template,
        assets: changed,
      );
      expect(third.version, isNot(first.version));
    });

    test('التعليق (label) بيتنضّف من أي حاجة غريبة', () {
      final ServiceWorkerBuild build = renderServiceWorker(
        template: _template,
        assets: _productionAssets(),
        label: "abc'123; alert(1)",
      );
      expect(build.label, 'abc123alert1');
      expect(build.output, contains("const SW_LABEL = 'abc123alert1';"));
    });

    test('مخرج ناقص: index.html مش موجود', () {
      final List<WebAsset> assets = _productionAssets()
        ..removeWhere((WebAsset asset) => asset.path == 'index.html');
      expect(
        () => renderServiceWorker(template: _template, assets: assets),
        throwsA(
          isA<StateError>().having(
            (StateError e) => e.message,
            'message',
            contains('index.html'),
          ),
        ),
      );
    });

    test('مخرج ناقص: الباندل مش موجود', () {
      final List<WebAsset> assets = _productionAssets()
        ..removeWhere((WebAsset asset) => asset.path.contains('.dart.js'));
      expect(
        () => renderServiceWorker(template: _template, assets: assets),
        throwsA(
          isA<StateError>().having(
            (StateError e) => e.message,
            'message',
            contains('main.<hash>.dart.js'),
          ),
        ),
      );
    });

    test('canvaskit مطلوب وقت النشر', () {
      final List<WebAsset> assets = _productionAssets()
        ..removeWhere((WebAsset asset) => asset.path.startsWith('ck/'));
      expect(
        () => renderServiceWorker(
          template: _template,
          assets: assets,
          requireCanvaskit: true,
        ),
        throwsA(
          isA<StateError>().having(
            (StateError e) => e.message,
            'message',
            contains('canvaskit.wasm'),
          ),
        ),
      );
      // من غير الفحص (بناء محلي) بيمشي.
      expect(
        renderServiceWorker(template: _template, assets: assets).urls,
        contains('index.html'),
      );
    });

    test('قالب غلط من غير placeholders', () {
      expect(
        () => renderServiceWorker(template: 'no placeholders', assets: _productionAssets()),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('readBuildAssets', () {
    test('بيقرا الملفات بمسارات نسبية ويطنّش المجلدات', () {
      final Directory dir = Directory.systemTemp.createTempSync('sw_build_test');
      addTearDown(() => dir.deleteSync(recursive: true));

      File('${dir.path}/index.html').writeAsStringSync('<html></html>');
      Directory('${dir.path}/ck/engine').createSync(recursive: true);
      File('${dir.path}/ck/engine/canvaskit.wasm').writeAsStringSync('wasm');

      final List<WebAsset> assets = readBuildAssets(dir);
      final Set<String> paths =
          assets.map((WebAsset asset) => asset.path).toSet();

      expect(paths, <String>{'index.html', 'ck/engine/canvaskit.wasm'});
      final WebAsset index =
          assets.firstWhere((WebAsset asset) => asset.path == 'index.html');
      expect(index.bytes, utf8.encode('<html></html>').length);
      expect(index.sha256, sha256.convert(utf8.encode('<html></html>')).toString());
    });
  });
}
