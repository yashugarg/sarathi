import 'dart:async';
import 'dart:typed_data';

import 'package:record/record.dart';

/// Microphone as 16 kHz mono PCM16 frames (protocol/README.md). A fake implements this in tests.
abstract interface class AudioCapture {
  /// Starts capture; returns null when the microphone permission is denied.
  Future<Stream<Uint8List>?> start();
  Future<void> stop();
}

class RecordAudioCapture implements AudioCapture {
  final AudioRecorder _recorder = AudioRecorder();

  @override
  Future<Stream<Uint8List>?> start() async {
    if (!await _recorder.hasPermission()) return null;
    // voiceCommunication turns on the platform AEC/NS path (HLD 6.2 echo mitigation 1).
    return _recorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 16000,
        numChannels: 1,
        echoCancel: true,
        noiseSuppress: true,
        autoGain: true,
        androidConfig: AndroidRecordConfig(
          audioSource: AndroidAudioSource.voiceCommunication,
        ),
      ),
    );
  }

  @override
  Future<void> stop() => _recorder.stop();
}

class FakeAudioCapture implements AudioCapture {
  bool running = false;
  bool permissionGranted = true;
  int startCount = 0;
  final _frames = StreamController<Uint8List>.broadcast();

  /// Test hook: pretend the mic produced a frame.
  void emit(Uint8List frame) => _frames.add(frame);

  @override
  Future<Stream<Uint8List>?> start() async {
    if (!permissionGranted) return null;
    if (running) throw StateError('capture started twice');
    running = true;
    startCount++;
    return _frames.stream;
  }

  @override
  Future<void> stop() async => running = false;
}
