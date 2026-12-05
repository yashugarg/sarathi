// Read-only views of the Firestore documents in HLD §9.1. Values arrive computed
// by the server (projections); the app only displays them.

int _i(Object? v) => (v as num?)?.toInt() ?? 0;

/// Firestore Timestamp / ISO string / null -> ISO string.
String? _ts(Object? v) {
  if (v == null) return null;
  if (v is String) return v;
  try {
    return (v as dynamic).toDate().toIso8601String() as String;
  } catch (_) {
    return v.toString();
  }
}

String _day(Object? v) {
  final s = _ts(v) ?? '';
  return s.length >= 10 ? s.substring(0, 10) : s;
}

class FarmerDoc {
  const FarmerDoc({
    required this.id,
    required this.name,
    this.honorific,
    this.mainCrop,
    this.mandiIds = const [],
    this.currentSeasonId,
  });
  final String id, name;
  final String? honorific, mainCrop, currentSeasonId;
  final List<String> mandiIds;

  factory FarmerDoc.fromMap(String id, Map<String, dynamic> m) => FarmerDoc(
        id: id,
        name: (m['name'] as String?) ?? '',
        honorific: m['honorific'] as String?,
        mainCrop: m['main_crop'] as String?,
        mandiIds: [for (final x in (m['mandi_ids'] as List? ?? [])) '$x'],
        currentSeasonId: m['current_season_id'] as String?,
      );
}

class Party {
  const Party({
    required this.id,
    required this.name,
    required this.kind,
    this.aliases = const [],
    this.balancePaise = 0,
    this.earnedPaise = 0,
    this.paidPaise = 0,
  });
  final String id, name, kind;
  final List<String> aliases;

  /// Positive: the farmer owes this party.
  final int balancePaise, earnedPaise, paidPaise;

  bool get isWorker => kind == 'labourer';

  factory Party.fromMap(String id, Map<String, dynamic> m) => Party(
        id: id,
        name: (m['name'] as String?) ?? id,
        kind: (m['kind'] as String?) ?? 'other',
        aliases: [for (final x in (m['aliases'] as List? ?? [])) '$x'],
        balancePaise: _i(m['balance_paise']),
        earnedPaise: _i(m['earned_paise']),
        paidPaise: _i(m['paid_paise']),
      );
}

class EntryDoc {
  const EntryDoc({
    required this.id,
    required this.kind,
    required this.date,
    required this.amountPaise,
    this.partyId,
    this.category,
    this.qty,
    this.unit,
    this.voided = false,
  });
  final String id, kind, date;
  final int amountPaise;
  final String? partyId, category, unit;
  final num? qty;
  final bool voided;

  factory EntryDoc.fromMap(String id, Map<String, dynamic> m) => EntryDoc(
        id: id,
        kind: (m['kind'] as String?) ?? 'other',
        date: _day(m['date']),
        amountPaise: _i(m['amount_paise']),
        partyId: m['party_id'] as String?,
        category: m['category'] as String?,
        qty: m['qty'] as num?,
        unit: m['unit'] as String?,
        voided: m['status'] == 'voided',
      );
}

class SummaryDoc {
  const SummaryDoc({
    this.salesPaise = 0,
    this.costsPaise = 0,
    this.profitPaise = 0,
    this.costsByCategory = const {},
    this.duesToPayPaise = 0,
    this.duesToReceivePaise = 0,
    this.updatedAt,
  });
  final int salesPaise, costsPaise, profitPaise;
  final int duesToPayPaise, duesToReceivePaise;
  final Map<String, int> costsByCategory;
  final String? updatedAt;

  factory SummaryDoc.fromMap(Map<String, dynamic> m) => SummaryDoc(
        salesPaise: _i(m['sales_paise']),
        costsPaise: _i(m['costs_paise']),
        profitPaise: _i(m['profit_paise']),
        costsByCategory: {
          for (final e in ((m['costs_by_category'] as Map?) ?? {}).entries)
            '${e.key}': _i(e.value),
        },
        duesToPayPaise: _i(m['dues_to_pay_paise']),
        duesToReceivePaise: _i(m['dues_to_receive_paise']),
        updatedAt: _ts(m['updated_at']),
      );
}

class FeedItemDoc {
  const FeedItemDoc({
    required this.id,
    required this.agent,
    required this.kind,
    this.params = const {},
    this.ts,
  });
  final String id, agent, kind;
  final Map<String, dynamic> params;
  final String? ts;

  factory FeedItemDoc.fromMap(String id, Map<String, dynamic> m) => FeedItemDoc(
        id: id,
        agent: (m['agent'] as String?) ?? '',
        kind: (m['kind'] as String?) ?? '',
        params: Map<String, dynamic>.from((m['params'] as Map?) ?? {}),
        ts: _ts(m['ts']),
      );
}

class MandiPrice {
  const MandiPrice({
    required this.mandiId,
    required this.date,
    required this.minPaise,
    required this.modalPaise,
    required this.maxPaise,
    this.prevModalPaise,
  });
  final String mandiId, date;
  final int minPaise, modalPaise, maxPaise;
  final int? prevModalPaise;
}

class PricesTodayDoc {
  const PricesTodayDoc({required this.cropId, this.byMandi = const [], this.asOf});
  final String cropId;
  final List<MandiPrice> byMandi;
  final String? asOf;

  /// Display order for the Mandi ranking: highest modal price first (R-3).
  List<MandiPrice> get ranked =>
      [...byMandi]..sort((a, b) => b.modalPaise.compareTo(a.modalPaise));

  factory PricesTodayDoc.fromMap(String cropId, Map<String, dynamic> m) =>
      PricesTodayDoc(
        cropId: cropId,
        asOf: _ts(m['as_of']),
        byMandi: [
          for (final e in ((m['by_mandi'] as Map?) ?? {}).entries)
            MandiPrice(
              mandiId: '${e.key}',
              date: _day((e.value as Map)['date']),
              minPaise: _i((e.value as Map)['min']),
              modalPaise: _i((e.value as Map)['modal']),
              maxPaise: _i((e.value as Map)['max']),
              prevModalPaise: (e.value as Map)['prev_modal'] == null
                  ? null
                  : _i((e.value as Map)['prev_modal']),
            ),
        ],
      );
}

class SeriesPoint {
  const SeriesPoint(this.date, this.minPaise, this.modalPaise, this.maxPaise, [this.variety]);
  final String date;

  /// A series stores every variety; only the series' pinned one belongs on a chart.
  final String? variety;
  final int minPaise, modalPaise, maxPaise;
}

class PriceSeriesDoc {
  const PriceSeriesDoc({this.points = const [], this.lastDate, this.variety});
  final List<SeriesPoint> points;
  final String? lastDate, variety;

  /// The pinned variety's points, by date, one per day (the server's `pinned_points`).
  /// Without a pin (old docs) every point is kept.
  List<SeriesPoint> get pinned => [
        for (final p in points)
          if (variety == null ||
              (p.variety != null && p.variety!.toLowerCase() == variety!.toLowerCase()))
            p,
      ]..sort((a, b) => a.date.compareTo(b.date));

  factory PriceSeriesDoc.fromMap(Map<String, dynamic> m) => PriceSeriesDoc(
        lastDate: _ts(m['last_date']),
        variety: m['variety'] as String?,
        points: [
          for (final p in (m['points'] as List? ?? []))
            SeriesPoint(
              _day((p as Map)['date']),
              _i(p['min']),
              _i(p['modal']),
              _i(p['max']),
              p['variety'] as String?,
            ),
        ],
      );
}

/// A snapshot plus whether it came from the local cache (drives the offline banner).
class Snap<T> {
  const Snap(this.value, {this.fromCache = false});
  final T value;
  final bool fromCache;
}
