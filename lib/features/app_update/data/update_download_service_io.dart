// تنزيل الـAPK على الجهاز مع نسبة تقدم وإلغاء — في الخلفية كمان.
//
// قبل كده كان التنزيل بيجري في الـmain isolate بـ`http`: أندرويد بيوقف
// التطبيق لما يروح للخلفية أو الشاشة تقفل، فملف ٧٧ ميجا مكانش بيكمل.
// دلوقتي التنزيل بيتنفّذ في خدمة أمامية (foreground service) عن طريق
// `background_downloader`، فبيكمل والشاشة مطفية، وبيبان إشعار فيه النسبة
// وزرار إلغاء.

import 'dart:async';
import 'dart:io';

import 'package:background_downloader/background_downloader.dart';

import '../../../../core/utils/logger.dart';
import 'update_size_check.dart';

class UpdateDownloadResult {
  const UpdateDownloadResult({this.filePath, this.failed, this.cancelled = false});

  final String? filePath;
  final String? failed;
  final bool cancelled;

  bool get ok => filePath != null;
}

class UpdateDownloadService {
  UpdateDownloadService();

  /// مجلد التنزيل جوه مجلد التطبيق المؤقت.
  static const String _directory = 'app_update';

  /// المجموعة اللي بتميّز تنزيل التحديث عن أي تنزيل تاني في التطبيق.
  static const String _group = 'app_update';

  DownloadTask? _task;
  bool _cancelled = false;

  bool get isSupported => true;

  /// بينزّل [url] ويرجّع مسار الملف.
  ///
  /// [onProgress] بياخد (المستلم، الإجمالي). الإجمالي بييجي من الخادم لو
  /// بعته، وإلا من حجم الإصدار المسجّل، وإلا بنبعت نسبة من ١٠٠٠ عشان
  /// الشريط يفضل شغال.
  Future<UpdateDownloadResult> download({
    required String url,
    required String fileName,
    int? expectedBytes,
    void Function(int received, int? total)? onProgress,
  }) async {
    _cancelled = false;

    final DownloadTask task = DownloadTask(
      url: url,
      filename: fileName,
      directory: _directory,
      baseDirectory: BaseDirectory.applicationSupport,
      group: _group,
      updates: Updates.statusAndProgress,
      retries: 2,
      allowPause: false,
      displayName: 'تحديث حسابي',
    );
    _task = task;

    try {
      // إشعار التقدم: النسبة بتتحدّث من الخدمة نفسها، و«إلغاء» بيوقف التنزيل.
      FileDownloader().configureNotification(
        running: const TaskNotification(
          'بيتم تنزيل التحديث',
          'سيب التطبيق في الخلفية — التنزيل بيكمل',
        ),
        complete: const TaskNotification(
          'تم تنزيل التحديث',
          'افتح التطبيق لتثبيت الإصدار الجديد',
        ),
        error: const TaskNotification(
          'فشل تنزيل التحديث',
          'افتح التطبيق وحاول تاني',
        ),
        canceled: const TaskNotification(
          'تم إلغاء تنزيل التحديث',
          '',
        ),
        progressBar: true,
      );

      final TaskStatusUpdate update = await FileDownloader().download(
        task,
        onProgress: (double progress) {
          if (progress < 0) return;
          final int? total = expectedBytes;
          if (total != null && total > 0) {
            onProgress?.call((progress * total).round(), total);
          } else {
            // مفيش حجم معروف: بنبعت النسبة على مقياس ١٠٠٠ والواجهة بتحسبها.
            onProgress?.call((progress * 1000).round(), 1000);
          }
        },
      );

      if (_cancelled || update.status == TaskStatus.canceled) {
        await _deletePartial(task);
        return const UpdateDownloadResult(cancelled: true);
      }

      if (update.status != TaskStatus.complete) {
        final String reason = update.exception?.description ??
            'تعذّر تنزيل التحديث (${update.status.name}).';
        await _deletePartial(task);
        return UpdateDownloadResult(failed: reason);
      }

      final String path = await task.filePath();
      final File file = File(path);
      if (!await file.exists()) {
        return const UpdateDownloadResult(
          failed: 'تعذّر تنزيل التحديث. جرّب تاني.',
        );
      }

      final String? sizeError = downloadSizeError(
        received: await file.length(),
        serverTotal: update.responseHeaders == null
            ? null
            : int.tryParse(update.responseHeaders!['content-length'] ?? ''),
        expectedBytes: expectedBytes,
      );
      if (sizeError != null) {
        await _deletePartial(task);
        return UpdateDownloadResult(failed: sizeError);
      }

      return UpdateDownloadResult(filePath: path);
    } on Object catch (error, stackTrace) {
      AppLogger.error('فشل تنزيل التحديث', error, stackTrace);
      await _deletePartial(task);
      if (_cancelled) return const UpdateDownloadResult(cancelled: true);
      return const UpdateDownloadResult(
        failed: 'تعذّر تنزيل التحديث. اتأكد من النت وجرّب تاني.',
      );
    } finally {
      _task = null;
    }
  }

  /// إلغاء من المستخدم: بيوقف المهمة في الخدمة (والإشعار بيتشال).
  void cancel() {
    _cancelled = true;
    final DownloadTask? task = _task;
    if (task == null) return;
    unawaited(FileDownloader().cancelTaskWithId(task.taskId));
  }

  Future<void> _deletePartial(DownloadTask task) async {
    try {
      final String path = await task.filePath();
      final File file = File(path);
      if (await file.exists()) await file.delete();
    } on Object {
      // ملف مؤقت مش هيوقف الرسالة للمستخدم.
    }
  }
}
