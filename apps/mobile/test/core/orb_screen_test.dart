import 'dart:io';

import 'package:flutter/services.dart';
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
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // Real fonts, so line heights and wraps match the phone.
    for (final (family, path) in [
      ('NotoSans', 'assets/fonts/NotoSans-Variable.ttf'),
      ('NotoSansDevanagari', 'assets/fonts/NotoSansDevanagari-Variable.ttf'),
    ]) {
      final loader = FontLoader(family)
        ..addFont(Future.value(ByteData.sublistView(File(path).readAsBytesSync())));
      await loader.load();
    }
  });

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
    expect(find.text(hi.orbTapToTalk), findsWidgets);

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
    // Sarathi is speaking: the header pill says so.
    expect(find.text(hi.orbSpeaking), findsOneWidget);

    // Leave the glow animation and idle timer cleanly.
    await tester.tap(find.byKey(const ValueKey('talk-end')));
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

    await tester.tap(find.byKey(const ValueKey('talk-end')));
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
        await tester.tap(find.byKey(const ValueKey('talk-end')));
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
    await tester.tap(find.byKey(const ValueKey('talk-end')));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
  }

  double fontSizeOf(WidgetTester tester, Finder f) {
    final w = tester.widget(f);
    if (w is Text) return (w.style ?? DefaultTextStyle.of(tester.element(f)).style).fontSize!;
    throw StateError('not text: $w');
  }

  testWidgets('listening: live words are big, the newest chunk grey, no labels or bubbles', (tester) async {
    final (server, hi) = await openTalk(tester);
    server.caption('farmer', 'आज सोयाबीन का ');
    server.caption('farmer', 'भाव क्या');
    await tester.pump(const Duration(milliseconds: 50));
    final words = find.byKey(const ValueKey('talk-live-words'));
    expect(words, findsOneWidget);
    // 26/600 per the design; the part not yet final is grey.
    final rich = tester.widget<Text>(words);
    expect(rich.style!.fontSize, 26);
    expect(rich.style!.fontWeight, FontWeight.w600);
    final spans = (rich.textSpan! as TextSpan).children!.cast<TextSpan>();
    expect(spans[0].text, 'आज सोयाबीन का ');
    expect(spans[1].text, 'भाव क्या');
    expect(spans[1].style!.color, const Color(0xFF9A96B0));
    // No chat labels, no orb copy.
    expect(find.text(hi.orbYouSaid), findsNothing);
    expect(find.text(hi.orbYouAreSpeaking), findsNothing);
    expect(find.text(hi.agentSarathi), findsOneWidget); // the header wordmark only
    expect(find.text(hi.orbListening), findsOneWidget); // the pill
    // The control bar: three labelled buttons.
    expect(find.text(hi.orbPhotoShort), findsOneWidget);
    expect(find.text(hi.orbPause), findsOneWidget);
    expect(find.text(hi.orbEnd), findsOneWidget);
    expect(tester.getSize(find.byKey(const ValueKey('talk-end'))).width, 64);
    // Hold-to-talk switch is gone from this screen.
    expect(find.byType(Switch), findsNothing);
    await endTalk(tester);
    expect(server.receivedTypes, contains('session.end'));
  });

  testWidgets('empty farmer text renders nothing, and an empty final keeps the words', (tester) async {
    final (server, _) = await openTalk(tester);
    server.caption('farmer', '');
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byKey(const ValueKey('talk-live-words')), findsNothing);
    server.caption('farmer', 'आज सोयाबीन का भाव?');
    // What the server really sends at the end of the turn: an empty final.
    server.caption('farmer', '', isFinal: true);
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('आज सोयाबीन का भाव?'), findsOneWidget);
    // Answer arrives: the farmer line stays, small and grey.
    server.caption('sarathi', 'सांवेर में ₹4,665 है।');
    await tester.pump(const Duration(milliseconds: 50));
    expect(fontSizeOf(tester, find.byKey(const ValueKey('talk-farmer'))), 17);
    expect(fontSizeOf(tester, find.byKey(const ValueKey('talk-reply'))), 22);
    await endTalk(tester);
  });

  testWidgets('pause toggles the label and stops mic frames; end ends the session', (tester) async {
    final (server, hi) = await openTalk(tester);
    await tester.tap(find.byKey(const ValueKey('talk-pause')));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text(hi.orbResume), findsOneWidget);
    expect(find.text(hi.orbPause), findsNothing);
    expect(find.text(hi.orbPaused), findsOneWidget); // header pill
    await tester.tap(find.byKey(const ValueKey('talk-pause')));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text(hi.orbPause), findsOneWidget);
    await endTalk(tester);
    expect(server.receivedTypes, contains('session.end'));
  });

  testWidgets('agent pill: speaking, asking (confirm) and working', (tester) async {
    final (server, hi) = await openTalk(tester);
    server.agentStatus('mandi', 'working');
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text(hi.orbAgentWorking(hi.orbAgentChip('mandi'))), findsOneWidget);
    server.agentStatus('mandi', 'done');
    server.audio(Uint8List(480));
    server.caption('sarathi', 'सांवेर में सोयाबीन ₹4,665 है');
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byKey(const ValueKey('agent-chip-sarathi')), findsOneWidget);
    server.sendJson({
      'type': 'card',
      'card_id': 'card-draft-01',
      'card_type': 'entry_confirm',
      'payload': {
        'speak': 'x',
        'as_of': '2026-12-05T10:00:00+05:30',
        'source': 'ledger',
        'draft_id': 'draft-01',
        'card_version': 1,
        'kind': 'labour_advance',
        'date': '2026-12-05',
        'total_paise': 50000,
        'missing': <String>[],
        'lines': [
          {'party_name': 'रामू', 'amount_paise': 50000},
        ],
      },
    });
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text(hi.orbAgentSpeaking(hi.orbAgentChip('hisaab'))), findsOneWidget);
    server.turnComplete();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text(hi.orbAgentAsking(hi.orbAgentChip('hisaab'))), findsOneWidget);
    // Sizes from the design: 36 amount, 15 hint, buttons 54 / 48 high.
    expect(fontSizeOf(tester, find.byKey(const ValueKey('confirm-amount'))), 36);
    expect(fontSizeOf(tester, find.text(hi.orbConfirmExamples)), 15);
    expect(tester.getSize(find.widgetWithText(FilledButton, hi.cardConfirmYes)).height, 54);
    expect(tester.getSize(find.widgetWithText(OutlinedButton, hi.cardEdit)).height, 48);
    await endTalk(tester);
  });

  testWidgets('answer: small farmer line, 22 px reply, compact price card (design sizes)', (tester) async {
    final (server, hi) = await openTalk(tester);
    server.caption('farmer', 'आज सोयाबीन का भाव क्या है?', isFinal: true);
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
    expect(find.text('आज सोयाबीन का भाव क्या है?'), findsOneWidget);
    expect(fontSizeOf(tester, find.byKey(const ValueKey('talk-farmer'))), 17);
    expect(fontSizeOf(tester, find.byKey(const ValueKey('talk-reply'))), 22);
    expect(find.text(hi.orbYouSaid), findsNothing);
    expect(fontSizeOf(tester, find.text(hi.cardPriceTitle('सोयाबीन'))), 17);
    expect(fontSizeOf(tester, find.text('₹4,665')), 18); // best row
    expect(fontSizeOf(tester, find.text('₹4,566')), 17);
    expect(find.text(hi.cardTopMandi), findsOneWidget);
    expect(tester.getSize(find.byKey(const ValueKey('price-row-0'))).height, 44); // 40 + 4 gap above
    await endTalk(tester);
  });
}
