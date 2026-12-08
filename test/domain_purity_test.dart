import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// `lib/domain/` is the whole of the business logic and must stay runnable
/// without a device, so this fails the build if a Flutter import creeps in.
void main() {
  test('no file in lib/domain imports Flutter or anything platform-bound', () {
    const banned = <String>[
      'package:flutter/',
      'dart:ui',
      'dart:io',
      'package:shared_preferences/',
    ];
    final offences = <String>[];
    final files = Directory('lib/domain').listSync().whereType<File>();
    expect(files.length, greaterThanOrEqualTo(4));
    for (final file in files) {
      for (final line in file.readAsLinesSync()) {
        final t = line.trim();
        if (!t.startsWith('import ') && !t.startsWith('export ')) continue;
        for (final b in banned) {
          if (t.contains(b)) offences.add('${file.path}: $t');
        }
      }
    }
    expect(offences, isEmpty);
  });

  test('nothing in lib makes a network call', () {
    const banned = <String>[
      'package:http/',
      'dart:html',
      'HttpClient',
      'Socket.connect',
      'WebSocket',
    ];
    final offences = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final src = f.readAsStringSync();
      for (final b in banned) {
        if (src.contains(b)) offences.add('${f.path}: $b');
      }
    }
    expect(offences, isEmpty);
  });
}
