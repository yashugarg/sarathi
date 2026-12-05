import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n/gen/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/data/data_providers.dart';
import '../../core/data/models.dart';
import '../../core/data/offline_banner.dart';
import '../../core/format/format.dart';

/// R-3: today's prices, a 30/90-day chart with high and low, and the Mandi ranking.
class PriceAnalysisScreen extends ConsumerStatefulWidget {
  const PriceAnalysisScreen({super.key, this.crop});

  /// From a `navigate` param; defaults to the farmer's main crop.
  final String? crop;

  @override
  ConsumerState<PriceAnalysisScreen> createState() => _State();
}

class _State extends ConsumerState<PriceAnalysisScreen> {
  int _days = 30;
  String? _mandi;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final farmer = ref.watch(farmerProvider).value?.value;
    final crop = widget.crop ?? farmer?.mainCrop;
    final names = ref.watch(mandiNamesProvider).value?.value ?? const {};
    String mandiName(String id) => names[id]?[lang] ?? id;

    if (crop == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.priceAnalysisTitle)),
        body: Center(child: Text(l10n.dataConnecting)),
      );
    }
    final todayAsync = ref.watch(pricesTodayProvider(crop));
    final today = todayAsync.value?.value;
    final ranking = [...?today?.byMandi]
      ..sort((a, b) => b.modalPaise.compareTo(a.modalPaise));
    final mandi = _mandi ??
        (farmer?.mandiIds.isNotEmpty == true
            ? farmer!.mandiIds.first
            : (ranking.isNotEmpty ? ranking.first.mandiId : null));
    final series = mandi == null
        ? null
        : ref.watch(priceSeriesProvider((crop: crop, mandi: mandi))).value?.value;
    final pts = series == null
        ? const <SeriesPoint>[]
        : (series.points.length > _days
            ? series.points.sublist(series.points.length - _days)
            : series.points);
    final hi = pts.isEmpty ? null : pts.map((p) => p.maxPaise).reduce((a, b) => a > b ? a : b);
    final lo = pts.isEmpty ? null : pts.map((p) => p.minPaise).reduce((a, b) => a < b ? a : b);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.priceAnalysisTitle)),
      body: ListView(
        children: [
          OfflineBanner(fromCache: snapFromCache(todayAsync), asOf: today?.asOf),
          if (ranking.isNotEmpty)
            // Today's best, as the Mandi agent's hero (design "Agent 1 · Mandi prices").
            Container(
              key: const ValueKey('insight'),
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AgentStyle.mandi.tint,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(children: [
                Icon(AgentStyle.mandi.icon, color: AgentStyle.mandi.ink, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l10n.pricesBestToday(
                        mandiName(ranking.first.mandiId), formatPaise(ranking.first.modalPaise)),
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ]),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
            child: Text(l10n.pricesRanking, style: theme.textTheme.titleMedium),
          ),
          if (ranking.isNotEmpty)
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              clipBehavior: Clip.antiAlias,
              child: Column(children: [
          for (final r in ranking)
            ListTile(
              key: ValueKey('rank-${r.mandiId}'),
              selected: r.mandiId == mandi,
              leading: const Icon(Icons.store, size: 28),
              title: Text(mandiName(r.mandiId)),
              subtitle: Text(l10n.cardPriceRange(
                  formatPaise(r.minPaise), formatPaise(r.maxPaise))),
              trailing: Text(formatPaise(r.modalPaise),
                  style: theme.textTheme.titleMedium),
              onTap: () => setState(() => _mandi = r.mandiId),
            ),
              ]),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: SegmentedButton<int>(
              segments: [
                ButtonSegment(value: 30, label: Text(l10n.prices30d)),
                ButtonSegment(value: 90, label: Text(l10n.prices90d)),
              ],
              selected: {_days},
              onSelectionChanged: (s) => setState(() => _days = s.first),
            ),
          ),
          if (pts.length > 1)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SizedBox(
                height: 180,
                child: CustomPaint(
                  key: const ValueKey('chart'),
                  size: Size.infinite,
                  painter: _LinePainter(
                    [for (final p in pts) p.modalPaise.toDouble()],
                    AgentStyle.mandi.ink,
                  ),
                ),
              ),
            ),
          if (hi != null && lo != null) ...[
            ListTile(
              key: const ValueKey('high'),
              leading: const Icon(Icons.arrow_upward, size: 28),
              title: Text(l10n.cardHigh),
              trailing: Text(formatPaise(hi)),
            ),
            ListTile(
              key: const ValueKey('low'),
              leading: const Icon(Icons.arrow_downward, size: 28),
              title: Text(l10n.cardLow),
              trailing: Text(formatPaise(lo)),
            ),
          ],
          if (today == null && pts.isEmpty)
            Padding(padding: const EdgeInsets.all(24), child: Text(l10n.dataNoData)),
        ],
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.values, this.color);
  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    var lo = values.reduce((a, b) => a < b ? a : b);
    var hi = values.reduce((a, b) => a > b ? a : b);
    if (hi == lo) {
      hi += 1;
      lo -= 1;
    }
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1);
      final y = size.height * (1 - (values[i] - lo) / (hi - lo));
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.values != values || old.color != color;
}
