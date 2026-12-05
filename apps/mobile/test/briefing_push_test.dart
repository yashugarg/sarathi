import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sarathi/app/app.dart';
import 'package:sarathi/app/l10n/gen/app_localizations_hi.dart';
import 'package:sarathi/app/router.dart';
import 'package:sarathi/core/audio/audio_capture.dart';
import 'package:sarathi/core/audio/audio_player.dart';
import 'package:sarathi/core/audio/audio_providers.dart';
import 'package:sarathi/features/auth/auth_controller.dart' show currentFarmerIdProvider;
import 'package:sarathi/core/live/live_session.dart';
import 'package:sarathi/core/protocol/messages.dart';
import 'package:sarathi/features/briefing/briefing_source.dart';
import 'package:sarathi/platform/notifications/notifications.dart';
import 'package:sarathi/platform/notifications/permissions.dart';

import '../integration_test/fake_live_server.dart';

Map<String, dynamic> _fixture(String name) =>
    jsonDecode(File('../../protocol/fixtures/cards/$name').readAsStringSync()) as Map<String, dynamic>;

void main() {
  testWidgets('push tap opens the Briefing, which downloads and plays the MP3', (tester) async {
    tester.platformDispatcher.localeTestValue = const Locale('hi');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    final card = (ServerMessage.fromJson(_fixture('briefing.hi.json')) as CardMessage).payload as dynamic;
    final source = FakeBriefingSource(
      TodayBriefing(card: card, audioPath: 'briefings/f1/2026-11-20.mp3'),
    );
    final player = FakeBriefingPlayer();
    final notifications = FakeNotifications();
    final hi = AppLocalizationsHi();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        currentFarmerIdProvider.overrideWithValue('f1'),
        notificationsProvider.overrideWithValue(notifications),
        briefingSourceProvider.overrideWithValue(source),
        briefingPlayerProvider.overrideWithValue(player),
        audioCaptureProvider.overrideWithValue(FakeAudioCapture()),
        audioPlayerProvider.overrideWithValue(FakeAudioPlayer()),
      ],
      child: SarathiApp(router: buildRouter()),
    ));
    await tester.pumpAndSettle();
    expect(notifications.subscribed, ['f1']);

    notifications.taps.add('2026-11-20');
    await tester.pumpAndSettle();

    expect(find.text(hi.briefingTellMore), findsOneWidget);
    expect(source.downloaded, ['briefings/f1/2026-11-20.mp3']);
    expect(player.played, ['/cache/briefings/f1/2026-11-20.mp3']);
  });

  testWidgets('a permission_camera notice triggers the OS prompt', (tester) async {
    final server = FakeLiveServer();
    final perms = FakePermissions();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        liveChannelFactoryProvider.overrideWithValue(server.factory),
        audioCaptureProvider.overrideWithValue(FakeAudioCapture()),
        audioPlayerProvider.overrideWithValue(FakeAudioPlayer()),
        notificationsProvider.overrideWithValue(FakeNotifications()),
        permissionsProvider.overrideWithValue(perms),
      ],
      child: SarathiApp(router: buildRouter(initialLocation: Routes.orb)),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.mic));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    server.sendJson({
      'type': 'card',
      'card_id': 'n-1',
      'card_type': 'notice',
      'payload': {
        'speak': 'कैमरा चाहिए',
        'as_of': '2026-12-05T10:00:00+05:30',
        'source': 'sarathi',
        'notice_kind': 'info',
        'code': 'permission_camera',
        'params': {'permission': 'camera'},
      },
    });
    await tester.pump(const Duration(milliseconds: 100));

    expect(perms.requested, ['camera']);
  });
}
