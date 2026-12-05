
import 'package:go_router/go_router.dart';

import '../core/live/live_session.dart';
import '../features/cards/card_actions.dart';
import '../features/cards/card_registry.dart';
import '../features/crop/diagnosis_screen.dart';
import '../features/orb/card_stack.dart';
import 'router.dart';

/// Plugs the card registry into the Orb card stack; card taps go out through the LiveSession.
final cardWiring = cardBuilderProvider.overrideWith(
  (ref) => (context, card) => buildCard(
    card,
    CardActions(
      send: ref.read(liveSessionProvider.notifier).send,
      onOpenPrices: (crop) => context.go(
        locationForScreen('price_analysis', {'crop': crop}),
      ),
    ),
  ),
);

final cropCardWiring = cropCardBuilderProvider.overrideWith(
  (ref) => (context, card) => buildCard(
    card,
    CardActions(send: ref.read(liveSessionProvider.notifier).send),
  ),
);
