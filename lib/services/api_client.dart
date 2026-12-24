import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;

  const ApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient._();

  static final ApiClient instance = ApiClient._();
  static const FlutterSecureStorage _storage = FlutterSecureStorage();
  static const String _configuredBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
  );

  String get baseUrl {
    if (_configuredBaseUrl.isNotEmpty) return _configuredBaseUrl;
    if (kIsWeb) return 'http://localhost:8000';
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'http://10.0.2.2:8000';
      default:
        return 'http://10.0.2.2:8000';
    }
  }

  Future<String?> get token => _storage.read(key: 'access_token');

  Future<void> saveToken(String value) =>
      _storage.write(key: 'access_token', value: value);

  Future<void> clearToken() => _storage.delete(key: 'access_token');

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, String>? query,
  }) async {
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: query);
    final response = await http
        .get(uri, headers: await _headers())
        .timeout(const Duration(seconds: 20));
    return _decode(response);
  }

  Future<List<Map<String, dynamic>>> pendingAdminUsers() async {
    final response = await get('/admin/queue/users');
    return (response['users'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
  }

  Future<Map<String, dynamic>> moderateUser(
    int userId, {
    required String action,
    required String reason,
  }) => post(
    '/admin/users/$userId/moderate',
    body: {'action': action, 'reason': reason},
  );

  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, Object?>? body,
  }) async {
    final response = await http
        .post(
          Uri.parse('$baseUrl$path'),
          headers: await _headers(json: true),
          body: jsonEncode(body ?? const {}),
        )
        .timeout(const Duration(seconds: 20));
    return _decode(response);
  }

  Future<Map<String, dynamic>> put(
    String path, {
    Map<String, Object?>? body,
  }) async {
    final response = await http
        .put(
          Uri.parse('$baseUrl$path'),
          headers: await _headers(json: true),
          body: jsonEncode(body ?? const {}),
        )
        .timeout(const Duration(seconds: 20));
    return _decode(response);
  }

  Future<Map<String, dynamic>> delete(String path) async {
    final response = await http
        .delete(Uri.parse('$baseUrl$path'), headers: await _headers())
        .timeout(const Duration(seconds: 20));
    return _decode(response);
  }

  Future<Map<String, dynamic>> upload(File file) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/media/upload'),
    );
    request.headers.addAll(await _headers());
    request.files.add(await http.MultipartFile.fromPath('file', file.path));
    final streamed = await request.send().timeout(const Duration(seconds: 30));
    return _decode(await http.Response.fromStream(streamed));
  }

  Future<Map<String, String>> _headers({bool json = false}) async {
    final result = <String, String>{};
    if (json) result['Content-Type'] = 'application/json';
    final accessToken = await token;
    if (accessToken != null) {
      result['Authorization'] = 'Bearer $accessToken';
    }
    return result;
  }

  Map<String, dynamic> _decode(http.Response response) {
    dynamic data;
    try {
      data = jsonDecode(response.body);
    } on FormatException {
      data = response.body;
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final detail = data is Map ? data['detail'] : null;
      throw ApiException(
        detail?.toString() ?? 'Request failed (${response.statusCode})',
        statusCode: response.statusCode,
      );
    }
    if (data is Map<String, dynamic>) return data;
    throw const ApiException('Unexpected server response');
  }

  WebSocketChannel connectWebSocket(String path) {
    final wsBase = baseUrl.replaceFirst(RegExp(r'^http'), 'ws');
    return WebSocketChannel.connect(Uri.parse('$wsBase$path'));
  }
}
