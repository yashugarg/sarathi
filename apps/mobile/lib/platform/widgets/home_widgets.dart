import '../../core/format/format.dart';
import '../../core/protocol/cards.dart';

/// Android home-screen widgets (W-1, W-2). Features depend on this interface;
/// tests use [FakeHomeWidgets].
abstract interface class HomeWidgets {
  /// Pushes the Mandi price widget's data. Call it whenever the `prices_today`
  /// listener fires and from the FCM `prices_updated` background handler.
  Future<void> updatePrice(PriceWidgetData data);
}

enum PriceDirection { up, down, flat }

/// What the Mandi price widget shows; strings are already formatted for the
/// app language because the native side only lays text out.
class PriceWidgetData {
  const PriceWidgetData({
    required this.crop,
    required this.price,
    required this.change,
    required this.direction,
    required this.asOf,
  });

  /// Best mandi (highest modal price) of a `price_today` card (W-2).
  factory PriceWidgetData.fromPriceToday(PriceToday card, String lang) {
    final best = card.rows.reduce((a, b) => b.modalPaise > a.modalPaise ? b : a);
    final change = best.changePaise;
    final flat = change == null || change == 0;
    return PriceWidgetData(
      crop: lang == 'hi' ? card.crop.names.hi : card.crop.names.en,
      price: formatPaise(best.modalPaise),
      change: flat ? '' : formatPaise(change.abs()),
      direction: flat
          ? PriceDirection.flat
          : change > 0
          ? PriceDirection.up
          : PriceDirection.down,
      asOf: formatDate(best.priceDate, lang),
    );
  }

  final String crop, price, change, asOf;
  final PriceDirection direction;

  /// SharedPreferences keys read by `PriceWidgetProvider.kt`.
  Map<String, String> toWidgetData() => {
    'price_crop': crop,
    'price_value': price,
    'price_change': change,
    'price_dir': direction.name,
    'price_as_of': asOf,
  };
}
