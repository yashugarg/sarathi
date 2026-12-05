import 'dart:convert';
import 'dart:io';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import '../../app/flavor.dart';
import '../../core/live/live_session.dart';
import '../../core/protocol/cards.dart';

class TodayBriefing {
  const TodayBriefing({required this.card, this.audioPath});
  final Briefing card;
  final String? audioPath; // Storage path in the media bucket; null when TTS failed (NF-8)
}

/// Today's Briefing from the server plus its MP3, cached on the phone.
abstract interface class BriefingSource {
  Future<TodayBriefing> today();

  /// Local file with the MP3, downloading it on first use (P-1: replay costs no data).
  Future<String> audioFile(String storagePath);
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
  Future<String> audioFile(String storagePath) async {
    final dir = await getApplicationCacheDirectory();
    final file = File('${dir.path}/${storagePath.replaceAll('/', '_')}');
    if (!await file.exists()) {
      final bytes = await FirebaseStorage.instanceFor(bucket: mediaBucket).ref(storagePath).getData(10 << 20);
      if (bytes == null) throw const HttpException('empty audio');
      await file.writeAsBytes(bytes, flush: true);
    }
    return file.path;
  }
}

class FakeBriefingSource implements BriefingSource {
  FakeBriefingSource(this.briefing);
  final TodayBriefing briefing;
  final List<String> downloaded = [];

  @override
  Future<TodayBriefing> today() async => briefing;
  @override
  Future<String> audioFile(String storagePath) async {
    downloaded.add(storagePath);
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
  Future<void> play(String filePath);
  Future<void> pause();
  Future<void> dispose();
  Stream<bool> get playing;
}

class JustAudioBriefingPlayer implements BriefingPlayer {
  final _player = AudioPlayer();
  @override
  Future<void> play(String filePath) async {
    await _player.setFilePath(filePath);
    await _player.play();
  }

  @override
  Future<void> pause() => _player.pause();
  @override
  Future<void> dispose() => _player.dispose();
  @override
  Stream<bool> get playing => _player.playingStream;
}

class FakeBriefingPlayer implements BriefingPlayer {
  final List<String> played = [];
  @override
  Future<void> play(String filePath) async => played.add(filePath);
  @override
  Future<void> pause() async {}
  @override
  Future<void> dispose() async {}
  @override
  Stream<bool> get playing => const Stream.empty();
}

final briefingPlayerProvider = Provider.autoDispose<BriefingPlayer>((ref) {
  final p = JustAudioBriefingPlayer();
  ref.onDispose(p.dispose);
  return p;
});
