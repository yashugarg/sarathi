import 'package:material_ui/material_ui.dart';

import '../../app/l10n/gen/app_localizations.dart';
import '../../app/theme.dart';
import '../format/format.dart';

/// "Offline. Showing data from 20 Nov 2026": shown while a snapshot comes from the cache.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key, required this.fromCache, this.asOf});
  final bool fromCache;

  /// ISO date or timestamp of the data on screen.
  final String? asOf;

  @override
  Widget build(BuildContext context) {
    if (!fromCache) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final text = (asOf == null || asOf!.length < 10)
        ? l10n.dataOffline
        : l10n.dataOfflineAsOf(formatDate(asOf!, lang));
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      decoration: BoxDecoration(
        color: SarathiColors.marigold.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(14),
      ),
      padding: const EdgeInsets.all(12),
      child: Row(children: [
        const Icon(Icons.cloud_off, size: 24),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 16))),
      ]),
    );
  }
}
