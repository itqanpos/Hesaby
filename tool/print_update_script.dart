// tool/print_update_script.dart
//
// يطبع نص `apply_update.cmd` اللي التطبيق بيكتبه، بنفس الكود اللي بيشتغل في
// الإنتاج. أداة التحقق على ويندوز بتستدعيه عشان تختبر السكربت الحقيقي.
//
//   dart run tool/print_update_script.dart \
//     --source <payload> --target <install> --exe probe.cmd --pid 1234 --cleanup <dir>

import 'dart:io';

import 'package:hesabi/core/update/update_script.dart';

void main(List<String> args) {
  final Map<String, String> opts = <String, String>{};
  for (int i = 0; i + 1 < args.length; i += 2) {
    opts[args[i].replaceFirst('--', '')] = args[i + 1];
  }

  final String source = opts['source'] ?? '';
  final String target = opts['target'] ?? '';
  final String exe = opts['exe'] ?? 'hesabi.exe';
  final String cleanup = opts['cleanup'] ?? target;
  final int pid = int.tryParse(opts['pid'] ?? '') ?? 0;

  if (source.isEmpty || target.isEmpty) {
    stderr.writeln('محتاج --source و--target.');
    exit(2);
  }

  stdout.write(buildUpdateScript(
    sourceDir: source,
    targetDir: target,
    executableName: exe,
    processId: pid,
    cleanupDir: cleanup,
  ));
}
