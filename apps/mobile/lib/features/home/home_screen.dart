import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n/gen/app_localizations.dart';
import '../../app/locale_provider.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/briefing/briefing_source.dart';
import '../../core/data/data_providers.dart';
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
    final farmer = ref.watch(farmerProvider).value?.value;
    final summaryAsync = ref.watch(summaryProvider);
    final summary = summaryAsync.value?.value;
    final parties = ref.watch(partiesProvider).value?.value ?? const [];
    final names = ref.watch(mandiNamesProvider).value?.value ?? const {};
    final crop = farmer?.mainCrop;
    final today = crop == null
        ? null
        : ref.watch(pricesTodayProvider(crop)).value?.value;
    final best = today?.ranked ?? const <MandiPrice>[];
    final worker = parties.where((p) => p.isWorker).firstOrNull;
    final t = Theme.of(context).textTheme;
    final cropLabel = crop == null ? null : l10n.cropName(crop);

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
                            onTap: () => context.push(Routes.prices),
                          ),
                          const SizedBox(height: 10),
                          _AgentCard(
                            key: const ValueKey('agent-hisaab'),
                            style: AgentStyle.hisaab,
                            title: l10n.homeAccounts,
                            big: summary == null
                                ? l10n.dataNoData
                                : l10n.homeProfitBig(
                                    formatPaise(summary.profitPaise),
                                  ),
                            small: summary == null
                                ? null
                                : l10n.homeDuesSmall(
                                    formatPaise(summary.duesToPayPaise),
                                  ),
                            onTap: () => context.push(Routes.farmBooks),
                          ),
                          const SizedBox(height: 10),
                          _AgentCard(
                            key: const ValueKey('agent-crop'),
                            style: AgentStyle.crop,
                            title: l10n.homeCropDoctor,
                            big: l10n.homeCropBig,
                            small: l10n.homeCropSmall,
                            onTap: () => context.push(Routes.diagnosis),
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
                      onTap: () => context.push('${Routes.orb}?autostart=1'),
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
    return DateFormat.MMMMEEEEd(lang).format(DateTime.now());
  } catch (_) {
    return formatDate(DateTime.now().toIso8601String(), lang);
  }
}

/// "3 दिसंबर" for an ISO date.
String _day(String iso, String lang) {
  try {
    return DateFormat.MMMMd(lang).format(DateTime.parse(iso.substring(0, 10)));
  } catch (_) {
    return formatDate(iso, lang);
  }
}

/// Logo and name on the left; one segment per supported language, each in its own
/// name (a new ARB file adds a segment, no code change).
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
        Container(
          key: const ValueKey('language-toggle'),
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: SarathiColors.surface,
            border: Border.all(color: const Color(0xFFD9D3C3)),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final code in _languageOrder())
                _LanguageSegment(
                  code: code,
                  selected: code == current,
                  onTap: onLanguage,
                ),
            ],
          ),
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

class _LanguageSegment extends StatelessWidget {
  const _LanguageSegment({
    required this.code,
    required this.selected,
    required this.onTap,
  });
  final String code;
  final bool selected;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final name = lookupAppLocalizations(Locale(code)).languageName;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? SarathiColors.brand : Colors.transparent,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          key: ValueKey('language-$code'),
          borderRadius: BorderRadius.circular(999),
          onTap: () => onTap(code),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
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
}

/// Plays today's briefing in place (no navigation): play/pause, progress, and the
/// start of the briefing text while it speaks.
class _BriefingBar extends ConsumerStatefulWidget {
  const _BriefingBar();

  @override
  ConsumerState<_BriefingBar> createState() => _BriefingBarState();
}

class _BriefingBarState extends ConsumerState<_BriefingBar> {
  String? _file;
  bool _playing = false, _loading = false, _failed = false;
  double _progress = 0;
  final _subs = <StreamSubscription<Object?>>[];

  @override
  void dispose() {
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    super.dispose();
  }

  void _listen(BriefingPlayer player) {
    if (_subs.isNotEmpty) return;
    _subs.add(
      player.playing.listen((p) {
        if (mounted) setState(() => _playing = p);
      }),
    );
    _subs.add(
      player.progress.listen((p) {
        if (mounted) setState(() => _progress = p);
      }),
    );
  }

  Future<void> _toggle(TodayBriefing b) async {
    final player = ref.read(briefingPlayerProvider);
    if (_loading) return;
    if (_playing) {
      await player.pause();
      if (mounted) setState(() => _playing = false);
      return;
    }
    setState(() {
      _loading = true;
      _failed = false;
    });
    final source = ref.read(briefingSourceProvider);
    try {
      _listen(player);
      try {
        _file ??= await source.audioFile(b.audioPath!);
        await player.play(_file!);
      } catch (e) {
        // A cached file can be truncated or unplayable: fetch a fresh copy once.
        debugPrint('briefing playback failed, retrying with a fresh download: $e');
        _file = await source.audioFile(b.audioPath!, refresh: true);
        await player.play(_file!);
      }
      if (mounted) setState(() => _playing = true);
    } catch (e, st) {
      // Never a silent dead button (NF-8): say so; the text is still readable on Briefing.
      debugPrint('briefing playback failed: $e\n$st');
      if (mounted) {
        setState(() {
          _playing = false;
          _failed = true;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final briefing = ref.watch(todayBriefingProvider);
    // Watching keeps the autoDispose player alive for as long as Home is.
    ref.watch(briefingPlayerProvider);
    final b = briefing.value;
    final noAudio = b != null && b.audioPath == null;
    final subline = noAudio
        ? l10n.briefingNoAudio
        : _playing && b != null
        ? b.card.speak
        : briefing.hasError || _failed
        ? l10n.briefingLoadFailed
        : l10n.homeBriefingHint;
    return Material(
      color: SarathiColors.brand,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        key: const ValueKey('briefing-bar'),
        borderRadius: BorderRadius.circular(20),
        onTap: noAudio
            ? null
            : briefing.hasError
            ? () => ref.invalidate(todayBriefingProvider)
            : b == null
            ? null
            : () => unawaited(_toggle(b)),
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
                    child: _loading || (b == null && !briefing.hasError)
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
                                : _playing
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
                            color: Color(0xFFCFE3D5),
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (_playing) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    key: const ValueKey('briefing-progress'),
                    value: _progress,
                    minHeight: 6,
                    backgroundColor: const Color(0xFF2E6B47),
                    color: SarathiColors.marigold,
                  ),
                ),
              ],
            ],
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
  });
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
        child: SizedBox(
          height: 104,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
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
                      if (small != null)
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
                color: SarathiColors.brand,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(color: SarathiColors.brandHalo, spreadRadius: 10),
                  BoxShadow(
                    color: Color(0x5914452B),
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
