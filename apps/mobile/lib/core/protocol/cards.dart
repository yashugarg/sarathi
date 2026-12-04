// Dart mirror of protocol/cards.schema.json (HLD 8.3). Schema first, then this file.
// Money is integer paise; dates are ISO strings (IST). Optional fields are omitted when null.

typedef Json = Map<String, dynamic>;

Json _clean(Json m) => m..removeWhere((_, v) => v == null);
List<T> _list<T>(Object? v, T Function(Json) f) =>
    (v as List).map((e) => f(e as Json)).toList();
List<Json> _out(List<dynamic> l) => l.map((e) => e.toJson() as Json).toList();
T? _opt<T>(Object? v, T Function(Json) f) => v == null ? null : f(v as Json);

class LocalisedText {
  const LocalisedText({required this.hi, required this.en});
  factory LocalisedText.fromJson(Json j) =>
      LocalisedText(hi: j['hi'] as String, en: j['en'] as String);
  final String hi, en;
  Json toJson() => {'hi': hi, 'en': en};
}

class Named {
  const Named({required this.id, required this.names});
  factory Named.fromJson(Json j) => Named(
    id: j['id'] as String,
    names: LocalisedText.fromJson(j['names'] as Json),
  );
  final String id;
  final LocalisedText names;
  Json toJson() => {'id': id, 'names': names.toJson()};
}

/// Fields every card payload carries; the rest is per card type.
abstract class CardPayload {
  const CardPayload({
    required this.speak,
    required this.asOf,
    required this.source,
  });
  final String speak, asOf, source;
  Json get _base => {'speak': speak, 'as_of': asOf, 'source': source};
  Json toJson();
}

class PriceRow {
  const PriceRow({
    required this.mandi,
    required this.priceDate,
    required this.modalPaise,
    required this.minPaise,
    required this.maxPaise,
    this.prevModalPaise,
    this.changePaise,
  });
  factory PriceRow.fromJson(Json j) => PriceRow(
    mandi: Named.fromJson(j['mandi'] as Json),
    priceDate: j['price_date'] as String,
    modalPaise: j['modal_paise'] as int,
    minPaise: j['min_paise'] as int,
    maxPaise: j['max_paise'] as int,
    prevModalPaise: j['prev_modal_paise'] as int?,
    changePaise: j['change_paise'] as int?,
  );
  final Named mandi;
  final String priceDate;
  final int modalPaise, minPaise, maxPaise;
  final int? prevModalPaise;
  final int?
  changePaise; // signed, computed by the server vs the previous reported day
  Json toJson() => _clean({
    'mandi': mandi.toJson(),
    'price_date': priceDate,
    'modal_paise': modalPaise,
    'min_paise': minPaise,
    'max_paise': maxPaise,
    'prev_modal_paise': prevModalPaise,
    'change_paise': changePaise,
  });
}

class PriceToday extends CardPayload {
  const PriceToday({
    required super.speak,
    required super.asOf,
    required super.source,
    required this.crop,
    required this.stale,
    required this.rows,
  });
  factory PriceToday.fromJson(Json j) => PriceToday(
    speak: j['speak'] as String,
    asOf: j['as_of'] as String,
    source: j['source'] as String,
    crop: Named.fromJson(j['crop'] as Json),
    stale: j['stale'] as bool,
    rows: _list(j['rows'], PriceRow.fromJson),
  );
  final Named crop;
  final bool stale;
  final List<PriceRow> rows;
  @override
  Json toJson() => {
    ..._base,
    'crop': crop.toJson(),
    'stale': stale,
    'rows': _out(rows),
  };
}

class DatedPrice {
  const DatedPrice({required this.paise, required this.date});
  factory DatedPrice.fromJson(Json j) =>
      DatedPrice(paise: j['paise'] as int, date: j['date'] as String);
  final int paise;
  final String date;
  Json toJson() => {'paise': paise, 'date': date};
}

class TrendPoint {
  const TrendPoint({required this.date, required this.modalPaise});
  factory TrendPoint.fromJson(Json j) => TrendPoint(
    date: j['date'] as String,
    modalPaise: j['modal_paise'] as int,
  );
  final String date;
  final int modalPaise;
  Json toJson() => {'date': date, 'modal_paise': modalPaise};
}

class PriceTrend extends CardPayload {
  const PriceTrend({
    required super.speak,
    required super.asOf,
    required super.source,
    required this.crop,
    required this.mandi,
    required this.windowDays,
    required this.direction,
    required this.changePct,
    required this.high,
    required this.low,
    required this.points,
  });
  factory PriceTrend.fromJson(Json j) => PriceTrend(
    speak: j['speak'] as String,
    asOf: j['as_of'] as String,
    source: j['source'] as String,
    crop: Named.fromJson(j['crop'] as Json),
    mandi: Named.fromJson(j['mandi'] as Json),
    windowDays: j['window_days'] as int,
    direction: j['direction'] as String,
    changePct: j['change_pct'] as num,
    high: DatedPrice.fromJson(j['high'] as Json),
    low: DatedPrice.fromJson(j['low'] as Json),
    points: _list(j['points'], TrendPoint.fromJson),
  );
  final Named crop, mandi;
  final int windowDays;
  final String direction; // up | down | flat
  final num changePct;
  final DatedPrice high, low;
  final List<TrendPoint> points;
  @override
  Json toJson() => {
    ..._base,
    'crop': crop.toJson(),
    'mandi': mandi.toJson(),
    'window_days': windowDays,
    'direction': direction,
    'change_pct': changePct,
    'high': high.toJson(),
    'low': low.toJson(),
    'points': _out(points),
  };
}

class CompareRow {
  const CompareRow({
    required this.mandi,
    required this.modalPaise,
    required this.gapPaise,
    required this.best,
  });
  factory CompareRow.fromJson(Json j) => CompareRow(
    mandi: Named.fromJson(j['mandi'] as Json),
    modalPaise: j['modal_paise'] as int,
    gapPaise: j['gap_paise'] as int,
    best: j['best'] as bool,
  );
  final Named mandi;
  final int modalPaise, gapPaise;
  final bool best;
  Json toJson() => {
    'mandi': mandi.toJson(),
    'modal_paise': modalPaise,
    'gap_paise': gapPaise,
    'best': best,
  };
}

class MandiCompare extends CardPayload {
  const MandiCompare({
    required super.speak,
    required super.asOf,
    required super.source,
    required this.crop,
    required this.rows,
  });
  factory MandiCompare.fromJson(Json j) => MandiCompare(
    speak: j['speak'] as String,
    asOf: j['as_of'] as String,
    source: j['source'] as String,
    crop: Named.fromJson(j['crop'] as Json),
    rows: _list(j['rows'], CompareRow.fromJson),
  );
  final Named crop;
  final List<CompareRow> rows;
  @override
  Json toJson() => {..._base, 'crop': crop.toJson(), 'rows': _out(rows)};
}

class DraftLine {
  const DraftLine({
    required this.amountPaise,
    this.partyName,
    this.category,
    this.qty,
    this.unit,
    this.ratePaise,
    this.crop,
    this.attendance,
    this.note,
  });
  factory DraftLine.fromJson(Json j) => DraftLine(
    amountPaise: j['amount_paise'] as int,
    partyName: j['party_name'] as String?,
    category: j['category'] as String?,
    qty: j['qty'] as num?,
    unit: j['unit'] as String?,
    ratePaise: j['rate_paise'] as int?,
    crop: j['crop'] as String?,
    attendance: j['attendance'] as String?,
    note: j['note'] as String?,
  );
  final int amountPaise;
  final String? partyName, category, unit, crop, attendance, note;
  final num? qty;
  final int? ratePaise;
  Json toJson() => _clean({
    'amount_paise': amountPaise,
    'party_name': partyName,
    'category': category,
    'qty': qty,
    'unit': unit,
    'rate_paise': ratePaise,
    'crop': crop,
    'attendance': attendance,
    'note': note,
  });
}

class EntryConfirm extends CardPayload {
  const EntryConfirm({
    required super.speak,
    required super.asOf,
    required super.source,
    required this.draftId,
    required this.cardVersion,
    required this.kind,
    required this.date,
    required this.totalPaise,
    required this.missing,
    required this.lines,
  });
  factory EntryConfirm.fromJson(Json j) => EntryConfirm(
    speak: j['speak'] as String,
    asOf: j['as_of'] as String,
    source: j['source'] as String,
    draftId: j['draft_id'] as String,
    cardVersion: j['card_version'] as int,
    kind: j['kind'] as String,
    date: j['date'] as String,
    totalPaise: j['total_paise'] as int,
    missing: (j['missing'] as List).cast<String>(),
    lines: _list(j['lines'], DraftLine.fromJson),
  );
  final String draftId, kind, date;
  final int cardVersion, totalPaise;
  final List<String> missing;
  final List<DraftLine> lines;
  @override
  Json toJson() => {
    ..._base,
    'draft_id': draftId,
    'card_version': cardVersion,
    'kind': kind,
    'date': date,
    'total_paise': totalPaise,
    'missing': missing,
    'lines': _out(lines),
  };
}

class EntrySaved extends CardPayload {
  const EntrySaved({
    required super.speak,
    required super.asOf,
    required super.source,
    required this.entryId,
    required this.kind,
    required this.amountPaise,
    required this.date,
    required this.undoUntil,
    this.partyName,
    this.balancePaise,
    this.vsModalPaise,
  });
  factory EntrySaved.fromJson(Json j) => EntrySaved(
    speak: j['speak'] as String,
    asOf: j['as_of'] as String,
    source: j['source'] as String,
    entryId: j['entry_id'] as String,
    kind: j['kind'] as String,
    amountPaise: j['amount_paise'] as int,
    date: j['date'] as String,
    undoUntil: j['undo_until'] as String,
    partyName: j['party_name'] as String?,
    balancePaise: j['balance_paise'] as int?,
    vsModalPaise: j['vs_modal_paise'] as int?,
  );
  final String entryId, kind, date, undoUntil;
  final String? partyName;
  final int amountPaise;
  final int? balancePaise, vsModalPaise;
  @override
  Json toJson() => _clean({
    ..._base,
    'entry_id': entryId,
    'kind': kind,
    'amount_paise': amountPaise,
    'date': date,
    'undo_until': undoUntil,
    'party_name': partyName,
    'balance_paise': balancePaise,
    'vs_modal_paise': vsModalPaise,
  });
}

class EntryCancelled extends CardPayload {
  const EntryCancelled({
    required super.speak,
    required super.asOf,
    required super.source,
    required this.draftId,
  });
  factory EntryCancelled.fromJson(Json j) => EntryCancelled(
    speak: j['speak'] as String,
    asOf: j['as_of'] as String,
    source: j['source'] as String,
    draftId: j['draft_id'] as String,
  );
  final String draftId;
  @override
  Json toJson() => {..._base, 'draft_id': draftId};
}

class EntryVoided extends CardPayload {
  const EntryVoided({
    required super.speak,
    required super.asOf,
    required super.source,
    required this.entryId,
    required this.kind,
    required this.amountPaise,
    this.partyName,
  });
  factory EntryVoided.fromJson(Json j) => EntryVoided(
    speak: j['speak'] as String,
    asOf: j['as_of'] as String,
    source: j['source'] as String,
    entryId: j['entry_id'] as String,
    kind: j['kind'] as String,
    amountPaise: j['amount_paise'] as int,
    partyName: j['party_name'] as String?,
  );
  final String entryId, kind;
  final String? partyName;
  final int amountPaise;
  @override
  Json toJson() => _clean({
    ..._base,
    'entry_id': entryId,
    'kind': kind,
    'amount_paise': amountPaise,
    'party_name': partyName,
  });
}

class Balance extends CardPayload {
  const Balance({
    required super.speak,
    required super.asOf,
    required super.source,
    required this.partyId,
    required this.partyName,
    required this.termsKind,
    required this.earnedPaise,
    required this.paidPaise,
    required this.balancePaise,
    this.agreedPaise,
  });
  factory Balance.fromJson(Json j) => Balance(
    speak: j['speak'] as String,
    asOf: j['as_of'] as String,
    source: j['source'] as String,
    partyId: j['party_id'] as String,
    partyName: j['party_name'] as String,
    termsKind: j['terms_kind'] as String,
    earnedPaise: j['earned_paise'] as int,
    paidPaise: j['paid_paise'] as int,
    balancePaise: j['balance_paise'] as int,
    agreedPaise: j['agreed_paise'] as int?,
  );
  final String partyId, partyName, termsKind;
  final int earnedPaise, paidPaise, balancePaise;
  final int? agreedPaise;
  @override
  Json toJson() => _clean({
    ..._base,
    'party_id': partyId,
    'party_name': partyName,
    'terms_kind': termsKind,
    'earned_paise': earnedPaise,
    'paid_paise': paidPaise,
    'balance_paise': balancePaise,
    'agreed_paise': agreedPaise,
  });
}

class SeasonSummary extends CardPayload {
  const SeasonSummary({
    required super.speak,
    required super.asOf,
    required super.source,
    required this.seasonId,
    required this.salesPaise,
    required this.costsPaise,
    required this.profitPaise,
    required this.costsByCategory,
    required this.duesToPayPaise,
    required this.duesToReceivePaise,
  });
  factory SeasonSummary.fromJson(Json j) => SeasonSummary(
    speak: j['speak'] as String,
    asOf: j['as_of'] as String,
    source: j['source'] as String,
    seasonId: j['season_id'] as String,
    salesPaise: j['sales_paise'] as int,
    costsPaise: j['costs_paise'] as int,
    profitPaise: j['profit_paise'] as int,
    costsByCategory: (j['costs_by_category'] as Json).cast<String, int>(),
    duesToPayPaise: j['dues_to_pay_paise'] as int,
    duesToReceivePaise: j['dues_to_receive_paise'] as int,
  );
  final String seasonId;
  final int salesPaise,
      costsPaise,
      profitPaise,
      duesToPayPaise,
      duesToReceivePaise;
  final Map<String, int> costsByCategory;
  @override
  Json toJson() => {
    ..._base,
    'season_id': seasonId,
    'sales_paise': salesPaise,
    'costs_paise': costsPaise,
    'profit_paise': profitPaise,
    'costs_by_category': costsByCategory,
    'dues_to_pay_paise': duesToPayPaise,
    'dues_to_receive_paise': duesToReceivePaise,
  };
}

class MonthTotals extends CardPayload {
  const MonthTotals({
    required super.speak,
    required super.asOf,
    required super.source,
    required this.month,
    required this.salesPaise,
    required this.costsPaise,
    required this.costsByCategory,
  });
  factory MonthTotals.fromJson(Json j) => MonthTotals(
    speak: j['speak'] as String,
    asOf: j['as_of'] as String,
    source: j['source'] as String,
    month: j['month'] as String,
    salesPaise: j['sales_paise'] as int,
    costsPaise: j['costs_paise'] as int,
    costsByCategory: (j['costs_by_category'] as Json).cast<String, int>(),
  );
  final String month; // YYYY-MM
  final int salesPaise, costsPaise;
  final Map<String, int> costsByCategory;
  @override
  Json toJson() => {
    ..._base,
    'month': month,
    'sales_paise': salesPaise,
    'costs_paise': costsPaise,
    'costs_by_category': costsByCategory,
  };
}

class ListedEntry {
  const ListedEntry({
    required this.entryId,
    required this.kind,
    required this.amountPaise,
    required this.date,
    required this.status,
    this.partyName,
  });
  factory ListedEntry.fromJson(Json j) => ListedEntry(
    entryId: j['entry_id'] as String,
    kind: j['kind'] as String,
    amountPaise: j['amount_paise'] as int,
    date: j['date'] as String,
    status: j['status'] as String,
    partyName: j['party_name'] as String?,
  );
  final String entryId, kind, date, status; // status: active | voided
  final String? partyName;
  final int amountPaise;
  Json toJson() => _clean({
    'entry_id': entryId,
    'kind': kind,
    'amount_paise': amountPaise,
    'date': date,
    'status': status,
    'party_name': partyName,
  });
}

class EntryList extends CardPayload {
  const EntryList({
    required super.speak,
    required super.asOf,
    required super.source,
    required this.entries,
  });
  factory EntryList.fromJson(Json j) => EntryList(
    speak: j['speak'] as String,
    asOf: j['as_of'] as String,
    source: j['source'] as String,
    entries: _list(j['entries'], ListedEntry.fromJson),
  );
  final List<ListedEntry> entries;
  @override
  Json toJson() => {..._base, 'entries': _out(entries)};
}

class ClarifyOption {
  const ClarifyOption({required this.value, this.label, this.names});
  factory ClarifyOption.fromJson(Json j) => ClarifyOption(
    value: j['value'] as String,
    label: j['label'] as String?,
    names: _opt(j['names'], LocalisedText.fromJson),
  );
  final String value;
  final String? label; // user data, e.g. a party name
  final LocalisedText? names; // content names
  Json toJson() =>
      _clean({'value': value, 'label': label, 'names': names?.toJson()});
}

class Clarify extends CardPayload {
  const Clarify({
    required super.speak,
    required super.asOf,
    required super.source,
    required this.field,
    required this.options,
  });
  factory Clarify.fromJson(Json j) => Clarify(
    speak: j['speak'] as String,
    asOf: j['as_of'] as String,
    source: j['source'] as String,
    field: j['field'] as String,
    options: _list(j['options'], ClarifyOption.fromJson),
  );
  final String field;
  final List<ClarifyOption> options;
  @override
  Json toJson() => {..._base, 'field': field, 'options': _out(options)};
}

class Candidate {
  const Candidate({
    required this.problemId,
    required this.names,
    required this.confidence,
    required this.matched,
  });
  factory Candidate.fromJson(Json j) => Candidate(
    problemId: j['problem_id'] as String,
    names: LocalisedText.fromJson(j['names'] as Json),
    confidence: j['confidence'] as String,
    matched: (j['matched'] as List).cast<String>(),
  );
  final String problemId, confidence; // confidence: high | medium | low
  final LocalisedText names;
  final List<String> matched;
  Json toJson() => {
    'problem_id': problemId,
    'names': names.toJson(),
    'confidence': confidence,
    'matched': matched,
  };
}

class Diagnosis extends CardPayload {
  const Diagnosis({
    required super.speak,
    required super.asOf,
    required super.source,
    required this.diagnosisId,
    required this.crop,
    required this.escalate,
    required this.candidates,
  });
  factory Diagnosis.fromJson(Json j) => Diagnosis(
    speak: j['speak'] as String,
    asOf: j['as_of'] as String,
    source: j['source'] as String,
    diagnosisId: j['diagnosis_id'] as String,
    crop: Named.fromJson(j['crop'] as Json),
    escalate: j['escalate'] as bool,
    candidates: _list(j['candidates'], Candidate.fromJson),
  );
  final String diagnosisId;
  final Named crop;
  final bool escalate;
  final List<Candidate> candidates;
  @override
  Json toJson() => {
    ..._base,
    'diagnosis_id': diagnosisId,
    'crop': crop.toJson(),
    'escalate': escalate,
    'candidates': _out(candidates),
  };
}

class Remedy extends CardPayload {
  const Remedy({
    required super.speak,
    required super.asOf,
    required super.source,
    required this.diagnosisId,
    required this.problemId,
    required this.names,
    required this.actions,
    required this.ppe,
    required this.organic,
    required this.watchFor,
    this.dose,
    this.phiDays,
  });
  factory Remedy.fromJson(Json j) => Remedy(
    speak: j['speak'] as String,
    asOf: j['as_of'] as String,
    source: j['source'] as String,
    diagnosisId: j['diagnosis_id'] as String,
    problemId: j['problem_id'] as String,
    names: LocalisedText.fromJson(j['names'] as Json),
    actions: _list(j['actions'], LocalisedText.fromJson),
    dose: _opt(j['dose'], LocalisedText.fromJson),
    ppe: _list(j['ppe'], LocalisedText.fromJson),
    organic: _list(j['organic'], LocalisedText.fromJson),
    watchFor: _list(j['watch_for'], LocalisedText.fromJson),
    phiDays: j['phi_days'] as int?,
  );
  final String diagnosisId, problemId;
  final LocalisedText names;
  final List<LocalisedText> actions, ppe, organic, watchFor;
  final LocalisedText? dose;
  final int? phiDays; // pre-harvest interval; null when the KB has none
  @override
  Json toJson() => _clean({
    ..._base,
    'diagnosis_id': diagnosisId,
    'problem_id': problemId,
    'names': names.toJson(),
    'actions': _out(actions),
    'dose': dose?.toJson(),
    'ppe': _out(ppe),
    'phi_days': phiDays,
    'organic': _out(organic),
    'watch_for': _out(watchFor),
  });
}

class Escalate extends CardPayload {
  const Escalate({
    required super.speak,
    required super.asOf,
    required super.source,
    required this.reason,
    required this.helplineNames,
    required this.helplinePhone,
  });
  factory Escalate.fromJson(Json j) => Escalate(
    speak: j['speak'] as String,
    asOf: j['as_of'] as String,
    source: j['source'] as String,
    reason: j['reason'] as String,
    helplineNames: LocalisedText.fromJson(
      (j['helpline'] as Json)['names'] as Json,
    ),
    helplinePhone: (j['helpline'] as Json)['phone'] as String,
  );
  final String reason, helplinePhone;
  final LocalisedText helplineNames;
  @override
  Json toJson() => {
    ..._base,
    'reason': reason,
    'helpline': {'names': helplineNames.toJson(), 'phone': helplinePhone},
  };
}

class PriceFact {
  const PriceFact({
    required this.crop,
    required this.bestMandi,
    required this.modalPaise,
    this.changePaise,
  });
  factory PriceFact.fromJson(Json j) => PriceFact(
    crop: Named.fromJson(j['crop'] as Json),
    bestMandi: Named.fromJson(j['best_mandi'] as Json),
    modalPaise: j['modal_paise'] as int,
    changePaise: j['change_paise'] as int?,
  );
  final Named crop, bestMandi;
  final int modalPaise;
  final int? changePaise; // null: no earlier report to compare with
  Json toJson() => {
    'crop': crop.toJson(),
    'best_mandi': bestMandi.toJson(),
    'modal_paise': modalPaise,
    if (changePaise != null) 'change_paise': changePaise,
  };
}

class DueFact {
  const DueFact({required this.partyName, required this.balancePaise});
  factory DueFact.fromJson(Json j) => DueFact(
    partyName: j['party_name'] as String,
    balancePaise: j['balance_paise'] as int,
  );
  final String partyName;
  final int balancePaise;
  Json toJson() => {'party_name': partyName, 'balance_paise': balancePaise};
}

class Todo {
  const Todo({required this.code, this.params});
  factory Todo.fromJson(Json j) =>
      Todo(code: j['code'] as String, params: j['params'] as Json?);
  final String code;
  final Json? params;
  Json toJson() => _clean({'code': code, 'params': params});
}

class Roundup extends CardPayload {
  const Roundup({
    required super.speak,
    required super.asOf,
    required super.source,
    required this.dues,
    required this.todos,
    this.price,
  });
  factory Roundup.fromJson(Json j) => Roundup(
    speak: j['speak'] as String,
    asOf: j['as_of'] as String,
    source: j['source'] as String,
    dues: _list(j['dues'], DueFact.fromJson),
    todos: _list(j['todos'], Todo.fromJson),
    price: _opt(j['price'], PriceFact.fromJson),
  );
  final List<DueFact> dues;
  final List<Todo> todos;
  final PriceFact? price;
  @override
  Json toJson() => _clean({
    ..._base,
    'price': price?.toJson(),
    'dues': _out(dues),
    'todos': _out(todos),
  });
}

class Briefing extends CardPayload {
  const Briefing({
    required super.speak,
    required super.asOf,
    required super.source,
    required this.briefingId,
    required this.date,
    required this.dues,
    required this.todos,
    this.price,
  });
  factory Briefing.fromJson(Json j) => Briefing(
    speak: j['speak'] as String,
    asOf: j['as_of'] as String,
    source: j['source'] as String,
    briefingId: j['briefing_id'] as String,
    date: j['date'] as String,
    dues: _list(j['dues'], DueFact.fromJson),
    todos: _list(j['todos'], Todo.fromJson),
    price: _opt(j['price'], PriceFact.fromJson),
  );
  final String briefingId, date;
  final List<DueFact> dues;
  final List<Todo> todos;
  final PriceFact? price;
  @override
  Json toJson() => _clean({
    ..._base,
    'briefing_id': briefingId,
    'date': date,
    'price': price?.toJson(),
    'dues': _out(dues),
    'todos': _out(todos),
  });
}

class ProfileCrop {
  const ProfileCrop({required this.crop, required this.areaAcres});
  factory ProfileCrop.fromJson(Json j) => ProfileCrop(
    crop: Named.fromJson(j['crop'] as Json),
    areaAcres: j['area_acres'] as num,
  );
  final Named crop;
  final num areaAcres;
  Json toJson() => {'crop': crop.toJson(), 'area_acres': areaAcres};
}

class Profile extends CardPayload {
  const Profile({
    required super.speak,
    required super.asOf,
    required super.source,
    required this.workers,
    required this.crops,
    required this.mandis,
    this.name,
    this.village,
    this.district,
  });
  factory Profile.fromJson(Json j) => Profile(
    speak: j['speak'] as String,
    asOf: j['as_of'] as String,
    source: j['source'] as String,
    workers: (j['workers'] as List).cast<String>(),
    crops: _list(j['crops'], ProfileCrop.fromJson),
    mandis: _list(j['mandis'], Named.fromJson),
    name: j['name'] as String?,
    village: j['village'] as String?,
    district: j['district'] as String?,
  );
  final List<String> workers;
  final List<ProfileCrop> crops;
  final List<Named> mandis;
  final String? name, village, district;
  @override
  Json toJson() => _clean({
    ..._base,
    'name': name,
    'village': village,
    'district': district,
    'workers': workers,
    'crops': _out(crops),
    'mandis': _out(mandis),
  });
}

class Notice extends CardPayload {
  const Notice({
    required super.speak,
    required super.asOf,
    required super.source,
    required this.noticeKind,
    required this.code,
    this.params,
  });
  factory Notice.fromJson(Json j) => Notice(
    speak: j['speak'] as String,
    asOf: j['as_of'] as String,
    source: j['source'] as String,
    noticeKind: j['notice_kind'] as String,
    code: j['code'] as String,
    params: j['params'] as Json?,
  );
  final String noticeKind,
      code; // noticeKind: disclaimer | consent | error | info
  final Json? params;
  @override
  Json toJson() => _clean({
    ..._base,
    'notice_kind': noticeKind,
    'code': code,
    'params': params,
  });
}

/// Maps `card_type` to its payload parser (HLD 8.3).
final Map<String, CardPayload Function(Json)> cardPayloadParsers = {
  'price_today': PriceToday.fromJson,
  'price_trend': PriceTrend.fromJson,
  'mandi_compare': MandiCompare.fromJson,
  'entry_confirm': EntryConfirm.fromJson,
  'entry_saved': EntrySaved.fromJson,
  'entry_cancelled': EntryCancelled.fromJson,
  'entry_voided': EntryVoided.fromJson,
  'balance': Balance.fromJson,
  'season_summary': SeasonSummary.fromJson,
  'month_totals': MonthTotals.fromJson,
  'entry_list': EntryList.fromJson,
  'clarify': Clarify.fromJson,
  'diagnosis': Diagnosis.fromJson,
  'remedy': Remedy.fromJson,
  'escalate': Escalate.fromJson,
  'roundup': Roundup.fromJson,
  'briefing': Briefing.fromJson,
  'profile': Profile.fromJson,
  'notice': Notice.fromJson,
};

/// A card_type this build does not know: kept raw so newer servers don't crash older apps.
class UnknownCardPayload extends CardPayload {
  UnknownCardPayload(this.raw)
    : super(
        speak: raw['speak'] as String? ?? '',
        asOf: raw['as_of'] as String? ?? '',
        source: raw['source'] as String? ?? '',
      );
  final Json raw;
  @override
  Json toJson() => raw;
}
