import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../live/live_session.dart';
import 'briefing_source.dart';

class BriefingPlaybackState {
  const BriefingPlaybackState({
    this.playing = false,
    this.loading = false,
    this.failed = false,
    this.progress = 0,
  });
  final bool playing, loading;

  /// The text loaded but the audio would not play (distinct from the briefing failing to load).
  final bool failed;
  final double progress;

  BriefingPlaybackState copyWith({
    bool? playing,
    bool? loading,
    bool? failed,
    double? progress,
  }) => BriefingPlaybackState(
    playing: playing ?? this.playing,
    loading: loading ?? this.loading,
    failed: failed ?? this.failed,
    progress: progress ?? this.progress,
  );
}

/// One briefing playback shared by Home and the Briefing screen: download (cached),
/// play, retry once with a fresh download, and expose the player's own state.
class BriefingPlayback extends Notifier<BriefingPlaybackState> {
  String? _file;

  @override
  BriefingPlaybackState build() {
    // Watching keeps the autoDispose player alive as long as this notifier.
    final player = ref.watch(briefingPlayerProvider);
    final subs = [
      player.playing.listen((p) => state = state.copyWith(playing: p)),
      player.progress.listen((p) => state = state.copyWith(progress: p)),
    ];
    ref.onDispose(() {
      for (final s in subs) {
        unawaited(s.cancel());
      }
    });
    // Never talk over Gemini: a live session starting silences the briefing.
    ref.listen(liveSessionProvider.select((s) => s.status), (_, s) {
      if (s == LiveStatus.connecting ||
          s == LiveStatus.listening ||
          s == LiveStatus.speaking) {
        unawaited(pause());
      }
    });
    return const BriefingPlaybackState();
  }

  Future<void> pause() async {
    await ref.read(briefingPlayerProvider).pause();
    state = state.copyWith(playing: false);
  }

  Future<void> toggle(TodayBriefing b) async {
    if (state.loading) return;
    if (state.playing) return pause();
    final path = b.audioPath;
    if (path == null) return;
    final player = ref.read(briefingPlayerProvider);
    final source = ref.read(briefingSourceProvider);
    state = state.copyWith(loading: true, failed: false);
    try {
      try {
        _file ??= await source.audioFile(path);
        await player.play(_file!);
      } catch (e) {
        // A cached file can be truncated or unplayable: fetch a fresh copy once.
        debugPrint('briefing playback failed, retrying with a fresh download: $e');
        _file = await source.audioFile(path, refresh: true);
        await player.play(_file!);
      }
      state = state.copyWith(playing: true, loading: false);
    } catch (e, st) {
      debugPrint('briefing playback failed: $e\n$st');
      state = state.copyWith(playing: false, loading: false, failed: true);
    }
  }
}

final briefingPlaybackProvider =
    NotifierProvider<BriefingPlayback, BriefingPlaybackState>(BriefingPlayback.new);
