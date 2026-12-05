import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n/gen/app_localizations.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/data/data_providers.dart';
import '../../core/data/models.dart';
import '../../core/data/offline_banner.dart';
import '../../core/format/format.dart';

/// R-3: today's prices, a 30/90-day chart with high and low, and the Mandi ranking
/// (design "Mandi prices").
class PriceAnalysisScreen extends ConsumerStatefulWidget {
  const PriceAnalysisScreen({super.key, this.crop});

  /// From a `navigate` param; defaults to the farmer's main crop.
  final String? crop;

  @override
  ConsumerState<PriceAnalysisScreen> createState() => _State();
}

/// The crops the app has prices for (same set as the `cropName` message).
const _knownCrops = ['soybean', 'wheat', 'chana'];

class _State extends ConsumerState<PriceAnalysisScreen> {
  int _days = 30;
  String? _crop;
  String? _mandi;
  final _chartKey = GlobalKey();

  // R-3: the farmer just tapped a mandi; make sure the chart that changed is on screen.
  void _pickMandi(String id) {
    setState(() => _mandi = id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _chartKey.currentContext;
      if (ctx == null || !ctx.mounted) return;
      Scrollable.ensureVisible(ctx,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final farmer = ref.watch(farmerProvider).value?.value;
    final crop = _crop ?? widget.crop ?? farmer?.mainCrop;
    final names = ref.watch(mandiNamesProvider).value?.value ?? const {};
    String mandiName(String id) => names[id]?[lang] ?? id;

    if (crop == null) {
      return Scaffold(body: SafeArea(child: Center(child: Text(l10n.dataConnecting))));
    }
    // The farmer's main crop first, then the other crops with prices.
    final main = widget.crop ?? farmer?.mainCrop;
    final crops = [
      ?main,
      for (final c in _knownCrops)
        if (c != main) c,
    ];
    final todayAsync = ref.watch(pricesTodayProvider(crop));
    final today = todayAsync.value?.value;
    final ranking = today?.ranked ?? const <MandiPrice>[];
    final mandi = _mandi ?? (ranking.isNotEmpty ? ranking.first.mandiId : null);
    final series = mandi == null
        ? null
        : ref.watch(priceSeriesProvider((crop: crop, mandi: mandi))).value?.value;
    // The pinned variety only, windowed by calendar days ending at the latest point.
    final all = series?.pinned ?? const <SeriesPoint>[];
    final pts = all.isEmpty
        ? const <SeriesPoint>[]
        : () {
            final last = DateTime.parse(all.last.date);
            final from = last.subtract(Duration(days: _days));
            return [
              for (final p in all)
                if (DateTime.parse(p.date).isAfter(from)) p,
            ];
          }();
    // High and low are picked from the same modal prices the line plots.
    final hi = pts.isEmpty ? null : pts.map((p) => p.modalPaise).reduce((a, b) => a > b ? a : b);
    final lo = pts.isEmpty ? null : pts.map((p) => p.modalPaise).reduce((a, b) => a < b ? a : b);
    final best = ranking.isEmpty ? null : ranking.first;
    final theme = Theme.of(context);
    TextStyle t(double size, FontWeight w, [Color color = SarathiColors.ink, double? height]) =>
        theme.textTheme.bodyMedium!
            .copyWith(fontSize: size, fontWeight: w, color: color, height: height);

    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                // Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                  child: Row(children: [
                    Semantics(
                      button: true,
                      label: l10n.mandiBack,
                      excludeSemantics: true,
                      child: InkWell(
                        key: const ValueKey('back'),
                        customBorder: const CircleBorder(),
                        onTap: () => context.canPop() ? context.pop() : context.go(Routes.home),
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: SarathiColors.surface,
                            shape: BoxShape.circle,
                            border: Border.all(color: SarathiColors.border),
                          ),
                          child: const Icon(Icons.chevron_left,
                              size: 22, color: SarathiColors.ink),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AgentStyle.mandi.tint,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(AgentStyle.mandi.icon, size: 22, color: AgentStyle.mandi.ink),
                    ),
                    const SizedBox(width: 12),
                    Text(l10n.priceAnalysisTitle, style: t(26, FontWeight.w800)),
                  ]),
                ),
                OfflineBanner(fromCache: snapFromCache(todayAsync), asOf: today?.asOf),
                // Crop chips
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                  child: Semantics(
                    container: true,
                    label: l10n.mandiCropsLabel,
                    child: Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final c in crops)
                        _CropChip(
                          key: ValueKey('crop-$c'),
                          label: l10n.cropName(c),
                          selected: c == crop,
                          style: t(17, c == crop ? FontWeight.w700 : FontWeight.w600,
                              c == crop ? Colors.white : SarathiColors.ink),
                          onTap: () => setState(() {
                            _crop = c;
                            _mandi = null;
                          }),
                        ),
                    ]),
                  ),
                ),
                // Hero
                if (best != null)
                  Container(
                    key: const ValueKey('insight'),
                    margin: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AgentStyle.mandi.tint,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(l10n.mandiBestLabel(mandiName(best.mandiId)),
                          style: t(16, FontWeight.w700, AgentStyle.mandi.ink)),
                      const SizedBox(height: 2),
                      Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(formatPaise(best.modalPaise),
                                key: const ValueKey('hero-price'),
                                style: t(42, FontWeight.w800, SarathiColors.ink, 1.1)),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(l10n.mandiPerQuintal,
                                  style: t(16, FontWeight.w400, SarathiColors.muted)),
                            ),
                          ]),
                      const SizedBox(height: 2),
                      Text(
                        l10n.mandiHeroNote(formatDayMonth(
                            best.date.length >= 10 ? best.date : (today?.asOf ?? best.date), lang)),
                        style: t(15, FontWeight.w400, SarathiColors.muted),
                      ),
                    ]),
                  ),
                // Chart card
                if (mandi != null)
                  Container(
                    key: _chartKey,
                    margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      color: SarathiColors.surface,
                      border: Border.all(color: SarathiColors.border),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        Flexible(
                          child: Text.rich(
                            key: const ValueKey('chart-title'),
                            _brandedName(l10n.mandiChartTitle(mandiName(mandi)),
                                mandiName(mandi), t(18, FontWeight.w800)),
                          ),
                        ),
                        Semantics(
                          container: true,
                          label: l10n.mandiPeriodLabel,
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: SarathiColors.ground,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              for (final d in const [30, 90])
                                _PeriodButton(
                                  key: ValueKey('period-$d'),
                                  label: d == 30 ? l10n.prices30d : l10n.prices90d,
                                  selected: _days == d,
                                  style: t(15, _days == d ? FontWeight.w700 : FontWeight.w600,
                                      _days == d ? Colors.white : SarathiColors.ink),
                                  onTap: () => setState(() => _days = d),
                                ),
                            ]),
                          ),
                        ),
                      ]),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 110,
                        child: CustomPaint(
                          key: const ValueKey('chart'),
                          size: Size.infinite,
                          painter: _LinePainter(
                            [for (final p in pts) p.modalPaise.toDouble()],
                            AgentStyle.mandi.ink,
                          ),
                        ),
                      ),
                      if (hi != null && lo != null) ...[
                        const SizedBox(height: 8),
                        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                          Text(l10n.mandiHighest(formatPaise(hi)),
                              key: const ValueKey('high'),
                              style: t(14, FontWeight.w400, SarathiColors.muted)),
                          Text(l10n.mandiLowest(formatPaise(lo)),
                              key: const ValueKey('low'),
                              style: t(14, FontWeight.w400, SarathiColors.muted)),
                        ]),
                      ],
                    ]),
                  ),
                // Ranking card
                if (ranking.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color: SarathiColors.surface,
                      border: Border.all(color: SarathiColors.border),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(l10n.mandiYours, style: t(18, FontWeight.w800)),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(l10n.mandiTapHint,
                            key: const ValueKey('rank-hint'),
                            style: t(15, FontWeight.w400, SarathiColors.muted)),
                      ),
                      for (final (i, r) in ranking.indexed)
                        _RankRow(
                          key: ValueKey('rank-${r.mandiId}'),
                          selected: r.mandiId == mandi,
                          semanticLabel:
                              '${l10n.mandiRankRow('${i + 1}', mandiName(r.mandiId))}, ${formatPaise(r.modalPaise)}',
                          name: l10n.mandiRankRow('${i + 1}', mandiName(r.mandiId)),
                          price: formatPaise(r.modalPaise),
                          tag: l10n.mandiOnChart,
                          nameStyle: t(17, i == 0 ? FontWeight.w700 : FontWeight.w400),
                          priceStyle: t(18, i == 0 ? FontWeight.w800 : FontWeight.w700),
                          tagStyle: t(14, FontWeight.w700, SarathiColors.brand),
                          onTap: () => _pickMandi(r.mandiId),
                        ),
                    ]),
                  ),
                if (today == null && pts.isEmpty)
                  Padding(padding: const EdgeInsets.all(24), child: Text(l10n.dataNoData)),
              ]),
            ),
          ),
          // Ask pill
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                key: const ValueKey('ask'),
                borderRadius: BorderRadius.circular(999),
                onTap: () => context.push('${Routes.orb}?autostart=1'),
                child: Ink(
                  decoration: BoxDecoration(
                    gradient: SarathiColors.brandGradient,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 60),
                    alignment: Alignment.center,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.mic_none, size: 24, color: Colors.white),
                      const SizedBox(width: 10),
                      Flexible(
                          child: Text(l10n.mandiAsk, style: t(18, FontWeight.w800, Colors.white))),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Splits [title] around the mandi [name] so the name carries the brand colour that also
/// marks the selected ranking row.
TextSpan _brandedName(String title, String name, TextStyle base) {
  final i = title.indexOf(name);
  if (i < 0) return TextSpan(text: title, style: base);
  return TextSpan(style: base, children: [
    TextSpan(text: title.substring(0, i)),
    TextSpan(text: name, style: base.copyWith(color: SarathiColors.brand)),
    TextSpan(text: title.substring(i + name.length)),
  ]);
}

class _RankRow extends StatelessWidget {
  const _RankRow({
    super.key,
    required this.selected,
    required this.semanticLabel,
    required this.name,
    required this.price,
    required this.tag,
    required this.nameStyle,
    required this.priceStyle,
    required this.tagStyle,
    required this.onTap,
  });
  final bool selected;
  final String semanticLabel, name, price, tag;
  final TextStyle nameStyle, priceStyle, tagStyle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        excludeSemantics: true,
        label: semanticLabel,
        onTap: onTap,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: selected ? SarathiColors.ringOuter : null,
              borderRadius: BorderRadius.circular(12),
              // Transparent when unselected so the row doesn't shift on selection.
              border: Border.all(
                  color: selected ? SarathiColors.brand : Colors.transparent, width: 1.5),
            ),
            child: Row(children: [
              if (selected) ...[
                const Icon(Icons.check_circle, size: 20, color: SarathiColors.brand),
                const SizedBox(width: 6),
              ],
              Expanded(child: Text(name, style: nameStyle)),
              const SizedBox(width: 8),
              if (selected) ...[
                Container(
                  key: const ValueKey('rank-selected-tag'),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: SarathiColors.surface,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(tag, style: tagStyle),
                ),
                const SizedBox(width: 8),
              ],
              Text(price, style: priceStyle),
            ]),
          ),
        ),
      );
}

class _CropChip extends StatelessWidget {
  const _CropChip(
      {super.key,
      required this.label,
      required this.selected,
      required this.style,
      required this.onTap});
  final String label;
  final bool selected;
  final TextStyle style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        excludeSemantics: true,
        label: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 18),
            decoration: BoxDecoration(
              color: selected ? SarathiColors.brand : SarathiColors.surface,
              borderRadius: BorderRadius.circular(999),
              border: selected ? null : Border.all(color: SarathiColors.outline),
            ),
            child: Center(widthFactor: 1, heightFactor: 1, child: Text(label, style: style)),
          ),
        ),
      );
}

class _PeriodButton extends StatelessWidget {
  const _PeriodButton(
      {super.key,
      required this.label,
      required this.selected,
      required this.style,
      required this.onTap});
  final String label;
  final bool selected;
  final TextStyle style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        excludeSemantics: true,
        label: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 34),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: selected ? SarathiColors.ink : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Center(widthFactor: 1, heightFactor: 1, child: Text(label, style: style)),
          ),
        ),
      );
}

/// Three grid lines (15, 55, 95 of 110), the modal line (3 px, round) and an end dot.
class _LinePainter extends CustomPainter {
  _LinePainter(this.values, this.color);
  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = const Color(0xFFEFEDF5)
      ..strokeWidth = 1;
    for (final y in const [15.0, 55.0, 95.0]) {
      final yy = size.height * y / 110;
      canvas.drawLine(Offset(0, yy), Offset(size.width, yy), grid);
    }
    if (values.length < 2) return;
    var lo = values.reduce((a, b) => a < b ? a : b);
    var hi = values.reduce((a, b) => a > b ? a : b);
    if (hi == lo) {
      hi += 1;
      lo -= 1;
    }
    // The design draws the line between its first and last grid line (y 15..95 of 110).
    final top = size.height * 15 / 110, bottom = size.height * 95 / 110;
    Offset at(int i) => Offset(size.width * i / (values.length - 1),
        bottom - (bottom - top) * (values[i] - lo) / (hi - lo));
    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < values.length; i++) {
      path.lineTo(at(i).dx, at(i).dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(at(values.length - 1), 5, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.values != values || old.color != color;
}
