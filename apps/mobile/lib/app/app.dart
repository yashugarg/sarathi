import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/data/data_providers.dart';
import 'l10n/gen/app_localizations.dart';
import 'locale_provider.dart';
import 'router.dart';
import 'theme.dart';

class SarathiApp extends ConsumerWidget {
  const SarathiApp({super.key, this.router});

  /// Tests inject their own router.
  final GoRouter? router;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(preloadProvider);
    return MaterialApp.router(
      onGenerateTitle: (context) => AppLocalizations.of(context).appName,
      theme: buildTheme(),
      locale: ref.watch(localeProvider),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      routerConfig: router ?? ref.watch(routerProvider),
    );
  }
}
