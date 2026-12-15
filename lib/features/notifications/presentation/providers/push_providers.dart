// lib/features/notifications/presentation/providers/push_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/network/supabase_client_provider.dart';
import '../../../../core/push/push_service.dart';
import '../../../../core/storage/preferences_storage.dart';

/// The push service, wired to the same Supabase client as the rest of the app.
final Provider<PushService> pushServiceProvider = Provider<PushService>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  return PushService(client);
});

/// Where the notification permission stands on this device.
enum PushState {
  /// This build cannot do push at all.
  unsupported,

  /// The browser cannot show notifications at all (an in-app browser).
  unsupportedBrowser,

  /// iOS opened in a Safari tab; Apple needs the site on the home screen.
  needsHomeScreen,

  /// iOS older than 16.4, which has no web push.
  iosTooOld,

  /// Push is possible but the Firebase configuration is incomplete.
  notConfigured,

  /// Ready to ask the user.
  idle,

  /// Asking the user, or waiting on Firebase.
  working,

  /// Permission granted and the token is stored.
  enabled,

  /// The browser or the phone refused.
  denied,

  /// Something failed; [PushStatus.message] says what.
  failed,
}

class PushStatus {
  const PushStatus(this.state, {this.message});

  final PushState state;
  final String? message;

  bool get isEnabled => state == PushState.enabled;
  bool get isBusy => state == PushState.working;
}

/// Drives the "turn on notifications" card and keeps the device token fresh.
///
/// The token is written on demand rather than at startup: a browser that has
/// not been granted permission has no token, and asking for one silently would
/// only produce a warning.
class PushController extends Notifier<PushStatus> {
  @override
  PushStatus build() {
    switch (ref.watch(pushServiceProvider).availability) {
      case PushAvailability.unsupported:
        return const PushStatus(PushState.unsupported);
      case PushAvailability.notConfigured:
        return const PushStatus(PushState.notConfigured);
      case PushAvailability.ready:
        // التسجيل بيبدأ لوحده بعد الدخول: الإذن لو ممنوح من قبل بيتسجل التوكن
        // على طول، ولو لسه ما اتسألش بنسأل مرة واحدة.
        Future<void>.microtask(autoRegister);
        return const PushStatus(PushState.idle);
    }
  }

  /// مفتاح «سألنا المستخدم قبل كده» في التخزين المحلي.
  static const String _askedKey = 'push.permission_asked';

  /// منع التسجيل من إنه يبدأ مرتين في نفس اللحظة: `build` بيكلّف بالتسجيل،
  /// والراوتر بينادي عليه بعد الدخول، والاتنين بيوصلوا لنافذة الإذن في نفس
  /// اللحظة قبل ما علم «سألنا» يتكتب — فالمستخدم يشوف طلبين ورا بعض.
  bool _autoRegistering = false;

  /// يسجّل الجهاز من غير ما يستنى المستخدم يدوس على الكارت.
  ///
  /// أندرويد 13+ مش بيعرض أي إشعار قبل ما التطبيق يطلب POST_NOTIFICATIONS،
  /// فبنطلبها أول دخول مرة واحدة وبعدها بنسجّل التوكن على طول. الرفض بيتحفظ
  /// فما بنزنّش على المستخدم كل مرة، والكارت بيفضل كطريق يدوي.
  ///
  /// [app] هو التطبيق اللي التوكن بتاعه: `hesaby` هنا و`rep` في تطبيق
  /// المندوب. فايربيز واحدة بتخدم الاتنين، فالسيرفر محتاج يعرف مصدر التوكن.
  Future<void> autoRegister({String app = 'hesaby'}) async {
    if (state.isBusy || _autoRegistering) return;
    _autoRegistering = true;
    try {
      final PushService service = ref.read(pushServiceProvider);
      final PushSupport support = await service.support();
      if (support != PushSupport.supported) {
        state = PushStatus(_stateFor(support));
        return;
      }

      PushPermission permission = await service.currentPermission();
      if (permission == PushPermission.notAsked) {
        if (await _permissionAskedBefore()) return;
        await _rememberPermissionAsked();
        permission = await service.requestPermission();
      }
      if (permission != PushPermission.granted) {
        state = PushStatus(
          permission == PushPermission.denied
              ? PushState.denied
              : PushState.idle,
        );
        return;
      }

      final String? token = await service.token();
      if (token == null || token.isEmpty) return;

      if (await service.registerToken(token: token, app: app)) {
        state = const PushStatus(PushState.enabled);
      }
    } finally {
      _autoRegistering = false;
    }
  }

  Future<bool> _permissionAskedBefore() async {
    try {
      final PreferencesStorage storage =
          await ref.read(preferencesStorageProvider.future);
      return (await storage.readBool(key: _askedKey)) ?? false;
    } on Object {
      return false;
    }
  }

  Future<void> _rememberPermissionAsked() async {
    try {
      final PreferencesStorage storage =
          await ref.read(preferencesStorageProvider.future);
      await storage.writeBool(key: _askedKey, value: true);
    } on Object {
      // مفيش تخزين: بنكمل. أسوأ حاجة إننا نسأل تاني في التشغيل الجاي.
    }
  }

  /// Asks for permission, gets the token and stores it for the signed-in user.
  ///
  /// [app] is the app the token belongs to: `hesaby` here, `rep` in the sales
  /// rep app. One Firebase project serves both, so the server needs to know
  /// which app a token came from.
  Future<void> enable({required String app}) async {
    if (state.isBusy || state.isEnabled) return;

    final PushService service = ref.read(pushServiceProvider);
    state = const PushStatus(PushState.working);

    final PushSupport support = await service.support();
    if (support != PushSupport.supported) {
      state = PushStatus(_stateFor(support));
      return;
    }

    final PushPermission permission = await service.requestPermission();
    if (permission == PushPermission.denied) {
      state = const PushStatus(PushState.denied);
      return;
    }
    if (permission == PushPermission.notAsked) {
      state = const PushStatus(
        PushState.failed,
        message: 'مقدرناش نطلب إذن الإشعارات من المتصفح.',
      );
      return;
    }

    final String? token = await service.token();
    if (token == null || token.isEmpty) {
      state = const PushStatus(
        PushState.failed,
        message: 'الإذن اتقبل بس مفيش توكن — جرّب تاني.',
      );
      return;
    }

    final bool saved = await service.registerToken(token: token, app: app);
    if (!saved) {
      state = const PushStatus(
        PushState.failed,
        message: 'الإذن اتقبل بس مقدرناش نسجّل الجهاز على السيرفر.',
      );
      return;
    }

    state = const PushStatus(PushState.enabled);
  }
}

/// Maps what the browser can do onto what the card shows.
PushState _stateFor(PushSupport support) {
  switch (support) {
    case PushSupport.supported:
      return PushState.idle;
    case PushSupport.notConfigured:
      return PushState.notConfigured;
    case PushSupport.needsHomeScreen:
      return PushState.needsHomeScreen;
    case PushSupport.iosTooOld:
      return PushState.iosTooOld;
    case PushSupport.unsupported:
      return PushState.unsupportedBrowser;
  }
}

final NotifierProvider<PushController, PushStatus> pushStatusProvider =
    NotifierProvider<PushController, PushStatus>(PushController.new);
