import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/data/data_providers.dart';
import '../core/photo/photo_sending_overlay.dart';
import 'l10n/gen/app_localizations.dart';
import 'locale_provider.dart';
import '../platform/notifications/notification_host.dart';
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
      builder: (context, child) => PhotoSendingOverlay(
        child: NotificationHost(router: router ?? ref.read(routerProvider), child: child ?? const SizedBox.shrink()),
      ),
      routerConfig: router ?? ref.watch(routerProvider),
    );
  }
}
