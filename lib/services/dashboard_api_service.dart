import 'api/api_client.dart';

/// `rr_enterprise.mobile_api.dashboard.get_summary`, used by the Admin
/// dashboard and Business Reports (Screen, API & ERP Mapping document).
///
/// The endpoint exists on the server, but it is not in the Postman
/// collection and its response fields are not documented, so the data is
/// returned as-is for the screen to read once the shape is confirmed.
class DashboardApiService {
  DashboardApiService([ApiClient? client])
      : _client = client ?? ApiClient.instance;

  static DashboardApiService instance = DashboardApiService();

  final ApiClient _client;

  /// [period] e.g. `this_month`.
  Future<Map<String, dynamic>> fetchSummary({String period = 'this_month'}) async {
    final response = await _client.get(
      ApiClient.mobile('dashboard.get_summary'),
      query: {'period': period},
    );
    return response.dataMap;
  }
}
