import 'dart:io';
import 'package:flutter/foundation.dart';

class AppConfig {
  static const String _defined = String.fromEnvironment('API_BASE_URL');

  static String get apiBaseUrl {
    if (_defined.isNotEmpty) return _defined;
    if (!kIsWeb && Platform.isAndroid) {
      // Emulators reach the host machine via 10.0.2.2. Physical devices reach
      // it via their own loopback (127.0.0.1) through `adb reverse tcp:4000
      // tcp:4000`, which run.sh sets up automatically.
      return _isEmulator ? 'http://10.0.2.2:4000' : 'http://127.0.0.1:4000';
    }
    return 'http://127.0.0.1:4000';
  }

  static bool get _isEmulator {
    // Google's Android emulator exposes these files; real hardware does not.
    const markers = [
      '/dev/goldfish_pipe',
      '/dev/qemu_pipe',
      '/sys/qemu_trace',
    ];
    for (final marker in markers) {
      try {
        if (File(marker).existsSync()) return true;
      } catch (_) {
        // ignore and try the next marker
      }
    }
    return false;
  }

  static String get uploadsBaseUrl => '$apiBaseUrl/uploads';
}
