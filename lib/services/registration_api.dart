import 'api/api_client.dart';

/// `rr_enterprise.entrepreneur_registration`, as described in the Screen, API
/// & ERP Mapping document. Not part of the Postman collection.
class RegistrationApi {
  RegistrationApi([ApiClient? client]) : _client = client ?? ApiClient.instance;

  static RegistrationApi instance = RegistrationApi();

  static const _module = 'rr_enterprise.entrepreneur_registration';

  final ApiClient _client;

  /// Guest self-registration. Required today: first_name, date_of_birth,
  /// mobile_no, city, email, password, accept_terms; services when
  /// `service_provider` is in entrepreneur_types. Returns the server message
  /// (the User stays disabled until an admin approves).
  Future<String> register(Map<String, dynamic> data) async {
    final response = await _client.post(
      '$_module.register',
      body: {'data': data},
      authenticated: false,
    );
    final result = response.data;
    if (result is String) return result;
    return response.message;
  }

  Future<void> approve(String entrepreneur) async {
    await _client.post(
      '$_module.approve',
      body: {'entrepreneur': entrepreneur},
    );
  }

  Future<void> reject(String entrepreneur, {String? reason}) async {
    await _client.post(
      '$_module.reject',
      body: {
        'entrepreneur': entrepreneur,
        if (reason != null && reason.isNotEmpty) 'reason': reason,
      },
    );
  }
}
