import 'package:flutter_test/flutter_test.dart';
import 'package:sarathi/platform/audio_session/fake_audio_session.dart';

void main() {
  test('fake audio session tracks activation', () async {
    final s = FakeAudioSession();
    await s.activate();
    expect(s.active, isTrue);
    await s.deactivate();
    expect(s.active, isFalse);
  });
}
