import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'config.dart';

class ApiException implements Exception {
  ApiException(this.status, this.message);
  final int status;
  final String message;

  @override
  String toString() => message;
}

class ApiClient {
  static const _tokenKey = 'fittrack_token';

  Future<String?> get token => SharedPreferences.getInstance().then((p) => p.getString(_tokenKey));

  Map<String, String> get _headers => {'Content-Type': 'application/json'};

  Future<Map<String, String>> _authHeaders() async {
    final t = await token;
    return {..._headers, if (t != null) 'Authorization': 'Bearer $t'};
  }

  Future<Map<String, String>> _authMultipartHeaders() async {
    final t = await token;
    return {if (t != null) 'Authorization': 'Bearer $t'};
  }

  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    final uri = Uri.parse('${AppConfig.apiBaseUrl}$path').replace(queryParameters: query);
    final res = await http.get(uri, headers: await _authHeaders());
    return _decode(res);
  }

  Future<dynamic> post(String path, {Object? body}) async {
    final res = await http.post(
      Uri.parse('${AppConfig.apiBaseUrl}$path'),
      headers: await _authHeaders(),
      body: body == null ? null : jsonEncode(body),
    );
    return _decode(res);
  }

  Future<dynamic> patch(String path, {Object? body}) async {
    final res = await http.patch(
      Uri.parse('${AppConfig.apiBaseUrl}$path'),
      headers: await _authHeaders(),
      body: body == null ? null : jsonEncode(body),
    );
    return _decode(res);
  }

  Future<dynamic> delete(String path) async {
    final res = await http.delete(Uri.parse('${AppConfig.apiBaseUrl}$path'), headers: await _authHeaders());
    return _decode(res);
  }

  Future<dynamic> upload(String path, {required File file, Map<String, String>? fields}) async {
    final req = http.MultipartRequest('POST', Uri.parse('${AppConfig.apiBaseUrl}$path'))
      ..headers.addAll(await _authMultipartHeaders())
      ..files.add(await http.MultipartFile.fromPath('photo', file.path));
    fields?.forEach((k, v) => req.fields[k] = v);
    final streamed = await req.send();
    final res = await http.Response.fromStream(streamed);
    return _decode(res);
  }

  dynamic _decode(http.Response res) {
    dynamic body;
    try {
      body = jsonDecode(res.body);
    } catch (_) {
      body = null;
    }
    if (res.statusCode >= 200 && res.statusCode < 300) return body;
    throw ApiException(res.statusCode, (body is Map && body['error'] != null) ? body['error'] as String : 'HTTP ${res.statusCode}');
  }

  Future<void> saveToken(String t) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_tokenKey, t);
  }

  Future<void> clearToken() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_tokenKey);
  }
}
