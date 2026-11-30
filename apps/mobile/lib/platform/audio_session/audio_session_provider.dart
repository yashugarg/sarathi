import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'audio_session.dart';
import 'fake_audio_session.dart';

/// Placeholder binding until the Android implementation exists.
final audioSessionProvider =
    Provider<AudioSession>((ref) => FakeAudioSession());
