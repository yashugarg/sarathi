import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n/gen/app_localizations.dart';
import '../../app/locale_provider.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/briefing/briefing_playback.dart';
import '../../core/briefing/briefing_source.dart';
import '../../core/data/data_providers.dart';
import '../../core/photo/photo_flow.dart';
import '../../core/data/models.dart';
import '../../core/data/offline_banner.dart';
import '../../core/format/format.dart';
import '../../core/ui/sarathi_ui.dart';

/// R-1, P-1, NF-22: Home is one screen with no scrolling: the briefing plays in place,
/// three equal agent cards, and the mic pushed to the bottom (design "Home v2").
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lang = ref.watch(localeProvider).languageCode;
    final farmerAsync = ref.watch(farmerProvider);
    final farmer = farmerAsync.value?.value;
    final summaryAsync = ref.watch(summaryProvider);
    final summary = summaryAsync.value?.value;
    final parties = ref.watch(partiesProvider).value?.value ?? const [];
    final names = ref.watch(mandiNamesProvider).value?.value ?? const {};
    final crop = farmer?.mainCrop;
    final priceAsync = crop == null ? null : ref.watch(pricesTodayProvider(crop));
    final today = priceAsync?.value?.value;
    // "No data" only once a snapshot has arrived empty (or the stream errored); before that
    // the cards show placeholders.
    bool pending(AsyncValue<Object?> v) => !v.hasValue && !v.hasError;
    final mandiLoading = pending(farmerAsync) || (priceAsync != null && pending(priceAsync));
    // No season id means no summary will ever arrive: that is empty, not loading.
    final hisaabLoading =
        pending(summaryAsync) && !(farmerAsync.hasValue && farmer?.currentSeasonId == null);
    final best = today?.ranked ?? const <MandiPrice>[];
    final worker = parties.where((p) => p.isWorker).firstOrNull;
    final t = Theme.of(context).textTheme;
    final cropLabel = crop == null ? null : l10n.cropName(crop);
    // Leaving Home for an agent or the mic silences the briefing (no overlap with live voice).
    void open(String location) {
      unawaited(ref.read(briefingPlaybackProvider.notifier).pause());
      context.push(location);
    }

    return Scaffold(
      body: SafeArea(
        // Fits a 390x844 phone without scrolling; only a shorter screen scrolls.
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                      child: _Header(
                        appName: l10n.appName,
                        current: lang,
                        onLanguage: (code) =>
                            ref.read(localeProvider.notifier).set(code),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _today(lang),
                            style: t.bodyMedium?.copyWith(
                              color: SarathiColors.muted,
                            ),
                          ),
                          Text(
                            farmer == null
                                ? l10n.homeGreeting
                                : l10n.homeGreetingName(_who(farmer)),
                            style: t.headlineMedium?.copyWith(
                              fontSize: 30,
                              height: 1.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                    OfflineBanner(
                      fromCache: snapFromCache(summaryAsync),
                      asOf: summary?.updatedAt,
                    ),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(20, 12, 20, 0),
                      child: _BriefingBar(),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                      child: Column(
                        children: [
                          _AgentCard(
                            key: const ValueKey('agent-mandi'),
                            style: AgentStyle.mandi,
                            title: l10n.homePrices,
                            loading: mandiLoading,
                            big: best.isEmpty
                                ? l10n.dataNoData
                                : l10n.homeMandiBig(
                                    cropLabel!,
                                    formatPaise(best.first.modalPaise),
                                  ),
                            small: best.isEmpty
                                ? null
                                : l10n.homeMandiSmall(
                                    names[best.first.mandiId]?[lang] ??
                                        best.first.mandiId,
                                    _day(best.first.date, lang),
                                  ),
                            onTap: () => open(Routes.prices),
                          ),
                          const SizedBox(height: 10),
                          _AgentCard(
                            key: const ValueKey('agent-hisaab'),
                            style: AgentStyle.hisaab,
                            title: l10n.homeAccounts,
                            loading: hisaabLoading,
                            big: summary == null
                                ? l10n.dataNoData
                                : l10n.homeProfitBig(
                                    formatPaise(summary.profitPaise),
                                  ),
                            small: summary == null
                                ? null
                                : summary.duesToReceivePaise > 0
                                ? l10n.homeDuesBoth(
                                    formatPaise(summary.duesToPayPaise),
                                    formatPaise(summary.duesToReceivePaise),
                                  )
                                : l10n.homeDuesSmall(
                                    formatPaise(summary.duesToPayPaise),
                                  ),
                            onTap: () => open(Routes.farmBooks),
                          ),
                          const SizedBox(height: 10),
                          _AgentCard(
                            key: const ValueKey('agent-crop'),
                            style: AgentStyle.crop,
                            title: l10n.homeCropDoctor,
                            big: l10n.homeCropBig,
                            small: l10n.homeCropSmall,
                            onTap: () => open(Routes.diagnosis),
                            trailing: _PhotoButton(
                              label: l10n.homeCropPhoto,
                              onTap: () async {
                                unawaited(
                                  ref
                                      .read(briefingPlaybackProvider.notifier)
                                      .pause(),
                                );
                                final checking = await startCropPhoto(
                                  ref,
                                  locale: lang,
                                );
                                // The orb screen is where Sarathi asks its follow-up questions.
                                if (context.mounted && checking) {
                                  context.go(Routes.orb);
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    _TalkButton(
                      label: l10n.homeTalkLabel,
                      example: cropLabel == null || worker == null
                          ? l10n.homeTalkExampleGeneric
                          : l10n.homeTalkExample(cropLabel, worker.name),
                      semantics: l10n.homeTalk,
                      onTap: () => open('${Routes.orb}?autostart=1'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _who(FarmerDoc f) => [f.name, f.honorific].whereType<String>().join(' ');

/// "शुक्रवार, 5 दिसंबर" in the app's language; intl carries the month and day names.
String _today(String lang) {
  try {
    return DateFormat.MMMMEEEEd(lang).format(_nowIst());
  } catch (_) {
    return formatDate(_nowIst().toIso8601String(), lang);
  }
}

/// Wall clock in India (UTC+5:30), whatever zone the phone is set to.
DateTime _nowIst() => DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));

/// "3 दिसंबर" for an ISO date.
String _day(String iso, String lang) {
  try {
    return DateFormat.MMMMd(lang).format(DateTime.parse(iso.substring(0, 10)));
  } catch (_) {
    return formatDate(iso, lang);
  }
}

/// Logo and name on the left, the language switch on the right.
class _Header extends StatelessWidget {
  const _Header({
    required this.appName,
    required this.current,
    required this.onLanguage,
  });
  final String appName, current;
  final ValueChanged<String> onLanguage;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Row(
      children: [
        const SarathiMark(),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            appName,
            style: t.titleLarge?.copyWith(
              fontSize: 24,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        LanguageSwitch(
          codes: _languageOrder(),
          current: current,
          onSelect: onLanguage,
        ),
      ],
    );
  }
}

/// Every ARB language, the default (Hindi) first.
List<String> _languageOrder() {
  final codes = [for (final l in AppLocalizations.supportedLocales) l.languageCode];
  return [...codes.where((c) => c == 'hi'), ...codes.where((c) => c != 'hi')];
}

String _ownName(String code) => lookupAppLocalizations(Locale(code)).languageName;

/// Two languages: a segmented toggle. More: one button with the current language's own
/// name that opens a menu of every language by its own name. A new ARB file adds an
/// entry with no code change.
class LanguageSwitch extends StatelessWidget {
  const LanguageSwitch({
    super.key,
    required this.codes,
    required this.current,
    required this.onSelect,
    this.nameOf = _ownName,
  });
  final List<String> codes;
  final String current;
  final ValueChanged<String> onSelect;
  final String Function(String code) nameOf;

  static const _decoration = BoxDecoration(
    color: SarathiColors.surface,
    borderRadius: BorderRadius.all(Radius.circular(999)),
  );

  @override
  Widget build(BuildContext context) {
    if (codes.length > 2) {
      return PopupMenuButton<String>(
        key: const ValueKey('language-menu'),
        tooltip: nameOf(current),
        onSelected: onSelect,
        itemBuilder: (_) => [
          for (final c in codes)
            CheckedPopupMenuItem<String>(
              key: ValueKey('language-$c'),
              value: c,
              checked: c == current,
              child: Text(nameOf(c), style: const TextStyle(fontSize: 16)),
            ),
        ],
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: _decoration.copyWith(
            border: Border.all(color: SarathiColors.outline),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.translate, size: 20),
              const SizedBox(width: 8),
              Text(
                nameOf(current),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const Icon(Icons.arrow_drop_down),
            ],
          ),
        ),
      );
    }
    return Container(
      key: const ValueKey('language-toggle'),
      padding: const EdgeInsets.all(3),
      decoration: _decoration.copyWith(
        border: Border.all(color: SarathiColors.outline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final code in codes)
            _LanguageSegment(
              code: code,
              name: nameOf(code),
              selected: code == current,
              onTap: onSelect,
            ),
        ],
      ),
    );
  }
}

class _LanguageSegment extends StatelessWidget {
  const _LanguageSegment({
    required this.code,
    required this.name,
    required this.selected,
    required this.onTap,
  });
  final String code, name;
  final bool selected;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: name,
    excludeSemantics: true,
    onTap: () => onTap(code),
    child: Material(
      color: selected ? SarathiColors.brand : Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        key: ValueKey('language-$code'),
        borderRadius: BorderRadius.circular(999),
        onTap: () => onTap(code),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Center(
              widthFactor: 1,
              child: Text(
                name,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? Colors.white : SarathiColors.ink,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Plays today's briefing in place (no navigation): play/pause, progress, and the
/// start of the briefing text while it speaks.
class _BriefingBar extends ConsumerWidget {
  const _BriefingBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final briefing = ref.watch(todayBriefingProvider);
    final play = ref.watch(briefingPlaybackProvider);
    final b = briefing.value;
    final noAudio = b != null && b.audioPath == null;
    final subline = noAudio
        ? l10n.briefingNoAudio
        : play.failed
        ? l10n.briefingAudioFailed
        : play.playing && b != null
        ? b.card.speak
        : briefing.hasError
        ? l10n.briefingLoadFailed
        : l10n.homeBriefingHint;
    return Semantics(
      button: true,
      enabled: !noAudio,
      label: play.playing ? l10n.briefingPause : l10n.briefingPlay,
      child: Material(
        type: MaterialType.transparency,
        child: Ink(
          decoration: BoxDecoration(
            gradient: SarathiColors.brandGradient,
            borderRadius: BorderRadius.circular(20),
          ),
          child: InkWell(
          key: const ValueKey('briefing-bar'),
          borderRadius: BorderRadius.circular(20),
          onTap: noAudio
              ? null
              : briefing.hasError
              ? () => ref.invalidate(todayBriefingProvider)
              : b == null
              ? null
              : () => unawaited(
                  ref.read(briefingPlaybackProvider.notifier).toggle(b),
                ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: const BoxDecoration(
                        color: SarathiColors.marigold,
                        shape: BoxShape.circle,
                      ),
                      child: play.loading || (b == null && !briefing.hasError)
                          ? const Padding(
                              padding: EdgeInsets.all(15),
                              child: CircularProgressIndicator(
                                strokeWidth: 3,
                                color: SarathiColors.brand,
                              ),
                            )
                          : Icon(
                              noAudio
                                  ? Icons.volume_off
                                  : play.playing
                                  ? Icons.pause
                                  : Icons.play_arrow,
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
                            l10n.homeBriefingListen,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            subline,
                            key: const ValueKey('briefing-subline'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: SarathiColors.onBrandMuted,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (play.playing) ...[
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      key: const ValueKey('briefing-progress'),
                      value: play.progress,
                      minHeight: 6,
                      backgroundColor: SarathiColors.onBrandTrack,
                      color: SarathiColors.marigold,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        ),
      ),
    );
  }
}

/// One agent on Home. All three share this exact size and structure: icon tile,
/// agent name, one big line, one small grey line, chevron.
class _AgentCard extends StatelessWidget {
  const _AgentCard({
    super.key,
    required this.style,
    required this.title,
    required this.big,
    required this.onTap,
    this.small,
    this.trailing,
    this.loading = false,
  });

  /// Snapshot not here yet: muted bars in place of the two lines, same card size.
  final bool loading;

  /// Replaces the chevron (the crop card's one-tap camera).
  final Widget? trailing;
  final AgentStyle style;
  final String title, big;
  final String? small;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: SarathiColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: SarathiColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        // Min height: all three are 104 dp at normal text size; a large system font
        // grows the card instead of overflowing it.
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 104),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: style.tint,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(style.icon, color: style.ink, size: 28),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: style.ink,
                        ),
                      ),
                      if (loading) ...[
                        const _PlaceholderBar(height: 26, width: 170),
                        const _PlaceholderBar(height: 22, width: 120),
                      ] else
                        Text(
                          big,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            height: 1.2,
                            color: SarathiColors.ink,
                          ),
                        ),
                      if (!loading && small != null)
                        Text(
                          small!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            color: SarathiColors.muted,
                          ),
                        ),
                    ],
                  ),
                ),
                trailing ??
                    const Icon(
                      Icons.chevron_right,
                      color: SarathiColors.muted,
                      size: 26,
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A muted bar standing in for a text line while data loads; the row is as tall as the
/// line so the card does not jump when the text arrives.
class _PlaceholderBar extends StatelessWidget {
  const _PlaceholderBar({required this.height, required this.width});
  final double height, width;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: Align(
      alignment: Alignment.centerLeft,
      child: Container(
        key: const ValueKey('placeholder-bar'),
        width: width,
        height: 14,
        decoration: BoxDecoration(
          color: SarathiColors.border,
          borderRadius: BorderRadius.circular(999),
        ),
      ),
    ),
  );
}

/// Round camera button on the crop card: starts the photo check directly.
class _PhotoButton extends StatelessWidget {
  const _PhotoButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    onTap: onTap,
    child: Material(
      color: AgentStyle.crop.ink,
      shape: const CircleBorder(),
      child: InkWell(
        key: const ValueKey('crop-photo-button'),
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: const SizedBox(
          width: 52,
          height: 52,
          child: Icon(Icons.photo_camera, color: Colors.white, size: 26),
        ),
      ),
    ),
  );
}

class _TalkButton extends StatelessWidget {
  const _TalkButton({
    required this.label,
    required this.example,
    required this.semantics,
    required this.onTap,
  });
  final String label, example, semantics;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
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
              width: 96,
              height: 96,
              decoration: const BoxDecoration(
                gradient: SarathiColors.brandGradient,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(color: SarathiColors.brandHalo, spreadRadius: 10),
                  BoxShadow(
                    color: SarathiColors.brandShadow,
                    blurRadius: 26,
                    offset: Offset(0, 12),
                  ),
                ],
              ),
              child: const Icon(Icons.mic, color: Colors.white, size: 40),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          label,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          example,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 16, color: SarathiColors.muted),
        ),
      ],
    ),
  );
}
