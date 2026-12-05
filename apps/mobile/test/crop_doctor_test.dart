import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sarathi/app/app.dart';
import 'package:sarathi/app/l10n/gen/app_localizations_hi.dart';
import 'package:sarathi/app/router.dart';
import 'package:sarathi/core/audio/audio_capture.dart';
import 'package:sarathi/core/audio/audio_player.dart';
import 'package:sarathi/core/audio/audio_providers.dart';
import 'package:sarathi/core/live/live_session.dart';
import 'package:sarathi/core/photo/photo_flow.dart';
import 'package:sarathi/features/auth/auth_controller.dart' show currentFarmerIdProvider;
import 'package:sarathi/features/crop/diagnosis_screen.dart';
import 'package:sarathi/platform/notifications/notifications.dart';
import 'package:sarathi/platform/notifications/permissions.dart';

import '../integration_test/fake_live_server.dart';

class _FakeCamera implements PhotoCamera {
  @override
  Future<Uint8List?> capture() async => Uint8List.fromList([1, 2, 3]);
}

class _FakeStore implements PhotoStore {
  @override
  Future<void> upload(String path, Uint8List jpeg) async {}
}

Map<String, dynamic> _card(String name) =>
    jsonDecode(File('../../protocol/fixtures/cards/$name').readAsStringSync()) as Map<String, dynamic>;

Future<void> _loadFonts() async {
  for (final (family, file) in [
    ('NotoSans', 'NotoSans-Variable.ttf'),
    ('NotoSansDevanagari', 'NotoSansDevanagari-Variable.ttf'),
  ]) {
    final bytes = File('assets/fonts/$file').readAsBytesSync();
    final loader = FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)));
    await loader.load();
  }
}

/// Set CROP_SHOT_DIR to also write the rendered PNGs.
final _shot = Platform.environment['CROP_SHOT_DIR'];
final _boundary = GlobalKey();

Future<FakeLiveServer> _pump(WidgetTester tester, List<Uri> calls, {String locale = 'hi'}) async {
  tester.platformDispatcher.localeTestValue = Locale(locale);
  addTearDown(tester.platformDispatcher.clearLocaleTestValue);
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final server = FakeLiveServer();
  await tester.pumpWidget(RepaintBoundary(
    key: _boundary,
    child: ProviderScope(
      overrides: [
        liveChannelFactoryProvider.overrideWithValue(server.factory),
        audioCaptureProvider.overrideWithValue(FakeAudioCapture()),
        audioPlayerProvider.overrideWithValue(FakeAudioPlayer()),
        currentFarmerIdProvider.overrideWithValue('f1'),
        photoCameraProvider.overrideWithValue(_FakeCamera()),
        photoStoreProvider.overrideWithValue(_FakeStore()),
        photoCompressorProvider.overrideWithValue((b) async => b),
        permissionsProvider.overrideWithValue(FakePermissions()),
        notificationsProvider.overrideWithValue(FakeNotifications()),
        callLauncherProvider.overrideWithValue((u) async => calls.add(u)),
      ],
      child: SarathiApp(router: buildRouter(initialLocation: Routes.diagnosis)),
    ),
  ));
  await tester.pumpAndSettle();
  return server;
}

Future<void> _png(WidgetTester tester, String name) async {
  final dir = _shot;
  if (dir == null) return;
  await tester.runAsync(() async {
    final b = _boundary.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: 1);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    Directory(dir).createSync(recursive: true);
    File('$dir/$name').writeAsBytesSync(data!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(_loadFonts);
  final hi = AppLocalizationsHi();

  testWidgets('start state: designed elements; photo button starts the photo flow; KCC calls', (tester) async {
    final calls = <Uri>[];
    final server = await _pump(tester, calls);
    expect(find.text(hi.homeCropDoctor), findsOneWidget);
    expect(find.text(hi.cropStartTitle), findsOneWidget);
    expect(find.text(hi.cropStartHint), findsOneWidget);
    expect(find.text(hi.cropHowTitle), findsOneWidget);
    for (final t in [hi.cropHow1, hi.cropHow2, hi.cropHow3]) {
      expect(find.text(t), findsOneWidget);
    }
    expect(find.text(hi.cropKccLine), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _png(tester, 'crop-v2-start-hi.png');

    await tester.tap(find.text(hi.cropKccLine));
    expect(calls, [kccUri]);

    await tester.tap(find.text(hi.homeCropPhoto));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(server.received.any((m) => m['type'] == 'image.attached'), isTrue);
  });

  testWidgets('result state from diagnosis + remedy + escalate fixtures', (tester) async {
    final calls = <Uri>[];
    final server = await _pump(tester, calls);
    final c = ProviderScope.containerOf(tester.element(find.byType(SarathiApp)));
    await tester.runAsync(() => c.read(liveSessionProvider.notifier).start(locale: 'hi', screen: 'diagnosis'));
    await tester.pump(const Duration(milliseconds: 200));
    server.sendJson(_card('diagnosis.hi.json'));
    server.sendJson(_card('remedy.hi.json'));
    server.sendJson(_card('escalate.hi.json'));
    await tester.pumpAndSettle();

    expect(find.text(hi.cropStartTitle), findsNothing);
    expect(find.text('सोयाबीन'), findsOneWidget); // subtitle
    expect(find.text(hi.cropMostLikely), findsOneWidget);
    expect(find.text('नाइट्रोजन की कमी'), findsOneWidget);
    expect(find.text(hi.cropConfChip('medium')), findsOneWidget);
    expect(find.text(hi.cropWhy), findsOneWidget);
    expect(find.text(hi.cropSymptom('yellow_leaves')), findsOneWidget);
    expect(find.text(hi.cropSymptom('lower_leaves_first')), findsOneWidget);
    expect(find.text(hi.cropSecond('पीला मोज़ैक', 'low')), findsOneWidget);
    expect(find.text(hi.cardRemedyActions), findsOneWidget);
    expect(find.text(hi.cropFirstTag), findsOneWidget);
    expect(find.text('यूरिया का 2% घोल छिड़कें'), findsOneWidget);
    expect(find.text(hi.cropMedicineTag), findsOneWidget);
    expect(find.text('लेबल के अनुसार · ${hi.cardPhi(7)}'), findsOneWidget);
    expect(find.text('${hi.cropRegNote} · दस्ताने और मास्क पहनें'), findsOneWidget);
    expect(find.text(hi.cardSpeak), findsOneWidget);
    expect(find.text(hi.cropDisclaimer), findsOneWidget);
    expect(find.text(hi.cropYourPhoto), findsOneWidget); // no photo taken: dashed placeholder
    expect(tester.takeException(), isNull);
    await _png(tester, 'crop-v2-result-hi.png');

    await tester.tap(find.text(hi.cardSpeak));
    await tester.pump();
    final speak = server.received.singleWhere((m) => m['type'] == 'ui.speak');
    expect(speak['card_id'], 'card-rem-01');

    await tester.tap(find.text(hi.cropExpertLine('1800-180-1551')));
    expect(calls, [kccUri]);
  });

  testWidgets('a new session clears the previous photo, so a voice-only diagnosis shows the placeholder', (tester) async {
    final server = await _pump(tester, []);
    final c = ProviderScope.containerOf(tester.element(find.byType(SarathiApp)));
    c.read(lastPhotoProvider.notifier).set(Uint8List.fromList([1, 2, 3]));
    expect(c.read(lastPhotoProvider), isNotNull);
    await tester.runAsync(() => c.read(liveSessionProvider.notifier).start(locale: 'hi', screen: 'diagnosis'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(c.read(lastPhotoProvider), isNull);
    server.sendJson(_card('diagnosis.hi.json'));
    await tester.pumpAndSettle();
    expect(find.text(hi.cropYourPhoto), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('escalate-only result shows the escalation title and text above the expert button', (tester) async {
    final server = await _pump(tester, []);
    final c = ProviderScope.containerOf(tester.element(find.byType(SarathiApp)));
    await tester.runAsync(() => c.read(liveSessionProvider.notifier).start(locale: 'hi', screen: 'diagnosis'));
    await tester.pump(const Duration(milliseconds: 200));
    server.sendJson(_card('escalate.hi.json'));
    await tester.pumpAndSettle();
    expect(find.text(hi.cardEscalateTitle), findsOneWidget);
    expect(find.text('इसके लिए किसान कॉल सेंटर से बात करें।'), findsOneWidget);
    expect(find.text(hi.cropExpertLine('1800-180-1551')), findsOneWidget);
  });
}
