import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/card_wiring.dart';

void main() {
  runApp(ProviderScope(overrides: [cardWiring], child: const SarathiApp()));
}
