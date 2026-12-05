import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sarathi/app/app.dart';
import 'package:sarathi/app/l10n/gen/app_localizations_hi.dart';
import 'package:sarathi/app/router.dart';
import 'package:sarathi/features/auth/auth_controller.dart';
import 'package:sarathi/core/audio/audio_capture.dart';
import 'package:sarathi/core/audio/audio_player.dart';
import 'package:sarathi/core/audio/audio_providers.dart';
import 'package:sarathi/core/live/live_session.dart';

import '../integration_test/fake_live_server.dart';

void main() {
  testWidgets('sarathi://talk deep link opens the Orb overlay', (tester) async {
    tester.platformDispatcher.localeTestValue = const Locale('hi');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    final router = buildRouter(initialLocation: 'sarathi://talk');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          liveChannelFactoryProvider.overrideWithValue(
            FakeLiveServer().factory,
          ),
          audioCaptureProvider.overrideWithValue(FakeAudioCapture()),
          audioPlayerProvider.overrideWithValue(FakeAudioPlayer()),
        ],
        child: SarathiApp(router: router),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text(AppLocalizationsHi().orbListening), findsOneWidget);
    expect(router.state.uri.path, Routes.orb);
  });

  testWidgets('starts on Home in Hindi', (tester) async {
    tester.platformDispatcher.localeTestValue = const Locale('hi');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    await tester.pumpWidget(
      ProviderScope(child: SarathiApp(router: buildRouter())),
    );
    await tester.pumpAndSettle();

    expect(find.text('नमस्ते'), findsOneWidget);
    expect(find.byType(Scaffold), findsOneWidget);
  });

  testWidgets(
    'cold-start sarathi://talk survives auth loading and lands on Orb',
    (tester) async {
      tester.platformDispatcher.localeTestValue = const Locale('hi');
      addTearDown(tester.platformDispatcher.clearLocaleTestValue);
      final status = ValueNotifier(AuthStatus.loading);
      final router = buildRouter(
        initialLocation: 'sarathi://talk',
        auth: status,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            liveChannelFactoryProvider.overrideWithValue(
              FakeLiveServer().factory,
            ),
            audioCaptureProvider.overrideWithValue(FakeAudioCapture()),
            audioPlayerProvider.overrideWithValue(FakeAudioPlayer()),
          ],
          child: SarathiApp(router: router),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(router.state.uri.path, Routes.splash);

      status.value = AuthStatus.ready;
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));

      expect(router.state.uri.toString(), '/orb?autostart=1');
    },
  );
}
