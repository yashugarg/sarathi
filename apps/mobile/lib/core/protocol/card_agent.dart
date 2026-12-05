import 'cards.dart';

/// Which agent a card belongs to ('mandi' | 'hisaab' | 'crop' | 'sarathi'): its colour on the
/// cards and the active-agent chip on Talk share this.
String agentOfCard(CardPayload p) => switch (p) {
      PriceToday() || PriceTrend() || MandiCompare() => 'mandi',
      EntryConfirm() || EntrySaved() || EntryCancelled() || EntryVoided() || Balance() ||
      SeasonSummary() || MonthTotals() || EntryList() =>
        'hisaab',
      Diagnosis() || Remedy() || Escalate() => 'crop',
      _ => 'sarathi',
    };
