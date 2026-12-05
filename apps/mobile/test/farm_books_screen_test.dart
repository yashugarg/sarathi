import 'dart:io';
import 'dart:ui' as ui;

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/widgets.dart';
import 'package:sarathi/features/hisaab/worker_ledger_screen.dart';
import 'package:sarathi/features/orb/orb_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sarathi/app/app.dart';
import 'package:sarathi/app/locale_provider.dart';
import 'package:sarathi/app/router.dart';
import 'package:sarathi/core/audio/audio_capture.dart';
import 'package:sarathi/core/audio/audio_player.dart';
import 'package:sarathi/core/audio/audio_providers.dart';
import 'package:sarathi/core/data/data_providers.dart';
import 'package:sarathi/core/live/live_session.dart';

import '../integration_test/fake_live_server.dart';

import 'package:sarathi/features/auth/auth_controller.dart';
import 'package:sarathi/platform/widgets/home_widgets_provider.dart';

import 'data_screens_test.dart' show seeded, loadAppFonts, widgets;

class _Hi extends LocaleNotifier {
  @override
  Locale build() => const Locale('hi');
}

/// The design's numbers (Hisab.dc.html): profit 73,000, six cost categories, four dues.
Future<FakeFirebaseFirestore> designSeed() async {
  final db = await seeded();
  final f = db.collection('farmers').doc('demo_ramesh');
  await f.collection('summaries').doc('kharif_2026').update({
    'costs_by_category': {
      'labour': 7110000,
      'seed': 2400000,
      'fertiliser': 2200000,
      'spray': 1200000,
      'diesel': 800000,
      'other': 380000,
    },
  });
  await f.collection('parties').doc('shyam').set({
    'name': 'श्याम',
    'kind': 'labourer',
    'balance_paise': 5000000,
  });
  await f.collection('parties').doc('geeta').set({
    'name': 'गीता',
    'kind': 'labourer',
    'balance_paise': 150000,
  });
  return db;
}

Future<GlobalKey> _pump(
  WidgetTester tester,
  FakeFirebaseFirestore db, {
  Size size = const Size(390, 844),
  bool hindi = true,
}) async {
  tester.platformDispatcher.localeTestValue = Locale(hindi ? 'hi' : 'en');
  addTearDown(tester.platformDispatcher.clearLocaleTestValue);
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: ProviderScope(
        overrides: [
          firestoreProvider.overrideWithValue(db),
          homeWidgetsProvider.overrideWithValue(widgets),
          currentFarmerIdProvider.overrideWithValue('demo_ramesh'),
          liveChannelFactoryProvider.overrideWithValue(
            FakeLiveServer().factory,
          ),
          audioCaptureProvider.overrideWithValue(FakeAudioCapture()),
          audioPlayerProvider.overrideWithValue(FakeAudioPlayer()),
          if (hindi) localeProvider.overrideWith(_Hi.new),
        ],
        child: SarathiApp(
          router: buildRouter(initialLocation: Routes.farmBooks),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return key;
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('hero, season, bar segments and sorted dues match the design', (
    tester,
  ) async {
    await _pump(tester, await designSeed());
    expect(find.text('हिसाब-किताब'), findsOneWidget);
    expect(find.text('ख़रीफ़ 2026'), findsOneWidget);
    expect(find.text('इस सीज़न का मुनाफ़ा'), findsOneWidget);
    expect(find.text('₹73,000'), findsOneWidget);
    expect(find.text('₹2,13,900'), findsOneWidget);
    expect(find.text('₹1,40,900'), findsOneWidget);
    expect(
      find.text('₹67,900'),
      findsOneWidget,
    ); // dues_to_pay from the summary

    // Segments have real height and are ordered largest first (widest to narrowest).
    final order = ['labour', 'seed', 'fertiliser', 'spray', 'diesel', 'other'];
    var prevWidth = double.infinity;
    var prevLeft = -1.0;
    for (final c in order) {
      final r = tester.getRect(find.byKey(ValueKey('bar-$c')));
      expect(r.height, 18, reason: c);
      expect(r.width, lessThanOrEqualTo(prevWidth), reason: c);
      expect(r.left, greaterThan(prevLeft), reason: c);
      prevWidth = r.width;
      prevLeft = r.left;
    }
    expect(find.text('मज़दूरी'), findsOneWidget);
    expect(find.text('₹71,100'), findsOneWidget);

    // Dues: largest first, with the kind label; the dealer is not a link.
    final ys = [
      for (final k in [
        'worker-shyam',
        'due-gupta',
        'worker-ramu',
        'worker-geeta',
      ])
        tester.getTopLeft(find.byKey(ValueKey(k))).dy,
    ];
    expect(ys, [...ys]..sort());
    expect(
      find.textContaining('· मज़दूर', findRichText: true),
      findsNWidgets(3),
    );
    expect(
      find.textContaining('· दुकानदार', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('₹50,000'), findsOneWidget);
    expect(find.text('बोलकर हिसाब लिखिए'), findsOneWidget);
    expect(find.text('Recent entries'), findsNothing);
  });

  testWidgets('a worker row opens that worker\'s ledger', (tester) async {
    await _pump(tester, await designSeed());
    await tester.tap(find.byKey(const ValueKey('worker-ramu')));
    await tester.pumpAndSettle();
    expect(find.text('₹2,200'), findsOneWidget); // Ramu's payment entry
    expect(find.byType(WorkerLedgerScreen), findsOneWidget);
  });

  testWidgets('the mic pill opens Talk with autostart', (tester) async {
    await _pump(tester, await designSeed());
    await tester.tap(find.byKey(const ValueKey('talk-pill')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(OrbScreen), findsOneWidget);
  });

  testWidgets('a small phone scrolls instead of clipping', (tester) async {
    await _pump(tester, await designSeed(), size: const Size(360, 560));
    expect(tester.takeException(), isNull);
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -600),
    );
    await tester.pump();
    expect(
      tester.getBottomLeft(find.byKey(const ValueKey('talk-pill'))).dy,
      lessThanOrEqualTo(560),
    );
  });

  testWidgets('render 390x844 PNG (Hindi, set HISAB_PNG to a path)', (
    tester,
  ) async {
    final key = await _pump(tester, await designSeed());
    await tester.runAsync(() async {
      final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final img = await b.toImage(pixelRatio: 1);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      final out = Platform.environment['HISAB_PNG']!;
      File(out).createSync(recursive: true);
      File(out).writeAsBytesSync(data!.buffer.asUint8List());
    });
  }, skip: Platform.environment['HISAB_PNG'] == null);
}
