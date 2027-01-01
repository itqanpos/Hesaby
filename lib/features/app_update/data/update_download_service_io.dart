// تنزيل الـAPK على الجهاز مع نسبة تقدم وإلغاء.

import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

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

  http.Client? _client;
  bool _cancelled = false;

  bool get isSupported => true;

  /// بينزّل [url] في ملف مؤقت ويرجّع مساره.
  ///
  /// بيتحقق من الحجم في الآخر لو الخادم بعت الطول: ملف ناقص مايتفتحش
  /// كتطبيق، والمستخدم لازم يعرف إن التنزيل فشل مش إن التسطيب باظ.
  Future<UpdateDownloadResult> download({
    required String url,
    required String fileName,
    int? expectedBytes,
    void Function(int received, int? total)? onProgress,
  }) async {
    final http.Client client = http.Client();
    _client = client;
    _cancelled = false;
    File? file;
    try {
      final http.StreamedResponse response =
          await client.send(http.Request('GET', Uri.parse(url)));
      if (response.statusCode != 200) {
        return UpdateDownloadResult(
          failed: 'تعذّر تنزيل التحديث (الخادم رد ${response.statusCode}).',
        );
      }

      final Directory dir = await getTemporaryDirectory();
      final File target = File('${dir.path}/$fileName');
      file = target;
      if (await target.exists()) await target.delete();

      // طول الخادم هو المرجع؛ الحجم المسجّل في app_releases مجرد تقدير.
      final int? serverTotal = response.contentLength;
      final int? total = serverTotal ?? expectedBytes;
      final IOSink sink = target.openWrite();
      int received = 0;

      try {
        await for (final List<int> chunk in response.stream) {
          if (_cancelled) {
            await sink.flush();
            await sink.close();
            if (await target.exists()) await target.delete();
            return const UpdateDownloadResult(cancelled: true);
          }
          sink.add(chunk);
          received += chunk.length;
          onProgress?.call(received, total);
        }
      } finally {
        // الإغلاق مرة واحدة: مرات كتير ورا بعض بيرمي «already closed».
        await sink.flush();
        await sink.close();
      }

      if (_cancelled) {
        if (await target.exists()) await target.delete();
        return const UpdateDownloadResult(cancelled: true);
      }

      final String? sizeError = downloadSizeError(
        received: received,
        serverTotal: serverTotal,
        expectedBytes: expectedBytes,
      );
      if (sizeError != null) {
        if (await target.exists()) await target.delete();
        return UpdateDownloadResult(failed: sizeError);
      }

      return UpdateDownloadResult(filePath: target.path);
    } on Object catch (error, stackTrace) {
      AppLogger.error('فشل تنزيل التحديث', error, stackTrace);
      final File? partial = file;
      if (partial != null && await partial.exists()) {
        try {
          await partial.delete();
        } on Object {
          // تجاهل: ملف مؤقت مش هيوقف الرسالة للمستخدم.
        }
      }
      if (_cancelled) return const UpdateDownloadResult(cancelled: true);
      return const UpdateDownloadResult(
        failed: 'تعذّر تنزيل التحديث. اتأكد من النت وجرّب تاني.',
      );
    } finally {
      client.close();
      _client = null;
    }
  }

  /// إلغاء من المستخدم: بيقفل الاتصال وبيخلّي الحلقة تحذف الملف الناقص.
  void cancel() {
    _cancelled = true;
    _client?.close();
    _client = null;
  }
}
