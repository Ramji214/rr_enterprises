import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/constants/api_config.dart';
import 'api_exception.dart';

/// A decoded `{ success, message, data, errors? }` response.
class ApiResponse {
  const ApiResponse({
    required this.statusCode,
    required this.message,
    required this.data,
  });

  final int statusCode;
  final String message;
  final dynamic data;

  Map<String, dynamic> get dataMap =>
      data is Map<String, dynamic> ? data as Map<String, dynamic> : const {};

  List<dynamic> get dataList => data is List ? data as List : const [];
}

/// HTTP client for the Frappe backend.
///
/// Every request goes to `/api/method/<method>`. Authenticated requests carry
/// the session id as `Cookie: sid=<sid>`, as the Postman collection does.
/// A response only counts as successful when its `success` flag is true, not
/// merely when the HTTP status is 2xx.
class ApiClient {
  ApiClient({
    http.Client? httpClient,
    String? baseUrl,
    String? siteName,
    String? apiToken,
  })  : _http = httpClient ?? http.Client(),
        _baseUrl = _trimSlash(baseUrl ?? ApiConfig.baseUrl),
        _siteName = siteName ?? ApiConfig.siteName,
        _apiToken = apiToken ?? ApiConfig.apiToken;

  /// Shared instance used by the app's services.
  static ApiClient instance = ApiClient();

  final http.Client _http;
  final String _baseUrl;
  final String _siteName;
  final String _apiToken;

  /// True when requests authenticate with a development API token.
  bool get usesApiToken => _apiToken.isNotEmpty;

  String? _sessionId;

  /// Called when an authenticated request comes back 401, after the session
  /// id has been cleared. The auth service uses it to send the user to login.
  void Function()? onSessionExpired;

  String? get sessionId => _sessionId;
  bool get hasSession =>
      usesApiToken || (_sessionId != null && _sessionId!.isNotEmpty);

  void setSession(String? sid) => _sessionId = sid;
  void clearSession() => _sessionId = null;

  /// Full method path for an endpoint of the mobile API, e.g.
  /// `mobile('documents.get_list')`.
  static String mobile(String endpoint) => '${ApiConfig.mobileApi}.$endpoint';

  Future<ApiResponse> get(
    String method, {
    Map<String, dynamic>? query,
    bool authenticated = true,
  }) {
    final uri = _uri(method, query);
    return _send(
      () => _http.get(uri, headers: _headers(authenticated)),
      authenticated: authenticated,
    );
  }

  /// Uploads a file with Frappe's `upload_file` and returns its `file_url`.
  Future<String> uploadFile({
    required String filename,
    required List<int> bytes,
    String? doctype,
    String? docname,
    String? fieldname,
    bool isPrivate = true,
  }) async {
    final uri = Uri.parse('$_baseUrl/api/method/upload_file');
    final headers = _headers(true)..remove('Content-Type');
    final request = http.MultipartRequest('POST', uri)
      ..headers.addAll(headers)
      ..fields['is_private'] = isPrivate ? '1' : '0'
      ..files.add(http.MultipartFile.fromBytes('file', bytes, filename: filename));
    if (doctype != null) request.fields['doctype'] = doctype;
    if (docname != null) request.fields['docname'] = docname;
    if (fieldname != null) request.fields['fieldname'] = fieldname;

    final response = await _send(
      () async => http.Response.fromStream(await _http.send(request)),
      authenticated: true,
    );
    final data = response.data;
    final url = data is Map ? data['file_url']?.toString() : null;
    if (url == null || url.isEmpty) {
      throw const ApiException('The server did not return the uploaded file.');
    }
    return url;
  }

  Future<ApiResponse> post(
    String method, {
    Map<String, dynamic>? body,
    bool authenticated = true,
  }) {
    final uri = _uri(method, null);
    return _send(
      () => _http.post(
        uri,
        headers: _headers(authenticated),
        body: jsonEncode(body ?? const <String, dynamic>{}),
      ),
      authenticated: authenticated,
    );
  }

  void dispose() => _http.close();

  Uri _uri(String method, Map<String, dynamic>? query) {
    final params = <String, String>{};
    query?.forEach((key, value) {
      if (value == null) return;
      // filters and other structured values are sent as JSON strings
      params[key] = value is Map || value is List
          ? jsonEncode(value)
          : value.toString();
    });

    final uri = Uri.parse('$_baseUrl/api/method/$method');
    return params.isEmpty ? uri : uri.replace(queryParameters: params);
  }

  Map<String, String> _headers(bool authenticated) {
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    };

    if (_siteName.isNotEmpty) {
      headers['X-Frappe-Site-Name'] = _siteName;
    }

    if (authenticated && usesApiToken) {
      headers['Authorization'] = 'token $_apiToken';
    } else if (authenticated) {
      if (!hasSession) {
        throw const SessionExpiredException('Please sign in to continue.');
      }
      headers['Cookie'] = 'sid=$_sessionId';
    }

    return headers;
  }

  Future<ApiResponse> _send(
    Future<http.Response> Function() request, {
    required bool authenticated,
  }) async {
    final http.Response response;
    try {
      response = await request().timeout(ApiConfig.requestTimeout);
    } on TimeoutException {
      throw const ApiException(
        'The server took too long to respond. Please try again.',
      );
    } on http.ClientException {
      throw const ApiException(
        'Unable to reach the server. Check your internet connection.',
      );
    }

    return _parse(response, authenticated: authenticated);
  }

  ApiResponse _parse(http.Response response, {required bool authenticated}) {
    final status = response.statusCode;
    final ok = status >= 200 && status < 300;

    Map<String, dynamic>? body;
    if (response.body.isNotEmpty) {
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) body = decoded;
      } on FormatException {
        body = null;
      }
    }

    if (status == 401 && authenticated) {
      clearSession();
      onSessionExpired?.call();
      throw SessionExpiredException(
        _message(body) ?? 'Your session has expired. Please sign in again.',
      );
    }

    if (body == null) {
      throw ApiException(
        ok
            ? 'The server returned an unexpected response.'
            : 'Request failed (HTTP $status).',
        statusCode: status,
      );
    }

    // rr_enterprise.mobile_api envelope: { success, message, data, errors? }
    if (body.containsKey('success')) {
      if (ok && body['success'] == true) {
        return ApiResponse(
          statusCode: status,
          message: body['message']?.toString() ?? '',
          data: body['data'],
        );
      }
      throw ApiException(
        _message(body) ?? 'Request failed (HTTP $status).',
        statusCode: status,
        errors: _fieldErrors(body['errors']),
      );
    }

    // Plain Frappe method (e.g. frappe.core.*): { message: <result> } or
    // { exc_type, _server_messages } on failure.
    if (ok && !body.containsKey('exc_type') && !body.containsKey('exception')) {
      return ApiResponse(statusCode: status, message: '', data: body['message']);
    }

    throw ApiException(
      _message(body) ?? 'Request failed (HTTP $status).',
      statusCode: status,
    );
  }

  /// Readable message from either response format.
  static String? _message(Map<String, dynamic>? body) {
    if (body == null) return null;

    final serverMessages = body['_server_messages'];
    if (serverMessages is String && serverMessages.isNotEmpty) {
      try {
        final list = jsonDecode(serverMessages);
        if (list is List && list.isNotEmpty) {
          final first = list.first;
          final parsed = first is String ? jsonDecode(first) : first;
          final text = parsed is Map ? parsed['message'] : parsed;
          if (text != null) return _stripHtml(text.toString());
        }
      } on FormatException {
        // fall through to the other fields
      }
    }

    final message = body['message'];
    if (message is String && message.isNotEmpty) return _stripHtml(message);

    final exception = body['exception'];
    if (exception is String && exception.isNotEmpty) {
      // "frappe.exceptions.ValidationError: Reason" -> "Reason"
      final idx = exception.indexOf(': ');
      return idx >= 0 ? exception.substring(idx + 2) : exception;
    }
    return null;
  }

  static Map<String, String> _fieldErrors(dynamic errors) {
    if (errors is Map) {
      return errors.map((k, v) => MapEntry(
            k.toString(),
            v is List ? v.join(', ') : v.toString(),
          ));
    }
    return const {};
  }

  static String _stripHtml(String text) =>
      text.replaceAll(RegExp(r'<[^>]*>'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

  static String _trimSlash(String url) =>
      url.endsWith('/') ? url.substring(0, url.length - 1) : url;
}
