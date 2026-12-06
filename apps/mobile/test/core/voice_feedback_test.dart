import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sarathi/app/app.dart';
import 'package:sarathi/app/l10n/gen/app_localizations_hi.dart';
import 'package:sarathi/app/router.dart';
import 'package:sarathi/core/audio/audio_capture.dart';
import 'package:sarathi/core/audio/audio_player.dart';
import 'package:sarathi/core/audio/audio_providers.dart';
import 'package:sarathi/core/audio/level_meter.dart';
import 'package:sarathi/core/live/live_session.dart';

import '../../integration_test/fake_live_server.dart';

/// 16 kHz PCM16 LE frame of a sine at [amp] (0..1 of full scale); 0 = silence.
Uint8List frame(double amp, {int ms = 50}) {
  final n = 16 * ms;
  final d = ByteData(n * 2);
  for (var i = 0; i < n; i++) {
    d.setInt16(i * 2, (amp * 32767 * math.sin(2 * math.pi * 440 * i / 16000)).round(), Endian.little);
  }
  return d.buffer.asUint8List();
}

double barHeight(WidgetTester t, int i) => t.getSize(find.byKey(ValueKey('voice-bar-$i'))).height;

void main() {
  test('level: silence ~0, loud sine high, quiet in between', () {
    expect(LevelMeter.raw(frame(0)), 0);
    expect(LevelMeter.raw(frame(0.5)), greaterThan(0.9));
    final quiet = LevelMeter.raw(frame(0.01));
    expect(quiet, inInclusiveRange(0.05, 0.6));
  });

  test('level smoothing: fast attack, slower decay, never overshoots', () {
    final m = LevelMeter();
    final up = [for (var i = 0; i < 4; i++) m.add(frame(0.5))];
    expect(up.first, lessThan(up.last)); // ramps, not a jump
    expect(up.last, greaterThan(0.6));
    expect(up.last, lessThanOrEqualTo(1.0));
    final peak = m.level;
    final d1 = m.add(frame(0));
    expect(d1, lessThan(peak));
    expect(d1, greaterThan(0)); // decays rather than snapping to zero
    for (var i = 0; i < 40; i++) {
      m.add(frame(0));
    }
    expect(m.level, lessThan(0.02));
  });

  Future<(FakeLiveServer, FakeAudioCapture)> open(WidgetTester tester) async {
    tester.platformDispatcher.localeTestValue = const Locale('hi');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    final server = FakeLiveServer();
    final capture = FakeAudioCapture();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        liveChannelFactoryProvider.overrideWithValue(server.factory),
        audioCaptureProvider.overrideWithValue(capture),
        audioPlayerProvider.overrideWithValue(FakeAudioPlayer()),
      ],
      child: SarathiApp(router: buildRouter(initialLocation: Routes.orb)),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.mic));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    return (server, capture);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('talk-end')));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('bars react to mic frames, go flat when paused', (tester) async {
    final (_, capture) = await open(tester);
    final rest = barHeight(tester, 6);
    expect(rest, 6); // idle: low resting height
    for (var i = 0; i < 8; i++) {
      capture.emit(frame(0.4));
      await tester.pump(const Duration(milliseconds: 60));
    }
    await tester.pump(const Duration(milliseconds: 200));
    expect(barHeight(tester, 6), greaterThan(20));
    expect(barHeight(tester, 0), greaterThan(20));

    await tester.tap(find.byKey(const ValueKey('talk-pause')));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text(AppLocalizationsHi().orbPaused), findsOneWidget);
    for (var i = 0; i < 7; i++) {
      expect(barHeight(tester, i), 6);
    }
    capture.emit(frame(0.4)); // frames while paused change nothing
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    expect(barHeight(tester, 6), 6);
    await close(tester);
  });

  testWidgets('placeholder until the first partial, which then renders at once', (tester) async {
    final (server, _) = await open(tester);
    final hi = AppLocalizationsHi();
    expect(find.text(hi.orbSpeakPlaceholder), findsOneWidget);

    server.caption('farmer', 'सोयाबीन');
    await tester.pump(const Duration(milliseconds: 20)); // no debounce
    expect(find.text(hi.orbSpeakPlaceholder), findsNothing);
    expect(find.byKey(const ValueKey('talk-live-words')), findsOneWidget);
    expect(find.textContaining('सोयाबीन', findRichText: true), findsOneWidget);

    server.caption('farmer', ' का भाव');
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.textContaining('सोयाबीन का भाव', findRichText: true), findsOneWidget);
    await close(tester);
  });
}
