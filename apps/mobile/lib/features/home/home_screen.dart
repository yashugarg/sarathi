import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n/gen/app_localizations.dart';
import '../../app/locale_provider.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/data/data_providers.dart';
import '../../core/data/models.dart';
import '../../core/data/offline_banner.dart';
import '../../core/format/format.dart';

/// R-1, P-3: Home puts the three agents (Mandi, Hisaab, Crop doctor) up front, each
/// with today's number and a phrase to say, and the mic one tap away (design "Home A").
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lang = ref.watch(localeProvider).languageCode;
    final farmer = ref.watch(farmerProvider).value?.value;
    final summaryAsync = ref.watch(summaryProvider);
    final summary = summaryAsync.value?.value;
    final feed = ref.watch(feedProvider).value?.value ?? const [];
    final parties = ref.watch(partiesProvider).value?.value ?? const [];
    final names = ref.watch(mandiNamesProvider).value?.value ?? const {};
    final crop = farmer?.mainCrop;
    final today = crop == null
        ? null
        : ref.watch(pricesTodayProvider(crop)).value?.value;
    // Same ranking rule as the Price analysis screen: highest modal price first.
    final best = [...?today?.byMandi]
      ..sort((a, b) => b.modalPaise.compareTo(a.modalPaise));
    final worker = parties.where((p) => p.isWorker).firstOrNull;
    final t = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                children: [
                  _Header(
                    appName: l10n.appName,
                    languageName: l10n.languageName,
                    tooltip: l10n.languageToggle,
                    onLanguage: () => ref.read(localeProvider.notifier).next(),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    _today(lang),
                    style: t.bodySmall?.copyWith(color: SarathiColors.muted),
                  ),
                  Text(
                    farmer == null
                        ? l10n.homeGreeting
                        : l10n.homeGreetingName(_who(farmer)),
                    style: t.headlineMedium,
                  ),
                  OfflineBanner(
                    fromCache: snapFromCache(summaryAsync),
                    asOf: summary?.updatedAt,
                  ),
                  const SizedBox(height: 14),
                  _BriefingBar(
                    title: l10n.homeBriefingListen,
                    hint: l10n.homeBriefingHint,
                    onTap: () => context.push(Routes.briefing),
                  ),
                  const SizedBox(height: 14),
                  _AgentCard(
                    key: const ValueKey('agent-mandi'),
                    style: AgentStyle.mandi,
                    title: l10n.homePrices,
                    lines: [
                      if (best.isNotEmpty) ...[
                        Text(
                          l10n.homeMandiBest(
                            l10n.cropName(crop!),
                            formatPaise(best.first.modalPaise),
                            names[best.first.mandiId]?[lang] ??
                                best.first.mandiId,
                          ),
                          style: t.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          l10n.homeMandiAsOf(formatDate(best.first.date, lang)),
                          style: t.bodySmall?.copyWith(
                            color: SarathiColors.muted,
                          ),
                        ),
                      ] else
                        Text(l10n.dataNoData, style: t.bodyMedium),
                    ],
                    hint: crop == null
                        ? null
                        : l10n.homeMandiAsk(l10n.cropName(crop)),
                    onTap: () => context.push(Routes.prices),
                  ),
                  const SizedBox(height: 10),
                  _AgentCard(
                    key: const ValueKey('agent-hisaab'),
                    style: AgentStyle.hisaab,
                    title: l10n.homeFarmBooks,
                    lines: [
                      if (summary != null) ...[
                        _Amount(
                          l10n.homeHisaabProfit,
                          summary.profitPaise,
                          SarathiColors.ink,
                        ),
                        _Amount(
                          l10n.homeHisaabDues,
                          summary.duesToPayPaise,
                          SarathiColors.warn,
                        ),
                      ] else
                        Text(l10n.dataNoData, style: t.bodyMedium),
                    ],
                    hint: worker == null
                        ? l10n.homeHisaabSayGeneric
                        : l10n.homeHisaabSay(worker.name),
                    onTap: () => context.push(Routes.farmBooks),
                  ),
                  const SizedBox(height: 10),
                  _AgentCard(
                    key: const ValueKey('agent-crop'),
                    style: AgentStyle.crop,
                    title: l10n.homeDiagnosis,
                    lines: [Text(l10n.homeCropLine, style: t.bodyMedium)],
                    hint: l10n.homeCropAsk,
                    action: l10n.homeCropPhoto,
                    onTap: () => context.push(Routes.diagnosis),
                  ),
                  if (feed.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Text(l10n.dataFeedTitle, style: t.titleMedium),
                    for (final item in feed)
                      ListTile(
                        key: ValueKey('feed-${item.id}'),
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          AgentStyle.of(item.agent).icon,
                          color: AgentStyle.of(item.agent).ink,
                          size: 26,
                        ),
                        title: Text(
                          l10n.dataFeedItem(item.kind),
                          style: t.bodyMedium,
                        ),
                        subtitle: item.ts == null || item.ts!.length < 10
                            ? null
                            : Text(
                                formatDate(item.ts!, lang),
                                style: t.bodySmall,
                              ),
                      ),
                  ],
                ],
              ),
            ),
            _TalkButton(
              label: l10n.homeTalkCta,
              semantics: l10n.homeTalk,
              onTap: () => context.push('${Routes.orb}?autostart=1'),
            ),
          ],
        ),
      ),
    );
  }
}

String _who(FarmerDoc f) => [f.name, f.honorific].whereType<String>().join(' ');

/// "शुक्रवार, 5 दिसंबर" in the app's language; intl carries the month and day names.
String _today(String lang) {
  try {
    return DateFormat.MMMMEEEEd(lang).format(DateTime.now());
  } catch (_) {
    return formatDate(DateTime.now().toIso8601String(), lang);
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.appName,
    required this.languageName,
    required this.tooltip,
    required this.onLanguage,
  });
  final String appName, languageName, tooltip;
  final VoidCallback onLanguage;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: SarathiColors.brand,
          borderRadius: BorderRadius.circular(11),
        ),
        child: const Icon(Icons.spa, color: SarathiColors.ground, size: 22),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Text(appName, style: Theme.of(context).textTheme.titleLarge),
      ),
      Tooltip(
        message: tooltip,
        child: OutlinedButton.icon(
          key: const ValueKey('language-switch'),
          onPressed: onLanguage,
          icon: const Icon(Icons.translate, size: 20),
          label: Text(languageName),
          style: OutlinedButton.styleFrom(
            backgroundColor: SarathiColors.surface,
            minimumSize: const Size(48, 44),
            shape: const StadiumBorder(),
          ),
        ),
      ),
    ],
  );
}

class _BriefingBar extends StatelessWidget {
  const _BriefingBar({
    required this.title,
    required this.hint,
    required this.onTap,
  });
  final String title, hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: SarathiColors.brand,
    borderRadius: BorderRadius.circular(18),
    child: InkWell(
      key: const ValueKey('briefing-bar'),
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: const BoxDecoration(
                color: SarathiColors.marigold,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.play_arrow,
                color: SarathiColors.brand,
                size: 28,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    hint,
                    style: const TextStyle(
                      color: Color(0xFFCFE3D5),
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// One agent on Home: its colour and icon, today's numbers, and a phrase to say.
class _AgentCard extends StatelessWidget {
  const _AgentCard({
    super.key,
    required this.style,
    required this.title,
    required this.lines,
    required this.onTap,
    this.hint,
    this.action,
  });
  final AgentStyle style;
  final String title;
  final List<Widget> lines;
  final String? hint, action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: style.tint,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(style.icon, color: style.ink, size: 28),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: t.titleMedium),
                    const SizedBox(height: 2),
                    ...lines,
                    if (hint != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        hint!,
                        style: t.bodySmall?.copyWith(
                          color: SarathiColors.muted,
                        ),
                      ),
                    ],
                    if (action != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: style.ink,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.photo_camera,
                                  color: Colors.white,
                                  size: 18,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  action!,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A label with its amount in bold, e.g. "इस सीज़न मुनाफ़ा  ₹73,000".
class _Amount extends StatelessWidget {
  const _Amount(this.label, this.paise, this.color);
  final String label;
  final int paise;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        children: [
          Expanded(child: Text(label, style: t.bodyMedium)),
          Text(
            formatPaise(paise),
            style: t.titleMedium?.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _TalkButton extends StatelessWidget {
  const _TalkButton({
    required this.label,
    required this.semantics,
    required this.onTap,
  });
  final String label, semantics;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          label: semantics,
          child: InkWell(
            key: const ValueKey('talk-button'),
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Container(
              width: 84,
              height: 84,
              decoration: const BoxDecoration(
                color: SarathiColors.brand,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(color: SarathiColors.brandHalo, spreadRadius: 8),
                  BoxShadow(
                    color: Color(0x5914452B),
                    blurRadius: 24,
                    offset: Offset(0, 10),
                  ),
                ],
              ),
              child: const Icon(Icons.mic, color: Colors.white, size: 38),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(label, style: Theme.of(context).textTheme.labelLarge),
      ],
    ),
  );
}
