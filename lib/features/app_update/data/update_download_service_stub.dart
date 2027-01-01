// نسخة الويب: مفيش تنزيل ملفات ولا تسطيب APK.

/// حالة التنزيل اللي الواجهة بتقراها.
class UpdateDownloadResult {
  const UpdateDownloadResult({this.filePath, this.failed, this.cancelled = false});

  final String? filePath;
  final String? failed;
  final bool cancelled;

  bool get ok => filePath != null;
}

class UpdateDownloadService {
  const UpdateDownloadService();

  bool get isSupported => false;

  Future<UpdateDownloadResult> download({
    required String url,
    required String fileName,
    int? expectedBytes,
    void Function(int received, int? total)? onProgress,
  }) async {
    return const UpdateDownloadResult(
      failed: 'تنزيل التحديث جوه التطبيق متاح على أندرويد بس.',
    );
  }

  void cancel() {}
}
