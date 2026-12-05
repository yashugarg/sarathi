// ignore_for_file: sort_child_properties_last
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/l10n/gen/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/format/format.dart';
import '../../core/protocol/messages.dart';
import 'card_actions.dart';

String _lang(BuildContext c) => Localizations.localeOf(c).languageCode;

/// Text in the farmer's locale, or '' when the content has none (never machine-translated).
String _loc(LocalisedText? t, String lang) =>
    t == null ? '' : (lang == 'hi' ? t.hi : t.en);

List<String> _locAll(List<LocalisedText> l, String lang) =>
    l.map((t) => _loc(t, lang)).where((s) => s.isNotEmpty).toList();

/// Which agent a card belongs to, for its colour (Home, Talk and the cards share it).
AgentStyle _agentOf(CardPayload p) => switch (p) {
      PriceToday() || PriceTrend() || MandiCompare() => AgentStyle.mandi,
      EntryConfirm() || EntrySaved() || EntryCancelled() || EntryVoided() || Balance() ||
      SeasonSummary() || MonthTotals() || EntryList() =>
        AgentStyle.hisaab,
      Diagnosis() || Remedy() || Escalate() => AgentStyle.crop,
      _ => AgentStyle.sarathi,
    };

/// Frame shared by every card: title, body, as-of line and the "सुनाओ" button.
class CardShell extends StatelessWidget {
  const CardShell({
    super.key,
    required this.cardId,
    required this.actions,
    required this.payload,
    required this.icon,
    required this.title,
    required this.children,
    this.footer = const [],
    this.stale = false,
  });
  final String cardId;
  final CardActions actions;
  final CardPayload payload;
  final IconData icon;
  final String title;
  final List<Widget> children, footer;
  final bool stale;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: _agentOf(payload).tint,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, size: 24, color: _agentOf(payload).ink),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(title, style: t.titleMedium)),
                if (stale)
                  Chip(
                    avatar: const Icon(Icons.history),
                    label: Text(l.cardStale),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            ...children,
            ...footer,
            const SizedBox(height: 8),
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
                  icon: const Icon(Icons.volume_up),
                  label: Text(l.cardSpeak),
                ),
              ],
            ),
          ],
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
    return CardShell(
      cardId: cardId,
      actions: actions,
      payload: p,
      icon: Icons.storefront,
      title: _loc(p.crop.names, lang),
      stale: p.stale,
      children: [
        for (final r in p.rows) ...[
          _Line(
            Icons.location_on,
            _loc(r.mandi.names, lang),
            l.cardPricePerQuintal(formatPaise(r.modalPaise)),
            bold: true,
          ),
          _Body(
            '${l.cardPriceRange(formatPaise(r.minPaise), formatPaise(r.maxPaise))}'
            ' · ${formatDate(r.priceDate, lang)}',
          ),
          if (r.changePaise != null)
            _Line(
              r.changePaise! >= 0 ? Icons.trending_up : Icons.trending_down,
              _change(l, r.changePaise!),
              '',
            ),
        ],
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

class EntryConfirmCard extends StatelessWidget {
  const EntryConfirmCard(this.cardId, this.p, this.actions, {super.key});
  final String cardId;
  final EntryConfirm p;
  final CardActions actions;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), lang = _lang(context);
    return CardShell(
      cardId: cardId,
      actions: actions,
      payload: p,
      icon: Icons.edit_note,
      title: l.cardKind(p.kind),
      children: [
        // H-2: the amount being confirmed is the biggest thing on the card.
        Center(
          child: Text(
            formatPaise(p.totalPaise),
            key: const ValueKey('confirm-amount'),
            style: Theme.of(context).textTheme.displaySmall,
          ),
        ),
        _Body(formatDate(p.date, lang)),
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
        if (p.lines.length > 1)
          _Line(
            Icons.functions,
            l.cardTotal,
            formatPaise(p.totalPaise),
            bold: true,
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
            style: FilledButton.styleFrom(minimumSize: const Size(64, 56)),
            icon: const Icon(Icons.check),
            label: Text(l.cardConfirm),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => actions.onEdit?.call(cardId),
                icon: const Icon(Icons.edit),
                label: Text(l.cardEdit),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => actions.cancel(cardId),
                style: OutlinedButton.styleFrom(foregroundColor: SarathiColors.danger),
                icon: const Icon(Icons.close),
                label: Text(l.cardCancel),
              ),
            ),
          ],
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
