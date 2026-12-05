import 'dart:convert';
import 'dart:io';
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
import 'package:sarathi/features/auth/auth_controller.dart' show currentFarmerIdProvider;
import 'package:sarathi/core/live/live_session.dart';
import 'package:sarathi/features/crop/diagnosis_screen.dart';
import 'package:sarathi/features/crop/photo_flow.dart';
import 'package:sarathi/platform/notifications/notifications.dart';
import 'package:sarathi/platform/notifications/permissions.dart';

import '../integration_test/fake_live_server.dart';

class _FakeCamera implements PhotoCamera {
  @override
  Future<Uint8List?> capture() async => Uint8List.fromList([1, 2, 3]);
}

class _FakeStore implements PhotoStore {
  final uploads = <String, Uint8List>{};
  @override
  Future<void> upload(String path, Uint8List jpeg) async => uploads[path] = jpeg;
}

Map<String, dynamic> _card(String name) =>
    jsonDecode(File('../../protocol/fixtures/cards/$name').readAsStringSync()) as Map<String, dynamic>;

void main() {
  testWidgets('photo -> upload -> image.attached -> diagnosis + remedy on the Diagnosis screen', (tester) async {
    tester.platformDispatcher.localeTestValue = const Locale('hi');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    final server = FakeLiveServer();
    final store = _FakeStore();
    final perms = FakePermissions();
    final hi = AppLocalizationsHi();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        cardWiring,
        cropCardWiring,
        liveChannelFactoryProvider.overrideWithValue(server.factory),
        audioCaptureProvider.overrideWithValue(FakeAudioCapture()),
        audioPlayerProvider.overrideWithValue(FakeAudioPlayer()),
        currentFarmerIdProvider.overrideWithValue('f1'),
        photoCameraProvider.overrideWithValue(_FakeCamera()),
        photoStoreProvider.overrideWithValue(store),
        photoCompressorProvider.overrideWithValue((b) async => b),
        permissionsProvider.overrideWithValue(perms),
        notificationsProvider.overrideWithValue(FakeNotifications()),
        callLauncherProvider.overrideWithValue((_) async {}),
      ],
      child: SarathiApp(router: buildRouter(initialLocation: Routes.orb)),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.photo_camera));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }

    expect(perms.requested, ['camera']);
    expect(store.uploads.keys.single, matches(RegExp(r'^uploads/f1/ph-\d+\.jpg$')));
    final attached = server.received.singleWhere((m) => m['type'] == 'image.attached');
    expect(attached['storage_path'], store.uploads.keys.single);
    expect(find.text(hi.photoChecking), findsOneWidget);

    server.sendJson(_card('diagnosis.hi.json'));
    server.sendJson(_card('remedy.hi.json'));
    await tester.pumpAndSettle();

    expect(find.text(hi.diagnosisTitle), findsOneWidget);
    expect(find.textContaining('यूरिया का 2% घोल छिड़कें'), findsOneWidget);
    expect(find.text(hi.kccCall, skipOffstage: false), findsOneWidget);
  });
}
