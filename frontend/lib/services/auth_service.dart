import 'dart:io';
import 'package:flutter/foundation.dart';
import '../core/api_client.dart';
import '../models/app_user.dart';

class AuthService extends ChangeNotifier {
  final ApiClient api;
  AppUser? user;
  bool loading = true;

  AuthService(this.api) {
    _restore();
  }

  Future<void> _restore() async {
    final t = await api.token;
    if (t != null) {
      try {
        final res = await api.get('/api/auth/me');
        user = AppUser.fromJson((res as Map)['user'] as Map<String, dynamic>);
      } catch (_) {
        await api.clearToken();
      }
    }
    loading = false;
    notifyListeners();
  }

  bool get loggedIn => user != null;

  Future<void> signup(String email, String password, String name) async {
    final res = await api.post('/api/auth/signup', body: {'email': email, 'password': password, 'name': name});
    await _handleAuth(res);
  }

  Future<void> login(String email, String password) async {
    final res = await api.post('/api/auth/login', body: {'email': email, 'password': password});
    await _handleAuth(res);
  }

  Future<void> _handleAuth(dynamic res) async {
    final token = (res as Map)['token'] as String;
    await api.saveToken(token);
    user = AppUser.fromJson(res['user'] as Map<String, dynamic>);
    notifyListeners();
  }

  Future<void> updateProfile(Map<String, dynamic> body) async {
    final res = await api.patch('/api/auth/me', body: body);
    user = AppUser.fromJson((res as Map)['user'] as Map<String, dynamic>);
    notifyListeners();
  }

  Future<void> logout() async {
    await api.clearToken();
    user = null;
    notifyListeners();
  }
}

class PhotoUpload {
  final File file;
  PhotoUpload(this.file);
}
