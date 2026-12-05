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

const _hisaabInk = Color(0xFF1D4E89);
const _heroLight = Color(0xFFDCE6F2);

/// H-12: the farm's books on one screen: season profit, where the money went, and who is
/// owed. Values arrive computed; the screen only lays them out.
class FarmBooksScreen extends ConsumerWidget {
  const FarmBooksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final summaryAsync = ref.watch(summaryProvider);
    final summary = summaryAsync.value?.value;
    final seasonId = ref.watch(farmerProvider).value?.value?.currentSeasonId;
    final parties = ref.watch(partiesProvider).value?.value ?? const <Party>[];
    // Display order only: largest balance first.
    final dues = parties.where((p) => p.balancePaise > 0).toList()
      ..sort((a, b) => b.balancePaise.compareTo(a.balancePaise));

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Header(seasonId: seasonId),
                    OfflineBanner(
                      fromCache: snapFromCache(summaryAsync),
                      asOf: summary?.updatedAt,
                    ),
                    if (summary == null)
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(l10n.dataNoData),
                      )
                    else ...[
                      _Hero(summary: summary),
                      _CostCard(summary: summary),
                    ],
                    _DuesCard(
                      dues: dues,
                      totalPaise: summary?.duesToPayPaise ?? 0,
                    ),
                    const Spacer(),
                    const _TalkPill(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.seasonId});
  final String? seasonId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final parts = seasonId?.split('_');
    final season = parts == null || parts.length < 2
        ? null
        : l10n.hisabSeason(parts.first, parts.last);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: l10n.hisabBack,
            child: GestureDetector(
              onTap: () =>
                  context.canPop() ? context.pop() : context.go(Routes.home),
              child: Container(
                key: const ValueKey('back'),
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: SarathiColors.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: SarathiColors.border),
                ),
                child: const _SvgIcon(
                  _backPath,
                  size: 22,
                  color: SarathiColors.ink,
                  stroke: 2.2,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AgentStyle.hisaab.tint,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const _SvgIcon(
              _docPath,
              size: 22,
              color: _hisaabInk,
              stroke: 2,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.hisabTitle,
                  style: const TextStyle(
                    fontSize: 26,
                    height: 1.1,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (season != null)
                  Text(
                    season,
                    style: const TextStyle(
                      fontSize: 15,
                      color: SarathiColors.muted,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.summary});
  final SummaryDoc summary;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    Widget part(String label, String value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 15, color: _heroLight)),
          Text(
            value,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _hisaabInk,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.dataSeasonProfit,
            style: const TextStyle(fontSize: 16, color: _heroLight),
          ),
          const SizedBox(height: 8),
          Text(
            formatPaise(summary.profitPaise),
            key: const ValueKey('profit'),
            style: const TextStyle(
              fontSize: 42,
              height: 1,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              part(l10n.cardSales, formatPaise(summary.salesPaise)),
              const SizedBox(width: 8),
              part(l10n.cardCosts, formatPaise(summary.costsPaise)),
            ],
          ),
        ],
      ),
    );
  }
}

BoxDecoration _cardDecoration() => BoxDecoration(
  color: SarathiColors.surface,
  border: Border.all(color: SarathiColors.border),
  borderRadius: BorderRadius.circular(20),
);

const _cardTitle = TextStyle(fontSize: 18, fontWeight: FontWeight.w800);

/// "Where money went": one proportional bar, widths from the server's category totals.
class _CostCard extends StatelessWidget {
  const _CostCard({required this.summary});
  final SummaryDoc summary;

  // Hisaab blues, dark to light, so neighbours differ in lightness, not hue alone.
  static const _colors = [
    Color(0xFF0F2A4D),
    Color(0xFF1D4E89),
    Color(0xFF4F7FBF),
    Color(0xFF8FB0DA),
    Color(0xFFC9D9EE),
    Color(0xFFE5EDF8),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cats =
        summary.costsByCategory.entries.where((e) => e.value > 0).toList()
          ..sort((a, b) => b.value.compareTo(a.value));
    Widget legend(MapEntry<String, int> c) => Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            l10n.cardCategory(c.key),
            style: const TextStyle(fontSize: 15),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          formatPaise(c.value),
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ],
    );
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.dataWhereMoneyWent, style: _cardTitle),
          if (cats.isNotEmpty) ...[
            const SizedBox(height: 10),
            Semantics(
              label: l10n.hisabCostBarSemantics,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: SizedBox(
                  height: 18,
                  // stretch: an empty ColoredBox otherwise lays out 0 px tall.
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < cats.length; i++)
                        Expanded(
                          flex: cats[i].value,
                          child: ColoredBox(
                            key: ValueKey('bar-${cats[i].key}'),
                            color: _colors[i % _colors.length],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < cats.length; i += 2)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : 2),
                child: Row(
                  children: [
                    Expanded(child: legend(cats[i])),
                    const SizedBox(width: 14),
                    Expanded(
                      child: i + 1 < cats.length
                          ? legend(cats[i + 1])
                          : const SizedBox(),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _DuesCard extends StatelessWidget {
  const _DuesCard({required this.dues, required this.totalPaise});
  final List<Party> dues;
  final int totalPaise;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(l10n.hisabWhoToPay, style: _cardTitle),
                Text(
                  formatPaise(totalPaise),
                  key: const ValueKey('dues-total'),
                  style: _cardTitle.copyWith(color: SarathiColors.warn),
                ),
              ],
            ),
          ),
          for (final p in dues) _DuesRow(party: p),
        ],
      ),
    );
  }
}

class _DuesRow extends StatelessWidget {
  const _DuesRow({required this.party});
  final Party party;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: party.name,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  TextSpan(
                    text: ' · ${l10n.hisabPartyKind(party.kind)}',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: SarathiColors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            formatPaise(party.balancePaise),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
    if (!party.isWorker) {
      return KeyedSubtree(key: ValueKey('due-${party.id}'), child: row);
    }
    return InkWell(
      key: ValueKey('worker-${party.id}'),
      onTap: () => context.push(
        locationForScreen('worker_ledger', {'party_id': party.id}),
      ),
      child: row,
    );
  }
}

class _TalkPill extends StatelessWidget {
  const _TalkPill();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: const BoxDecoration(
            gradient: SarathiColors.brandGradient,
            borderRadius: BorderRadius.all(Radius.circular(999)),
          ),
          child: InkWell(
            key: const ValueKey('talk-pill'),
            customBorder: const StadiumBorder(),
            onTap: () => context.push('${Routes.orb}?autostart=1'),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 60),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const _SvgIcon(
                    _micPath,
                    size: 24,
                    color: Colors.white,
                    stroke: 2.2,
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      l10n.hisabSpeakCta,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// The mock's icons, drawn from their SVG paths (24 x 24 grid, round caps and joins).
Path _backPath() => Path()
  ..moveTo(15, 5)
  ..lineTo(8, 12)
  ..lineTo(15, 19);

Path _docPath() => Path()
  ..moveTo(5, 4)
  ..lineTo(16, 4)
  ..lineTo(19, 7)
  ..lineTo(19, 20)
  ..lineTo(5, 20)
  ..close()
  ..moveTo(9, 10)
  ..lineTo(15, 10)
  ..moveTo(9, 14)
  ..lineTo(15, 14)
  ..moveTo(9, 18)
  ..lineTo(12, 18);

Path _micPath() => Path()
  ..addRRect(RRect.fromLTRBR(9, 3, 15, 14, const Radius.circular(3)))
  ..moveTo(5, 11)
  ..arcToPoint(
    const Offset(19, 11),
    radius: const Radius.circular(7),
    clockwise: false,
  )
  ..moveTo(12, 18)
  ..lineTo(12, 21);

class _SvgIcon extends StatelessWidget {
  const _SvgIcon(
    this.path, {
    required this.size,
    required this.color,
    required this.stroke,
  });
  final Path Function() path;
  final double size, stroke;
  final Color color;

  @override
  Widget build(BuildContext context) => Center(
    child: ExcludeSemantics(
      child: CustomPaint(
        size: Size.square(size),
        painter: _SvgIconPainter(path(), color, stroke),
      ),
    ),
  );
}

class _SvgIconPainter extends CustomPainter {
  _SvgIconPainter(this.path, this.color, this.stroke);
  final Path path;
  final Color color;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 24;
    canvas.drawPath(
      path.transform(Matrix4.diagonal3Values(k, k, 1).storage),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke * k
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_SvgIconPainter old) =>
      old.color != color || old.stroke != stroke;
}
