import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n/gen/app_localizations.dart';
import '../../core/data/data_providers.dart';
import '../../core/data/models.dart';
import '../../core/data/offline_banner.dart';
import '../../core/format/format.dart';

/// H-8: one worker's earned, paid and Balance, with their Entries. Opened by
/// `party_id`, or by `party` (a spoken name matched against names and aliases).
class WorkerLedgerScreen extends ConsumerWidget {
  const WorkerLedgerScreen({super.key, this.partyId, this.partyName});
  final String? partyId, partyName;

  static Party? resolve(List<Party> parties, {String? id, String? name}) {
    for (final p in parties) {
      if (id != null && p.id == id) return p;
    }
    final q = name?.trim().toLowerCase();
    if (q == null || q.isEmpty) return null;
    for (final p in parties) {
      if ([p.name, ...p.aliases].any((n) => n.trim().toLowerCase() == q)) return p;
    }
    for (final p in parties) {
      if (p.name.toLowerCase().contains(q) || q.contains(p.name.toLowerCase())) {
        return p;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final partiesAsync = ref.watch(partiesProvider);
    final parties = partiesAsync.value?.value ?? const <Party>[];
    final party = resolve(parties, id: partyId, name: partyName);
    final entries = (ref.watch(entriesProvider).value?.value ?? const <EntryDoc>[])
        .where((e) => party != null && e.partyId == party.id && !e.voided);

    Widget row(IconData icon, String label, int paise, {Key? key}) => ListTile(
          key: key,
          leading: Icon(icon, size: 28),
          title: Text(label),
          trailing: Text(formatPaise(paise),
              style: Theme.of(context).textTheme.titleLarge),
        );

    return Scaffold(
      appBar: AppBar(title: Text(party?.name ?? l10n.cardWorkers)),
      body: ListView(
        children: [
          OfflineBanner(fromCache: snapFromCache(partiesAsync)),
          if (party == null)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(partiesAsync.hasValue
                  ? l10n.dataWorkerNotFound
                  : l10n.dataConnecting),
            )
          else ...[
            row(Icons.work, l10n.cardEarned, party.earnedPaise),
            row(Icons.payments, l10n.cardPaid, party.paidPaise),
            row(Icons.account_balance_wallet, l10n.cardBalance, party.balancePaise,
                key: const ValueKey('balance')),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
              child: Text(l10n.dataRecentEntries,
                  style: Theme.of(context).textTheme.titleMedium),
            ),
            for (final e in entries)
              ListTile(
                key: ValueKey('entry-${e.id}'),
                leading: const Icon(Icons.receipt_long, size: 28),
                title: Text(l10n.cardKind(e.kind)),
                subtitle: Text(formatDate(e.date, lang)),
                trailing: e.amountPaise == 0 ? null : Text(formatPaise(e.amountPaise)),
              ),
          ],
        ],
      ),
    );
  }
}
