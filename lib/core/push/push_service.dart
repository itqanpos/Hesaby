// lib/core/push/push_service.dart

import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/logger.dart';
import 'platform/notification_channel.dart';
import 'platform/web_push_platform.dart';
import 'push_config.dart';

/// What the device can do about push right now.
enum PushAvailability {
  /// The platform has no push support in this build.
  unsupported,

  /// Push is possible but the Firebase configuration is incomplete.
  notConfigured,

  /// Push is ready to ask the user for permission.
  ready,
}

/// What this browser can do about web push.
enum PushSupport {
  /// Ready to ask.
  supported,

  /// Firebase configuration is incomplete.
  notConfigured,

  /// iOS opened in a Safari tab: Apple only allows push to a site added to
  /// the home screen and running standalone.
  needsHomeScreen,

  /// iOS older than 16.4, which has no web push at all.
  iosTooOld,

  /// An in-app browser or a browser without the notification APIs.
  unsupported,
}

/// The outcome of asking the user to allow notifications.
enum PushPermission {
  granted,
  denied,
  notAsked,
}

/// Talks to Firebase Cloud Messaging and keeps the device token in Supabase.
///
/// The token is what the server pushes to, so it is stored per user rather
/// than per company: the same person may work in more than one company and
/// should get the alerts of whichever one they are signed into.
class PushService {
  PushService(this._client);

  final SupabaseClient? _client;

  bool _initialised = false;
  bool _initialising = false;

  /// بيتنادى لما المستخدم يدوس على إشعار (من البلجن المحلي). التطبيق بيوصّله
  /// بفتح صفحة الإشعارات.
  static void Function(String? payload)? onNotificationTap;

  /// مستمع `onMessage` بيتسجل مرة واحدة.
  bool _foregroundListening = false;

  /// مستمع `onTokenRefresh` بيتسجل مرة واحدة لكل عمر التطبيق.
  bool _tokenRefreshListening = false;

  /// آخر تطبيق سجّل توكن على الجهاز ده. فايربيز واحدة بتخدم حسابي والمندوب،
  /// والسيرفر محتاج يعرف التوكن لمين، فالتجديد بيروح لنفس التطبيق.
  String _lastApp = 'hesaby';

  /// Where the app stores tokens. Created by
  /// `supabase/migrations/202612090003_device_tokens.sql`.
  static const String tableName = 'device_tokens';

  PushAvailability get availability {
    if (!kIsWeb) {
      // Firebase Messaging is wired for Android and iOS only. A Windows,
      // Linux or macOS build has no push channel at all, so it must not
      // promise one: the «فعّل الإشعارات» card would be a dead button there.
      switch (defaultTargetPlatform) {
        case TargetPlatform.android:
        case TargetPlatform.iOS:
          // Android reads its configuration from google-services.json, so
          // the build either has it or the app cannot start Firebase at all.
          return PushAvailability.ready;
        default:
          return PushAvailability.unsupported;
      }
    }
    return PushConfig.hasWebConfig
        ? PushAvailability.ready
        : PushAvailability.notConfigured;
  }

  /// Initialises Firebase once. Safe to call from every screen.
  Future<bool> ensureInitialised() async {
    if (_initialised) return true;
    if (_initialising) return false;
    if (availability != PushAvailability.ready) return false;

    _initialising = true;
    try {
      if (Firebase.apps.isEmpty) {
        if (kIsWeb) {
          await Firebase.initializeApp(
            options: const FirebaseOptions(
              apiKey: PushConfig.webApiKey,
              appId: PushConfig.webAppId,
              messagingSenderId: PushConfig.messagingSenderId,
              projectId: PushConfig.projectId,
              authDomain: PushConfig.authDomain,
              storageBucket: PushConfig.storageBucket,
            ),
          );
        } else {
          await Firebase.initializeApp();
        }
      }
      // Android drops a push that names a channel the app never created,
      // so the channel exists before the first token is even registered.
      await ensureNotificationChannel();
      // الإشعارات المحلية قبل أي مستمع: من غيرها الإشعار اللي بيوصل
      // والتطبيق مفتوح بيتسلم ومحدش بيرسمه.
      await initLocalNotifications(onNotificationTap);
      _listenForegroundMessages();
      _listenForTokenRefresh();
      _initialised = true;
      AppLogger.info('Firebase initialised for push notifications.');
      return true;
    } on Object catch (error, stackTrace) {
      AppLogger.error('Firebase could not be initialised.', error, stackTrace);
      return false;
    } finally {
      _initialising = false;
    }
  }

  /// الإشعارات اللي بتوصل والتطبيق في المقدمة.
  ///
  /// فايربيز على أندرويد/iOS مابيعرضش إشعار من نفسه في الحالة دي — بيبعت
  /// الرسالة للتطبيق بس. فبنعرضها إحنا كإشعار محلي على نفس القناة، وضغطتها
  /// بتفتح صفحة الإشعارات.
  void _listenForegroundMessages() {
    if (_foregroundListening || kIsWeb) return;
    _foregroundListening = true;
    try {
      FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
        final ({String title, String body}) text = notificationText(message);
        await showLocalNotification(
          title: text.title,
          body: text.body,
          payload: message.data['route']?.toString(),
        );
      });
      // دوسة على إشعار والتطبيق في الخلفية.
      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        onNotificationTap?.call(message.data['route']?.toString());
      });
      // التطبيق اتفتح من إشعار وهو مقفول تمامًا.
      unawaited(FirebaseMessaging.instance.getInitialMessage().then(
        (RemoteMessage? message) {
          if (message == null) return;
          onNotificationTap?.call(message.data['route']?.toString());
        },
        onError: (Object error) {
          AppLogger.warning('Initial push message could not be read: $error');
        },
      ));
    } on Object catch (error) {
      AppLogger.warning('Foreground push listener failed: $error');
    }
  }

  /// يتابع تجديد فايربيز للتوكن.
  ///
  /// من غير المستمع ده، الصف في `device_tokens` بيفضل شايل توكن قديم بعد ما
  /// فايربيز تبدّله، والسيرفر يبعت على توكن ميت. الفشل هنا بيتسجل ومش بيرمي.
  void _listenForTokenRefresh() {
    if (_tokenRefreshListening) return;
    _tokenRefreshListening = true;
    try {
      FirebaseMessaging.instance.onTokenRefresh.listen((String token) async {
        if (token.isEmpty) return;
        await registerToken(token: token, app: _lastApp);
      });
    } on Object catch (error) {
      AppLogger.warning('Push token refresh could not be watched: $error');
    }
  }

  /// Whether this browser can do web push, and why not when it cannot.
  ///
  /// Firebase is started first on purpose: `isSupported()` is answered by the
  /// Firebase messaging script, and asking before that script is loaded
  /// reports "unsupported" on every browser, iOS included.
  Future<PushSupport> support() async {
    if (!kIsWeb) {
      // أندرويد بياخد إعداده من `google-services.json` وقت البناء. لو
      // فايربيز ما قامتش، مفيش إذن يتقري ومفيش توكن يتولد — فالحالة الصح
      // «الإعداد ناقص»، مش «جاهز للتفعيل». قبل كده كانت بترجّع `supported`
      // من غير ما تجرّب، و`currentPermission` كانت بتحوّل فشل الإقلاع لـ
      // «لسه ما سألناش» — فالزر يفضل ظاهر للأبد وإحنا بنقول للمستخدم دوس.
      return await ensureInitialised()
          ? PushSupport.supported
          : PushSupport.notConfigured;
    }
    if (!PushConfig.hasWebConfig) return PushSupport.notConfigured;
    if (!await ensureInitialised()) return PushSupport.notConfigured;

    bool firebaseSaysSupported = false;
    try {
      firebaseSaysSupported = await FirebaseMessaging.instance.isSupported();
    } on Object catch (error) {
      AppLogger.warning('Firebase could not answer isSupported: $error');
    }
    if (firebaseSaysSupported) return PushSupport.supported;

    final WebPushPlatform platform = readWebPushPlatform();
    if (platform.isIos) {
      // Safari in a tab never gets push, whatever the version: Apple requires
      // the site to be on the home screen and opened standalone.
      if (!platform.isStandalone) return PushSupport.needsHomeScreen;
      if (!platform.hasPushManager || !platform.hasNotificationApi) {
        return PushSupport.iosTooOld;
      }
    }
    return PushSupport.unsupported;
  }

  /// The permission as it already stands, without asking the user.
  ///
  /// Used at startup so a browser that was allowed last time does not have to
  /// show the "turn on notifications" card again.
  Future<PushPermission> currentPermission() async {
    if (!await ensureInitialised()) return PushPermission.notAsked;

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      // أندرويد: الحالة الحقيقية هي «التطبيق مسموح له ينبّه» في النظام، مش
      // مجرد إذن وقت التشغيل. المستخدم ممكن يقفل الإشعارات من إعدادات
      // الموبايل بعد ما وافق، وساعتها فايربيز بترجّع denied برضه.
      final bool? enabled = await androidNotificationsEnabled();
      if (enabled != null) {
        return enabled ? PushPermission.granted : PushPermission.denied;
      }
    }

    try {
      final NotificationSettings settings =
          await FirebaseMessaging.instance.getNotificationSettings();
      switch (settings.authorizationStatus) {
        case AuthorizationStatus.authorized:
        case AuthorizationStatus.provisional:
          return PushPermission.granted;
        case AuthorizationStatus.denied:
        case AuthorizationStatus.deniedPermanently:
          return PushPermission.denied;
        case AuthorizationStatus.notDetermined:
          return PushPermission.notAsked;
      }
    } on Object catch (error) {
      AppLogger.warning('Could not read the push permission: $error');
      return PushPermission.notAsked;
    }
  }

  /// Asks the browser or the phone for permission. Returns the answer.
  Future<PushPermission> requestPermission() async {
    if (!await ensureInitialised()) return PushPermission.notAsked;

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      // أندرويد 13+: POST_NOTIFICATIONS إذن وقت تشغيل، ولازم يتطلب من
      // التطبيق. من غير الطلب ده النظام بيرجّع denied من الأول، والتوكن
      // ما بيتسجلش أصلاً — وده اللي كان بيوقف إشعارات الموبايل.
      final bool? granted = await requestAndroidNotificationPermission();
      if (granted != null) {
        return granted ? PushPermission.granted : PushPermission.denied;
      }
      // البلجن ما جاوبش: بنكمّل على مسار فايربيز.
    }

    try {
      final NotificationSettings settings =
          await FirebaseMessaging.instance.requestPermission();
      switch (settings.authorizationStatus) {
        case AuthorizationStatus.authorized:
        case AuthorizationStatus.provisional:
          return PushPermission.granted;
        case AuthorizationStatus.denied:
        case AuthorizationStatus.deniedPermanently:
          return PushPermission.denied;
        case AuthorizationStatus.notDetermined:
          return PushPermission.notAsked;
      }
    } on Object catch (error) {
      AppLogger.warning('Push permission request failed: $error');
      return PushPermission.notAsked;
    }
  }

  /// The current device token, registering the device for push first when the
  /// platform needs it.
  Future<String?> token() async {
    if (!await ensureInitialised()) return null;

    try {
      if (kIsWeb) {
        if (!PushConfig.hasWebPushConfig) {
          AppLogger.warning(
            'Web push needs a VAPID key before a token can be requested.',
          );
          return null;
        }
        // The replacement API needs a stream listener; this path asks once.
        // The worker is registered here instead of being left to the plugin:
        // its default path is `/firebase-messaging-sw.js` at the origin root,
        // and this app is served from a sub-path, where that URL is a 404.
        // ignore: deprecated_member_use
        return await FirebaseMessaging.instance.getToken(
          vapidKey: PushConfig.vapidKey,
          serviceWorkerScriptPath: webServiceWorkerPath(),
        );
      }
      // ignore: deprecated_member_use
      return await FirebaseMessaging.instance.getToken();
    } on Object catch (error) {
      AppLogger.warning('Could not read the push token: $error');
      return null;
    }
  }

  /// هل فيه مستخدم مسجّل؟ التوكن بيتكتب لصاحب الجلسة، فمن غير مستخدم مفيش
  /// صف يتكتب — والحالة ما تتغيّرش بدل ما تتسجل «فشل» على الفاضي.
  bool get hasSignedInUser => _client?.auth.currentUser != null;

  /// Stores the token for the signed-in user so the server knows where to
  /// send. Returns false when the row could not be written.
  Future<bool> registerToken({
    required String token,
    required String app,
  }) async {
    final SupabaseClient? client = _client;
    if (client == null || token.isEmpty) return false;

    final User? user = client.auth.currentUser;
    if (user == null) {
      AppLogger.warning('No signed-in user; push token not registered.');
      return false;
    }

    _lastApp = app;

    // التوكن بيسجّل من خلال دالة على القاعدة، مش بكتابة مباشرة على الجدول:
    // توكن فايربيز واحد للجهاز، ولو الجهاز ده دخل عليه حساب تاني قبل كده
    // الصف بقى ملك الحساب القديم، و`upsert` من الحساب الجديد بيرفضه RLS
    // («new row violates row-level security policy») — فالتوكن يفضل
    // ما اتسجلش للأبد مهما دوس «جرّب تاني». الدالة بتنقل ملكية التوكن
    // للحساب اللي داخل دلوقتي.
    try {
      await client.rpc<dynamic>(
        'register_device_token',
        params: <String, dynamic>{
          'p_token': token,
          'p_platform': kIsWeb ? 'web' : 'android',
          'p_app': app,
        },
      );
      AppLogger.info('Push token registered for ${kIsWeb ? 'web' : 'android'}.');
      return true;
    } on Object catch (error) {
      // قاعدة لسه ما اترقّت (الدالة مش موجودة): بنرجع للكتابة المباشرة.
      if (!_looksLikeMissingFunction(error)) {
        AppLogger.warning('Push token could not be stored: $error');
        return false;
      }
    }

    try {
      await client.from(tableName).upsert(
        <String, dynamic>{
          'user_id': user.id,
          'token': token,
          'platform': kIsWeb ? 'web' : 'android',
          'app': app,
          'last_seen_at': DateTime.now().toUtc().toIso8601String(),
        },
        onConflict: 'token',
      );
      AppLogger.info(
          'Push token registered for ${kIsWeb ? 'web' : 'android'}.');
      return true;
    } on Object catch (error) {
      AppLogger.warning('Push token could not be stored: $error');
      return false;
    }
  }

  /// هل الفشل معناه إن دالة التسجيل مش موجودة على القاعدة؟
  bool _looksLikeMissingFunction(Object error) {
    final String text = error.toString().toLowerCase();
    return text.contains('could not find the function') ||
        text.contains('pgrst202') ||
        text.contains('does not exist');
  }

  /// يفتح إعدادات إشعارات التطبيق في النظام.
  ///
  /// أندرويد ما بيعرضش نافذة الإذن تاني بعد رفض دائم، فده الطريق الوحيد
  /// لتفعيلها من جديد.
  Future<bool> openNotificationSettings() async {
    if (kIsWeb) return false;
    if (defaultTargetPlatform != TargetPlatform.android) return false;
    return openAndroidNotificationSettings();
  }

  /// Removes the token on sign-out so a shared device stops receiving alerts
  /// for the user who left.
  Future<void> unregisterToken(String token) async {
    final SupabaseClient? client = _client;
    if (client == null || token.isEmpty) return;
    try {
      await client.from(tableName).delete().eq('token', token);
    } on Object catch (error) {
      AppLogger.warning('Push token could not be removed: $error');
    }
  }

  /// Stops the token from being used, then forgets it.
  Future<void> disable() async {
    try {
      if (_initialised) {
        // ignore: deprecated_member_use
        await FirebaseMessaging.instance.deleteToken();
      }
    } on Object catch (error) {
      AppLogger.warning('Push token could not be deleted: $error');
    }
  }
}

/// عنوان ونص الإشعار: من حمولة الإشعار الرسمية، وإلا من `data`.
///
/// دالة عادية (مش في الكلاس) عشان تتستخدم في هاندلر الخلفية كمان، وتتختبر
/// من غير فايربيز.
({String title, String body}) notificationText(RemoteMessage message) {
  final String title = (message.notification?.title ??
          message.data['title']?.toString() ??
          '')
      .trim();
  final String body = (message.notification?.body ??
          message.data['body']?.toString() ??
          '')
      .trim();
  return (
    title: title.isEmpty ? 'حسابي' : title,
    body: body,
  );
}
