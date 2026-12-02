import 'dart:convert';

import 'package:http/http.dart' as http;

import '../domain/models.dart';

class SyncException implements Exception {
  const SyncException(
    this.code,
    this.message, {
    this.retryable = false,
    this.details,
  });
  final String code, message;
  final bool retryable;
  final dynamic details;
  @override
  String toString() => message;
}

abstract class SyncTransport {
  Future<JsonMap> request({required String url, required JsonMap body});
}

class GoogleSyncTransport implements SyncTransport {
  GoogleSyncTransport({http.Client? client})
    : _client = client ?? http.Client();
  final http.Client _client;
  static bool validEndpoint(String value) {
    final uri = Uri.tryParse(value);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host == 'script.google.com' &&
        RegExp(r'^/macros/s/[A-Za-z0-9_-]+/exec$').hasMatch(uri.path) &&
        uri.userInfo.isEmpty &&
        uri.query.isEmpty &&
        uri.fragment.isEmpty;
  }

  @override
  Future<JsonMap> request({required String url, required JsonMap body}) async {
    if (!validEndpoint(url)) {
      throw const SyncException(
        'INVALID_URL',
        'Cần URL triển khai Apps Script HTTPS kết thúc bằng /exec.',
      );
    }
    try {
      var uri = Uri.parse(url);
      var request = http.Request('POST', uri)
        ..followRedirects = false
        ..headers['Content-Type'] = 'application/json; charset=utf-8'
        ..body = jsonEncode(body);
      var response = await http.Response.fromStream(
        await _client.send(request).timeout(const Duration(seconds: 25)),
      ).timeout(const Duration(seconds: 25));
      // ContentService redirects POST responses to a one-time GET URL. Never
      // forward the device token or original body to this response host.
      for (
        var redirects = 0;
        const [301, 302, 303, 307, 308].contains(response.statusCode);
        redirects++
      ) {
        if (redirects >= 3 || response.headers['location'] == null) {
          throw const SyncException(
            'REDIRECT',
            'Phản hồi Google chuyển hướng không hợp lệ.',
          );
        }
        uri = uri.resolve(response.headers['location']!);
        if (uri.scheme != 'https' ||
            !const [
              'script.google.com',
              'script.googleusercontent.com',
            ].contains(uri.host) ||
            uri.userInfo.isNotEmpty) {
          throw const SyncException(
            'REDIRECT_HOST',
            'Google trả về địa chỉ chuyển hướng không được phép.',
          );
        }
        request = http.Request('GET', uri)..followRedirects = false;
        response = await http.Response.fromStream(
          await _client.send(request).timeout(const Duration(seconds: 25)),
        ).timeout(const Duration(seconds: 25));
      }
      if (response.statusCode != 200) {
        throw SyncException(
          'HTTP_${response.statusCode}',
          'Google chưa xử lý được yêu cầu (${response.statusCode}).',
          retryable: response.statusCode == 429 || response.statusCode >= 500,
        );
      }
      JsonMap payload;
      try {
        payload = jsonMap(jsonDecode(utf8.decode(response.bodyBytes)));
      } catch (_) {
        throw const SyncException(
          'INVALID_RESPONSE',
          'URL Google chưa trả dữ liệu JSON. Kiểm tra quyền triển khai và địa chỉ /exec.',
        );
      }
      if (payload['ok'] != true) {
        final error = payload['error'] is Map
            ? jsonMap(payload['error'])
            : <String, dynamic>{};
        throw SyncException(
          error['code'] as String? ?? 'SERVER',
          error['message'] as String? ?? 'Máy chủ từ chối giao dịch.',
          retryable: error['retryable'] == true,
          details: error['details'],
        );
      }
      return payload;
    } on SyncException {
      rethrow;
    } catch (_) {
      throw const SyncException(
        'NETWORK',
        'Chưa kết nối được Google. Giao dịch được giữ an toàn trên máy để gửi lại.',
        retryable: true,
      );
    }
  }
}
