import 'package:flutter_tts/flutter_tts.dart';

/// Local, free TTS for live form-coaching voice feedback.
class TtsService {
  final FlutterTts _tts = FlutterTts();
  bool _ready = false;
  DateTime _lastSpoken = DateTime.fromMillisecondsSinceEpoch(0);

  Future<void> init() async {
    await _tts.setLanguage('en-US');
    await _tts.setSpeechRate(0.5);
    await _tts.setVolume(1.0);
    _ready = true;
  }

  /// Speak a short coaching cue, but never more often than [cooldownMs].
  /// Prevents feedback spam during fast reps.
  Future<void> speak(String text, {int cooldownMs = 6000}) async {
    if (!_ready) return;
    if (text.isEmpty) return;
    final now = DateTime.now();
    if (now.difference(_lastSpoken).inMilliseconds < cooldownMs) return;
    _lastSpoken = now;
    await _tts.speak(text);
  }

  Future<void> stop() => _tts.stop();
}
