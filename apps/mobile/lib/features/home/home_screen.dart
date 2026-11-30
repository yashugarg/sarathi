import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n/gen/app_localizations.dart';
import '../../app/locale_provider.dart';
import '../../app/router.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final locale = ref.watch(localeProvider);
    Widget tile(IconData icon, String label, String route) => ListTile(
          leading: Icon(icon, size: 32),
          title: Text(label),
          onTap: () => context.push(route),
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
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(l10n.homeGreeting,
                style: Theme.of(context).textTheme.headlineMedium),
          ),
          tile(Icons.mic, l10n.homeTalk, Routes.orb),
          tile(Icons.menu_book, l10n.homeFarmBooks, Routes.farmBooks),
          tile(Icons.show_chart, l10n.homePrices, Routes.prices),
          tile(Icons.local_florist, l10n.homeDiagnosis, Routes.diagnosis),
          tile(Icons.campaign, l10n.homeBriefing, Routes.briefing),
        ],
      ),
    );
  }
}
