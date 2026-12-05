
import '../core/live/live_session.dart';
import '../features/cards/card_actions.dart';
import '../features/cards/card_registry.dart';
import '../features/orb/card_stack.dart';

/// Plugs the card registry into the Orb card stack; card taps go out through the LiveSession.
final cardWiring = cardBuilderProvider.overrideWith(
  (ref) => (context, card) => buildCard(
    card,
    CardActions(send: ref.read(liveSessionProvider.notifier).send),
  ),
);
