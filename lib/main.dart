// lib/main.dart
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/bootstrap/app_initializer.dart';
import 'app/config/app_config.dart';
import 'core/push/push_background_handler.dart';
import 'core/utils/logger.dart';

Future<void> main() async {
  final AppConfig config = AppConfig.fromEnvironment();

  await AppInitializer.initialize(config);

  // تسجيل هاندلر الخلفية **بعد** الإقلاع، مش قبله.
  //
  // `FirebaseMessaging.onBackgroundMessage` بيتكلم مع قناة البلجن وبيسأل
  // `Firebase.app()` — ولو الـbinding لسه ما اتظبطش أو Firebase ما قامتش،
  // الاستثناء بيرمي جوه `main` قبل `runApp` فالتطبيق يفضل على شاشة اللوجو
  // للأبد (ده اللي حصل في بناء ٨٨٨). كل حاجة هنا محاطة بـtry/catch وبحد
  // زمني: البوش مايوقفش فتح التطبيق أبدًا.
  await _registerPushBackgroundHandler();

  runApp(
    ProviderScope(
      overrides: <Override>[appConfigProvider.overrideWithValue(config)],
      // لو خط التطبيق وصل بعد ما الإقلاع كمّل، `appFontEpoch` بينبض وبناكل
      // الشجرة تتبني تاني فالنص يترسم بالخط بدل ما يفضل مربعات. النوع
      // والمفتاح زي ما هما، فالحالة (التنقل، الودجت الـstateful) بتفضل.
      child: ValueListenableBuilder<int>(
        valueListenable: AppInitializer.appFontEpoch,
        builder: (BuildContext context, int epoch, Widget? child) {
          // ignore: prefer_const_constructors — لازم نسخة جديدة عشان إعادة
          // البناء تحصل؛ `const` هيرجّع نفس الـinstance وFlutter هيتخطى الشجرة.
          return HesabiApp();
        },
      ),
    ),
  );
}

/// بيسجّل هاندلر إشعارات الخلفية من غير ما يخاطر بإقلاع التطبيق.
///
/// أندرويد بيشغّل الهاندلر في isolate لوحده، فالتسجيل لازم يحصل في كل تشغيل —
/// بس فشله أو تعليقه مايصحّش يمنع `runApp`.
Future<void> _registerPushBackgroundHandler() async {
  if (kIsWeb) return;
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp().timeout(const Duration(seconds: 5));
    }
    FirebaseMessaging.onBackgroundMessage(pushBackgroundHandler);
  } on Object catch (error, stackTrace) {
    AppLogger.warning('Push background handler was not registered: $error');
    if (error is Error) {
      AppLogger.error('Push background handler failed.', error, stackTrace);
    }
  }
}
