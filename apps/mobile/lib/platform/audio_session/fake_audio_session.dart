import 'audio_session.dart';

class FakeAudioSession implements AudioSession {
  bool active = false;

  @override
  Future<void> activate() async => active = true;

  @override
  Future<void> deactivate() async => active = false;
}
