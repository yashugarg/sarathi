import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// NF-24: every user-facing word comes from ARB. `Text('...')` and `Text("...")`
// with a literal first argument are banned under lib/features.
void main() {
  test('no string literals in Text( widgets under lib/features', () {
    final literal = RegExp(r'''Text\(\s*(const\s+)?['"]''');
    final offenders = <String>[];
    for (final f in Directory('lib/features')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))) {
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (literal.hasMatch(lines[i])) offenders.add('${f.path}:${i + 1}');
      }
    }
    expect(offenders, isEmpty, reason: 'Use AppLocalizations instead');
  });
}
