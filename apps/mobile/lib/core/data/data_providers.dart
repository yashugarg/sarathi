import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/locale_provider.dart';
import '../../features/auth/auth_controller.dart' show currentFarmerIdProvider;
import '../../platform/widgets/home_widgets.dart';
import '../../platform/widgets/home_widgets_provider.dart';
import '../protocol/cards.dart';
import 'farm_repository.dart';
import 'models.dart';

/// Offline persistence is on by default on Android; stated here so it stays on.
final firestoreProvider = Provider<FirebaseFirestore>((ref) {
  final db = FirebaseFirestore.instance;
  db.settings = const Settings(persistenceEnabled: true);
  return db;
});

final farmRepositoryProvider = Provider<FarmRepository?>((ref) {
  final id = ref.watch(currentFarmerIdProvider);
  return id == null ? null : FarmRepository(ref.watch(firestoreProvider), id);
});

StreamProvider<Snap<T>> _stream<T>(
  Stream<Snap<T>> Function(FarmRepository r, Ref ref) open,
) =>
    StreamProvider<Snap<T>>((ref) {
      final repo = ref.watch(farmRepositoryProvider);
      return repo == null ? const Stream.empty() : open(repo, ref);
    });

final farmerProvider = _stream<FarmerDoc?>((r, _) => r.farmer());
final partiesProvider = _stream<List<Party>>((r, _) => r.parties());
final entriesProvider = _stream<List<EntryDoc>>((r, _) => r.entries());
final feedProvider = _stream<List<FeedItemDoc>>((r, _) => r.feed());
final mandiNamesProvider =
    _stream<Map<String, Map<String, String>>>((r, _) => r.mandiNames());

final summaryProvider = _stream<SummaryDoc>((r, ref) {
  final season = ref.watch(farmerProvider).value?.value?.currentSeasonId;
  return season == null ? const Stream.empty() : r.summary(season);
});

final pricesTodayProvider = StreamProvider.family<Snap<PricesTodayDoc>, String>((ref, crop) {
  final repo = ref.watch(farmRepositoryProvider);
  return repo == null ? const Stream.empty() : repo.pricesToday(crop);
});

typedef SeriesKey = ({String crop, String mandi});

final priceSeriesProvider = StreamProvider.family<Snap<PriceSeriesDoc>, SeriesKey>((ref, k) {
  final repo = ref.watch(farmRepositoryProvider);
  return repo == null ? const Stream.empty() : repo.priceSeries(k.crop, k.mandi);
});

/// HLD §6.4: every report listener starts at app start (and restarts when the
/// farmer id changes), not when a screen opens, so offline screens have a cache.
final preloadProvider = Provider<void>((ref) {
  ref
    ..watch(partiesProvider)
    ..watch(entriesProvider)
    ..watch(summaryProvider)
    ..watch(feedProvider)
    ..watch(mandiNamesProvider);
  final farmer = ref.watch(farmerProvider).value?.value;
  final crop = farmer?.mainCrop;
  if (farmer != null && crop != null) {
    // W-2: this provider re-runs on every prices_today snapshot, so refresh
    // the Mandi price widget here.
    final doc = ref.watch(pricesTodayProvider(crop)).value?.value;
    if (doc != null && doc.byMandi.isNotEmpty) {
      final lang = ref.read(localeProvider).languageCode;
      ref.read(homeWidgetsProvider).updatePrice(
          PriceWidgetData.fromPriceToday(_priceCard(doc), lang));
    }
    for (final m in farmer.mandiIds) {
      ref.watch(priceSeriesProvider((crop: crop, mandi: m)));
    }
  }
});

/// True when the farm data on screen comes from the local cache.
bool snapFromCache(AsyncValue<Snap<Object?>> v) => v.value?.fromCache ?? false;

/// prices_today stores prev_modal; the widget model wants a signed change. The
/// crop id stands in for its name until the crops collection is read.
PriceToday _priceCard(PricesTodayDoc d) {
  final name = LocalisedText(hi: d.cropId, en: d.cropId);
  return PriceToday(
    speak: '',
    asOf: d.asOf ?? '',
    source: 'prices_today',
    crop: Named(id: d.cropId, names: name),
    stale: false,
    rows: [
      for (final m in d.byMandi)
        PriceRow(
          mandi: Named(id: m.mandiId, names: LocalisedText(hi: m.mandiId, en: m.mandiId)),
          priceDate: m.date,
          modalPaise: m.modalPaise,
          minPaise: m.minPaise,
          maxPaise: m.maxPaise,
          prevModalPaise: m.prevModalPaise,
          changePaise: m.prevModalPaise == null ? null : m.modalPaise - m.prevModalPaise!,
        ),
    ],
  );
}
