/// Backend configuration for the Frappe ERP server.
///
/// Values can be overridden at build time without editing source, e.g.
///   flutter run --dart-define=API_BASE_URL=http://rr.local:8000 \
///               --dart-define=FRAPPE_SITE_NAME=rr.local
class ApiConfig {
  ApiConfig._();

  /// Frappe server, e.g. https://erp.example.com or http://rr.local:8000
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://rrenterprises.frappe.cloud',
  );

  /// Sent as X-Frappe-Site-Name when set. Needed only when [baseUrl] is an
  /// IP address or localhost; a Frappe Cloud domain resolves the site itself.
  static const String siteName = String.fromEnvironment('FRAPPE_SITE_NAME');

  /// Development only: a Frappe API key and secret as `key:secret`, sent as
  /// `Authorization: token key:secret` instead of the login session.
  /// Supply it from the git-ignored config/dev.json:
  ///   flutter run --dart-define-from-file=config/dev.json
  /// Never set it for a release build: anyone with the APK can read it.
  static const String apiToken = String.fromEnvironment('API_TOKEN');

  static bool get usesApiToken => apiToken.isNotEmpty;

  /// Development only, with [apiToken]: which dashboard to open
  /// (`admin`, `entrepreneur` or `logistics`). Empty uses the token user's
  /// Frappe roles.
  static const String devRole = String.fromEnvironment('DEV_ROLE');

  /// Development only, with [apiToken]: the Entrepreneur record (e.g.
  /// `ENT-2026-00002`) the entrepreneur screens act as. Empty picks the
  /// signed-in user's Entrepreneur, else the first one with a customer.
  static const String devEntrepreneur = String.fromEnvironment('DEV_ENTREPRENEUR');

  /// Prefix of every endpoint in the rr_enterprise.mobile_api app.
  static const String mobileApi = 'rr_enterprise.mobile_api';

  static const Duration requestTimeout = Duration(seconds: 30);

  /// documents.get_list accepts at most 100 rows per page.
  static const int defaultPageLength = 20;
  static const int maxPageLength = 100;
}
