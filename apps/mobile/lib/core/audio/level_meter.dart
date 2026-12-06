import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// Smoothed 0..1 microphone level from PCM16 LE 16 kHz mono frames. Runs on the frames the
/// session already captures (no second recorder); one pass over the bytes per frame.
class LevelMeter {
  LevelMeter({this.attack = const Duration(milliseconds: 50), this.decay = const Duration(milliseconds: 220)});

  final Duration attack, decay;
  double _level = 0;

  double get level => _level;

  /// Instantaneous level of one frame: RMS in dBFS mapped from -50 dB (0) to -15 dB (1).
  static double raw(Uint8List frame) {
    final n = frame.lengthInBytes ~/ 2;
    if (n == 0) return 0;
    final data = ByteData.sublistView(frame);
    var sum = 0.0;
    for (var i = 0; i < n; i++) {
      final v = data.getInt16(i * 2, Endian.little) / 32768.0;
      sum += v * v;
    }
    final rms = math.sqrt(sum / n);
    if (rms <= 0) return 0;
    final db = 20 * math.log(rms) / math.ln10;
    return ((db + 50) / 35).clamp(0.0, 1.0);
  }

  /// Folds one frame in (time-weighted: fast attack, slower decay) and returns the new level.
  double add(Uint8List frame) {
    final r = raw(frame);
    final dtMs = frame.lengthInBytes / 2 / 16.0; // 16 samples per ms
    final tau = (r > _level ? attack : decay).inMilliseconds;
    final a = 1 - math.exp(-dtMs / tau);
    _level = (_level + (r - _level) * a).clamp(0.0, 1.0);
    return _level;
  }

  void reset() => _level = 0;
}

/// Level holder that notifies on every publish (even an unchanged value), so a saturated
/// level still ticks the bars' rolling history.
class LevelNotifier extends ChangeNotifier implements ValueListenable<double> {
  double _value = 0;

  @override
  double get value => _value;

  void publish(double v) {
    _value = v;
    notifyListeners();
  }
}
