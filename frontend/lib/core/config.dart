import 'dart:io';
import 'package:flutter/foundation.dart';

class AppConfig {
  static const String _defined = String.fromEnvironment('API_BASE_URL');

  static String get apiBaseUrl {
    if (_defined.isNotEmpty) return _defined;
    if (!kIsWeb && Platform.isAndroid) return 'http://10.0.2.2:4000';
    return 'http://127.0.0.1:4000';
  }

  static String get uploadsBaseUrl => '$apiBaseUrl/uploads';
}
