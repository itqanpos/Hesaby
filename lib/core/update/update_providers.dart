// lib/core/update/update_providers.dart
//
// حالة التحديث للتطبيق كله: التحقق، التحميل، والتثبيت.

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_release.dart';
import 'windows_update_service.dart';

final Provider<WindowsUpdateService> windowsUpdateServiceProvider =
    Provider<WindowsUpdateService>((Ref ref) => WindowsUpdateService());

/// هل ميزة التحديث الذاتي متاحة على المنصة دي؟
///
/// ويندوز بس: أندرويد بيحدّث نفسه من المتجر/الـAPK، والويب بيتحدّث بالريفريش.
bool get selfUpdateSupported => !kIsWeb && Platform.isWindows;

@immutable
class UpdateState {
  const UpdateState({
    this.release,
    this.checking = false,
    this.installing = false,
    this.progress,
    this.error,
    this.checked = false,
    this.upToDateBuild,
  });

  /// الإصدار الأحدث المتاح، لو فيه.
  final AppRelease? release;

  final bool checking;
  final bool installing;

  /// تقدّم التحميل 0..1.
  final double? progress;

  /// فشل التحقق أو التثبيت — رسالة جاهزة للعرض.
  final String? error;

  /// تم التحقق مرة على الأقل (عشان نعرض «أنت على آخر إصدار»).
  final bool checked;

  /// رقم البناء الشغال وقت آخر تحقق ناجح.
  final int? upToDateBuild;

  bool get hasUpdate => release != null;

  UpdateState copyWith({
    AppRelease? release,
    bool clearRelease = false,
    bool? checking,
    bool? installing,
    double? progress,
    bool clearProgress = false,
    String? error,
    bool clearError = false,
    bool? checked,
    int? upToDateBuild,
  }) {
    return UpdateState(
      release: clearRelease ? null : (release ?? this.release),
      checking: checking ?? this.checking,
      installing: installing ?? this.installing,
      progress: clearProgress ? null : (progress ?? this.progress),
      error: clearError ? null : (error ?? this.error),
      checked: checked ?? this.checked,
      upToDateBuild: upToDateBuild ?? this.upToDateBuild,
    );
  }
}

/// رسالة عربية لكل نوع فشل.
String updateFailureMessage(WindowsUpdateFailure kind) {
  switch (kind) {
    case WindowsUpdateFailure.network:
      return 'تعذّر الوصول لخادم التحديثات. تحقق من الاتصال وحاول تاني.';
    case WindowsUpdateFailure.unavailable:
      return 'خادم التحديثات مش متاح دلوقتي. جرّب بعد شوية.';
    case WindowsUpdateFailure.badResponse:
      return 'رد غير متوقع من خادم التحديثات.';
    case WindowsUpdateFailure.download:
      return 'التحميل وقف في النص. جرّب تاني.';
    case WindowsUpdateFailure.corrupt:
      return 'الملف اللي اتنزّل تالف. جرّب تاني.';
    case WindowsUpdateFailure.extract:
      return 'تعذّر فك ضغط التحديث.';
    case WindowsUpdateFailure.install:
      return 'تعذّر تشغيل التحديث.';
  }
}

class WindowsUpdateController extends AsyncNotifier<UpdateState> {
  @override
  Future<UpdateState> build() async => const UpdateState();

  WindowsUpdateService get _service => ref.read(windowsUpdateServiceProvider);

  /// يتحقق من آخر إصدار. `silent` بيخفي حالة «جارٍ التحقق» (للتحقق التلقائي
  /// عند فتح التطبيق) لكنه بيحفظ النتيجة زي العادي.
  Future<void> check({bool silent = false}) async {
    if (!selfUpdateSupported) return;
    final UpdateState current = state.valueOrNull ?? const UpdateState();
    if (current.checking || current.installing) return;

    state = AsyncData<UpdateState>(
      current.copyWith(checking: !silent, clearError: true),
    );
    try {
      final AppRelease? release = await _service.checkForUpdate();
      final int build = await _service.currentBuild();
      state = AsyncData<UpdateState>(
        UpdateState(
          release: release,
          checked: true,
          upToDateBuild: build,
        ),
      );
    } on WindowsUpdateException catch (error) {
      state = AsyncData<UpdateState>(
        current.copyWith(
          checking: false,
          checked: true,
          error: updateFailureMessage(error.kind),
        ),
      );
    } on Object {
      state = AsyncData<UpdateState>(
        current.copyWith(
          checking: false,
          checked: true,
          error: updateFailureMessage(WindowsUpdateFailure.network),
        ),
      );
    }
  }

  /// ينزّل التحديث، يفكّه، ويشغّل سكربت الاستبدال. التطبيق بيقفل في الآخر.
  ///
  /// بيرجع `true` لو السكربت اشتغل (وبعدها التطبيق بيخرج)، و`false` لو فيه
  /// فشل اتسجّل في الحالة.
  /// إلغاء التنزيل من المستخدم.
  ///
  /// بيوقف العملية المساعدة، وبيرجّع الحالة لشكلها قبل التنزيل — الشاشة
  /// بترجع تعرض «تحديث الآن» بدل شريط واقف.
  void cancelInstall() {
    _service.cancel();
    final UpdateState current = state.valueOrNull ?? const UpdateState();
    state = AsyncData<UpdateState>(
      current.copyWith(installing: false, clearProgress: true),
    );
  }

  Future<bool> install() async {
    final UpdateState current = state.valueOrNull ?? const UpdateState();
    final AppRelease? release = current.release;
    if (!selfUpdateSupported || release == null) return false;
    if (current.installing) return false;

    state = AsyncData<UpdateState>(
      current.copyWith(installing: true, clearError: true, progress: 0),
    );
    try {
      final File zip = await _service.download(
        release,
        onProgress: (UpdateDownloadProgress p) {
          final UpdateState now = state.valueOrNull ?? current;
          state = AsyncData<UpdateState>(
            now.copyWith(progress: p.fraction),
          );
        },
      );
      final Directory payload = await _service.extract(zip);
      final Directory installDir = File(Platform.resolvedExecutable).parent;
      final String executableName =
          Platform.resolvedExecutable.split(Platform.pathSeparator).last;
      await _service.launchInstaller(
        payload: payload,
        installDir: installDir,
        executableName: executableName,
      );
      // السكربت شغال ومستني العملية تقفل؛ بنقفل إحنا الأول.
      exit(0);
    } on WindowsUpdateException catch (error) {
      state = AsyncData<UpdateState>(
        current.copyWith(
          installing: false,
          clearProgress: true,
          error: updateFailureMessage(error.kind),
        ),
      );
      return false;
    } on Object {
      state = AsyncData<UpdateState>(
        current.copyWith(
          installing: false,
          clearProgress: true,
          error: updateFailureMessage(WindowsUpdateFailure.install),
        ),
      );
      return false;
    }
  }
}

final AsyncNotifierProvider<WindowsUpdateController, UpdateState>
    windowsUpdateProvider =
    AsyncNotifierProvider<WindowsUpdateController, UpdateState>(
  WindowsUpdateController.new,
);
