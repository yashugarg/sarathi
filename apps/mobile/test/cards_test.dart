import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sarathi/app/l10n/gen/app_localizations.dart';
import 'package:sarathi/app/theme.dart';
import 'package:sarathi/core/protocol/messages.dart';
import 'package:sarathi/features/cards/card_actions.dart';
import 'package:sarathi/features/cards/card_registry.dart';

// Fixed clock: 2026-11-20 06:30:00 IST = 01:00:00 UTC.
final _now = DateTime.utc(2026, 11, 20, 1, 0, 0);

CardMessage fixture(String name) => ServerMessage.fromJson(
  jsonDecode(File('../../protocol/fixtures/cards/$name').readAsStringSync())
      as Map<String, dynamic>,
) as CardMessage;

Widget host(Widget child, String lang) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: buildTheme(),
  locale: Locale(lang),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: [
    AppLocalizations.delegate,
    ...GlobalMaterialLocalizations.delegates,
  ],
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

CardActions fakeChannel(
  List<ClientMessage> sent, {
  DateTime Function()? clock,
}) =>
    CardActions(send: sent.add, clock: clock ?? () => _now, call: (_) async {});

void main() {
  final files =
      Directory('../../protocol/fixtures/cards')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .map((f) => f.uri.pathSegments.last)
          .toList()
        ..sort();

  for (final lang in ['hi', 'en']) {
    for (final name in files) {
      testWidgets('$name renders in $lang with a speak button', (tester) async {
        final card = fixture(name);
        await tester.pumpWidget(host(buildCard(card, fakeChannel([])), lang));
        expect(tester.takeException(), isNull);
        final l = await AppLocalizations.delegate.load(Locale(lang));
        // Price and confirm cards carry their own controls (a speaker icon; the voice hint for confirm).
        if (name.startsWith('price_today')) {
          expect(find.byTooltip(l.cardSpeakAgain), findsOneWidget);
        } else if (!name.startsWith('entry_confirm')) {
          expect(find.text(l.cardSpeak), findsOneWidget);
        }
      });
    }
  }

  testWidgets('every card sends ui.speak with its card_id', (tester) async {
    final sent = <ClientMessage>[];
    await tester.pumpWidget(
      host(buildCard(fixture('balance.hi.json'), fakeChannel(sent)), 'hi'),
    );
    await tester.tap(find.text('सुनाओ'));
    expect(sent.single.toJson()['type'], 'ui.speak');
    expect(sent.single.toJson()['card_id'], fixture('balance.hi.json').cardId);
  });

  testWidgets('confirm carries the card_version; cancel is a ui.action', (
    tester,
  ) async {
    final sent = <ClientMessage>[];
    final card = fixture('entry_confirm.hi.amend.json');
    await tester.pumpWidget(host(buildCard(card, fakeChannel(sent)), 'hi'));
    await tester.tap(find.text('हाँ, सही है'));
    await tester.tap(find.text('नहीं'));
    final a = sent[0].toJson(), b = sent[1].toJson();
    expect(a['type'], 'ui.action');
    expect(a['action'], 'confirm');
    expect(a['card_id'], card.cardId);
    expect(a['card_version'], 2);
    expect(b['action'], 'cancel');
  });

  testWidgets('price card highlights the first row; its buttons speak and open prices', (
    tester,
  ) async {
    final sent = <ClientMessage>[];
    String? opened;
    final actions = CardActions(
      send: sent.add,
      clock: () => _now,
      onOpenPrices: (c) => opened = c,
    );
    final card = fixture('price_today.hi.json');
    await tester.pumpWidget(host(buildCard(card, actions), 'hi'));
    expect(find.text('सोयाबीन · आज का भाव'), findsOneWidget);
    expect(find.text('सबसे ऊपर'), findsOneWidget);
    final first = tester.widget<Container>(find.byKey(const ValueKey('price-row-0')));
    expect((first.decoration as BoxDecoration).color, AgentStyle.mandi.tint);
    expect(find.text('₹4,850'), findsOneWidget);
    await tester.tap(find.byTooltip('फिर सुनाओ'));
    expect(sent.single.toJson()['type'], 'ui.speak');
    await tester.tap(find.text('पूरा भाव देखें'));
    expect(opened, 'soybean');
  });

  testWidgets('confirm card: amount and who / what / when line; edit calls back', (tester) async {
    final sent = <ClientMessage>[];
    String? edited;
    final actions = CardActions(send: sent.add, clock: () => _now, onEdit: (c) => edited = c);
    final card = fixture('entry_confirm.hi.json'); // dated 2026-11-20 = today at the fixed clock
    await tester.pumpWidget(host(buildCard(card, actions), 'hi'));
    expect(find.text('पक्का करें'), findsOneWidget);
    expect(find.text('अभी सेव नहीं हुआ'), findsOneWidget);
    // Amount, then "who · what · when" on one line.
    expect(find.text('₹500'), findsOneWidget);
    expect(find.text('रामू · पेशगी · आज'), findsOneWidget);
    await tester.tap(find.text('बदलो'));
    expect(edited, card.cardId);
    // Yesterday and older dates.
    await tester.pumpWidget(host(
      buildCard(card, CardActions(send: (_) {}, clock: () => _now.add(const Duration(days: 1)))),
      'hi',
    ));
    expect(find.text('रामू · पेशगी · कल'), findsOneWidget);
    await tester.pumpWidget(host(
      buildCard(card, CardActions(send: (_) {}, clock: () => _now.add(const Duration(days: 5)))),
      'hi',
    ));
    expect(find.text('रामू · पेशगी · 20 नवंबर 2026'), findsOneWidget);
  });

  testWidgets('entry_confirm shows rupee amount with Indian grouping', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(buildCard(fixture('month_totals.hi.json'), fakeChannel([])), 'hi'),
    );
    expect(find.text('₹1,85,000'), findsOneWidget);
    expect(find.text('₹42,000'), findsWidgets);
  });

  testWidgets('clarify option tap sends choose with the value', (tester) async {
    final sent = <ClientMessage>[];
    await tester.pumpWidget(
      host(buildCard(fixture('clarify.hi.json'), fakeChannel(sent)), 'hi'),
    );
    await tester.tap(find.text('रामू यादव'));
    expect(sent.single.toJson()['action'], 'choose');
    expect(sent.single.toJson()['value'], 'party_ramu_yadav');
  });

  group('undo bar', () {
    // undo_until is 06:30:10 IST, so at 06:30:00 there are 10 s left.
    testWidgets('undo tap within the window sends undo', (tester) async {
      final sent = <ClientMessage>[];
      await tester.pumpWidget(
        host(
          buildCard(fixture('entry_saved.hi.json'), fakeChannel(sent)),
          'hi',
        ),
      );
      await tester.tap(find.text('वापस लो'));
      await tester.pump();
      expect(sent.single.toJson()['action'], 'undo');
      expect(find.text('वापस लो'), findsNothing);
    });

    testWidgets('bar disappears after 10 s', (tester) async {
      await tester.pumpWidget(
        host(buildCard(fixture('entry_saved.hi.json'), fakeChannel([])), 'hi'),
      );
      expect(find.text('वापस लो'), findsOneWidget);
      await tester.pump(const Duration(seconds: 9));
      expect(find.text('वापस लो'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('वापस लो'), findsNothing);
    });

    testWidgets('already expired: no bar', (tester) async {
      final late = fakeChannel(
        [],
        clock: () => _now.add(const Duration(minutes: 5)),
      );
      await tester.pumpWidget(
        host(buildCard(fixture('entry_saved.hi.json'), late), 'hi'),
      );
      expect(find.text('वापस लो'), findsNothing);
    });
  });

  testWidgets('escalate tap-to-call dials the helpline', (tester) async {
    String? dialled;
    final actions = CardActions(
      send: (_) {},
      clock: () => _now,
      call: (p) async => dialled = p,
    );
    await tester.pumpWidget(
      host(buildCard(fixture('escalate.hi.json'), actions), 'hi'),
    );
    await tester.tap(find.byIcon(Icons.call));
    expect(dialled, '18001801551');
  });

  testWidgets('remedy shows only text that exists in the locale', (
    tester,
  ) async {
    final json = jsonDecode(
      File('../../protocol/fixtures/cards/remedy.hi.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final p = json['payload'] as Map<String, dynamic>;
    p['actions'] = [
      {'hi': '', 'en': 'Spray 2% urea solution'},
    ];
    p['dose'] = {'hi': '', 'en': 'As per label'};
    final card = ServerMessage.fromJson(json) as CardMessage;
    await tester.pumpWidget(host(buildCard(card, fakeChannel([])), 'hi'));
    expect(find.textContaining('Spray'), findsNothing);
    expect(find.textContaining('As per label'), findsNothing);
    await tester.pumpWidget(host(buildCard(card, fakeChannel([])), 'en'));
    expect(find.textContaining('Spray 2% urea'), findsOneWidget);
  });

  testWidgets('unknown card type renders nothing', (tester) async {
    final card = ServerMessage.fromJson({
      'type': 'card', 'id': 'y', 'ts': '2026-11-20T06:30:00+05:30', //
      'card_id': 'c', 'card_type': 'future_card', 'payload': {'speak': 'hi'},
    }) as CardMessage;
    await tester.pumpWidget(host(buildCard(card, fakeChannel([])), 'hi'));
    expect(find.byType(Card), findsNothing);
  });

  test('replaces swaps a card in place; otherwise appends', () {
    final v1 = fixture('entry_confirm.hi.json');
    final other = fixture('balance.hi.json');
    final amend = fixture('entry_confirm.hi.amend.json');
    final replacing = CardMessage(
      id: 'r',
      ts: amend.ts,
      cardId: 'new',
      cardType: amend.cardType,
      payload: amend.payload,
      replaces: v1.cardId, //
    );
    final out = applyCard([v1, other], replacing);
    expect(out.map((c) => c.cardId), ['new', other.cardId]);
    expect(applyCard([v1], other).map((c) => c.cardId), [
      v1.cardId,
      other.cardId,
    ]);
  });

  // Goldens are rasterised per platform (macOS vs Linux fonts differ by ~1%), so they only run on macOS.
  group('goldens', skip: !Platform.isMacOS, () {
    for (final name in [
      'entry_confirm.hi.json',
      'price_today.hi.json',
      'diagnosis.hi.json',
    ]) {
      testWidgets('golden $name', (tester) async {
        await tester.binding.setSurfaceSize(const Size(400, 520));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          host(buildCard(fixture(name), fakeChannel([])), 'hi'),
        );
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/${name.replaceAll('.json', '')}.png'),
        );
      });
    }
  });
}
