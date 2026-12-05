import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n/gen/app_localizations.dart';
import '../../app/locale_provider.dart';
import '../../app/router.dart';
import '../../core/data/data_providers.dart';
import '../../core/data/models.dart';
import '../../core/data/offline_banner.dart';
import '../../core/format/format.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final locale = ref.watch(localeProvider);
    final farmer = ref.watch(farmerProvider).value?.value;
    final summaryAsync = ref.watch(summaryProvider);
    final summary = summaryAsync.value?.value;
    final feed = ref.watch(feedProvider).value?.value ?? const [];

    Widget tile(IconData icon, String label, String route) => ListTile(
          leading: Icon(icon, size: 32),
          title: Text(label),
          onTap: () => context.push(route),
        );
    Widget number(IconData icon, String label, int paise) => ListTile(
          leading: Icon(icon, size: 28),
          title: Text(label),
          trailing: Text(formatPaise(paise),
              style: Theme.of(context).textTheme.titleLarge),
        );

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.appName),
        actions: [
          IconButton(
            tooltip: l10n.languageToggle,
            icon: const Icon(Icons.translate),
            onPressed: () => ref
                .read(localeProvider.notifier)
                .set(locale.languageCode == 'hi' ? 'en' : 'hi'),
          ),
        ],
      ),
      body: ListView(
        children: [
          OfflineBanner(
              fromCache: snapFromCache(summaryAsync),
              asOf: summary?.updatedAt),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(l10n.homeGreeting,
                style: Theme.of(context).textTheme.headlineMedium),
          ),
          if (farmer != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(_who(farmer),
                  style: Theme.of(context).textTheme.titleLarge),
            ),
          if (summary != null) ...[
            number(Icons.trending_up, l10n.dataSeasonProfit, summary.profitPaise),
            number(Icons.call_made, l10n.cardDuesToPay, summary.duesToPayPaise),
            number(Icons.call_received, l10n.cardDuesToReceive,
                summary.duesToReceivePaise),
          ],
          tile(Icons.mic, l10n.homeTalk, Routes.orb),
          tile(Icons.menu_book, l10n.homeFarmBooks, Routes.farmBooks),
          tile(Icons.show_chart, l10n.homePrices, Routes.prices),
          tile(Icons.local_florist, l10n.homeDiagnosis, Routes.diagnosis),
          tile(Icons.campaign, l10n.homeBriefing, Routes.briefing),
          if (feed.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(l10n.dataFeedTitle,
                  style: Theme.of(context).textTheme.titleMedium),
            ),
            for (final item in feed)
              ListTile(
                key: ValueKey('feed-${item.id}'),
                leading: const Icon(Icons.notifications_none, size: 28),
                title: Text(l10n.dataFeedItem(item.kind)),
                subtitle: item.ts == null || item.ts!.length < 10
                    ? null
                    : Text(formatDate(item.ts!, locale.languageCode)),
              ),
          ],
        ],
      ),
    );
  }
}

String _who(FarmerDoc f) => [f.name, f.honorific].whereType<String>().join(' ');
