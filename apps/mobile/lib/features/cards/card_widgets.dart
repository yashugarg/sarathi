// ignore_for_file: sort_child_properties_last
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/l10n/gen/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/format/format.dart';
import '../../core/protocol/card_agent.dart';
import '../../core/protocol/messages.dart';
import 'card_actions.dart';

String _lang(BuildContext c) => Localizations.localeOf(c).languageCode;

/// Text in the farmer's locale, or '' when the content has none (never machine-translated).
String _loc(LocalisedText? t, String lang) =>
    t == null ? '' : (lang == 'hi' ? t.hi : t.en);

List<String> _locAll(List<LocalisedText> l, String lang) =>
    l.map((t) => _loc(t, lang)).where((s) => s.isNotEmpty).toList();

AgentStyle _agentOf(CardPayload p) => AgentStyle.of(agentOfCard(p));

/// Compact type for everything inside a card on the Talk screen (px values from the approved
/// design: rows 17, muted 14, titles 17/800). Theme defaults (18 to 20) are too big here.
TextTheme _compactText(TextTheme base) => base.copyWith(
  titleMedium: base.titleMedium?.copyWith(fontSize: 17, fontWeight: FontWeight.w800),
  bodyLarge: base.bodyLarge?.copyWith(fontSize: 17),
  bodyMedium: base.bodyMedium?.copyWith(fontSize: 17),
  bodySmall: base.bodySmall?.copyWith(fontSize: 14, color: SarathiColors.muted),
  labelLarge: base.labelLarge?.copyWith(fontSize: 16),
);

/// Frame shared by every card: title, body, as-of line and the "सुनाओ" button. White, 1 px
/// border, radius 18, padding 12 to 14 (Talk design). With no [icon] the header is just the title
/// and an optional [trailing] widget.
class CardShell extends StatelessWidget {
  const CardShell({
    super.key,
    required this.cardId,
    required this.actions,
    required this.payload,
    this.icon,
    required this.title,
    required this.children,
    this.footer = const [],
    this.stale = false,
    this.showSpeak = true,
    this.trailing,
  });
  final String cardId;
  final CardActions actions;
  final CardPayload payload;
  final IconData? icon;
  final String title;
  final List<Widget> children, footer;
  final bool stale;
  final Widget? trailing;

  /// The footer's "सुनाओ" button; cards with their own speak button turn it off.
  final bool showSpeak;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = _compactText(Theme.of(context).textTheme);
    final titleText = Text(
      title,
      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, height: 1.3),
    );
    return Theme(
      data: Theme.of(context).copyWith(textTheme: t),
      child: Card(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: SarathiColors.border),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: icon == null ? CrossAxisAlignment.baseline : CrossAxisAlignment.center,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  if (icon != null) ...[
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: _agentOf(payload).tint,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(icon, size: 20, color: _agentOf(payload).ink),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(child: titleText),
                  if (trailing != null) ...[const SizedBox(width: 8), Flexible(child: trailing!)],
                  if (stale)
                    Chip(
                      avatar: const Icon(Icons.history),
                      label: Text(l.cardStale),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              ...children,
              ...footer,
              if (showSpeak) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    if (payload.asOf.isNotEmpty)
                      Expanded(
                        child: Text(
                          l.cardAsOf(formatDate(payload.asOf, _lang(context))),
                          style: t.bodySmall,
                        ),
                      )
                    else
                      const Spacer(),
                    TextButton.icon(
                      onPressed: () => actions.speak(cardId),
                      icon: const Icon(Icons.volume_up, size: 20),
                      label: Text(l.cardSpeak),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.icon, this.label, this.value, {this.bold = false});
  final IconData icon;
  final String label, value;
  final bool bold;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final style = bold ? t.titleMedium : t.bodyMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(label, style: style)),
          Text(value, style: style),
        ],
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body(this.text, {this.style});
  final String text;
  final TextStyle? style;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Text(text, style: style ?? Theme.of(context).textTheme.bodyMedium),
  );
}

class _Section extends StatelessWidget {
  const _Section(this.icon, this.title, this.items);
  final IconData icon;
  final String title;
  final List<String> items;
  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20),
              const SizedBox(width: 6),
              Text(title, style: Theme.of(context).textTheme.labelLarge),
            ],
          ),
          for (final i in items) _Body('• $i'),
        ],
      ),
    );
  }
}

String _change(AppLocalizations l, int paise) => paise >= 0
    ? l.cardChangeUp(formatPaise(paise))
    : l.cardChangeDown(formatPaise(-paise));

// ---- Mandi ----

class PriceTodayCard extends StatelessWidget {
  const PriceTodayCard(this.cardId, this.p, this.actions, {super.key});
  final String cardId;
  final PriceToday p;
  final CardActions actions;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), lang = _lang(context);
    final agent = AgentStyle.mandi;
    final date = p.rows.isEmpty ? p.asOf : p.rows.first.priceDate;
    return CardShell(
      cardId: cardId,
      actions: actions,
      payload: p,
      title: l.cardPriceTitle(_loc(p.crop.names, lang)),
      stale: p.stale,
      showSpeak: false,
      trailing: date.isEmpty
          ? null
          : Text(
              l.cardPriceSubtitle(formatDate(date, lang)),
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 14, color: SarathiColors.muted),
            ),
      children: [
        // The payload is ordered best first (M-1); the app only highlights the first row.
        for (final (i, r) in p.rows.indexed)
          Container(
            key: ValueKey('price-row-$i'),
            constraints: BoxConstraints(minHeight: i == 0 ? 40 : 36),
            margin: const EdgeInsets.only(top: 4),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: i == 0 ? agent.tint : null,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _loc(r.mandi.names, lang),
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: i == 0 ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                ),
                if (i == 0) ...[
                  Text(
                    l.cardTopMandi,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: agent.ink),
                  ),
                  const SizedBox(width: 8),
                ],
                Text(
                  formatPaise(r.modalPaise),
                  style: TextStyle(fontSize: i == 0 ? 18 : 17, fontWeight: i == 0 ? FontWeight.w800 : FontWeight.w700),
                ),
              ],
            ),
          ),
      ],
      footer: [
        Row(
          children: [
            TextButton(
              onPressed: () => actions.onOpenPrices?.call(p.crop.id),
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                textStyle: Theme.of(context).textTheme.labelLarge!.copyWith(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(l.cardFullPrices),
                const Icon(Icons.chevron_right, size: 20),
              ]),
            ),
            const Spacer(),
            IconButton(
              tooltip: l.cardSpeakAgain,
              onPressed: () => actions.speak(cardId),
              icon: const Icon(Icons.volume_up, size: 22),
              color: SarathiColors.muted,
            ),
          ],
        ),
      ],
    );
  }
}

class PriceTrendCard extends StatelessWidget {
  const PriceTrendCard(this.cardId, this.p, this.actions, {super.key});
  final String cardId;
  final PriceTrend p;
  final CardActions actions;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), lang = _lang(context);
    return CardShell(
      cardId: cardId,
      actions: actions,
      payload: p,
      icon: Icons.show_chart,
      title: '${_loc(p.crop.names, lang)} · ${_loc(p.mandi.names, lang)}',
      children: [
        _Line(
          p.direction == 'down' ? Icons.trending_down : Icons.trending_up,
          l.cardTrend(p.windowDays, p.changePct, p.direction),
          '',
          bold: true,
        ),
        _Line(
          Icons.arrow_upward,
          '${l.cardHigh} · ${formatDate(p.high.date, lang)}',
          formatPaise(p.high.paise),
        ),
        _Line(
          Icons.arrow_downward,
          '${l.cardLow} · ${formatDate(p.low.date, lang)}',
          formatPaise(p.low.paise),
        ),
      ],
    );
  }
}

class MandiCompareCard extends StatelessWidget {
  const MandiCompareCard(this.cardId, this.p, this.actions, {super.key});
  final String cardId;
  final MandiCompare p;
  final CardActions actions;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), lang = _lang(context);
    return CardShell(
      cardId: cardId,
      actions: actions,
      payload: p,
      icon: Icons.compare_arrows,
      title: _loc(p.crop.names, lang),
      children: [
        for (final r in p.rows)
          _Line(
            r.best ? Icons.star : Icons.location_on,
            r.best
                ? '${_loc(r.mandi.names, lang)} · ${l.cardBestMandi}'
                : '${_loc(r.mandi.names, lang)} · ${l.cardGapBelow(formatPaise(r.gapPaise))}',
            formatPaise(r.modalPaise),
            bold: r.best,
          ),
      ],
    );
  }
}

// ---- Hisaab ----

/// "आज" / "कल" when [iso] is today / yesterday in IST, else the formatted date.
String _whenLabel(AppLocalizations l, String lang, String iso, DateTime now) {
  final ist = now.toUtc().add(const Duration(hours: 5, minutes: 30));
  String ymd(DateTime d) => d.toIso8601String().substring(0, 10);
  final day = iso.substring(0, 10);
  if (day == ymd(ist)) return l.cardToday;
  if (day == ymd(ist.subtract(const Duration(days: 1)))) return l.cardYesterday;
  return formatDate(iso, lang);
}

class EntryConfirmCard extends StatelessWidget {
  const EntryConfirmCard(this.cardId, this.p, this.actions, {super.key});
  final String cardId;
  final EntryConfirm p;
  final CardActions actions;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), lang = _lang(context);
    final parties = {
      for (final line in p.lines)
        if (line.partyName != null) line.partyName!,
    }.join(', ');
    // The amount in words is shown only if the payload carries it; the app never spells numbers.
    final detailed = p.lines.length > 1 || p.lines.any((x) => x.qty != null);
    final kind = l.cardKind(p.kind);
    final category = p.lines.length == 1 && p.lines.first.category != null
        ? l.cardCategory(p.lines.first.category!)
        : null;
    final summary = [
      if (parties.isNotEmpty) parties,
      kind,
      if (category != null && category != kind) category,
      _whenLabel(l, lang, p.date, actions.clock()),
    ].join(' · ');
    const outline = BorderSide(color: SarathiColors.outline);
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    return CardShell(
      cardId: cardId,
      actions: actions,
      payload: p,
      title: l.cardConfirmTitle,
      showSpeak: false,
      trailing: Align(
        alignment: Alignment.centerRight,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: AgentStyle.mandi.tint,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            l.cardNotSavedYet,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: SarathiColors.warn,
            ),
          ),
        ),
      ),
      children: [
        const SizedBox(height: 6),
        // H-2: the amount being confirmed is the biggest thing on the card.
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              formatPaise(p.totalPaise),
              key: const ValueKey('confirm-amount'),
              style: const TextStyle(fontSize: 36, height: 1.1, fontWeight: FontWeight.w800),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                summary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 17, color: SarathiColors.muted),
              ),
            ),
          ],
        ),
        if (detailed)
          for (final line in p.lines)
            _Line(
              Icons.person,
              [
                if (line.partyName != null) line.partyName!,
                if (line.category != null) l.cardCategory(line.category!),
                if (line.qty != null)
                  '${formatQty(line.qty!)}${line.unit == null ? '' : ' ${line.unit}'}',
              ].join(' · '),
              formatPaise(line.amountPaise),
            ),
        if (p.missing.isNotEmpty) _Line(Icons.help_outline, l.cardMissing, ''),
      ],
      footer: [
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: p.missing.isEmpty
                ? () => actions.confirm(cardId, p.cardVersion)
                : null,
            style: FilledButton.styleFrom(
              minimumSize: const Size(64, 54),
              shape: shape,
              textStyle: Theme.of(context).textTheme.labelLarge!.copyWith(fontSize: 19, fontWeight: FontWeight.w800),
            ),
            icon: const Icon(Icons.check, size: 22),
            label: Text(l.cardConfirmYes),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => actions.onEdit?.call(cardId),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(64, 48),
                  shape: shape,
                  side: outline,
                  textStyle: Theme.of(context).textTheme.labelLarge!.copyWith(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                child: Text(l.cardEdit),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: () => actions.cancel(cardId),
                style: OutlinedButton.styleFrom(
                  foregroundColor: SarathiColors.danger,
                  minimumSize: const Size(64, 48),
                  shape: shape,
                  side: outline,
                  textStyle: Theme.of(context).textTheme.labelLarge!.copyWith(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                child: Text(l.cardNo),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Center(
          child: Text(
            l.orbConfirmExamples,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15, color: SarathiColors.muted),
          ),
        ),
      ],
    );
  }
}

/// Saved entry with a 10 s undo bar that closes at `undo_until`.
class EntrySavedCard extends StatefulWidget {
  const EntrySavedCard(this.cardId, this.p, this.actions, {super.key});
  final String cardId;
  final EntrySaved p;
  final CardActions actions;
  @override
  State<EntrySavedCard> createState() => _EntrySavedCardState();
}

class _EntrySavedCardState extends State<EntrySavedCard> {
  Timer? _timer;
  late bool _open;

  @override
  void initState() {
    super.initState();
    final left = DateTime.parse(widget.p.undoUntil)
        .difference(widget.actions.clock());
    _open = left > Duration.zero;
    if (_open) {
      _timer = Timer(left, () {
        if (mounted) setState(() => _open = false);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), p = widget.p;
    return CardShell(
      cardId: widget.cardId,
      actions: widget.actions,
      payload: p,
      icon: Icons.check_circle,
      title: '${l.cardSaved} · ${l.cardKind(p.kind)}',
      children: [
        _Line(
          Icons.person,
          p.partyName ?? '',
          formatPaise(p.amountPaise),
          bold: true,
        ),
        if (p.balancePaise != null)
          _Line(
            Icons.account_balance_wallet,
            l.cardBalance,
            formatPaise(p.balancePaise!),
          ),
      ],
      footer: [
        if (_open)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () {
                widget.actions.undo(widget.cardId);
                setState(() => _open = false);
              },
              icon: const Icon(Icons.undo),
              label: Text(l.cardUndo),
            ),
          ),
      ],
    );
  }
}

class EntryCancelledCard extends StatelessWidget {
  const EntryCancelledCard(this.cardId, this.p, this.actions, {super.key});
  final String cardId;
  final EntryCancelled p;
  final CardActions actions;
  @override
  Widget build(BuildContext context) => CardShell(
    cardId: cardId,
    actions: actions,
    payload: p,
    icon: Icons.cancel,
    title: AppLocalizations.of(context).cardCancelled,
    children: const [],
  );
}

class EntryVoidedCard extends StatelessWidget {
  const EntryVoidedCard(this.cardId, this.p, this.actions, {super.key});
  final String cardId;
  final EntryVoided p;
  final CardActions actions;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return CardShell(
      cardId: cardId,
      actions: actions,
      payload: p,
      icon: Icons.delete_outline,
      title: l.cardVoided,
      children: [
        _Line(
          Icons.person,
          '${p.partyName ?? ''} · ${l.cardKind(p.kind)}',
          formatPaise(p.amountPaise),
        ),
      ],
    );
  }
}

class BalanceCard extends StatelessWidget {
  const BalanceCard(this.cardId, this.p, this.actions, {super.key});
  final String cardId;
  final Balance p;
  final CardActions actions;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return CardShell(
      cardId: cardId,
      actions: actions,
      payload: p,
      icon: Icons.account_balance_wallet,
      title: p.partyName,
      children: [
        _Line(Icons.work, l.cardEarned, formatPaise(p.earnedPaise)),
        _Line(Icons.payments, l.cardPaid, formatPaise(p.paidPaise)),
        _Line(
          Icons.balance,
          l.cardBalance,
          formatPaise(p.balancePaise),
          bold: true,
        ),
      ],
    );
  }
}

Widget _categories(AppLocalizations l, Map<String, int> m) => Column(
  children: [
    for (final e in m.entries)
      _Line(Icons.label_outline, l.cardCategory(e.key), formatPaise(e.value)),
  ],
);

class SeasonSummaryCard extends StatelessWidget {
  const SeasonSummaryCard(this.cardId, this.p, this.actions, {super.key});
  final String cardId;
  final SeasonSummary p;
  final CardActions actions;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return CardShell(
      cardId: cardId,
      actions: actions,
      payload: p,
      icon: Icons.agriculture,
      title: l.cardProfit,
      children: [
        _Line(
          Icons.savings,
          l.cardProfit,
          formatPaise(p.profitPaise),
          bold: true,
        ),
        _Line(Icons.sell, l.cardSales, formatPaise(p.salesPaise)),
        _Line(Icons.shopping_cart, l.cardCosts, formatPaise(p.costsPaise)),
        _categories(l, p.costsByCategory),
        _Line(Icons.call_made, l.cardDuesToPay, formatPaise(p.duesToPayPaise)),
        _Line(
          Icons.call_received,
          l.cardDuesToReceive,
          formatPaise(p.duesToReceivePaise),
        ),
      ],
    );
  }
}

class MonthTotalsCard extends StatelessWidget {
  const MonthTotalsCard(this.cardId, this.p, this.actions, {super.key});
  final String cardId;
  final MonthTotals p;
  final CardActions actions;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return CardShell(
      cardId: cardId,
      actions: actions,
      payload: p,
      icon: Icons.calendar_month,
      title: l.cardMonthTotals(formatMonth(p.month, _lang(context))),
      children: [
        _Line(Icons.sell, l.cardSales, formatPaise(p.salesPaise), bold: true),
        _Line(
          Icons.shopping_cart,
          l.cardCosts,
          formatPaise(p.costsPaise),
          bold: true,
        ),
        _categories(l, p.costsByCategory),
      ],
    );
  }
}

class EntryListCard extends StatelessWidget {
  const EntryListCard(this.cardId, this.p, this.actions, {super.key});
  final String cardId;
  final EntryList p;
  final CardActions actions;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), lang = _lang(context);
    return CardShell(
      cardId: cardId,
      actions: actions,
      payload: p,
      icon: Icons.list_alt,
      title: l.cardKind('other'),
      children: [
        for (final e in p.entries)
          _Line(
            e.status == 'voided' ? Icons.delete_outline : Icons.receipt_long,
            '${formatDate(e.date, lang)} · ${e.partyName ?? ''} · ${l.cardKind(e.kind)}'
            '${e.status == 'voided' ? ' · ${l.cardVoidedTag}' : ''}',
            formatPaise(e.amountPaise),
          ),
      ],
    );
  }
}

class ClarifyCard extends StatelessWidget {
  const ClarifyCard(this.cardId, this.p, this.actions, {super.key});
  final String cardId;
  final Clarify p;
  final CardActions actions;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), lang = _lang(context);
    return CardShell(
      cardId: cardId,
      actions: actions,
      payload: p,
      icon: Icons.help_outline,
      title: l.cardPickOne,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final o in p.options)
              ActionChip(
                label: Text(o.label ?? _loc(o.names, lang)),
                onPressed: () => actions.choose(cardId, o.value),
              ),
          ],
        ),
      ],
    );
  }
}

// ---- Crop doctor ----

class DiagnosisCard extends StatelessWidget {
  const DiagnosisCard(this.cardId, this.p, this.actions, {super.key});
  final String cardId;
  final Diagnosis p;
  final CardActions actions;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), lang = _lang(context);
    return CardShell(
      cardId: cardId,
      actions: actions,
      payload: p,
      icon: Icons.local_florist,
      title: '${_loc(p.crop.names, lang)} · ${l.cardLikelyProblem}',
      children: [
        if (p.candidates.isNotEmpty)
          // The most likely problem leads, large; the others follow as lines.
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_loc(p.candidates.first.names, lang),
                  style: Theme.of(context).textTheme.titleLarge),
              Container(
                margin: const EdgeInsets.only(top: 4),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AgentStyle.mandi.tint,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(l.cardConfidence(p.candidates.first.confidence),
                    style: TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700, color: AgentStyle.mandi.ink)),
              ),
            ]),
          ),
        for (final c in p.candidates.skip(1))
          _Line(Icons.bug_report, _loc(c.names, lang), l.cardConfidence(c.confidence)),
      ],
    );
  }
}

class RemedyCard extends StatelessWidget {
  const RemedyCard(this.cardId, this.p, this.actions, {super.key});
  final String cardId;
  final Remedy p;
  final CardActions actions;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), lang = _lang(context);
    final dose = _loc(p.dose, lang);
    return CardShell(
      cardId: cardId,
      actions: actions,
      payload: p,
      icon: Icons.healing,
      title: _loc(p.names, lang),
      children: [
        _Section(
          Icons.checklist,
          l.cardRemedyActions,
          _locAll(p.actions, lang),
        ),
        if (dose.isNotEmpty) _Line(Icons.science, l.cardDose, dose),
        _Section(Icons.masks, l.cardPpe, _locAll(p.ppe, lang)),
        if (p.phiDays != null) _Line(Icons.event, l.cardPhi(p.phiDays!), ''),
        _Section(Icons.eco, l.cardOrganic, _locAll(p.organic, lang)),
        _Section(Icons.visibility, l.cardWatchFor, _locAll(p.watchFor, lang)),
      ],
    );
  }
}

class EscalateCard extends StatelessWidget {
  const EscalateCard(this.cardId, this.p, this.actions, {super.key});
  final String cardId;
  final Escalate p;
  final CardActions actions;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final name = _loc(p.helplineNames, _lang(context));
    return CardShell(
      cardId: cardId,
      actions: actions,
      payload: p,
      icon: Icons.support_agent,
      title: l.cardEscalateTitle,
      children: [
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: () => actions.call(p.helplinePhone),
            style: FilledButton.styleFrom(backgroundColor: AgentStyle.crop.ink),
            icon: const Icon(Icons.call),
            label: Text(l.cardCall(name)),
          ),
        ),
      ],
    );
  }
}

// ---- Coordinator ----

List<Widget> _digest(
  BuildContext context,
  PriceFact? price,
  List<DueFact> dues,
  List<Todo> todos,
) {
  final l = AppLocalizations.of(context), lang = _lang(context);
  return [
    if (price != null) ...[
      _Line(
        Icons.storefront,
        '${_loc(price.crop.names, lang)} · ${_loc(price.bestMandi.names, lang)}',
        l.cardPricePerQuintal(formatPaise(price.modalPaise)),
        bold: true,
      ),
      if (price.changePaise != null)
        _Line(
          price.changePaise! >= 0 ? Icons.trending_up : Icons.trending_down,
          _change(l, price.changePaise!),
          '',
        ),
    ],
    if (dues.isNotEmpty) ...[
      _Body(l.cardDues, style: Theme.of(context).textTheme.labelLarge),
      for (final d in dues)
        _Line(Icons.person, d.partyName, formatPaise(d.balancePaise)),
    ],
    if (todos.isNotEmpty) ...[
      _Body(l.cardTodos, style: Theme.of(context).textTheme.labelLarge),
      for (final t in todos)
        _Line(
          Icons.task_alt,
          l.cardTodo(t.code, (t.params?['plot'] as String?) ?? ''),
          '',
        ),
    ],
  ];
}

class RoundupCard extends StatelessWidget {
  const RoundupCard(this.cardId, this.p, this.actions, {super.key});
  final String cardId;
  final Roundup p;
  final CardActions actions;
  @override
  Widget build(BuildContext context) => CardShell(
    cardId: cardId,
    actions: actions,
    payload: p,
    icon: Icons.summarize,
    title: AppLocalizations.of(context).cardRoundupTitle,
    children: _digest(context, p.price, p.dues, p.todos),
  );
}

class BriefingCard extends StatelessWidget {
  const BriefingCard(this.cardId, this.p, this.actions, {super.key});
  final String cardId;
  final Briefing p;
  final CardActions actions;
  @override
  Widget build(BuildContext context) => CardShell(
    cardId: cardId,
    actions: actions,
    payload: p,
    icon: Icons.wb_sunny,
    title: AppLocalizations.of(context)
        .cardBriefingTitle(formatDate(p.date, _lang(context))),
    children: _digest(context, p.price, p.dues, p.todos),
  );
}

class ProfileCard extends StatelessWidget {
  const ProfileCard(this.cardId, this.p, this.actions, {super.key});
  final String cardId;
  final Profile p;
  final CardActions actions;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), lang = _lang(context);
    return CardShell(
      cardId: cardId,
      actions: actions,
      payload: p,
      icon: Icons.badge,
      title: [p.name, p.village].whereType<String>().join(' · ').isEmpty
          ? l.cardProfileTitle
          : [p.name, p.village].whereType<String>().join(' · '),
      children: [
        _Section(Icons.groups, l.cardWorkers, p.workers),
        _Section(Icons.grass, l.cardCrops, [
          for (final c in p.crops)
            '${_loc(c.crop.names, lang)} · ${l.cardAcres(c.areaAcres)}',
        ]),
        _Section(Icons.storefront, l.cardMandis, [
          for (final m in p.mandis) _loc(m.names, lang),
        ]),
      ],
    );
  }
}

class NoticeCard extends StatelessWidget {
  const NoticeCard(this.cardId, this.p, this.actions, {super.key});
  final String cardId;
  final Notice p;
  final CardActions actions;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return CardShell(
      cardId: cardId,
      actions: actions,
      payload: p,
      icon: p.noticeKind == 'error' ? Icons.error_outline : Icons.info_outline,
      title: l.cardNotice(p.code),
      children: const [],
    );
  }
}
