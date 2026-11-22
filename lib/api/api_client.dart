import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../app/config.dart';

/// An error answer from the My Office API (or no answer at all).
class ApiException implements Exception {
  ApiException(this.message, {this.status = 0, this.code = '', this.data, this.offline = false});

  final String message;
  final int status;

  /// Machine-readable reason, e.g. `plan_limit` or `conflict`.
  final String code;
  final Map<String, dynamic>? data;
  final bool offline;

  bool get isPlanLimit => code == 'plan_limit';
  bool get isConflict => code == 'conflict';
  bool get isUnauthorized => status == 401;

  /// The website doesn't have this action yet (an older release than the app expects).
  bool get isOutdatedServer => status == 404 && data?['error'] == 'Unknown action.';

  @override
  String toString() => message;
}

/// Thin client for the PHP API in the website's `/api` folder.
///
/// Mirrors `assets/js/api.js` on the website, except that the account is
/// identified by a sign-in token (`X-Nestiy-Token`) instead of a cookie.
class ApiClient {
  ApiClient({http.Client? httpClient}) : _http = httpClient ?? http.Client();

  final http.Client _http;

  /// Set by [AuthService] once signed in.
  String? token;

  /// Called when the server no longer accepts [token] (signed out elsewhere,
  /// password changed, account removed).
  void Function()? onUnauthorized;

  Map<String, String> get _headers => {
    'Accept': 'application/json',
    // The API's CSRF guard: every POST must carry this header.
    'X-Requested-With': 'NestiyApp',
    'X-Nestiy-Client': 'smart-office-app',
    'X-Nestiy-Device': AppConfig.deviceLabel,
    'X-Nestiy-Token': ?token,
  };

  Uri _uri(String endpoint, String action, Map<String, String>? query) {
    return Uri.parse('${AppConfig.apiBase}/$endpoint.php').replace(queryParameters: {'action': action, ...?query});
  }

  Future<Map<String, dynamic>> get(String endpoint, String action, {Map<String, String>? query}) {
    return _send(() => _http.get(_uri(endpoint, action, query), headers: _headers));
  }

  /// [timeout] is longer for slow actions such as Nestiy Support reports.
  Future<Map<String, dynamic>> post(String endpoint, String action, [Map<String, dynamic>? body, Duration timeout = const Duration(seconds: 60)]) {
    return _send(
      () => _http.post(_uri(endpoint, action, null), headers: {..._headers, 'Content-Type': 'application/json'}, body: jsonEncode(body ?? const {})),
      timeout: timeout,
    );
  }

  /// Sends raw bytes (for example a part of a recording) with [query] parameters.
  Future<Map<String, dynamic>> postBytes(
    String endpoint,
    String action,
    Map<String, String> query,
    List<int> bytes, {
    Duration timeout = const Duration(seconds: 120),
  }) {
    return _send(
      () => _http.post(_uri(endpoint, action, query), headers: {..._headers, 'Content-Type': 'application/octet-stream'}, body: bytes),
      timeout: timeout,
    );
  }

  Future<Map<String, dynamic>> _send(Future<http.Response> Function() request, {Duration timeout = const Duration(seconds: 60)}) async {
    http.Response res;
    try {
      res = await request().timeout(timeout);
    } on TimeoutException {
      throw ApiException('The Nestiy server took too long to answer. Please try again.', offline: true, code: 'timeout');
    } catch (_) {
      throw ApiException('Cannot reach the Nestiy server. Check your internet connection.', offline: true);
    }
    Map<String, dynamic>? data;
    try {
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      if (decoded is Map<String, dynamic>) data = decoded;
    } catch (_) {
      data = null;
    }
    if (data == null) {
      throw ApiException(
        'The Nestiy server is not available right now'
        '${res.statusCode != 200 ? ' (error ${res.statusCode})' : ''}. Please try again later.',
        status: res.statusCode,
        offline: true,
      );
    }
    if (res.statusCode >= 400 || data['ok'] == false) {
      final outdated = res.statusCode == 404 && data['error'] == 'Unknown action.';
      final e = ApiException(
        outdated
            ? 'This needs the latest update of the Nestiy website. Please try again after the website is updated.'
            : (data['error'] as String?) ?? 'Request failed (${res.statusCode}).',
        status: res.statusCode,
        code: (data['code'] as String?) ?? '',
        data: data,
      );
      if (e.isUnauthorized && token != null) onUnauthorized?.call();
      throw e;
    }
    return data;
  }
}
