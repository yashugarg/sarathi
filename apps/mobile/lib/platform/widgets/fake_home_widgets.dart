import 'home_widgets.dart';

class FakeHomeWidgets implements HomeWidgets {
  PriceWidgetData? lastPrice;

  @override
  Future<void> updatePrice(PriceWidgetData data) async => lastPrice = data;
}
