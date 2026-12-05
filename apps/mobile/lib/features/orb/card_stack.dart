import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/protocol/messages.dart';

/// How the Orb renders one card. Ticket 19 overrides this provider with its card registry
/// (one line in the app's ProviderScope); until then a plain placeholder shows the spoken text.
final cardBuilderProvider = Provider<Widget Function(BuildContext, CardMessage)>(
  (ref) =>
      (context, card) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Text(card.payload.speak, style: const TextStyle(fontSize: 16)),
        ),
      ),
);

class CardStack extends ConsumerWidget {
  const CardStack({super.key, required this.cards});
  final List<CardMessage> cards;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final build = ref.watch(cardBuilderProvider);
    return ListView(
      shrinkWrap: true,
      children: [for (final c in cards) KeyedSubtree(key: ValueKey(c.cardId), child: build(context, c))],
    );
  }
}
