import 'dart:typed_data';

import 'package:flutter_pcm_sound/flutter_pcm_sound.dart';

/// Streams the model's 24 kHz mono PCM16 speech. `flush` drops everything queued (barge-in).
abstract interface class AudioPlayer {
  Future<void> enqueue(Uint8List pcm);
  Future<void> flush();
  Future<void> stop();

  /// True while queued audio is still audible; the half-duplex mic gate reads it.
  bool get isPlaying;
}

class PcmSoundPlayer implements AudioPlayer {
  static const sampleRate = 24000;
  bool _ready = false;
  int _remainingFrames = 0;
  int _epoch = 0; // bumps on flush so chunks queued before it never reach the speaker
  int? _carry; // odd trailing byte of a chunk, prepended to the next one

  @override
  bool get isPlaying => _remainingFrames > 0;

  Future<void> _setup() async {
    if (_ready) return;
    await FlutterPcmSound.setup(sampleRate: sampleRate, channelCount: 1);
    FlutterPcmSound.setFeedCallback((remaining) => _remainingFrames = remaining);
    _ready = true;
  }

  @override
  Future<void> enqueue(Uint8List pcm) async {
    final epoch = _epoch;
    await _setup();
    if (epoch != _epoch) return;
    var bytes = pcm;
    if (_carry != null) {
      bytes = Uint8List(pcm.length + 1)
        ..[0] = _carry!
        ..setRange(1, pcm.length + 1, pcm);
      _carry = null;
    }
    if (bytes.length.isOdd) {
      _carry = bytes.last;
      bytes = Uint8List.sublistView(bytes, 0, bytes.length - 1);
    }
    if (bytes.isEmpty) return;
    _remainingFrames += bytes.length ~/ 2;
    if (epoch != _epoch) return;
    await FlutterPcmSound.feed(
      PcmArrayInt16(bytes: ByteData.sublistView(bytes)),
    );
  }

  // The plugin has no flush call; releasing the track drops its queue.
  @override
  Future<void> flush() async {
    _epoch++;
    _carry = null;
    _remainingFrames = 0;
    if (!_ready) return;
    _ready = false;
    await FlutterPcmSound.release();
  }

  @override
  Future<void> stop() => flush();
}

class FakeAudioPlayer implements AudioPlayer {
  final List<Uint8List> queued = [];
  int flushCount = 0;
  bool playing = false;

  @override
  bool get isPlaying => playing;

  @override
  Future<void> enqueue(Uint8List pcm) async {
    queued.add(pcm);
    playing = true;
  }

  @override
  Future<void> flush() async {
    queued.clear();
    flushCount++;
    playing = false;
  }

  @override
  Future<void> stop() => flush();
}
