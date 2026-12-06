import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sarathi/core/audio/audio_capture.dart';
import 'package:sarathi/core/audio/audio_player.dart';
import 'package:sarathi/core/audio/audio_providers.dart';
import 'package:sarathi/core/live/live_session.dart';

import '../../integration_test/fake_live_server.dart';

Future<void> settle([int ms = 20]) => Future<void>.delayed(Duration(milliseconds: ms));

class Rig {
  Rig({bool halfDuplex = true}) {
    container = ProviderContainer(
      overrides: [
        liveChannelFactoryProvider.overrideWithValue(server.factory),
        audioCaptureProvider.overrideWithValue(mic),
        audioPlayerProvider.overrideWithValue(player),
        idTokenProvider.overrideWithValue(() async => 'tok-123'),
        liveConfigProvider.overrideWithValue(LiveConfig(
          idleTimeout: const Duration(milliseconds: 300),
          backoff: const [Duration(milliseconds: 10), Duration(milliseconds: 10), Duration(milliseconds: 10)],
          halfDuplex: halfDuplex,
        )),
      ],
    );
    addTearDown(container.dispose);
  }
  final server = FakeLiveServer();
  final mic = FakeAudioCapture();
  final player = FakeAudioPlayer();
  late final ProviderContainer container;
  LiveSession get session => container.read(liveSessionProvider.notifier);
  LiveState get state => container.read(liveSessionProvider);
  Future<void> open() async {
    container.listen(liveSessionProvider, (_, _) {});
    await session.start();
    await settle();
  }
}

Uint8List pcm(int n) => Uint8List(n);

void main() {
  test('start connects with the token as a header value, sends session.start, then listens', () async {
    final r = Rig();
    await r.open();
    expect(r.server.tokens, ['tok-123']);
    expect(r.server.urls.single.query, isEmpty); // token never in the URL
    expect(r.server.received.first['type'], 'session.start');
    expect(r.server.received.first['locale'], 'hi');
    expect(r.state.status, LiveStatus.listening);
    expect(r.mic.running, isTrue);
  });

  test('mic frames are streamed as binary while listening', () async {
    final r = Rig();
    await r.open();
    r.mic.emit(pcm(1280));
    await settle();
    expect(r.server.audioReceived.single.length, 1280);
  });

  test('server audio -> speaking and plays; turn.complete -> listening', () async {
    final r = Rig();
    await r.open();
    r.server.audio(pcm(480));
    await settle();
    expect(r.state.status, LiveStatus.speaking);
    expect(r.player.queued.length, 1);
    r.server.turnComplete();
    await settle();
    expect(r.state.status, LiveStatus.listening);
  });

  test('interrupted flushes the player, returns to listening and marks the caption cut off', () async {
    final r = Rig();
    await r.open();
    r.server.caption('sarathi', 'आज सोयाबीन का भाव');
    r.server.audio(pcm(480));
    await settle();
    r.server.interrupted();
    await settle();
    expect(r.player.flushCount, 1);
    expect(r.state.status, LiveStatus.listening);
    expect(r.state.sarathi!.cutOff, isTrue);
  });

  test('half-duplex drops mic frames while speaking; full-duplex keeps them', () async {
    final half = Rig();
    await half.open();
    half.server.audio(pcm(480));
    await settle();
    half.mic.emit(pcm(1280));
    await settle();
    expect(half.server.audioReceived, isEmpty);

    final full = Rig(halfDuplex: false);
    await full.open();
    full.server.audio(pcm(480));
    await settle();
    full.mic.emit(pcm(1280));
    await settle();
    expect(full.server.audioReceived.length, 1);
  });

  test('captions and agent.status update state; unknown messages are ignored', () async {
    final r = Rig();
    await r.open();
    r.server.caption('farmer', 'सोयाबीन का भाव');
    r.server.agentStatus('mandi', 'working');
    r.server.sendJson({'type': 'future.thing', 'x': 1});
    r.server.raw('not json');
    await settle();
    expect(r.state.farmer!.text, 'सोयाबीन का भाव');
    expect(r.state.agents['mandi'], 'working');
    expect(r.state.status, LiveStatus.listening);
  });

  test('card is added; a card with replaces swaps in place; confirm sends card_version', () async {
    final r = Rig();
    await r.open();
    Map<String, dynamic> card(String id, int version, {String? replaces}) => {
      'type': 'card',
      'card_id': id,
      'card_type': 'entry_confirm',
      'replaces': ?replaces,
      'payload': {
        'speak': 'रामू, पेशगी ₹500',
        'as_of': '2026-12-05T10:00:00+05:30',
        'source': 'ledger',
        'draft_id': 'd1',
        'card_version': version,
        'kind': 'labour_advance',
        'date': '2026-12-05',
        'total_paise': 50000,
        'missing': <String>[],
        'lines': [
          {'party_name': 'रामू', 'category': 'peshgi', 'amount_paise': 50000},
        ],
      },
    };
    r.server.sendJson(card('c1', 1));
    await settle();
    r.server.sendJson(card('c2', 2, replaces: 'c1'));
    await settle();
    expect(r.state.cards.map((c) => c.cardId), ['c2']);
    r.session.confirm(r.state.cards.single);
    await settle();
    final action = r.server.received.last;
    expect(action['type'], 'ui.action');
    expect(action['action'], 'confirm');
    expect(action['card_id'], 'c2');
    expect(action['card_version'], 2);
  });

  test('a card that arrives again with the same card_id is updated in place, not duplicated', () async {
    final r = Rig();
    await r.open();
    Map<String, dynamic> saved(String id, {String? replaces}) => {
      'type': 'card',
      'card_id': id,
      'card_type': 'entry_saved',
      'replaces': ?replaces,
      'payload': {
        'speak': 'रामू को ₹500 पेशगी लिख दी।',
        'as_of': '2026-12-05T10:00:00+05:30',
        'source': 'ledger',
        'entry_id': 'e1',
        'kind': 'labour_advance',
        'amount_paise': 50000,
        'date': '2026-12-05',
        'undo_until': '2026-12-05T10:10:00+05:30',
        'party_name': 'रामू',
      },
    };
    r.server.sendJson(saved('saved-e1', replaces: 'c1'));
    await settle();
    r.server.sendJson(saved('saved-e1', replaces: 'c1'));
    await settle();
    expect(r.state.cards.map((c) => c.cardId), ['saved-e1']);
  });

  test('hold-to-talk sends activity.start/end and gates mic frames', () async {
    final r = Rig(halfDuplex: false);
    await r.open();
    r.session.setHoldToTalk(true);
    r.mic.emit(pcm(1280));
    await settle();
    expect(r.server.audioReceived, isEmpty);
    r.session.pressTalk();
    r.mic.emit(pcm(1280));
    await settle();
    r.session.releaseTalk();
    await settle();
    expect(r.server.audioReceived.length, 1);
    expect(r.server.receivedTypes.where((t) => t.startsWith('activity')), ['activity.start', 'activity.end']);
  });

  group('captions arrive as chunks (adk_live.py _caption / _close_captions)', () {
    test('farmer chunks accumulate; the empty final only marks the turn final', () async {
      final r = Rig();
      await r.open();
      r.server.caption('farmer', 'आज सोयाबीन का ');
      r.server.caption('farmer', 'भाव?');
      await settle();
      expect(r.state.farmer!.text, 'आज सोयाबीन का भाव?');
      expect(r.state.farmer!.isFinal, isFalse);
      expect(r.state.farmer!.pending, 'भाव?');
      // The server closes the open caption with an EMPTY final: it must not blank the words.
      r.server.caption('farmer', '', isFinal: true);
      await settle();
      expect(r.state.farmer!.text, 'आज सोयाबीन का भाव?');
      expect(r.state.farmer!.isFinal, isTrue);
      expect(r.state.farmer!.pending, '');
    });

    test('an empty caption before any words leaves no farmer utterance', () async {
      final r = Rig();
      await r.open();
      r.server.caption('farmer', '', isFinal: true);
      r.server.caption('farmer', '');
      await settle();
      expect(r.state.farmer, isNull);
    });

    test('a late farmer chunk after Sarathi began answering extends the same turn', () async {
      final r = Rig();
      await r.open();
      r.server.caption('farmer', 'सोयाबीन का', isFinal: true);
      r.server.audio(pcm(480));
      r.server.caption('sarathi', 'सांवेर में ');
      await settle();
      r.server.caption('farmer', 'भाव');
      await settle();
      expect(r.state.farmer!.text, 'सोयाबीन का भाव');
      expect(r.state.sarathi!.text, 'सांवेर में '); // the answer is not wiped
    });

    test('after turn.complete a new farmer chunk starts a fresh turn and clears the old answer', () async {
      final r = Rig();
      await r.open();
      r.server.caption('farmer', 'पहला', isFinal: true);
      r.server.caption('sarathi', 'जवाब', isFinal: true);
      r.server.turnComplete();
      r.server.caption('farmer', 'दूसरा');
      await settle();
      expect(r.state.farmer!.text, 'दूसरा');
      expect(r.state.sarathi, isNull);
    });

    test('sarathi chunks accumulate too', () async {
      final r = Rig();
      await r.open();
      r.server.caption('sarathi', 'सांवेर में ');
      r.server.caption('sarathi', 'सोयाबीन ₹4,665 है');
      await settle();
      expect(r.state.sarathi!.text, 'सांवेर में सोयाबीन ₹4,665 है');
    });
  });

  test('pause drops mic frames until resumed; the session stays open', () async {
    final r = Rig(halfDuplex: false);
    await r.open();
    r.session.setPaused(true);
    r.mic.emit(pcm(1280));
    await settle();
    expect(r.server.audioReceived, isEmpty);
    expect(r.state.status, LiveStatus.listening);
    r.session.setPaused(false);
    r.mic.emit(pcm(1280));
    await settle();
    expect(r.server.audioReceived.length, 1);
  });

  test('60 s of silence (scaled) ends the session', () async {
    final r = Rig();
    await r.open();
    await settle(400);
    expect(r.server.receivedTypes.last, 'session.end');
    expect(r.state.status, LiveStatus.idle);
    expect(r.mic.running, isFalse);
  });

  test('end() sends session.end and goes idle; session.closed also goes idle', () async {
    final r = Rig();
    await r.open();
    await r.session.end();
    expect(r.server.receivedTypes.last, 'session.end');
    expect(r.state.status, LiveStatus.idle);

    await r.session.start();
    await settle();
    r.server.sendJson({'type': 'session.closed', 'reason': 'idle_timeout'});
    await settle();
    expect(r.state.status, LiveStatus.idle);
  });

  test('a dropped socket reconnects and sends session.start again', () async {
    final r = Rig();
    await r.open();
    await r.server.drop();
    await settle(80);
    expect(r.server.connections, 2);
    expect(r.state.status, LiveStatus.listening);
    expect(r.server.receivedTypes.where((t) => t == 'session.start').length, 2);
  });

  test('3 failed reconnects end in degraded', () async {
    final r = Rig();
    await r.open();
    r.server.failConnects = 3;
    await r.server.drop();
    await settle(150);
    expect(r.state.status, LiveStatus.degraded);
    expect(r.mic.running, isFalse);
  });

  test('non-recoverable error degrades', () async {
    final r = Rig();
    await r.open();
    r.server.sendJson({
      'type': 'error',
      'code': 'unauthenticated',
      'message': 'x',
      'recoverable': false,
    });
    await settle();
    expect(r.state.status, LiveStatus.degraded);
    expect(r.state.errorCode, 'unauthenticated');
  });

  test('mic permission denied ends the session and degrades with mic_denied', () async {
    final r = Rig();
    r.mic.permissionGranted = false;
    await r.open();
    expect(r.server.receivedTypes.last, 'session.end');
    expect(r.state.status, LiveStatus.degraded);
    expect(r.state.errorCode, 'mic_denied');
  });

  test('a fatal error before session.ready fails fast, not after readyTimeout', () async {
    final r = Rig();
    r.server.autoReady = false;
    final start = r.session.start(); // readyTimeout is 10 s
    await settle();
    r.server.sendJson({'type': 'error', 'code': 'unauthenticated', 'message': 'x', 'recoverable': false});
    await start.timeout(const Duration(seconds: 2));
    expect(r.state.status, LiveStatus.degraded);
    expect(r.server.connections, 1); // no reconnect for a fatal error
  });

  test('a socket drop before session.ready fails fast and reconnects', () async {
    final r = Rig();
    r.server.autoReady = false;
    final start = r.session.start();
    await settle();
    await r.server.drop();
    r.server.autoReady = true;
    await start;
    await settle(80);
    expect(r.server.connections, 2);
    expect(r.state.status, LiveStatus.listening);
  });
}
