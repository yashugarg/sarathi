import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sarathi/app/app.dart';
import 'package:sarathi/app/card_wiring.dart';
import 'package:sarathi/app/router.dart';
import 'package:sarathi/core/audio/audio_capture.dart';
import 'package:sarathi/core/audio/audio_player.dart';
import 'package:sarathi/core/audio/audio_providers.dart';
import 'package:sarathi/core/live/live_session.dart';

import '../integration_test/fake_live_server.dart';

/// The three approved Talk states (listening, answer, confirm) at 411x891 (a 1080x2340, 420 dpi phone) with the real fonts.
/// Rasterised per platform, so macOS only (like the card goldens).
void main() {
  Future<void> loadFonts() async {
    for (final (family, path) in [
      ('NotoSans', 'assets/fonts/NotoSans-Variable.ttf'),
      ('NotoSansDevanagari', 'assets/fonts/NotoSansDevanagari-Variable.ttf'),
    ]) {
      final loader = FontLoader(family)
        ..addFont(Future.value(ByteData.sublistView(File(path).readAsBytesSync())));
      await loader.load();
    }
  }

  Future<FakeLiveServer> open(WidgetTester tester) async {
    tester.platformDispatcher.localeTestValue = const Locale('hi');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    await tester.binding.setSurfaceSize(const Size(411, 891));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await loadFonts();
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
    return server;
  }

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pump(const Duration(milliseconds: 100));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
    // Leave the pulse and idle timers cleanly.
    await tester.tap(find.byKey(const ValueKey('talk-end')));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
  }

  group('talk goldens', skip: !Platform.isMacOS, () {
    testWidgets('listening', (tester) async {
      final server = await open(tester);
      server.caption('farmer', 'आज सोयाबीन का भाव');
      await tester.pump(const Duration(milliseconds: 50));
      await shot(tester, 'talk_listening.hi');
    });

    testWidgets('answer: price', (tester) async {
      final server = await open(tester);
      server.caption('farmer', 'आज सोयाबीन का भाव क्या है?', isFinal: true);
      server.caption('sarathi', 'सांवेर में सोयाबीन ₹4,665 है, आपकी मंडियों में सबसे ऊपर।');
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
            for (final (id, name, p) in [
              ('sanwer', 'सांवेर', 466500),
              ('mhow', 'महू', 456600),
              ('indore', 'इंदौर', 451600),
            ])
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
      await shot(tester, 'talk_answer_price.hi');
    });

    testWidgets('confirm: entry', (tester) async {
      final server = await open(tester);
      server.caption('farmer', 'रामू को पाँच सौ एडवांस दिए', isFinal: true);
      server.caption('sarathi', 'रामू को ₹500 एडवांस, आज की तारीख़ में। सही है?');
      final now = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
      server.sendJson({
        'type': 'card',
        'card_id': 'card-draft-01',
        'card_type': 'entry_confirm',
        'payload': {
          'speak': 'x',
          'as_of': '${now.toIso8601String().substring(0, 10)}T10:00:00+05:30',
          'source': 'ledger',
          'draft_id': 'draft-01',
          'card_version': 1,
          'kind': 'labour_advance',
          'date': now.toIso8601String().substring(0, 10),
          'total_paise': 50000,
          'missing': <String>[],
          'lines': [
            {'party_name': 'रामू', 'amount_paise': 50000},
          ],
        },
      });
      await tester.pump(const Duration(milliseconds: 50));
      await shot(tester, 'talk_confirm.hi');
    });
  });
}
