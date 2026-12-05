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
    expect(find.text(hi.orbSpeaking), findsOneWidget);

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
    final confirm = find.text(hi.cardConfirm);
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
}
