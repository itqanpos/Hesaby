// رندر شاشة «إعدادات الطابعة» على الويندوز — للفحص البصري فقط.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/core/network/network_status_provider.dart';
import 'package:hesabi/features/auth/presentation/providers/auth_provider.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/pos/domain/entities/printer_device.dart';
import 'package:hesabi/features/pos/presentation/pages/printer_settings_page.dart';
import 'package:hesabi/features/pos/data/services/printer_service.dart';
import 'package:hesabi/features/pos/presentation/providers/printer_providers.dart';
import 'package:hesabi/features/settings/domain/entities/company_settings.dart';
import 'package:hesabi/features/settings/presentation/providers/company_settings_providers.dart';

class _PreviewAuth extends AuthNotifier {
  @override
  AuthState build() => const AuthState.unauthenticated();
}

class _FakeCompanyContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        currentCompany: Company(
          id: 'co1',
          name: 'شركة اختبار — Instinct',
          currency: 'EGP',
          timezone: 'Africa/Cairo',
          isActive: true,
          subscriptionStatus: 'active',
          subscribedUntil: DateTime(2027, 6, 1),
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 1, 1),
        ),
      );
}

/// خدمة طابعة وهمية: بتبدأ غير متصلة، و`connect` بتنقلها لمتصل — عشان
/// الهارنس يغطّي مسار الاتصال نفسه، والصورة تطلع في الآخر بحالة «متصل».
class _FakePrinterService implements PrinterService {
  bool _connected = false;

  @override
  bool get isConnected => _connected;

  @override
  Future<bool> connect(PrinterDevice device) async {
    _connected = true;
    return true;
  }

  @override
  Future<void> disconnect() async {
    _connected = false;
  }

  @override
  Future<void> sendBytes(List<int> bytes) async {}

  @override
  Future<List<PrinterDevice>> getUsbDevices() async => <PrinterDevice>[];
}

class _FakeSavedPrinter extends SavedPrinterNotifier {
  @override
  Future<SavedPrinter?> build() async => const SavedPrinter(
        name: 'XP-58 Thermal',
        address: 'USB001',
        connectionType: PrinterConnectionType.usb,
      );
}

class _FakeSettings extends CompanySettingsNotifier {
  @override
  Future<CompanySettings> build() async => CompanySettings(
        companyId: 'co1',
        defaultTaxRate: 14,
        maxDiscountPercent: 20,
        allowSaleWithoutStock: true,
        allowCreditSale: false,
        receiptFooter: 'شكرًا لتعاملكم معنا',
        printFontScale: 1,
        printFontWeight: PrintFontWeight.normal,
        printFontScaleA4: 1,
        printDirectEnabled: true,
        showTaxNumberOnPrint: true,
        showCommercialRegisterOnPrint: false,
        showCurrencySymbol: true,
        showQrOnPrint: true,
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );
}

const _teal = Color(0xff0f7b6c);

void main() {
  testWidgets('preview printer settings desktop', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1366, 768);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() async {
      await (FontLoader('Cairo')
            ..addFont(File('assets/fonts/Cairo-Regular.ttf')
                .readAsBytes()
                .then(ByteData.sublistView))
            ..addFont(File('assets/fonts/Cairo-Bold.ttf')
                .readAsBytes()
                .then(ByteData.sublistView)))
          .load();
      await (FontLoader('MaterialIcons')
            ..addFont(File('build/unit_test_assets/fonts/MaterialIcons-Regular.otf')
                .readAsBytes()
                .then(ByteData.sublistView)))
          .load();
    });

    final GlobalKey key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: ProviderScope(
        overrides: <Override>[
          authProvider.overrideWith(_PreviewAuth.new),
          networkStatusStreamProvider
              .overrideWith((Ref ref) => const Stream<NetworkStatus>.empty()),
          companyContextProvider.overrideWith(_FakeCompanyContext.new),
          savedPrinterProvider.overrideWith(_FakeSavedPrinter.new),
          printerServiceProvider.overrideWithValue(_FakePrinterService()),
          companySettingsProvider.overrideWith(_FakeSettings.new),
        ],
        child: MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const <Locale>[Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            fontFamily: 'Cairo',
            colorScheme: ColorScheme.fromSeed(seedColor: _teal)
                .copyWith(surface: Colors.white),
            scaffoldBackgroundColor: const Color(0xfff5f7f7),
          ),
          home: const PrinterSettingsPage(),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // الصفحة بتعمل `_autoConnect()` في initState، فالاتصال بيحصل لوحده بعد
    // أول frame. مش بنحاول ندوس زر «الاتصال بالطابعة» لأنه بيكون اتحوّل
    // خلاص؛ بنأكّد إن الاتصال حصل والزر بقى «طباعة تجريبية».
    expect(find.text('طباعة تجريبية'), findsOneWidget);
    expect(find.text('الاتصال بالطابعة'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.runAsync(() async {
      final RenderRepaintBoundary boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final ui.Image image = await boundary.toImage();
      final ByteData? bytes =
          await image.toByteData(format: ui.ImageByteFormat.png);
      await File('/downloads/printer-settings-desktop-real.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
    debugDefaultTargetPlatformOverride = null;
  });
}
