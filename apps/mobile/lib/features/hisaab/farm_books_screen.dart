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
import '../../core/ui/sarathi_ui.dart';

class FarmBooksScreen extends ConsumerWidget {
  const FarmBooksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final summaryAsync = ref.watch(summaryProvider);
    final summary = summaryAsync.value?.value;
    final parties = ref.watch(partiesProvider).value?.value ?? const <Party>[];
    final entries = ref.watch(entriesProvider).value?.value ?? const <EntryDoc>[];
    final names = {for (final p in parties) p.id: p.name};
    final workers = parties.where((p) => p.isWorker).toList();
    final dealers =
        parties.where((p) => !p.isWorker && p.balancePaise != 0).toList();
    final recent = entries.where((e) => !e.voided && e.amountPaise != 0).take(10);

    Widget heading(String t) => SectionHeading(t);
    Widget section(List<Widget> children) => SectionCard(children: children);
    Widget row(IconData icon, String label, int paise, {VoidCallback? onTap, Key? key}) =>
        ListTile(
          key: key,
          leading: Icon(icon, size: 28),
          title: Text(label),
          trailing: Text(formatPaise(paise),
              style: Theme.of(context).textTheme.titleMedium),
          onTap: onTap,
        );

    return Scaffold(
      appBar: AppBar(title: Text(l10n.farmBooksTitle)),
      body: ListView(
        children: [
          OfflineBanner(
              fromCache: snapFromCache(summaryAsync), asOf: summary?.updatedAt),
          if (summary == null)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(l10n.dataNoData),
            )
          else ...[
            HeroPanel(
              color: AgentStyle.hisaab.ink,
              icon: Icons.trending_up,
              label: l10n.dataSeasonProfit,
              value: formatPaise(summary.profitPaise),
              valueKey: const ValueKey('profit'),
              parts: [
                (Icons.sell, l10n.cardSales, formatPaise(summary.salesPaise)),
                (Icons.shopping_cart, l10n.cardCosts, formatPaise(summary.costsPaise)),
              ],
            ),
            heading(l10n.dataWhereMoneyWent),
            section([
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: _CostBar(summary: summary),
              ),
            ]),
          ],
          heading(l10n.cardWorkers),
          section([
          for (final w in workers)
            row(Icons.person, w.name, w.balancePaise,
                key: ValueKey('worker-${w.id}'),
                onTap: () => context.push(
                    locationForScreen('worker_ledger', {'party_id': w.id}))),
          ]),
          if (dealers.isNotEmpty) heading(l10n.dataDealerDues),
          if (dealers.isNotEmpty)
            section([
          for (final d in dealers)
            row(Icons.storefront, d.name, d.balancePaise),
            ]),
          heading(l10n.dataRecentEntries),
          section([
          for (final e in recent)
            ListTile(
              key: ValueKey('entry-${e.id}'),
              leading: const Icon(Icons.receipt_long, size: 28),
              title: Text(l10n.cardKind(e.kind)),
              subtitle: Text([
                formatDate(e.date, Localizations.localeOf(context).languageCode),
                if (names[e.partyId] != null) names[e.partyId]!,
              ].join('  ')),
              trailing: Text(formatPaise(e.amountPaise)),
            ),
          ]),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

/// "Where money went": one proportional bar, widths from the server's category totals.
class _CostBar extends StatelessWidget {
  const _CostBar({required this.summary});
  final SummaryDoc summary;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cats = summary.costsByCategory.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (cats.isEmpty) return const SizedBox.shrink();
    // Hisaab blues, dark to light, so neighbours differ in lightness, not hue alone.
    const colors = [
      Color(0xFF0F2A4D), Color(0xFF1D4E89), Color(0xFF4F7FBF),
      Color(0xFF8FB0DA), Color(0xFFC9D9EE), Color(0xFFE5EDF8),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            height: 20,
            // stretch: an empty ColoredBox otherwise lays out 0 px tall.
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var i = 0; i < cats.length; i++)
                Expanded(
                  flex: cats[i].value,
                  child: ColoredBox(
                      key: ValueKey('bar-${cats[i].key}'),
                      color: colors[i % colors.length]),
                ),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < cats.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(children: [
              Icon(Icons.circle, size: 14, color: colors[i % colors.length]),
              const SizedBox(width: 8),
              Expanded(child: Text(l10n.cardCategory(cats[i].key))),
              Text(formatPaise(cats[i].value)),
            ]),
          ),
      ]),
    );
  }
}
