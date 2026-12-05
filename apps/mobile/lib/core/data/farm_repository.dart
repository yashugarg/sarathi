import 'package:cloud_firestore/cloud_firestore.dart';

import 'models.dart';

/// Read-only Firestore access (ADR-0004: the server is the only writer).
/// Streams include metadata changes so `fromCache` flips when we go online.
class FarmRepository {
  FarmRepository(this._db, this.farmerId);
  final FirebaseFirestore _db;
  final String farmerId;

  DocumentReference<Map<String, dynamic>> get _farmer =>
      _db.collection('farmers').doc(farmerId);

  Stream<Snap<T>> _doc<T>(
    DocumentReference<Map<String, dynamic>> ref,
    T Function(String id, Map<String, dynamic> m) parse,
    T empty,
  ) =>
      ref.snapshots(includeMetadataChanges: true).map((s) => Snap(
            s.exists ? parse(s.id, s.data()!) : empty,
            fromCache: s.metadata.isFromCache,
          ));

  Stream<Snap<List<T>>> _query<T>(
    Query<Map<String, dynamic>> q,
    T Function(String id, Map<String, dynamic> m) parse,
  ) =>
      q.snapshots(includeMetadataChanges: true).map((s) => Snap(
            [for (final d in s.docs) parse(d.id, d.data())],
            fromCache: s.metadata.isFromCache,
          ));

  Stream<Snap<FarmerDoc?>> farmer() =>
      _doc<FarmerDoc?>(_farmer, FarmerDoc.fromMap, null);

  Stream<Snap<List<Party>>> parties() =>
      _query(_farmer.collection('parties'), Party.fromMap);

  Stream<Snap<List<EntryDoc>>> entries() => _query(
        _farmer.collection('entries').orderBy('date', descending: true).limit(200),
        EntryDoc.fromMap,
      );

  Stream<Snap<SummaryDoc>> summary(String seasonId) => _doc(
        _farmer.collection('summaries').doc(seasonId),
        (_, m) => SummaryDoc.fromMap(m),
        const SummaryDoc(),
      );

  Stream<Snap<List<FeedItemDoc>>> feed() => _query(
        _farmer.collection('feed').orderBy('ts', descending: true).limit(20),
        FeedItemDoc.fromMap,
      );

  Stream<Snap<PricesTodayDoc>> pricesToday(String cropId) => _doc(
        _db.collection('prices_today').doc(cropId),
        PricesTodayDoc.fromMap,
        PricesTodayDoc(cropId: cropId),
      );

  Stream<Snap<PriceSeriesDoc>> priceSeries(String cropId, String mandiId) => _doc(
        _db.collection('price_series').doc('${cropId}_$mandiId'),
        (_, m) => PriceSeriesDoc.fromMap(m),
        const PriceSeriesDoc(),
      );

  /// mandi id -> {lang: name}.
  Stream<Snap<Map<String, Map<String, String>>>> mandiNames() =>
      _db.collection('mandis').snapshots(includeMetadataChanges: true).map(
            (s) => Snap({
              for (final d in s.docs)
                d.id: {
                  for (final e in ((d.data()['names'] as Map?) ?? {}).entries)
                    '${e.key}': '${e.value}',
                },
            }, fromCache: s.metadata.isFromCache),
          );
}
