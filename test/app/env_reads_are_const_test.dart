// test/app/env_reads_are_const_test.dart

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// `String.fromEnvironment` and friends are const constructors.
///
/// Called from a non-const place they behave differently on every target: a
/// release APK silently reads the default, while a JavaScript runtime throws
/// "String.fromEnvironment can only be used as a const constructor" on the
/// screen the user is looking at. Neither is acceptable, and both are invisible
/// to a normal unit test on the host, so the shape is checked here: every
/// environment read in `lib/` must sit inside a `const` declaration.
/// Drops comments, so a sentence that mentions a constructor is not counted as
/// a call to it.
String _withoutComments(String source) {
  final StringBuffer out = StringBuffer();
  bool inBlock = false;
  for (final String line in source.split('\n')) {
    String rest = line;
    if (inBlock) {
      final int close = rest.indexOf('*/');
      if (close < 0) continue;
      rest = rest.substring(close + 2);
      inBlock = false;
    }
    while (true) {
      final int open = rest.indexOf('/*');
      if (open < 0) break;
      final int close = rest.indexOf('*/', open + 2);
      if (close < 0) {
        rest = rest.substring(0, open);
        inBlock = true;
        break;
      }
      rest = rest.substring(0, open) + rest.substring(close + 2);
    }
    final int slashes = rest.indexOf('//');
    if (slashes >= 0) rest = rest.substring(0, slashes);
    out.writeln(rest);
  }
  return out.toString();
}

void main() {
  test('every build-time environment read is a const initializer', () {
    final RegExp read = RegExp(r'\b(?:String|bool|int)\.fromEnvironment\b');
    final RegExp constRead =
        RegExp(r'const\s+[^;{}]*?\b(?:String|bool|int)\.fromEnvironment\b');

    final List<String> offenders = <String>[];
    int total = 0;
    int anchored = 0;

    for (final FileSystemEntity entity
        in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final String source = _withoutComments(entity.readAsStringSync());
      final int reads = read.allMatches(source).length;
      if (reads == 0) continue;
      total += reads;
      anchored += constRead.allMatches(source).length;
      if (reads != constRead.allMatches(source).length) {
        offenders.add('${entity.path} ($reads read(s), '
            '${constRead.allMatches(source).length} inside a const)');
      }
    }

    expect(total, greaterThan(0),
        reason: 'the scan found no environment reads at all; it is not working');
    expect(offenders, isEmpty,
        reason: 'these files read a build-time value outside a const '
            'initializer, which breaks a release APK:\n${offenders.join('\n')}');
    expect(anchored, total);
  });
}
