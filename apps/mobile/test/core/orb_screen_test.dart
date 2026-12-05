import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sarathi/app/app.dart';
import 'package:sarathi/app/card_wiring.dart';
import 'package:sarathi/app/l10n/gen/app_localizations_hi.dart';
import 'package:sarathi/app/router.dart';
import 'package:sarathi/core/audio/audio_capture.dart';
import 'package:sarathi/core/audio/audio_player.dart';
import 'package:sarathi/core/audio/audio_providers.dart';
import 'package:sarathi/core/live/live_session.dart';

import '../../integration_test/fake_live_server.dart';

void main() {
  testWidgets('orb tap -> session.start -> audio plays -> captions shown', (tester) async {
    tester.platformDispatcher.localeTestValue = const Locale('hi');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    final server = FakeLiveServer();
    final player = FakeAudioPlayer();
    final hi = AppLocalizationsHi();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        liveChannelFactoryProvider.overrideWithValue(server.factory),
        audioCaptureProvider.overrideWithValue(FakeAudioCapture()),
        audioPlayerProvider.overrideWithValue(player),
      ],
      child: SarathiApp(router: buildRouter(initialLocation: Routes.orb)),
    ));
    await tester.pumpAndSettle();
    expect(find.text(hi.orbTapToTalk), findsOneWidget);

    await tester.tap(find.byIcon(Icons.mic));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    expect(server.receivedTypes, ['session.start']);
    expect(find.text(hi.orbListening), findsOneWidget);

    server.audio(Uint8List(480));
    server.caption('sarathi', 'आज सोयाबीन ४,२०० रुपये क्विंटल है');
    await tester.pump(const Duration(milliseconds: 50));
    expect(player.queued, isNotEmpty);
    expect(find.text('आज सोयाबीन ४,२०० रुपये क्विंटल है'), findsOneWidget);
    // Answer state: the farmer's mic drops to "और पूछिए" with an example.
    expect(find.text(hi.orbAskMore), findsOneWidget);

    // Leave the pulse animation and idle timer cleanly.
    await tester.tap(find.byIcon(Icons.close));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('a card from the server renders in the Orb and confirm sends card_version', (tester) async {
    tester.platformDispatcher.localeTestValue = const Locale('hi');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    final server = FakeLiveServer();
    final hi = AppLocalizationsHi();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        cardWiring,
        liveChannelFactoryProvider.overrideWithValue(server.factory),
        audioCaptureProvider.overrideWithValue(FakeAudioCapture()),
        audioPlayerProvider.overrideWithValue(FakeAudioPlayer()),
      ],
      child: SarathiApp(router: buildRouter(initialLocation: Routes.orb)),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.mic));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));

    server.sendJson({
      'type': 'card',
      'card_id': 'card-draft-01',
      'card_type': 'entry_confirm',
      'payload': {
        'speak': 'रामू, पेशगी, पाँच सौ रुपये (₹500), आज। सही है?',
        'as_of': '2026-12-05T10:00:00+05:30',
        'source': 'ledger',
        'draft_id': 'draft-01',
        'card_version': 3,
        'kind': 'labour_advance',
        'date': '2026-12-05',
        'total_paise': 50000,
        'missing': <String>[],
        'lines': [
          {'party_name': 'रामू', 'category': 'peshgi', 'amount_paise': 50000},
        ],
      },
    });
    await tester.pump(const Duration(milliseconds: 50));
    final confirm = find.text(hi.cardConfirmYes);
    expect(confirm, findsOneWidget);
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await tester.pump(const Duration(milliseconds: 50));

    final action = server.received.last;
    expect(action['type'], 'ui.action');
    expect(action['action'], 'confirm');
    expect(action['card_id'], 'card-draft-01');
    expect(action['card_version'], 3);

    await tester.tap(find.byTooltip(hi.orbEnd));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('sarathi://talk autostarts the session; plain /orb waits for a tap', (tester) async {
    tester.platformDispatcher.localeTestValue = const Locale('hi');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    for (final (loc, expected) in [
      ('sarathi://talk', ['session.start']),
      (Routes.orb, <String>[]),
    ]) {
      final server = FakeLiveServer();
      await tester.pumpWidget(ProviderScope(
        key: UniqueKey(),
        overrides: [
          liveChannelFactoryProvider.overrideWithValue(server.factory),
          audioCaptureProvider.overrideWithValue(FakeAudioCapture()),
          audioPlayerProvider.overrideWithValue(FakeAudioPlayer()),
        ],
        child: SarathiApp(router: buildRouter(initialLocation: loc)),
      ));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(server.receivedTypes, expected, reason: loc);
      if (expected.isNotEmpty) {
        await tester.tap(find.byTooltip(AppLocalizationsHi().orbEnd));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }
  });

  Future<(FakeLiveServer, AppLocalizationsHi)> openTalk(WidgetTester tester) async {
    tester.platformDispatcher.localeTestValue = const Locale('hi');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final server = FakeLiveServer();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        cardWiring,
        liveChannelFactoryProvider.overrideWithValue(server.factory),
        audioCaptureProvider.overrideWithValue(FakeAudioCapture()),
        audioPlayerProvider.overrideWithValue(FakeAudioPlayer()),
      ],
      child: SarathiApp(router: buildRouter(initialLocation: Routes.orb)),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.mic));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    return (server, AppLocalizationsHi());
  }

  Future<void> endTalk(WidgetTester tester) async {
    await tester.tap(find.byTooltip(AppLocalizationsHi().orbEnd));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('listening state: live words, hint and the end button', (tester) async {
    final (server, hi) = await openTalk(tester);
    server.caption('farmer', 'आज सोयाबीन का भाव');
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('आज सोयाबीन का भाव'), findsOneWidget);
    expect(find.text(hi.orbYouAreSpeaking), findsOneWidget);
    expect(find.text(hi.orbListening), findsOneWidget);
    expect(find.text(hi.orbHint), findsOneWidget);
    expect(find.text(hi.orbAskMore), findsNothing);
    await tester.tap(find.text(hi.orbEndTalk));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    expect(server.receivedTypes, contains('session.end'));
  });

  testWidgets('answer state: bubble, caption and the card; chip follows the working agent', (tester) async {
    final (server, hi) = await openTalk(tester);
    // No agent yet: plain "सारथी" in brand violet, no chip.
    expect(find.byKey(const ValueKey('agent-chip-mandi')), findsNothing);
    server.caption('farmer', 'आज सोयाबीन का भाव क्या है?', isFinal: true);
    server.agentStatus('mandi', 'working');
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byKey(const ValueKey('agent-chip-mandi')), findsOneWidget);
    expect(find.text(hi.orbAgentChip('mandi')), findsOneWidget);
    server.agentStatus('mandi', 'done');
    server.agentStatus('hisaab', 'working');
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byKey(const ValueKey('agent-chip-hisaab')), findsOneWidget);
    server.agentStatus('hisaab', 'done');
    server.caption('sarathi', 'सांवेर में सोयाबीन ₹4,665 है');
    server.sendJson({
      'type': 'card',
      'card_id': 'card-price-01',
      'card_type': 'price_today',
      'payload': {
        'speak': 'x',
        'as_of': '2026-12-03T10:00:00+05:30',
        'source': 'agmarknet',
        'crop': {'id': 'soybean', 'names': {'hi': 'सोयाबीन', 'en': 'Soybean'}},
        'stale': false,
        'rows': [
          for (final (id, name, p) in [('sanwer', 'सांवेर', 466500), ('mhow', 'महू', 456600)])
            {
              'mandi': {'id': id, 'names': {'hi': name, 'en': id}},
              'price_date': '2026-12-03',
              'modal_paise': p,
              'min_paise': p - 1000,
              'max_paise': p + 1000,
            },
        ],
      },
    });
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text(hi.orbYouSaid), findsOneWidget);
    expect(find.text('आज सोयाबीन का भाव क्या है?'), findsOneWidget);
    expect(find.text('सांवेर में सोयाबीन ₹4,665 है'), findsOneWidget);
    expect(find.text('₹4,665'), findsOneWidget);
    expect(find.text(hi.orbEndTalk), findsNothing);
    // Idle agents: the chip falls back to the latest card's agent (Mandi).
    expect(find.byKey(const ValueKey('agent-chip-mandi')), findsOneWidget);
    await endTalk(tester);
  });
}
