import 'package:flutter/widgets.dart';

import '../../core/protocol/messages.dart';
import 'card_actions.dart';
import 'card_widgets.dart';

/// One-line plug-in for the Orb card stack. Unknown card types render nothing.
Widget buildCard(CardMessage card, CardActions actions) {
  final p = card.payload;
  final id = card.cardId;
  return switch (p) {
    PriceToday() => PriceTodayCard(id, p, actions),
    PriceTrend() => PriceTrendCard(id, p, actions),
    MandiCompare() => MandiCompareCard(id, p, actions),
    EntryConfirm() => EntryConfirmCard(id, p, actions),
    EntrySaved() => EntrySavedCard(id, p, actions),
    EntryCancelled() => EntryCancelledCard(id, p, actions),
    EntryVoided() => EntryVoidedCard(id, p, actions),
    Balance() => BalanceCard(id, p, actions),
    SeasonSummary() => SeasonSummaryCard(id, p, actions),
    MonthTotals() => MonthTotalsCard(id, p, actions),
    EntryList() => EntryListCard(id, p, actions),
    Clarify() => ClarifyCard(id, p, actions),
    Diagnosis() => DiagnosisCard(id, p, actions),
    Remedy() => RemedyCard(id, p, actions),
    Escalate() => EscalateCard(id, p, actions),
    Roundup() => RoundupCard(id, p, actions),
    Briefing() => BriefingCard(id, p, actions),
    Profile() => ProfileCard(id, p, actions),
    Notice() => NoticeCard(id, p, actions),
    _ => const SizedBox.shrink(),
  };
}

/// Adds [incoming] to [cards]; a card with `replaces` takes the place of that card (in-place update).
List<CardMessage> applyCard(List<CardMessage> cards, CardMessage incoming) {
  final target = incoming.replaces;
  final i = target == null ? -1 : cards.indexWhere((c) => c.cardId == target);
  if (i < 0) return [...cards, incoming];
  return [...cards.sublist(0, i), incoming, ...cards.sublist(i + 1)];
}
