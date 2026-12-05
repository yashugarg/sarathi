import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'audio_capture.dart';
import 'audio_player.dart';

final audioCaptureProvider = Provider<AudioCapture>((ref) => RecordAudioCapture());
final audioPlayerProvider = Provider<AudioPlayer>((ref) => PcmSoundPlayer());
