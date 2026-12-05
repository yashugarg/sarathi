import 'package:url_launcher/url_launcher.dart';

import '../../core/protocol/messages.dart';

/// What a tap on a card does. Cards never talk to a channel; the owner of the
/// card stack passes `send` (the LiveSession's outbound sink).
class CardActions {
  CardActions({
    required this.send,
    this.onEdit,
    this.onOpenPrices,
    Future<void> Function(String phone)? call,
    DateTime Function()? clock,
  }) : call = call ?? _dial,
       clock = clock ?? DateTime.now;

  final void Function(ClientMessage message) send;
  final void Function(String cardId)?
  onEdit; // editing is by voice: the owner opens the mic
  /// "पूरा भाव देखें": the owner opens Price analysis for this crop id.
  final void Function(String cropId)? onOpenPrices;
  final Future<void> Function(String phone) call;
  final DateTime Function() clock;
  int _seq = 0;

  String get _ts {
    final ist = clock().toUtc().add(const Duration(hours: 5, minutes: 30));
    return '${ist.toIso8601String().replaceFirst('Z', '')}+05:30';
  }

  String get _id => 'ui-${clock().microsecondsSinceEpoch}-${_seq++}';

  void confirm(String cardId, int cardVersion) => send(
    UiAction(
      id: _id,
      ts: _ts,
      cardId: cardId,
      action: 'confirm',
      cardVersion: cardVersion,
    ),
  );
  void cancel(String cardId) =>
      send(UiAction(id: _id, ts: _ts, cardId: cardId, action: 'cancel'));
  void undo(String cardId) =>
      send(UiAction(id: _id, ts: _ts, cardId: cardId, action: 'undo'));
  void choose(String cardId, String value) => send(
    UiAction(id: _id, ts: _ts, cardId: cardId, action: 'choose', value: value),
  );
  void speak(String cardId) => send(UiSpeak(id: _id, ts: _ts, cardId: cardId));
}

Future<void> _dial(String phone) async {
  await launchUrl(Uri(scheme: 'tel', path: phone));
}
