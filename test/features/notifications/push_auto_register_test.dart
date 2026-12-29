// test/features/notifications/push_auto_register_test.dart
//
// محمد 2026-12-15: «الإشعارات: سجّل توكن أندرويد تلقائي» — من غير ما يستنى
// دوسة على كارت «شغّل الإشعارات». اللي بيتمنع هنا:
//   * أول دخول على أندرويد 13+ ما بيسألش عن الإذن، فالتوكن ما بيتسجلش أبدًا؛
//   * التطبيق يسأل كل مرة يفتح لو المستخدم رفض (زنّ)؛
//   * التوكن يتسجل من غير إذن ممنوح.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/push/push_service.dart';
import 'package:hesabi/core/storage/preferences_storage.dart';
import 'package:hesabi/features/notifications/presentation/providers/push_providers.dart';

/// خدمة دفع مزيّفة: بتسجّل كل حاجة بتتطلب منها بدل ما تكلم فايربيز.
class _FakePushService extends PushService {
  _FakePushService({
    this.permission = PushPermission.granted,
    this.permissionAfterAsking,
    this.tokenValue = 'tok-1',
    this.saveSucceeds = true,
  }) : super(null);

  PushPermission permission;
  final PushPermission? permissionAfterAsking;
  final String? tokenValue;
  final bool saveSucceeds;

  int askCount = 0;
  int tokenCount = 0;
  final List<({String token, String app})> saved = <({String token, String app})>[];

  /// `false` يعني فايربيز ما قامتش على الجهاز (بناء من غير إعداد).
  bool firebaseReady = true;

  /// `false` يعني مفيش جلسة مسجّلة (بداية التطبيق قبل استرجاع الجلسة).
  bool signedIn = true;

  @override
  bool get hasSignedInUser => signedIn;

  @override
  PushAvailability get availability => PushAvailability.ready;

  @override
  Future<bool> ensureInitialised() async => true;

  @override
  Future<PushSupport> support() async =>
      firebaseReady ? PushSupport.supported : PushSupport.notConfigured;

  @override
  Future<PushPermission> currentPermission() async => permission;

  @override
  Future<PushPermission> requestPermission() async {
    askCount++;
    permission = permissionAfterAsking ?? permission;
    return permission;
  }

  @override
  Future<String?> token() async {
    tokenCount++;
    return tokenValue;
  }

  @override
  Future<bool> registerToken({
    required String token,
    required String app,
  }) async {
    if (!saveSucceeds) return false;
    saved.add((token: token, app: app));
    return true;
  }
}

class _MemoryStorage implements PreferencesStorage {
  final Map<String, bool> bools = <String, bool>{};
  final Map<String, String> strings = <String, String>{};

  @override
  Future<bool?> readBool({required String key}) async => bools[key];

  @override
  Future<String?> readString({required String key}) async => strings[key];

  @override
  Future<void> writeBool({required String key, required bool value}) async {
    bools[key] = value;
  }

  @override
  Future<void> writeString({required String key, required String value}) async {
    strings[key] = value;
  }

  @override
  Future<void> remove({required String key}) async {
    bools.remove(key);
    strings.remove(key);
  }

  @override
  Future<void> clear() async {
    bools.clear();
    strings.clear();
  }
}

Future<ProviderContainer> _container(
  _FakePushService service,
  _MemoryStorage storage,
) async {
  final ProviderContainer container = ProviderContainer(
    overrides: <Override>[
      pushServiceProvider.overrideWithValue(service),
      preferencesStorageProvider.overrideWith((Ref ref) async => storage),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('الإذن ممنوح: التوكن بيتسجل لوحده من غير أي دوسة', () async {
    final _FakePushService service = _FakePushService(tokenValue: 'tok-granted');
    final ProviderContainer container =
        await _container(service, _MemoryStorage());

    await container.read(pushStatusProvider.notifier).autoRegister();

    expect(service.askCount, 0, reason: 'الإذن ممنوح، مفيش داعي نسأل');
    expect(service.saved, isNotEmpty);
    // التسجيل upsert: تكراره مش بيعمل صف تاني، والمهم إنه اتبعت بالمفتاح الصح.
    expect(
        service.saved.every((s) => s.token == 'tok-granted' && s.app == 'hesaby'),
        isTrue);
    expect(container.read(pushStatusProvider).isEnabled, isTrue);
  });

  test('أول مرة على أندرويد: بيسأل مرة واحدة ويسجّل على طول', () async {
    final _FakePushService service = _FakePushService(
      permission: PushPermission.notAsked,
      permissionAfterAsking: PushPermission.granted,
    );
    final _MemoryStorage storage = _MemoryStorage();
    final ProviderContainer container = await _container(service, storage);

    await container.read(pushStatusProvider.notifier).autoRegister();

    expect(service.askCount, 1, reason: 'طلب الإذن مرة واحدة');
    expect(service.saved, isNotEmpty);
    expect(service.saved.first.token, 'tok-1');
    expect(storage.bools['push.permission_asked'], isTrue);
    expect(container.read(pushStatusProvider).isEnabled, isTrue);
  });

  test('رفض الإذن بيتحفظ فما بنسألش تاني في التشغيل اللي بعده', () async {
    final _FakePushService first = _FakePushService(
      permission: PushPermission.notAsked,
      permissionAfterAsking: PushPermission.denied,
    );
    final _MemoryStorage storage = _MemoryStorage();
    final ProviderContainer c1 = await _container(first, storage);

    await c1.read(pushStatusProvider.notifier).autoRegister();
    expect(first.askCount, 1);
    expect(first.saved, isEmpty);
    expect(c1.read(pushStatusProvider).state, PushState.denied);

    // تشغيل جديد: نفس التخزين، والإذن لسه notAsked (زي ما أندرويد بيعمل
    // لما المستخدم يسيب النافذة).
    final _FakePushService second = _FakePushService(
      permission: PushPermission.notAsked,
      permissionAfterAsking: PushPermission.granted,
    );
    final ProviderContainer c2 = await _container(second, storage);

    await c2.read(pushStatusProvider.notifier).autoRegister();
    expect(second.askCount, 0, reason: 'سألنا قبل كده، ما بنزنّش');
    expect(second.saved, isEmpty);
  });

  // أندرويد 13+: النظام بيرجّع denied لأي تطبيق لسه ما طلبش
  // POST_NOTIFICATIONS، فقراءة الحالة لوحدها مش دليل إن المستخدم رفض. لازم
  // نسأل مرة واحدة على الأقل، وإلا التوكن ما بيتسجلش أبدًا (بلاغ محمد).
  test('denied من غير ما نسأل: بنسأل مرة واحدة، والرفض مالوش توكن', () async {
    final _FakePushService service = _FakePushService(
      permission: PushPermission.denied,
      permissionAfterAsking: PushPermission.denied,
    );
    final ProviderContainer container =
        await _container(service, _MemoryStorage());

    await container.read(pushStatusProvider.notifier).autoRegister();

    expect(service.askCount, 1, reason: 'الحالة denied مش معناها إننا سألنا');
    expect(service.tokenCount, 0);
    expect(service.saved, isEmpty);
    expect(container.read(pushStatusProvider).state, PushState.denied);
  });

  test('سألنا قبل كده والنظام لسه رافض: مفيش سؤال تاني ولا تسجيل', () async {
    final _FakePushService service =
        _FakePushService(permission: PushPermission.denied);
    final _MemoryStorage storage = _MemoryStorage()
      ..bools['push.permission_asked'] = true;
    final ProviderContainer container = await _container(service, storage);

    await container.read(pushStatusProvider.notifier).autoRegister();

    expect(service.askCount, 0);
    expect(service.tokenCount, 0);
    expect(service.saved, isEmpty);
    expect(container.read(pushStatusProvider).state, PushState.denied);
  });

  // الراوتر بينادي autoRegister بعد الدخول. قبل الدخول مفيش صف يتكتب،
  // والحالة دي مش فشل — وإلا الكارت يقول «التوكن ما اتسجلش» وهو لسه ما حاولش.
  test('مفيش مستخدم مسجّل: idle مش failed', () async {
    final _FakePushService service = _FakePushService()..signedIn = false;
    final ProviderContainer container =
        await _container(service, _MemoryStorage());

    await container.read(pushStatusProvider.notifier).autoRegister();

    expect(container.read(pushStatusProvider).state, PushState.idle);
    expect(service.tokenCount, 0);
    expect(service.saved, isEmpty);
  });

  test('فشل حفظ التوكن ما بيخليش الحالة enabled — وبيقول السبب', () async {
    final _FakePushService service = _FakePushService(saveSucceeds: false);
    final ProviderContainer container =
        await _container(service, _MemoryStorage());

    await container.read(pushStatusProvider.notifier).autoRegister();

    final PushStatus status = container.read(pushStatusProvider);
    expect(status.isEnabled, isFalse);
    // قبل كده كانت تفضل idle والكارت يقول «فعّل» وكأن المستخدم هو السبب.
    expect(status.state, PushState.failed);
    expect(status.message, isNotNull);
  });

  test('مفيش توكن من فايربيز: الحالة failed مش idle', () async {
    final _FakePushService service = _FakePushService(tokenValue: null);
    final ProviderContainer container =
        await _container(service, _MemoryStorage());

    await container.read(pushStatusProvider.notifier).autoRegister();

    final PushStatus status = container.read(pushStatusProvider);
    expect(status.state, PushState.failed);
    expect(status.message, isNotNull);
  });

  test('فايربيز ما قامتش: الحالة notConfigured مش زر تفعيل', () async {
    final _FakePushService service = _FakePushService()..firebaseReady = false;
    final ProviderContainer container =
        await _container(service, _MemoryStorage());

    await container.read(pushStatusProvider.notifier).autoRegister();

    expect(container.read(pushStatusProvider).state, PushState.notConfigured);
    expect(service.tokenCount, 0);
    expect(service.saved, isEmpty);
  });

  // محمد: فعّل الإشعارات من إعدادات الموبايل والزر لسه ظاهر. الإصلاح إن
  // الحالة بتتعاد قراءتها، مش إنها بتتحسب مرة واحدة.
  test('الإذن اتفتح من إعدادات الموبايل: refresh بيخفي الزر', () async {
    final _FakePushService service = _FakePushService(
      permission: PushPermission.notAsked,
      permissionAfterAsking: PushPermission.denied,
    );
    final _MemoryStorage storage = _MemoryStorage();
    final ProviderContainer container = await _container(service, storage);

    await container.read(pushStatusProvider.notifier).autoRegister();
    expect(container.read(pushStatusProvider).state, PushState.denied);
    expect(service.saved, isEmpty);

    // المستخدم راح لإعدادات الموبايل وفعّل الإشعارات، ورجع للتطبيق.
    service.permission = PushPermission.granted;

    await container.read(pushStatusProvider.notifier).refresh();

    final PushStatus status = container.read(pushStatusProvider);
    expect(status.isEnabled, isTrue, reason: 'الإذن ممنوح دلوقتي');
    expect(service.saved.single.token, 'tok-1');
    expect(service.askCount, 1, reason: 'refresh مابيسألش تاني');
  });

  test('refresh على إذن لسه مش ممنوح ما بيسجّلش توكن', () async {
    final _FakePushService service =
        _FakePushService(permission: PushPermission.denied);
    final ProviderContainer container =
        await _container(service, _MemoryStorage());

    await container.read(pushStatusProvider.notifier).refresh();

    expect(container.read(pushStatusProvider).state, PushState.denied);
    expect(service.tokenCount, 0);
    expect(service.saved, isEmpty);
  });
}
