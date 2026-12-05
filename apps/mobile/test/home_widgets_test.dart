import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sarathi/core/protocol/cards.dart';
import 'package:sarathi/platform/widgets/fake_home_widgets.dart';
import 'package:sarathi/platform/widgets/home_widgets.dart';

PriceToday _fixture(String lang) {
  final j =
      jsonDecode(
            File(
              '../../protocol/fixtures/cards/price_today.$lang.json',
            ).readAsStringSync(),
          )
          as Map<String, dynamic>;
  return PriceToday.fromJson(j['payload'] as Map<String, dynamic>);
}

void main() {
  test('price_today fixture becomes the widget keys (hi)', () {
    final data = PriceWidgetData.fromPriceToday(_fixture('hi'), 'hi');
    expect(data.toWidgetData(), {
      'price_crop': 'सोयाबीन',
      'price_value': '₹4,850',
      'price_change': '₹120',
      'price_dir': 'up',
      'price_as_of': '20 नवंबर 2026',
    });
  });

  test('English labels and flat direction without a previous price', () {
    final card = _fixture('en');
    final noPrev = PriceToday(
      speak: card.speak,
      asOf: card.asOf,
      source: card.source,
      crop: card.crop,
      stale: false,
      rows: [
        PriceRow(
          mandi: card.rows.first.mandi,
          priceDate: '2026-11-20',
          modalPaise: 473000,
          minPaise: 460000,
          maxPaise: 480000,
        ),
      ],
    );
    final data = PriceWidgetData.fromPriceToday(noPrev, 'en');
    expect(data.toWidgetData(), {
      'price_crop': 'Soybean',
      'price_value': '₹4,730',
      'price_change': '',
      'price_dir': 'flat',
      'price_as_of': '20 Nov 2026',
    });
  });

  test('fake records the last update', () async {
    final fake = FakeHomeWidgets();
    final data = PriceWidgetData.fromPriceToday(_fixture('en'), 'en');
    await fake.updatePrice(data);
    expect(fake.lastPrice, same(data));
  });
}
