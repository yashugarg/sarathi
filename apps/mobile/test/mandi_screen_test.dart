import 'dart:io';
import 'dart:typed_data' show ByteData;
import 'dart:ui' as ui;

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sarathi/app/app.dart';
import 'package:sarathi/app/locale_provider.dart';
import 'package:sarathi/app/router.dart';
import 'package:sarathi/app/theme.dart';
import 'package:sarathi/core/audio/audio_capture.dart';
import 'package:sarathi/core/audio/audio_player.dart';
import 'package:sarathi/core/audio/audio_providers.dart';
import 'package:sarathi/core/data/data_providers.dart';
import 'package:sarathi/core/live/live_session.dart';
import 'package:sarathi/features/orb/orb_screen.dart';

import '../integration_test/fake_live_server.dart';
import 'package:sarathi/features/auth/auth_controller.dart';
import 'package:sarathi/platform/widgets/home_widgets_provider.dart';


import 'data_screens_test.dart' show loadAppFonts, seeded, widgets;

class _Locale extends LocaleNotifier {
  _Locale(this.code);
  final String code;
  @override
  Locale build() => Locale(code);
}

/// The design's data (Mandi.dc.html): Saanver 4,665 / Mhow 4,566 / Indore 4,516.
Future<FakeFirebaseFirestore> _db() async {
  final db = await seeded();
  for (final (id, hi, en) in [('saanver', 'सांवेर', 'Saanver'), ('mhow', 'महू', 'Mhow')]) {
    await db.collection('mandis').doc(id).set({'names': {'hi': hi, 'en': en}});
  }
  await db.collection('mandis').doc('indore').set({'names': {'hi': 'इंदौर', 'en': 'Indore'}});
  await db.collection('prices_today').doc('soybean').set({
    'as_of': '2026-12-03',
    'by_mandi': {
      'indore': {'date': '2026-12-03', 'min': 440000, 'modal': 451600, 'max': 460000},
      'saanver': {'date': '2026-12-03', 'min': 450000, 'modal': 466500, 'max': 470000},
      'mhow': {'date': '2026-12-03', 'min': 445000, 'modal': 456600, 'max': 465000},
    },
  });
  await db.collection('prices_today').doc('wheat').set({
    'as_of': '2026-12-03',
    'by_mandi': {
      'indore': {'date': '2026-12-03', 'min': 250000, 'modal': 260000, 'max': 270000},
    },
  });
  // Real shape: one point a day to 3 Dec, the last equal to today's price, the pinned variety
  // plus a pricier variety that must not reach the chart.
  final end = DateTime(2026, 12, 3);
  for (final (id, today) in [('indore', 451600), ('saanver', 466500), ('mhow', 456600)]) {
    String d(int ago) => end.subtract(Duration(days: ago)).toIso8601String().substring(0, 10);
    int modal(int ago) => ago == 0 ? today : today - 3000 + (ago * 37) % 2500 + (ago == 45 ? 9000 : 0);
    await db.collection('price_series').doc('soybean_$id').set({
      'variety': 'Yellow',
      'last_date': '2026-12-03',
      'points': [
        for (var ago = 89; ago >= 0; ago--) ...[
          {'date': d(ago), 'min': modal(ago) - 5000, 'modal': modal(ago), 'max': modal(ago) + 5000, 'variety': 'Yellow'},
          {'date': d(ago), 'min': 600000, 'modal': 610000, 'max': 620000, 'variety': 'Black'},
        ],
      ],
    });
  }
  return db;
}

final _boundary = GlobalKey();

Future<GoRouter> _pump(WidgetTester tester, FakeFirebaseFirestore db, {String lang = 'en', Size size = const Size(390, 844)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = buildRouter(initialLocation: '/prices?crop=soybean');
  await tester.pumpWidget(ProviderScope(
    overrides: [
      firestoreProvider.overrideWithValue(db),
      currentFarmerIdProvider.overrideWithValue('demo_ramesh'),
      homeWidgetsProvider.overrideWithValue(widgets),
      liveChannelFactoryProvider.overrideWithValue(FakeLiveServer().factory),
      audioCaptureProvider.overrideWithValue(FakeAudioCapture()),
      audioPlayerProvider.overrideWithValue(FakeAudioPlayer()),
      localeProvider.overrideWith(() => _Locale(lang)),
    ],
    child: RepaintBoundary(key: _boundary, child: SarathiApp(router: router)),
  ));
  await tester.pumpAndSettle();
  return router;
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('hero shows the best mandi and price; ranking is best first', (tester) async {
    await _pump(tester, await _db());
    expect(find.text('Best today · Saanver'), findsOneWidget);
    expect(find.byKey(const ValueKey('hero-price')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const ValueKey('hero-price'))).data, '₹4,665');
    expect(find.text('per quintal'), findsOneWidget);
    expect(find.text('Price of 3 Dec · information only, not advice to sell'), findsOneWidget);
    expect(find.text('Saanver · past days'), findsOneWidget);
    final ys = [
      for (final id in ['saanver', 'mhow', 'indore'])
        tester.getTopLeft(find.byKey(ValueKey('rank-$id'))).dy,
    ];
    expect(ys[0] < ys[1] && ys[1] < ys[2], isTrue);
    expect(find.text('1. Saanver'), findsOneWidget);
    expect(find.text('3. Indore'), findsOneWidget);
    // High/low come from the plotted modal prices of the pinned variety, today's included.
    expect(find.text('Highest ₹4,665'), findsOneWidget);
    expect(find.textContaining('Lowest'), findsOneWidget);
    expect(find.textContaining('Lowest'), findsOneWidget);
  });

  Finder rank(String id) => find.byKey(ValueKey('rank-$id'));
  bool selected(WidgetTester tester, String id) =>
      tester.getSemantics(rank(id)).flagsCollection.isSelected == ui.Tristate.isTrue;

  testWidgets('tapping a ranking row selects it and switches the chart mandi', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, await _db());
    expect(find.text('Tap a mandi to see its chart'), findsOneWidget);
    // Default: the best mandi is the selected one.
    expect(selected(tester, 'saanver'), isTrue);
    await tester.ensureVisible(rank('indore'));
    await tester.tap(rank('indore'));
    await tester.pumpAndSettle();
    expect(find.text('Indore · past days'), findsOneWidget);
    expect([for (final id in ['saanver', 'mhow', 'indore']) selected(tester, id)],
        [false, false, true]);
    expect(find.byKey(const ValueKey('rank-selected-tag')), findsOneWidget);
    expect(find.text('On chart'), findsOneWidget);
    // The best row keeps its numbering.
    expect(find.text('1. Saanver'), findsOneWidget);
    // The mandi name in the chart title takes the brand colour.
    final title = tester.widget<RichText>(
        find.descendant(of: find.byKey(const ValueKey('chart-title')), matching: find.byType(RichText)));
    final spans = <TextSpan>[];
    title.text.visitChildren((s) {
      if (s is TextSpan && s.text != null) spans.add(s);
      return true;
    });
    expect(spans.where((s) => s.text == 'Indore').single.style!.color, SarathiColors.brand);
    handle.dispose();
  });

  testWidgets('switching crop resets the selection to that crop\'s best mandi', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, await _db());
    await tester.ensureVisible(rank('indore'));
    await tester.tap(rank('indore'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('crop-wheat')));
    await tester.tap(find.byKey(const ValueKey('crop-wheat')));
    await tester.pumpAndSettle();
    expect(selected(tester, 'indore'), isTrue);
    expect(find.byKey(const ValueKey('rank-selected-tag')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('crop-soybean')));
    await tester.pumpAndSettle();
    expect(selected(tester, 'saanver'), isTrue);
    expect(selected(tester, 'indore'), isFalse);
    handle.dispose();
  });

  testWidgets('chips switch the crop and its data', (tester) async {
    await _pump(tester, await _db());
    expect(find.byKey(const ValueKey('crop-soybean')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('crop-wheat')));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const ValueKey('hero-price'))).data, '₹2,600');
    expect(find.text('Best today · Indore'), findsOneWidget);
  });

  testWidgets('30/90 day toggle changes the high and low', (tester) async {
    await _pump(tester, await _db());
    String high() => tester.widget<Text>(find.byKey(const ValueKey('high'))).data!;
    final h30 = high();
    await tester.tap(find.byKey(const ValueKey('period-90')));
    await tester.pumpAndSettle();
    expect(high(), isNot(h30));
  });

  testWidgets('the mic pill opens Talk with autostart', (tester) async {
    final router = await _pump(tester, await _db());
    await tester.tap(find.byKey(const ValueKey('ask')));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    final orb = tester.widget<OrbScreen>(find.byType(OrbScreen));
    expect(orb.autostart, isTrue);
    expect(router.state.uri.path, Routes.orb);
  });

  testWidgets('renders 390x844 in Hindi to a PNG', (tester) async {
    // Icons render as boxes without the icon font; load it when the SDK has it (picture only).
    final root = Platform.environment['FLUTTER_ROOT'];
    final iconFont = root == null
        ? null
        : File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (iconFont != null && iconFont.existsSync()) {
      await (FontLoader('MaterialIcons')
            ..addFont(Future.value(ByteData.sublistView(iconFont.readAsBytesSync()))))
          .load();
    }
    await _pump(tester, await _db(), lang: 'hi');
    expect(find.text('आज सबसे अच्छा · सांवेर'), findsOneWidget);
    expect(find.text('3 दिसंबर का भाव · सिर्फ़ जानकारी, बेचने की सलाह नहीं'), findsOneWidget);
    expect(find.text('1. सांवेर'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.runAsync(() async {
      final b = _boundary.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final img = await b.toImage();
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      // Set MANDI_PNG_DIR to also write the picture (local design check; CI skips it).
      final out = Platform.environment['MANDI_PNG_DIR'];
      if (out == null) return;
      await Directory(out).create(recursive: true);
      await File('$out/mandi-v2-hi.png').writeAsBytes(data!.buffer.asUint8List());
    });
  });

  testWidgets('renders 411x891 in Hindi with a non-best mandi selected', (tester) async {
    // Icons render as boxes without the icon font; load it when the SDK has it (picture only).
    final root = Platform.environment['FLUTTER_ROOT'];
    final iconFont = root == null
        ? null
        : File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (iconFont != null && iconFont.existsSync()) {
      await (FontLoader('MaterialIcons')
            ..addFont(Future.value(ByteData.sublistView(iconFont.readAsBytesSync()))))
          .load();
    }
    await _pump(tester, await _db(), lang: 'hi', size: const Size(411, 891));
    await tester.ensureVisible(rank('mhow'));
    await tester.tap(rank('mhow'));
    await tester.pumpAndSettle();
    expect(find.text('महू · पिछले दिन'), findsOneWidget);
    await tester.ensureVisible(rank('indore'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.runAsync(() async {
      final b = _boundary.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final img = await b.toImage();
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      // Set MANDI_PNG_DIR to also write the picture (local design check; CI skips it).
      final out = Platform.environment['MANDI_PNG_DIR'];
      if (out == null) return;
      await Directory(out).create(recursive: true);
      await File('$out/mandi-select-hi.png').writeAsBytes(data!.buffer.asUint8List());
    });
  });
}
