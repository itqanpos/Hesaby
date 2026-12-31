// lib/main.dart
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/bootstrap/app_initializer.dart';
import 'app/config/app_config.dart';
import 'core/push/push_background_handler.dart';

Future<void> main() async {
  final AppConfig config = AppConfig.fromEnvironment();

  // لازم قبل `runApp`: أندرويد بيشغّل الهاندلر في isolate لوحده لما إشعار
  // يوصل والتطبيق في الخلفية أو مقفول.
  if (!kIsWeb) {
    FirebaseMessaging.onBackgroundMessage(pushBackgroundHandler);
  }

  await AppInitializer.initialize(config);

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
