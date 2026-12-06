import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show ByteData, Uint8List;

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:material_ui/material_ui.dart' show Icons, MaterialApp, Scaffold;
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter/widgets.dart' show Locale, ScrollableState, SizedBox, Size, ValueKey, Scrollable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sarathi/app/app.dart';
import 'package:sarathi/app/l10n/gen/app_localizations.dart';
import 'package:sarathi/app/l10n/gen/app_localizations_en.dart';
import 'package:sarathi/app/locale_provider.dart';
import 'package:sarathi/core/audio/audio_capture.dart';
import 'package:sarathi/core/audio/audio_player.dart';
import 'package:sarathi/core/audio/audio_providers.dart';
import 'package:sarathi/core/briefing/briefing_source.dart';
import 'package:sarathi/core/photo/photo_flow.dart';
import 'package:sarathi/platform/notifications/permissions.dart';
import 'package:sarathi/features/home/home_screen.dart' show LanguageSwitch;
import 'package:sarathi/core/protocol/messages.dart';
import 'package:sarathi/app/router.dart';
import 'package:sarathi/core/data/data_providers.dart';
import 'package:sarathi/core/data/offline_banner.dart';
import 'package:sarathi/features/auth/auth_controller.dart';
import 'package:sarathi/core/data/models.dart';
import 'package:sarathi/platform/widgets/fake_home_widgets.dart';
import 'package:sarathi/platform/widgets/home_widgets_provider.dart';

// Shapes follow HLD §9.1; values are the demo seed's (seed/demo_farmer.yaml,
// pinned in server tests/unit/admin/test_seed.py): profit ₹73,000, Ramu baaki ₹2,400.
Future<FakeFirebaseFirestore> seeded() async {
  final db = FakeFirebaseFirestore();
  final f = db.collection('farmers').doc('demo_ramesh');
  await f.set({
    'name': 'रमेश',
    'honorific': 'जी',
    'main_crop': 'soybean',
    'mandi_ids': ['indore', 'dewas'],
    'current_season_id': 'kharif_2026',
  });
  await f.collection('summaries').doc('kharif_2026').set({
    'sales_paise': 21390000,
    'costs_paise': 14090000,
    'profit_paise': 7300000,
    'costs_by_category': {'seed': 2400000, 'fertiliser': 2200000},
    'dues_to_pay_paise': 6790000,
    'dues_to_receive_paise': 0,
    'updated_at': '2026-12-03T10:00:00+05:30',
  });
  await f.collection('parties').doc('ramu').set({
    'name': 'रामू',
    'aliases': ['Ramu', 'रामू भैया'],
    'kind': 'labourer',
    'earned_paise': 660000,
    'paid_paise': 420000,
    'balance_paise': 240000,
  });
  await f.collection('parties').doc('gupta').set({
    'name': 'गुप्ता',
    'kind': 'dealer',
    'balance_paise': 1400000,
  });
  await f.collection('entries').doc('e_ramu_pay').set({
    'kind': 'labour_payment',
    'party_id': 'ramu',
    'date': '2026-11-28',
    'amount_paise': 220000,
    'status': 'active',
  });
  await f.collection('feed').doc('briefing-1').set({
    'agent': 'sarathi',
    'kind': 'briefing',
    'params': {},
    'ts': '2026-12-03T06:00:00+05:30',
  });
  await db.collection('mandis').doc('indore').set({
    'names': {'hi': 'इंदौर', 'en': 'Indore'},
  });
  await db.collection('mandis').doc('dewas').set({
    'names': {'hi': 'देवास', 'en': 'Dewas'},
  });
  await db.collection('prices_today').doc('soybean').set({
    'as_of': '2026-12-05',
    'by_mandi': {
      'indore': {'date': '2026-12-05', 'min': 450000, 'modal': 465000, 'max': 480000, 'prev_modal': 460000},
      'dewas': {'date': '2026-12-05', 'min': 440000, 'modal': 470000, 'max': 485000, 'prev_modal': 468000},
    },
  });
  await db.collection('price_series').doc('soybean_indore').set({
    'last_date': '2026-12-05',
    'points': [
      for (var i = 0; i < 40; i++)
        {
          'date': '2026-10-${(i % 28 + 1).toString().padLeft(2, '0')}',
          'min': 440000 + i * 100,
          'modal': 450000 + i * 100,
          'max': 460000 + i * 100,
        },
    ],
  });
  return db;
}

final widgets = FakeHomeWidgets();

class _CountingCamera implements PhotoCamera {
  int captures = 0;
  @override
  Future<Uint8List?> capture() async {
    captures++;
    return null; // the farmer backs out: no navigation, no upload
  }
}

Future<TodayBriefing> _briefing({String? audio = 'briefings/f1/2026-11-20.mp3'}) async {
  final card = (ServerMessage.fromJson(jsonDecode(
              File('../../protocol/fixtures/cards/briefing.hi.json').readAsStringSync())
          as Map<String, dynamic>) as CardMessage)
      .payload as dynamic;
  return TodayBriefing(card: card, audioPath: audio);
}

/// Tests render in the Ahem box font by default, which is far wider than Noto;
/// layout-fit checks need the app's real fonts.
Future<void> loadAppFonts() async {
  for (final (family, file) in [
    ('NotoSans', 'NotoSans-Variable.ttf'),
    ('NotoSansDevanagari', 'NotoSansDevanagari-Variable.ttf'),
  ]) {
    final bytes = File('assets/fonts/$file').readAsBytesSync();
    final loader = FontLoader(family)
      ..addFont(Future.value(ByteData.sublistView(bytes)));
    await loader.load();
  }
}

class _FixedLocale extends LocaleNotifier {
  _FixedLocale(this.code);
  final String code;
  @override
  Locale build() => Locale(code);
}

Future<void> pump(WidgetTester tester, FakeFirebaseFirestore db, String location,
    {List overrides = const []}) async {
  tester.platformDispatcher.localeTestValue = const Locale('en');
  addTearDown(tester.platformDispatcher.clearLocaleTestValue);
  tester.view.physicalSize = const Size(800, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      firestoreProvider.overrideWithValue(db),
      homeWidgetsProvider.overrideWithValue(widgets),
      currentFarmerIdProvider.overrideWithValue('demo_ramesh'),
      ...overrides,
    ],
    child: SarathiApp(router: buildRouter(initialLocation: location)),
  ));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadAppFonts);
  testWidgets('Home shows the farmer, profit and dues', (tester) async {
    await pump(tester, await seeded(), Routes.home);
    expect(find.text('Namaste, रमेश जी'), findsOneWidget);
    expect(find.text('Profit ₹73,000'), findsOneWidget);
    expect(find.text('To pay ₹67,900'), findsOneWidget);
  });

  testWidgets('Home has three equal agent cards with today\'s numbers', (tester) async {
    await pump(tester, await seeded(), Routes.home);
    const keys = ['agent-mandi', 'agent-hisaab', 'agent-crop'];
    for (final k in keys) {
      expect(find.byKey(ValueKey(k)), findsOneWidget);
    }
    final sizes = [for (final k in keys) tester.getSize(find.byKey(ValueKey(k)))];
    expect(sizes.toSet().length, 1, reason: 'all three cards are the same size');
    expect(sizes.first.height, 104);
    // Best mandi today is Dewas at ₹4,700 (seed above).
    expect(find.text('Soybean ₹4,700'), findsOneWidget);
    expect(find.textContaining('Best at Dewas'), findsOneWidget);
    expect(find.text('Farm accounts'), findsOneWidget);
    expect(find.text('Crop doctor'), findsOneWidget);
    expect(find.textContaining('Paid रामू 500'), findsOneWidget);
  });

  for (final lang in ['hi', 'en']) {
    testWidgets('Home fits a 390x844 phone without scrolling ($lang)', (tester) async {
      final db = await seeded();
      await pump(tester, db, Routes.home, overrides: [
        localeProvider.overrideWith(() => _FixedLocale(lang)),
      ]);
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
      expect(scroll.position.maxScrollExtent, 0);
      expect(find.byKey(const ValueKey('talk-button')), findsOneWidget);
    });
  }

  testWidgets('the language toggle shows every language by its own name and switches', (tester) async {
    await pump(tester, await seeded(), Routes.home);
    for (final l in AppLocalizations.supportedLocales) {
      expect(find.text(lookupAppLocalizations(l).languageName), findsOneWidget);
    }
    await tester.tap(find.byKey(const ValueKey('language-hi')));
    await tester.pumpAndSettle();
    expect(find.text('नमस्ते, रमेश जी'), findsOneWidget);
    expect(find.text('सोयाबीन ₹4,700'), findsOneWidget);
    expect(find.text('देवास सबसे ऊपर · 5 दिसंबर'), findsOneWidget);
    expect(find.text('बोलिए'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('language-en')));
    await tester.pumpAndSettle();
    expect(find.text('Namaste, रमेश जी'), findsOneWidget);
  });

  testWidgets('tapping the briefing bar plays in place and does not navigate', (tester) async {
    final card = (ServerMessage.fromJson(jsonDecode(File(
                    '../../protocol/fixtures/cards/briefing.hi.json')
                .readAsStringSync()) as Map<String, dynamic>)
            as CardMessage)
        .payload as dynamic;
    final source = FakeBriefingSource(
        TodayBriefing(card: card, audioPath: 'briefings/f1/2026-11-20.mp3'));
    final player = FakeBriefingPlayer();
    await pump(tester, await seeded(), Routes.home, overrides: [
      briefingSourceProvider.overrideWithValue(source),
      briefingPlayerProvider.overrideWithValue(player),
    ]);
    await tester.tap(find.byKey(const ValueKey('briefing-bar')));
    await tester.pumpAndSettle();
    expect(player.played, ['/cache/briefings/f1/2026-11-20.mp3']);
    expect(find.byKey(const ValueKey('talk-button')), findsOneWidget); // still Home
    expect(find.byKey(const ValueKey('briefing-progress')), findsOneWidget);
    expect(find.byIcon(Icons.pause), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('briefing-bar')));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
  });

  testWidgets('an unplayable cached briefing is re-downloaded once, then plays', (tester) async {
    final card = (ServerMessage.fromJson(jsonDecode(File(
                    '../../protocol/fixtures/cards/briefing.hi.json')
                .readAsStringSync()) as Map<String, dynamic>)
            as CardMessage)
        .payload as dynamic;
    final source = FakeBriefingSource(
        TodayBriefing(card: card, audioPath: 'briefings/f1/2026-11-20.mp3'));
    final player = FakeBriefingPlayer()..failures = 1;
    await pump(tester, await seeded(), Routes.home, overrides: [
      briefingSourceProvider.overrideWithValue(source),
      briefingPlayerProvider.overrideWithValue(player),
    ]);
    await tester.tap(find.byKey(const ValueKey('briefing-bar')));
    await tester.pumpAndSettle();
    expect(source.refreshed, ['briefings/f1/2026-11-20.mp3']);
    expect(player.played, hasLength(1));
    expect(find.byIcon(Icons.pause), findsOneWidget);
  });

  testWidgets('the play icon follows the player, and the mic and agent cards pause it', (tester) async {
    final source = FakeBriefingSource(await _briefing());
    final player = FakeBriefingPlayer();
    await pump(tester, await seeded(), Routes.home, overrides: [
      briefingSourceProvider.overrideWithValue(source),
      briefingPlayerProvider.overrideWithValue(player),
    ]);
    await tester.tap(find.byKey(const ValueKey('briefing-bar')));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.pause), findsOneWidget);
    player.emitPlaying(false); // the audio ended on its own
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    // Playing again, then opening an agent pauses it.
    await tester.tap(find.byKey(const ValueKey('briefing-bar')));
    await tester.pumpAndSettle();
    final before = player.pauses;
    await tester.tap(find.byKey(const ValueKey('agent-hisaab')));
    await tester.pumpAndSettle();
    expect(player.pauses, before + 1);
  });

  testWidgets('tapping the mic pauses the briefing', (tester) async {
    final player = FakeBriefingPlayer();
    await pump(tester, await seeded(), Routes.home, overrides: [
      briefingSourceProvider.overrideWithValue(FakeBriefingSource(await _briefing())),
      briefingPlayerProvider.overrideWithValue(player),
      audioCaptureProvider.overrideWithValue(FakeAudioCapture()),
      audioPlayerProvider.overrideWithValue(FakeAudioPlayer()),
    ]);
    await tester.tap(find.byKey(const ValueKey('briefing-bar')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('talk-button')));
    await tester.pump();
    expect(player.pauses, greaterThan(0));
    await tester.pumpWidget(const SizedBox()); // dispose the orb's timers
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('Briefing screen: an unplayable cache is re-downloaded; a second failure is shown', (tester) async {
    final source = FakeBriefingSource(await _briefing());
    final player = FakeBriefingPlayer()..failures = 1;
    await pump(tester, await seeded(), Routes.briefing, overrides: [
      briefingSourceProvider.overrideWithValue(source),
      briefingPlayerProvider.overrideWithValue(player),
    ]);
    expect(source.refreshed, ['briefings/f1/2026-11-20.mp3']);
    expect(player.played, hasLength(1));
    expect(find.byIcon(Icons.pause), findsOneWidget);
  });

  testWidgets('Briefing screen shows a distinct audio-failed message', (tester) async {
    final player = FakeBriefingPlayer()..failures = 2;
    await pump(tester, await seeded(), Routes.briefing, overrides: [
      briefingSourceProvider.overrideWithValue(FakeBriefingSource(await _briefing())),
      briefingPlayerProvider.overrideWithValue(player),
    ]);
    expect(find.text(AppLocalizationsEn().briefingAudioFailed), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
  });

  testWidgets('three languages become one button with a menu of own names', (tester) async {
    String? picked;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: LanguageSwitch(
          codes: const ['hi', 'en', 'mr'],
          current: 'hi',
          nameOf: (c) => {'hi': 'हिंदी', 'en': 'English', 'mr': 'मराठी'}[c]!,
          onSelect: (c) => picked = c,
        ),
      ),
    ));
    expect(find.text('हिंदी'), findsOneWidget);
    expect(find.text('English'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('language-menu')));
    await tester.pumpAndSettle();
    expect(find.text('English'), findsOneWidget);
    expect(find.text('मराठी'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('language-mr')));
    await tester.pumpAndSettle();
    expect(picked, 'mr');
  });

  testWidgets('the briefing bar and language segments are labelled for screen readers', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, await seeded(), Routes.home, overrides: [
      briefingSourceProvider.overrideWithValue(FakeBriefingSource(await _briefing())),
      briefingPlayerProvider.overrideWithValue(FakeBriefingPlayer()),
    ]);
    expect(find.bySemanticsLabel(RegExp('^Play')), findsOneWidget);
    expect(tester.getSemantics(find.byKey(const ValueKey('language-en'))).flagsCollection.isSelected.toString(),
        contains('isTrue'));
    expect(tester.getSize(find.byKey(const ValueKey('language-en'))).height, greaterThanOrEqualTo(48));
    handle.dispose();
  });

  testWidgets('the crop card camera button starts the photo flow and pauses the briefing', (tester) async {
    final camera = _CountingCamera();
    final player = FakeBriefingPlayer();
    await pump(tester, await seeded(), Routes.home, overrides: [
      briefingSourceProvider.overrideWithValue(FakeBriefingSource(await _briefing())),
      briefingPlayerProvider.overrideWithValue(player),
      photoCameraProvider.overrideWithValue(camera),
      permissionsProvider.overrideWithValue(FakePermissions()),
    ]);
    await tester.tap(find.byKey(const ValueKey('briefing-bar')));
    await tester.pumpAndSettle();
    final before = player.pauses;
    expect(find.bySemanticsLabel('Take photo'), findsOneWidget);
    expect(tester.getSize(find.byKey(const ValueKey('crop-photo-button'))).height, greaterThanOrEqualTo(48));
    await tester.tap(find.byKey(const ValueKey('crop-photo-button')));
    await tester.pumpAndSettle();
    expect(camera.captures, 1);
    expect(player.pauses, before + 1);
    expect(find.byKey(const ValueKey('talk-button')), findsOneWidget); // still Home
  });

  testWidgets('to-receive shows on the accounts card only when non-zero', (tester) async {
    await pump(tester, await seeded(), Routes.home);
    expect(find.text('To pay ₹67,900'), findsOneWidget);
    expect(find.textContaining('To get'), findsNothing);
    final db = await seeded();
    await db.collection('farmers').doc('demo_ramesh').collection('summaries')
        .doc('kharif_2026').update({'dues_to_receive_paise': 1200000});
    await pump(tester, db, Routes.home);
    expect(find.text('To pay ₹67,900 · To get ₹12,000'), findsOneWidget);
    expect(tester.getSize(find.byKey(const ValueKey('agent-hisaab'))).height, 104);
  });

  testWidgets('while Firestore is loading Home shows placeholders, not the no-data text', (tester) async {
    await pump(tester, await seeded(), Routes.home, overrides: [
      farmerProvider.overrideWith((ref) => const Stream.empty()),
      summaryProvider.overrideWith((ref) => const Stream.empty()),
    ]);
    expect(find.text('Namaste'), findsOneWidget); // plain greeting until the farmer loads
    expect(find.text(AppLocalizationsEn().dataNoData), findsNothing);
    expect(find.byKey(const ValueKey('placeholder-bar')), findsNWidgets(4)); // mandi + accounts
    for (final k in ['agent-mandi', 'agent-hisaab', 'agent-crop']) {
      expect(tester.getSize(find.byKey(ValueKey(k))).height, 104);
    }
  });

  testWidgets('a failed stream shows the no-data text, not placeholders forever', (tester) async {
    await pump(tester, await seeded(), Routes.home, overrides: [
      farmerProvider.overrideWith((ref) => Stream.error(StateError('denied'))),
      summaryProvider.overrideWith((ref) => Stream.error(StateError('denied'))),
    ]);
    expect(find.byKey(const ValueKey('placeholder-bar')), findsNothing);
    expect(find.text(AppLocalizationsEn().dataNoData), findsWidgets);
  });

  testWidgets('genuinely empty data still shows the no-data text once loaded', (tester) async {
    final db = FakeFirebaseFirestore();
    await db.collection('farmers').doc('demo_ramesh').set({'name': 'रमेश', 'honorific': 'जी'});
    await pump(tester, db, Routes.home);
    expect(find.text(AppLocalizationsEn().dataNoData), findsWidgets);
    expect(find.byKey(const ValueKey('placeholder-bar')), findsNothing);
  });

  testWidgets('a briefing without audio shows the no-audio text, not a dead button', (tester) async {
    final card = (ServerMessage.fromJson(jsonDecode(File(
                    '../../protocol/fixtures/cards/briefing.hi.json')
                .readAsStringSync()) as Map<String, dynamic>)
            as CardMessage)
        .payload as dynamic;
    await pump(tester, await seeded(), Routes.home, overrides: [
      briefingSourceProvider
          .overrideWithValue(FakeBriefingSource(TodayBriefing(card: card))),
    ]);
    expect(find.text(AppLocalizationsEn().briefingNoAudio), findsOneWidget);
  });

  testWidgets('Farm books shows profit, dues sorted largest first and no entries list', (tester) async {
    await pump(tester, await seeded(), Routes.farmBooks);
    expect(find.text('₹73,000'), findsOneWidget);
    expect(find.text('₹2,400'), findsOneWidget); // Ramu's Balance
    expect(find.text('₹14,000'), findsOneWidget); // Gupta
    expect(find.text('₹22,000'), findsOneWidget); // fertiliser
    expect(find.text('₹2,200'), findsNothing); // the old recent-entries list is gone
    expect(find.text('Recent entries'), findsNothing);
    expect(find.byKey(const ValueKey('bar-seed')), findsOneWidget);
    // Regression: the bar's segments used to lay out 0 px tall (invisible).
    expect(tester.getSize(find.byKey(const ValueKey('bar-seed'))).height, 18);
  });

  testWidgets('a Firestore change updates Farm books live', (tester) async {
    final db = await seeded();
    await pump(tester, db, Routes.farmBooks);
    await db
        .collection('farmers').doc('demo_ramesh')
        .collection('parties').doc('ramu')
        .update({'balance_paise': 100000});
    await tester.pumpAndSettle();
    expect(find.text('₹2,400'), findsNothing);
    expect(find.text('₹1,000'), findsOneWidget);
  });

  testWidgets('Worker ledger resolves a spoken name and shows the Balance', (tester) async {
    await pump(tester, await seeded(), locationForScreen('worker_ledger', {'party': 'Ramu'}));
    expect(find.text('रामू'), findsWidgets);
    expect(find.text('₹2,400'), findsOneWidget);
    expect(find.text('₹2,200'), findsOneWidget);
  });

  testWidgets('Worker ledger opens by party_id', (tester) async {
    await pump(tester, await seeded(), locationForScreen('worker_ledger', {'party_id': 'ramu'}));
    expect(find.text('₹2,400'), findsOneWidget);
  });

  testWidgets('Price analysis shows today soybean price, ranking, high and low', (tester) async {
    await pump(tester, await seeded(),
        locationForScreen('price_analysis', {'crop': 'soybean'}));
    expect(find.text('₹4,650'), findsOneWidget); // Indore modal
    expect(find.text('Best today · Dewas'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('rank-indore'))); // the seed has Indore's series
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('chart')), findsOneWidget);
    expect(find.byKey(const ValueKey('high')), findsOneWidget);
    expect(find.text('2. Indore'), findsOneWidget);
  });

  testWidgets('cached data shows the offline banner with its as-of date', (tester) async {
    final db = await seeded();
    await pump(tester, db, Routes.farmBooks, overrides: [
      summaryProvider.overrideWith((ref) => Stream.value(
          const Snap(SummaryDoc(profitPaise: 7300000, updatedAt: '2026-12-03T10:00:00+05:30'),
              fromCache: true))),
    ]);
    await tester.pump(OfflineBanner.grace);
    expect(find.text('Offline. Showing data from 3 Dec 2026'), findsOneWidget);
    expect(find.text('₹73,000'), findsOneWidget);
  });

  test('navigate events map to canonical routes with params', () {
    expect(locationForScreen('price_analysis', {'crop': 'soybean'}), '/prices?crop=soybean');
    expect(locationForScreen('worker_ledger', {'party_id': 'ramu'}),
        '/worker-ledger?party_id=ramu');
    expect(locationForScreen('farm_books', {}), '/farm-books');
    expect(locationForScreen('briefing_player', {}), '/briefing');
    expect(locationForScreen('home', {}), '/');
  });

  testWidgets('sarathi://screen deep link opens the worker ledger', (tester) async {
    await pump(tester, await seeded(), 'sarathi://screen/worker_ledger?party=Ramu');
    expect(find.text('₹2,400'), findsOneWidget);
  });

  testWidgets('a prices_today snapshot refreshes the Mandi price widget', (tester) async {
    await pump(tester, await seeded(), Routes.home);
    expect(widgets.lastPrice?.price, '₹4,700'); // best mandi: Dewas
    expect(widgets.lastPrice?.change, ''); // no app-side arithmetic
  });
}
