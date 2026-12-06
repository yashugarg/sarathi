import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/l10n/gen/app_localizations.dart';
import '../../app/theme.dart';
import '../format/format.dart';

/// "Offline. Showing data from 20 Nov 2026": shown while a snapshot comes from the cache.
class OfflineBanner extends StatefulWidget {
  const OfflineBanner({super.key, required this.fromCache, this.asOf});
  final bool fromCache;

  /// ISO date or timestamp of the data on screen.
  final String? asOf;

  /// Firestore emits the cached snapshot first even when online; wait this long
  /// for the server snapshot before calling the data offline.
  static const grace = Duration(seconds: 4);

  @override
  State<OfflineBanner> createState() => _OfflineBannerState();
}

class _OfflineBannerState extends State<OfflineBanner> {
  Timer? _timer;
  bool _show = false;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(OfflineBanner old) {
    super.didUpdateWidget(old);
    if (old.fromCache != widget.fromCache) _sync();
  }

  void _sync() {
    _timer?.cancel();
    _timer = null;
    _show = false;
    if (widget.fromCache) {
      _timer = Timer(OfflineBanner.grace, () => setState(() => _show = true));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final asOf = widget.asOf;
    if (!widget.fromCache || !_show) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final text = (asOf == null || asOf.length < 10)
        ? l10n.dataOffline
        : l10n.dataOfflineAsOf(formatDate(asOf, lang));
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
