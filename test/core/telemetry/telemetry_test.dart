import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/core/telemetry/telemetry.dart';

void main() {
  tearDown(Telemetry.debugReset);

  group('sanitize', () {
    test('بيشيل كلمات السر والتوكنات', () {
      final Map<String, Object?> out = Telemetry.sanitize(<String, Object?>{
        'email': 'a@b.c',
        'password': 'hunter2',
        'access_token': 'eyJhbGciOi...',
        'card_number': '4111111111111111',
        'cvv': '123',
        'Authorization': 'Bearer abc',
      });
      expect(out['email'], 'a@b.c');
      expect(out['password'], '[redacted]');
      expect(out['access_token'], '[redacted]');
      expect(out['card_number'], '[redacted]');
      expect(out['cvv'], '[redacted]');
      expect(out['Authorization'], '[redacted]');
    });

    test('بيقص النصوص الطويلة ويحافظ على الأرقام', () {
      final Map<String, Object?> out = Telemetry.sanitize(<String, Object?>{
        'count': 12,
        'amount': 44.5,
        'ok': true,
        'note': 'x' * 500,
      });
      expect(out['count'], 12);
      expect(out['amount'], 44.5);
      expect(out['ok'], true);
      expect((out['note']! as String).length, lessThan(220));
    });

    test('بينزل في الخرايط والقوايم المتداخلة ويشيل المفاتيح الحساسة جواها', () {
      final Map<String, Object?> out = Telemetry.sanitize(<String, Object?>{
        'request': <String, Object?>{'url': '/rest/v1/sales', 'token': 'secret'},
        'lines': <Object?>[
          <String, Object?>{'product': 'شيبسي', 'price': 10},
          <String, Object?>{'product': 'جبنة', 'price': 20},
        ],
      });
      final Map<String, Object?> request = out['request']! as Map<String, Object?>;
      expect(request['url'], '/rest/v1/sales');
      expect(request['token'], '[redacted]');
      expect((out['lines']! as List<Object?>).length, 2);
    });

    test('بيسقّف عدد المفاتيح', () {
      final Map<String, Object?> big = <String, Object?>{
        for (int i = 0; i < 50; i++) 'k$i': i,
      };
      expect(Telemetry.sanitize(big).length, 20);
    });
  });

  group('normalizeMessage', () {
    test('بيستبدل المعرّفات والأرقام عشان نفس الخطأ يبقى نفس البصمة', () {
      final String a = Telemetry.normalizeMessage(
        'Sale 1f2e3d4c-1111-2222-3333-444455556666 failed with 404 at 0x9f',
      );
      final String b = Telemetry.normalizeMessage(
        'Sale 99999999-aaaa-bbbb-cccc-dddddddddddd failed with 500 at 0xff',
      );
      expect(a, b);
    });

    test('بيضغط المسافات الزيادة', () {
      expect(Telemetry.normalizeMessage('a\n\n   b'), 'a b');
    });

    test('أسماء البناء المضغوط بتتطبّع عشان التكرار يتجمّع', () {
      final String a = Telemetry.normalizeMessage(
        'TypeError: minified:awf#3d4a1 is not a function',
      );
      final String b = Telemetry.normalizeMessage(
        'TypeError: minified:qzx#91bf2 is not a function',
      );
      expect(a, b);
      expect(a, contains('<minified>'));
    });

    test('الهاش العريان (من غير minified:) بيتطبّع كمان', () {
      final String a = Telemetry.normalizeMessage('render failed at #3d4a1');
      final String b = Telemetry.normalizeMessage('render failed at #91bf2');
      expect(a, b);
      expect(a, contains('<hash>'));
    });
  });

  group('fingerprintOf', () {
    test('نفس الخطأ بأرقام مختلفة بيطلع نفس البصمة', () {
      final String one = Telemetry.fingerprintOf(
        'Exception',
        'فشل تحميل 12 فاتورة',
        '#0      Repo.load (package:x/repo.dart:12:3)\n#1      main',
      );
      final String two = Telemetry.fingerprintOf(
        'Exception',
        'فشل تحميل 99 فاتورة',
        '#0      Repo.load (package:x/repo.dart:12:3)\n#1      main',
      );
      expect(one, two);
    });

    test('نفس الخطأ على شاشة مختلفة بيطلع بصمة مختلفة', () {
      final String products = Telemetry.fingerprintOf(
        'Bad state',
        'RenderBox was not laid out',
        '#0  build',
        screen: 'products',
      );
      final String inventory = Telemetry.fingerprintOf(
        'Bad state',
        'RenderBox was not laid out',
        '#0  build',
        screen: 'inventory',
      );
      expect(products, isNot(inventory));
    });

    test('نوع مختلف أو مكان مختلف بيطلع بصمة مختلفة', () {
      final String base = Telemetry.fingerprintOf('A', 'message', '#0  a');
      expect(Telemetry.fingerprintOf('B', 'message', '#0  a'), isNot(base));
      expect(Telemetry.fingerprintOf('A', 'message', '#0  b'), isNot(base));
    });

    test('قيمة البصمة ثابتة (نفس الرقم على الموبايل والويب)', () {
      // الرقم ده محسوب بنفس الخوارزمية بره Dart. لو اتغير، معناها إن الحساب
      // مش دقيق على منصة من المنصتين (JS مفيش فيه int 64-bit).
      expect(
        Telemetry.fingerprintOf(
          'Exception',
          'فشل تحميل 12 فاتورة',
          '#0      Repo.load (package:x/repo.dart:12:3)\n#1      main',
        ),
        '879c8723f1fe4f4d',
      );
    });

    test('البصمة 16 حرف hex على الأقل 8', () {
      final String fp = Telemetry.fingerprintOf('A', 'message', '#0  a');
      expect(fp.length, 16);
      expect(RegExp(r'^[0-9a-f]+$').hasMatch(fp), isTrue);
    });
  });

  test('الإرسال من غير عميل مش بيرمي استثناء', () {
    Telemetry.debugReset();
    expect(
      () => Telemetry.reportError(StateError('boom'), StackTrace.current),
      returnsNormally,
    );
    expect(
      () => Telemetry.reportPerf('screen_open', const Duration(milliseconds: 12)),
      returnsNormally,
    );
  });
}
