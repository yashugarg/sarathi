import 'package:home_widget/home_widget.dart';

import 'home_widgets.dart';

/// Real binding: writes the keys, then asks the launcher to redraw.
class HomeWidgetBridge implements HomeWidgets {
  static const priceProvider = 'in.sarathi.app.widgets.PriceWidgetProvider';

  @override
  Future<void> updatePrice(PriceWidgetData data) async {
    for (final e in data.toWidgetData().entries) {
      await HomeWidget.saveWidgetData<String>(e.key, e.value);
    }
    await HomeWidget.updateWidget(qualifiedAndroidName: priceProvider);
  }
}
