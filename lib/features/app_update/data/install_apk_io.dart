// تسطيب الـAPK: بنفتح مثبّت النظام على الملف، والمستخدم هو اللي بيأكد.

import 'package:open_filex/open_filex.dart';

import '../../../../core/utils/logger.dart';

class ApkInstaller {
  const ApkInstaller();

  /// بيرجّع رسالة خطأ، أو null لو المثبّت اتفتح.
  Future<String?> open(String filePath) async {
    try {
      final OpenResult result = await OpenFilex.open(filePath);
      if (result.type == ResultType.done) return null;
      AppLogger.info('تسطيب التحديث لم يكتمل: ${result.type} ${result.message}');
      return result.message.isEmpty
          ? 'مافتحش مثبّت التطبيقات. افتح الملف من مدير الملفات.'
          : result.message;
    } on Object catch (error, stackTrace) {
      AppLogger.error('تعذّر فتح مثبّت التطبيقات', error, stackTrace);
      return 'تعذّر فتح مثبّت التطبيقات.';
    }
  }
}
