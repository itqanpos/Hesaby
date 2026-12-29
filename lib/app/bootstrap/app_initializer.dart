// lib/app/bootstrap/app_initializer.dart

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter/widgets.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/errors/error_handler.dart';
import '../../core/telemetry/frame_jank_reporter.dart';
import '../../core/telemetry/telemetry.dart';
import '../../core/utils/logger.dart';
import '../config/app_config.dart';
import '../config/app_constants.dart';

abstract final class AppInitializer {
  static Future<void> initialize(AppConfig config) async {
    WidgetsFlutterBinding.ensureInitialized();

    AppLogger.configure(verbose: config.isDevelopment);

    await initializeDateFormatting(AppConstants.defaultLocaleTag);

    _installErrorHandlers();

    // الخط العربي بيتسجّل مع المحرك **قبل** أول فريم، وبيتحمّل بالتوازي مع
    // Supabase مش بعده.
    //
    // على الويب أول فريم كان بيرسم قبل ما Cairo يوصل، فالعربي بيقع على Roboto
    // اللي مالهاش جليفات عربية وبيطلع مربعات فاضية في هيدر الشاشة لحد ما
    // المستخدم يعمل refresh (الخط بيكون في الكاش). الـpreload في index.html
    // بيفتح الطلب بدري، والانتظار هنا بيضمن إن أول فريم بيرسم بخط جاهز.
    final Future<void> fonts = _loadAppFonts();
    await _initializeSupabase(config);
    // على الويب الخط بيتحمّل من الشبكة، فانتظاره هو اللي بيضمن إن أول فريم
    // بيرسم بالعربي بدل مربعات فاضية (السبب الأصلي اللي فوق).
    //
    // على الموبايل والديسكتوب الخط جوه الحزمة نفسها — قراءة محلية ملهاش
    // لازمة نوقف أول فريم عليها، و`appFontEpoch` بيعيد الرسم لو اتأخرت.
    if (kIsWeb) {
      await fonts;
    } else {
      unawaited(fonts);
    }

    // نسخة التطبيق وتسجيل الجهاز: الاتنين في الخلفية ومش بيوقفوا الإقلاع.
    //
    // `warmUp` بيسأل المنصة عن نسخة التطبيق، وعلى الويب ده طلب شبكة. وأي
    // قراءة مباشرة لـ`Supabase.instance` هنا بترمي استثناء لو الـinitialize
    // اللي فوق فشل (فشله بيتبلع في try/catch)، والاستثناء ده كان بيقتل `main`
    // قبل `runApp`. `registerDevice` بتتحقق من الجاهزية بنفسها وبتتبلع فشلها.
    unawaited(Telemetry.warmUp());
    unawaited(Telemetry.registerDevice());

    // قياس التقطيع من الجهاز نفسه: توقيت كل إطار (build + raster) بيتجمّع
    // ويتبعت ملخص كل نافذة. مش بيتشغّل في debug، ومش بيوقف الإقلاع.
    FrameJankReporter.instance.start();

    AppLogger.info(
      'Hesabi initialised (environment: ${config.environment.name}, '
      'supabaseConfigured: ${config.isSupabaseConfigured}).',
    );
  }

  /// بينبض لما خط التطبيق يوصل **بعد** ما الإقلاع كمّل (شبكة بطيئة).
  ///
  /// `main` بيسمعه ويعيد بناء `HesabiApp`، فالنص بيترسم بالخط بدل ما يفضل
  /// مربعات لحد ما المستخدم يعمل refresh. إعادة البناء مش بتضيّع الحالة لأن
  /// نوع الودجت والمفتاح زي ما هما.
  static final ValueNotifier<int> appFontEpoch = ValueNotifier<int>(0);

  /// تحميل خط التطبيق (Cairo) وتسجيله قبل أول فريم.
  ///
  /// المهلة مقصودة: لو الخط اتأخر على شبكة بطيئة، الإقلاع بيكمّل عادي بدل ما
  /// التطبيق يعلّق على شاشة بيضا — وأول ما الخط يوصل بنعيد البناء عشان النص
  /// يظهر صح من غير refresh. فشل التحميل مش خطأ قاتل.
  static Future<void> _loadAppFonts() async {
    final FontLoader loader = FontLoader('Cairo')
      ..addFont(rootBundle.load('assets/fonts/Cairo-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/Cairo-Bold.ttf'));
    final Future<void> loading = loader.load();
    try {
      await loading.timeout(const Duration(seconds: 4));
    } on TimeoutException {
      AppLogger.warning(
        'Cairo font is not ready after 4s; starting the app and re-rendering '
        'when it lands.',
      );
      unawaited(
        loading.then((_) {
          appFontEpoch.value++;
        }).catchError((Object error) {
          AppLogger.warning('Cairo font preload failed: $error');
        }),
      );
    } on Object catch (error) {
      AppLogger.warning('Cairo font preload failed: $error');
    }
  }

  static void _installErrorHandlers() {
    FlutterError.onError = ErrorHandler.handleFlutterError;
    WidgetsBinding.instance.platformDispatcher.onError =
        ErrorHandler.handlePlatformError;
  }

  static Future<void> _initializeSupabase(AppConfig config) async {
    if (!config.isSupabaseConfigured) {
      AppLogger.warning(
        'Supabase credentials were not provided at build time. '
        'Skipping Supabase initialisation.',
      );
      return;
    }

    try {
      await Supabase.initialize(
        url: config.supabaseUrl,
        publishableKey: config.supabaseAnonKey,
        debug: config.isDevelopment,
      );
      AppLogger.info('Supabase client initialised.');
    } on Object catch (error, stackTrace) {
      ErrorHandler.handle(
        error,
        stackTrace,
        source: 'AppInitializer._initializeSupabase',
      );
    }
  }
}
