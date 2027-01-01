// lib/core/update/update_script.dart
//
// نص `apply_update.cmd` اللي التطبيق بيكتبه قبل ما يقفل.
//
// الملف ده **من غير أي استيراد Flutter** عن قصد: أداة التحقق على runner
// ويندوز (`tool/print_update_script.dart`) بتطبعه بـ`dart run` عشان الاختبار
// يستخدم نفس السكربت الحقيقي بالحرف، مش نسخة مكتوبة بالإيد.

String buildUpdateScript({
  required String sourceDir,
  required String targetDir,
  required String executableName,
  required int processId,
  required String cleanupDir,
}) {
  return '''
@echo off
setlocal enableextensions
rem set "X=..." بيحط علامات التنصيص بنفسه، فمفيش تنصيص جوّاه.
set "SRC=$sourceDir"
set "DST=$targetDir"
set "EXE=$executableName"
set "PID=$processId"
set "CLEAN=$cleanupDir"

rem استنى التطبيق يقفل: وهو شغال، hesabi.exe مقفول ومش بيتستبدل.
:wait
tasklist /FI "PID eq %PID%" 2>nul | find "%PID%" >nul
if not errorlevel 1 (
  ping -n 2 127.0.0.1 >nul
  goto wait
)

rem نسخ ملفات التطبيق فقط (نسخ عادي مش مرآة): أي ملف مش في الحزمة
rem بيفضل زي ما هو، وأي بيانات محلية في مجلد التثبيت مستثناة صريحة.
robocopy "%SRC%" "%DST%" /E /R:2 /W:2 /NFL /NDL /NJH /NJS /XF *.db *.log /XD data

rem افتح التطبيق تاني.
start "" "%DST%\\%EXE%"

rem نضّف المؤقت من عملية تانية عشان مينفعش نمسح ملف السكربت الشغال.
start "" /min cmd /c "ping -n 6 127.0.0.1 >nul & rmdir /s /q %CLEAN%"
exit /b 0
''';
}
