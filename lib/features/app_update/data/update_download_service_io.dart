// تنزيل الـAPK على الجهاز مع نسبة تقدم وإلغاء.

import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../../../../core/utils/logger.dart';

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
    IOSink? sink;
    try {
      final http.StreamedResponse response =
          await client.send(http.Request('GET', Uri.parse(url)));
      if (response.statusCode != 200) {
        return UpdateDownloadResult(
          failed: 'تعذّر تنزيل التحديث (الخادم رد ${response.statusCode}).',
        );
      }

      final Directory dir = await getTemporaryDirectory();
      file = File('${dir.path}/$fileName');
      if (await file.exists()) await file.delete();

      final int? total = response.contentLength ?? expectedBytes;
      sink = file.openWrite();
      int received = 0;

      await for (final List<int> chunk in response.stream) {
        if (_cancelled) {
          await sink.close();
          sink = null;
          if (await file.exists()) await file.delete();
          return const UpdateDownloadResult(cancelled: true);
        }
        sink.add(chunk);
        received += chunk.length;
        onProgress?.call(received, total);
      }
      await sink.close();
      sink = null;

      if (expectedBytes != null && expectedBytes > 0 && received != expectedBytes) {
        if (await file.exists()) await file.delete();
        return UpdateDownloadResult(
          failed: 'الملف ناقص ($received من $expectedBytes بايت). جرّب التنزيل تاني.',
        );
      }

      return UpdateDownloadResult(filePath: file.path);
    } on Object catch (error, stackTrace) {
      AppLogger.error('فشل تنزيل التحديث', error, stackTrace);
      try {
        await sink?.close();
      } on Object {
        // تجاهل: الملف نفسه هيتشال تحت.
      }
      if (file != null && await file.exists()) {
        try {
          await file.delete();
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
