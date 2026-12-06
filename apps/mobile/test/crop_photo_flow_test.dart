import 'dart:async';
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
import 'package:sarathi/core/photo/photo_flow.dart';
import 'package:sarathi/platform/notifications/notifications.dart';
import 'package:sarathi/platform/notifications/permissions.dart';

import '../integration_test/fake_live_server.dart';

class _FakeCamera implements PhotoCamera {
  @override
  Future<Uint8List?> capture() async => Uint8List.fromList([1, 2, 3]);
}

class _SlowStore implements PhotoStore {
  final gate = Completer<void>();
  bool fail = false;
  @override
  Future<void> upload(String path, Uint8List jpeg) async {
    await gate.future;
    if (fail) throw StateError('upload failed');
  }
}

/// Each upload waits on its own gate, so a test can finish photo 1 and photo 2 separately.
class _QueueStore implements PhotoStore {
  final gates = <Completer<bool>>[]; // complete with true to throw
  @override
  Future<void> upload(String path, Uint8List jpeg) async {
    final g = Completer<bool>();
    gates.add(g);
    if (await g.future) throw StateError('upload failed');
  }
}

class _FakeStore implements PhotoStore {
  final uploads = <String, Uint8List>{};
  @override
  Future<void> upload(String path, Uint8List jpeg) async => uploads[path] = jpeg;
}

Map<String, dynamic> _card(String name) =>
    jsonDecode(File('../../protocol/fixtures/cards/$name').readAsStringSync()) as Map<String, dynamic>;

Future<(FakeLiveServer, _FakeStore)> _pump(WidgetTester tester, String initial, {PhotoStore? slow}) async {
  tester.platformDispatcher.localeTestValue = const Locale('hi');
  addTearDown(tester.platformDispatcher.clearLocaleTestValue);
  final server = FakeLiveServer();
  final store = _FakeStore();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      cardWiring,
      cropCardWiring,
      liveChannelFactoryProvider.overrideWithValue(server.factory),
      audioCaptureProvider.overrideWithValue(FakeAudioCapture()),
      audioPlayerProvider.overrideWithValue(FakeAudioPlayer()),
      currentFarmerIdProvider.overrideWithValue('f1'),
      photoCameraProvider.overrideWithValue(_FakeCamera()),
      photoStoreProvider.overrideWithValue(slow ?? store),
      photoCompressorProvider.overrideWithValue((b) async => b),
      permissionsProvider.overrideWithValue(FakePermissions()),
      notificationsProvider.overrideWithValue(FakeNotifications()),
      callLauncherProvider.overrideWithValue((_) async {}),
    ],
    child: SarathiApp(router: buildRouter(initialLocation: initial)),
  ));
  await tester.pumpAndSettle();
  return (server, store);
}

Future<void> _pumpFor(WidgetTester tester, int ms) async {
  for (var i = 0; i < ms ~/ 150; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

void main() {
  testWidgets('Crop check with no cards offers a photo button that sends the photo and opens the orb', (tester) async {
    final hi = AppLocalizationsHi();
    final (server, store) = await _pump(tester, Routes.diagnosis);

    expect(find.text(hi.cropStartTitle), findsOneWidget);
    await tester.tap(find.text(hi.homeCropPhoto));
    await _pumpFor(tester, 1500);

    expect(store.uploads, hasLength(1));
    expect(server.received.any((m) => m['type'] == 'image.attached'), isTrue);
    expect(find.text(hi.photoChecking), findsOneWidget); // now on the orb screen
    expect(find.text(hi.cropStartTitle), findsNothing);
  });

  testWidgets('shows a sending overlay right after the photo is taken and clears it on hand-off', (tester) async {
    final hi = AppLocalizationsHi();
    final slow = _SlowStore();
    await _pump(tester, Routes.diagnosis, slow: slow);

    await tester.tap(find.text(hi.homeCropPhoto));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text(hi.photoSending), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsWidgets);

    slow.gate.complete();
    await _pumpFor(tester, 1500);
    expect(find.text(hi.photoSending), findsNothing);
    expect(find.text(hi.photoChecking), findsOneWidget); // handed off, now on the orb screen
  });

  testWidgets('a failed upload clears the overlay, shows the error and returns to normal', (tester) async {
    final hi = AppLocalizationsHi();
    final slow = _SlowStore()..fail = true;
    await _pump(tester, Routes.diagnosis, slow: slow);

    await tester.tap(find.text(hi.homeCropPhoto));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text(hi.photoSending), findsOneWidget);

    slow.gate.complete();
    await _pumpFor(tester, 600);
    expect(find.text(hi.photoSending), findsNothing);
    expect(find.text(hi.photoFailed), findsOneWidget);
    expect(find.text(hi.cropStartTitle), findsOneWidget);
    expect(find.text(hi.homeCropPhoto), findsOneWidget);
    final c = ProviderScope.containerOf(tester.element(find.byType(SarathiApp)));
    expect(c.read(sendingPhotoProvider), isNull);
  });

  testWidgets('a stalled upload times out into the failed path and a late finish sends nothing', (tester) async {
    final hi = AppLocalizationsHi();
    final slow = _SlowStore();
    final (server, _) = await _pump(tester, Routes.diagnosis, slow: slow);

    await tester.tap(find.text(hi.homeCropPhoto));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text(hi.photoSending), findsOneWidget);

    await tester.pump(PhotoFlow.sendTimeout + const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(hi.photoSending), findsNothing);
    expect(find.text(hi.photoFailed), findsOneWidget);
    final c = ProviderScope.containerOf(tester.element(find.byType(SarathiApp)));
    expect(c.read(sendingPhotoProvider), isNull);

    slow.gate.complete(); // late completion
    await _pumpFor(tester, 1500);
    expect(c.read(photoFlowProvider), PhotoStatus.idle);
    expect(server.received.any((m) => m['type'] == 'image.attached'), isFalse);
  });

  testWidgets('an upload that throws after a cancel stays idle with no snackbar', (tester) async {
    final hi = AppLocalizationsHi();
    final slow = _SlowStore()..fail = true;
    await _pump(tester, Routes.diagnosis, slow: slow);

    await tester.tap(find.text(hi.homeCropPhoto));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 100));

    slow.gate.complete(); // abandoned upload now throws
    await _pumpFor(tester, 1000);
    final c = ProviderScope.containerOf(tester.element(find.byType(SarathiApp)));
    expect(c.read(photoFlowProvider), PhotoStatus.idle);
    expect(find.text(hi.photoFailed), findsNothing);
  });

  testWidgets('a cancelled photo 1 throwing late does not kill photo 2', (tester) async {
    final hi = AppLocalizationsHi();
    final q = _QueueStore();
    final (server, _) = await _pump(tester, Routes.diagnosis, slow: q);

    await tester.tap(find.text(hi.homeCropPhoto));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.binding.handlePopRoute(); // cancel photo 1
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text(hi.homeCropPhoto)); // photo 2
    await tester.pump(const Duration(milliseconds: 50));
    expect(q.gates, hasLength(2));
    expect(find.text(hi.photoSending), findsOneWidget);

    q.gates[0].complete(true); // stale photo 1 throws
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(hi.photoFailed), findsNothing);
    expect(find.text(hi.photoSending), findsOneWidget);

    q.gates[1].complete(false);
    await _pumpFor(tester, 1500);
    expect(server.received.where((m) => m['type'] == 'image.attached'), hasLength(1));
    expect(find.text(hi.photoFailed), findsNothing);
    expect(find.text(hi.photoChecking), findsOneWidget);
  });

  testWidgets('back during sending cancels quietly', (tester) async {
    final hi = AppLocalizationsHi();
    final slow = _SlowStore();
    final (server, _) = await _pump(tester, Routes.diagnosis, slow: slow);

    await tester.tap(find.text(hi.homeCropPhoto));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text(hi.photoSending), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(hi.photoSending), findsNothing);
    expect(find.text(hi.photoFailed), findsNothing);
    final c = ProviderScope.containerOf(tester.element(find.byType(SarathiApp)));
    expect(c.read(sendingPhotoProvider), isNull);
    expect(c.read(photoFlowProvider), PhotoStatus.idle);

    slow.gate.complete();
    await _pumpFor(tester, 1500);
    expect(server.received.any((m) => m['type'] == 'image.attached'), isFalse);
    expect(find.text(hi.cropStartTitle), findsOneWidget);
  });

  testWidgets('checking state clears after 90 s without a diagnosis', (tester) async {
    final hi = AppLocalizationsHi();
    await _pump(tester, Routes.orb);
    await tester.tap(find.byIcon(Icons.photo_camera_outlined));
    await _pumpFor(tester, 1500);
    expect(find.text(hi.photoChecking), findsOneWidget);

    await tester.pump(const Duration(seconds: 91));
    expect(find.text(hi.photoChecking), findsNothing);
    expect(find.byIcon(Icons.photo_camera_outlined), findsOneWidget);
  });

  testWidgets('checking state clears when the live session ends', (tester) async {
    final hi = AppLocalizationsHi();
    await _pump(tester, Routes.orb);
    await tester.tap(find.byIcon(Icons.photo_camera_outlined));
    await _pumpFor(tester, 1500);
    expect(find.text(hi.photoChecking), findsOneWidget);

    final c = ProviderScope.containerOf(tester.element(find.byType(SarathiApp)));
    await tester.runAsync(() => c.read(liveSessionProvider.notifier).end());
    await tester.pump();
    expect(find.text(hi.photoChecking), findsNothing);
  });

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

    await tester.tap(find.byIcon(Icons.photo_camera_outlined));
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

    expect(find.text(hi.homeCropDoctor), findsOneWidget);
    expect(find.textContaining('यूरिया का 2% घोल छिड़कें'), findsOneWidget);
    expect(find.text(hi.cropExpertLine('1800-180-1551'), skipOffstage: false), findsOneWidget);
  });
}
