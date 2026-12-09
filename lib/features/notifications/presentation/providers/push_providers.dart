// lib/features/notifications/presentation/providers/push_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/network/supabase_client_provider.dart';
import '../../../../core/push/push_service.dart';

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
        // The permission may already be granted from a previous visit; check
        // without prompting so the card does not come back after a reload.
        Future<void>.microtask(_restoreRegistration);
        return const PushStatus(PushState.idle);
    }
  }

  /// Re-registers the device when the browser already allows notifications.
  ///
  /// Silent by design: no prompt, and a failure leaves the card in place for
  /// the user to press.
  Future<void> _restoreRegistration() async {
    final PushService service = ref.read(pushServiceProvider);
    final PushSupport support = await service.support();
    if (support != PushSupport.supported) {
      state = PushStatus(_stateFor(support));
      return;
    }
    if (await service.currentPermission() != PushPermission.granted) return;

    final String? token = await service.token();
    if (token == null || token.isEmpty) return;

    if (await service.registerToken(token: token, app: 'hesaby')) {
      state = const PushStatus(PushState.enabled);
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
