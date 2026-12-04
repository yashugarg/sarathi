import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sarathi/core/protocol/messages.dart';

// Contract test: every protocol/fixtures file parses into the Dart models and serialises back equal.
const clientTypes = {
  'session.start', 'session.end', 'activity.start', 'activity.end', //
  'ui.action', 'ui.speak', 'image.attached', 'ping',
};

List<File> fixtures(String dir) {
  final d = Directory('../../protocol/fixtures/$dir');
  final files =
      d
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  return files;
}

void main() {
  for (final dir in ['ws', 'cards']) {
    for (final f in fixtures(dir)) {
      test('round-trips $dir/${f.uri.pathSegments.last}', () {
        final json = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
        final msg = clientTypes.contains(json['type'])
            ? ClientMessage.fromJson(json)
            : ServerMessage.fromJson(json);
        expect(jsonDecode(jsonEncode(msg.toJson())), json);
      });
    }
  }

  test('unknown message and card types are tolerated, not thrown', () {
    final msg = ServerMessage.fromJson({
      'type': 'future.thing',
      'id': 'x',
      'ts': '2026-11-20T06:30:00+05:30',
      'a': 1, //
    });
    expect(msg, isA<UnknownServerMessage>());
    final card = ServerMessage.fromJson({
      'type': 'card', 'id': 'y', 'ts': '2026-11-20T06:30:00+05:30', //
      'card_id': 'c', 'card_type': 'future_card', 'payload': {'speak': 'hi'},
    }) as CardMessage;
    expect(card.payload, isA<UnknownCardPayload>());
    expect(card.payload.speak, 'hi');
  });

  test('every HLD 8.3 card type has a fixture and a parser', () {
    final types = fixtures('cards')
        .map((f) => (jsonDecode(f.readAsStringSync()) as Map)['card_type'])
        .toSet();
    expect(types, cardPayloadParsers.keys.toSet());
    expect(types.length, 19);
  });

  test('entry_confirm and price_today fixtures exist in hi and en', () {
    final names = fixtures('cards').map((f) => f.uri.pathSegments.last).toSet();
    for (final t in ['entry_confirm', 'price_today']) {
      expect(names, containsAll(['$t.hi.json', '$t.en.json']));
    }
  });
}
