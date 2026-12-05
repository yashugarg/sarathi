import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'home_widget_bridge.dart';
import 'home_widgets.dart';

// TODO(20): on each prices_today snapshot call
// ref.read(homeWidgetsProvider).updatePrice(PriceWidgetData.fromPriceToday(card, lang)).
final homeWidgetsProvider = Provider<HomeWidgets>((ref) => HomeWidgetBridge());
