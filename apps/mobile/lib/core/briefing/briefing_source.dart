import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import '../../app/flavor.dart';
import '../live/live_session.dart';
import '../protocol/cards.dart';

class TodayBriefing {
  const TodayBriefing({required this.card, this.audioPath});
  final Briefing card;
  final String? audioPath; // Storage path in the media bucket; null when TTS failed (NF-8)
}

/// Today's Briefing from the server plus its MP3, cached on the phone.
abstract interface class BriefingSource {
  Future<TodayBriefing> today();

  /// Local file with the MP3, downloading it on first use (P-1: replay costs no data).
  /// [refresh] drops a cached copy first (a truncated or unplayable file).
  Future<String> audioFile(String storagePath, {bool refresh = false});
}

class ServerBriefingSource implements BriefingSource {
  ServerBriefingSource(this._token);
  final Future<String?> Function() _token;

  @override
  Future<TodayBriefing> today() async {
    final token = await _token();
    final res = await http.post(
      Uri.parse('$apiBaseUrl/v1/briefings/today'),
      headers: {if (token != null) 'Authorization': 'Bearer $token'},
    );
    if (res.statusCode != 200) throw HttpException('briefing ${res.statusCode}');
    final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    return TodayBriefing(
      card: Briefing.fromJson(j['card'] as Map<String, dynamic>),
      audioPath: j['audio_path'] as String?,
    );
  }

  @override
  Future<String> audioFile(String storagePath, {bool refresh = false}) async {
    final dir = await getApplicationCacheDirectory();
    final file = File('${dir.path}/${storagePath.replaceAll('/', '_')}');
    if (refresh && await file.exists()) await file.delete();
    // A zero-byte or half-written file from an interrupted download is not a cache hit.
    if (!await file.exists() || await file.length() == 0) {
      final bytes = await FirebaseStorage.instanceFor(bucket: mediaBucket).ref(storagePath).getData(10 << 20);
      if (bytes == null || bytes.isEmpty) throw const HttpException('empty audio');
      // Write beside, then rename, so a crash never leaves a partial file under the real name.
      final tmp = File('${file.path}.part');
      await tmp.writeAsBytes(bytes, flush: true);
      await tmp.rename(file.path);
    }
    return file.path;
  }
}

class FakeBriefingSource implements BriefingSource {
  FakeBriefingSource(this.briefing);
  final TodayBriefing briefing;
  final List<String> downloaded = [];
  final List<String> refreshed = [];

  @override
  Future<TodayBriefing> today() async => briefing;
  @override
  Future<String> audioFile(String storagePath, {bool refresh = false}) async {
    downloaded.add(storagePath);
    if (refresh) refreshed.add(storagePath);
    return '/cache/$storagePath';
  }
}

final briefingSourceProvider =
    Provider<BriefingSource>((ref) => ServerBriefingSource(ref.read(idTokenProvider)));

final todayBriefingProvider = FutureProvider.autoDispose<TodayBriefing>(
  (ref) => ref.read(briefingSourceProvider).today(),
);

/// Plays one local MP3.
abstract interface class BriefingPlayer {
  /// Loads the file (throws if it is unplayable) and starts it; returns once started.
  Future<void> play(String filePath);
  Future<void> pause();
  Future<void> dispose();
  Stream<bool> get playing;

  /// 0..1 through the current file.
  Stream<double> get progress;
}

class JustAudioBriefingPlayer implements BriefingPlayer {
  final _player = AudioPlayer();
  String? _loaded;
  @override
  Future<void> play(String filePath) async {
    // Same file after a pause resumes; otherwise load it (and restart after the end).
    if (_loaded != filePath || _player.processingState == ProcessingState.completed) {
      await _player.setFilePath(filePath);
      _loaded = filePath;
    }
    // just_audio's play() completes only when playback ends or pauses; return once started.
    unawaited(_player.play());
  }

  @override
  Future<void> pause() => _player.pause();
  @override
  Future<void> dispose() => _player.dispose();
  @override
  Stream<bool> get playing => _player.playerStateStream
      .map((s) => s.playing && s.processingState != ProcessingState.completed)
      .distinct();
  @override
  Stream<double> get progress => _player.positionStream.map((p) {
        final d = _player.duration?.inMilliseconds ?? 0;
        return d == 0 ? 0.0 : (p.inMilliseconds / d).clamp(0.0, 1.0);
      });
}

class FakeBriefingPlayer implements BriefingPlayer {
  final List<String> played = [];
  int pauses = 0;
  int failures = 0; // the next this-many play() calls throw, like an unplayable file
  final _playing = StreamController<bool>.broadcast();

  /// Test hook: the player reports its own state (e.g. false when the audio ends).
  void emitPlaying(bool p) => _playing.add(p);

  @override
  Future<void> play(String filePath) async {
    if (failures > 0) {
      failures--;
      throw StateError('unplayable');
    }
    played.add(filePath);
    _playing.add(true);
  }

  @override
  Future<void> pause() async {
    pauses++;
    _playing.add(false);
  }

  @override
  Future<void> dispose() async {}
  @override
  Stream<bool> get playing => _playing.stream;
  @override
  Stream<double> get progress => const Stream.empty();
}

final briefingPlayerProvider = Provider.autoDispose<BriefingPlayer>((ref) {
  final p = JustAudioBriefingPlayer();
  ref.onDispose(p.dispose);
  return p;
});
