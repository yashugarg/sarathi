import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n/gen/app_localizations.dart';
import '../../app/router.dart';
import '../../core/live/live_session.dart';
import 'briefing_source.dart';

/// Screen id `briefing_player`: plays today's Briefing and offers "और बताओ" to continue by voice.
class BriefingScreen extends ConsumerStatefulWidget {
  const BriefingScreen({super.key});

  @override
  ConsumerState<BriefingScreen> createState() => _BriefingScreenState();
}

class _BriefingScreenState extends ConsumerState<BriefingScreen> {
  bool _started = false;
  bool _playing = false;
  String? _file;

  Future<void> _autoplay(TodayBriefing b) async {
    final path = b.audioPath;
    if (_started || path == null) return;
    _started = true;
    try {
      final file = await ref.read(briefingSourceProvider).audioFile(path);
      if (!mounted) return;
      _file = file;
      await _toggle();
    } catch (_) {
      // Text is still on screen; the farmer can read it (NF-8).
    }
  }

  Future<void> _toggle() async {
    final player = ref.read(briefingPlayerProvider);
    if (_playing) {
      await player.pause();
    } else if (_file != null) {
      unawaited(player.play(_file!));
    }
    if (mounted) setState(() => _playing = !_playing);
  }

  void _tellMore() {
    final locale = Localizations.localeOf(context).languageCode;
    unawaited(ref.read(briefingPlayerProvider).pause());
    unawaited(ref.read(liveSessionProvider.notifier).start(locale: locale));
    context.go(Routes.orb);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final today = ref.watch(todayBriefingProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.briefingTitle)),
      body: SafeArea(
        child: today.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(l10n.briefingLoadFailed, style: const TextStyle(fontSize: 18)),
                const SizedBox(height: 12),
                FilledButton.icon(
                  icon: const Icon(Icons.refresh),
                  label: Text(l10n.orbRetry, style: const TextStyle(fontSize: 16)),
                  onPressed: () => ref.invalidate(todayBriefingProvider),
                ),
              ]),
            ),
          ),
          data: (b) {
            unawaited(_autoplay(b));
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (b.audioPath == null)
                  Text(l10n.briefingNoAudio, style: const TextStyle(fontSize: 16))
                else
                  Center(
                    child: IconButton.filled(
                      iconSize: 64,
                      tooltip: _playing ? l10n.briefingPause : l10n.briefingPlay,
                      icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
                      onPressed: _file == null ? null : () => unawaited(_toggle()),
                    ),
                  ),
                const SizedBox(height: 16),
                Text(b.card.speak, style: const TextStyle(fontSize: 18)),
                const SizedBox(height: 24),
                FilledButton.icon(
                  icon: const Icon(Icons.mic),
                  label: Text(l10n.briefingTellMore, style: const TextStyle(fontSize: 18)),
                  onPressed: _tellMore,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
