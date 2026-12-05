import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// NF-24: a language is complete when its ARB file has every message the template has.
// Adding a language = adding app_<code>.arb; this test names any missing keys.
void main() {
  test('every ARB file has the same message keys as the template (app_hi.arb)', () {
    Set<String> keys(File f) => (jsonDecode(f.readAsStringSync()) as Map<String, dynamic>)
        .keys
        .where((k) => !k.startsWith('@'))
        .toSet();
    final dir = Directory('lib/app/l10n');
    final template = keys(File('${dir.path}/app_hi.arb'));
    for (final f in dir.listSync().whereType<File>().where((f) => f.path.endsWith('.arb'))) {
      final k = keys(f);
      expect(template.difference(k), isEmpty, reason: '${f.path} is missing keys');
      expect(k.difference(template), isEmpty, reason: '${f.path} has keys the template lacks');
    }
  });
}
