import 'package:flutter/foundation.dart';

import '../core/constants/api_config.dart';

import '../models/app_user.dart';
import 'api/api_client.dart';
import 'api/api_exception.dart';
import 'session_store.dart';

/// Frappe sign-in for the app, using the `rr_enterprise.mobile_api.auth`
/// endpoints. Notifies listeners whenever the signed-in user changes, so the
/// router can redirect.
class AuthService extends ChangeNotifier {
  AuthService({ApiClient? client, SessionStore? store})
      : _client = client ?? ApiClient.instance,
        _store = store ?? SecureSessionStore() {
    _client.onSessionExpired = _handleSessionExpired;
  }

  static AuthService instance = AuthService();

  static const _loginMethod = 'auth.login';
  static const _loggedUserMethod = 'auth.get_logged_user';
  static const _logoutMethod = 'auth.logout';

  final ApiClient _client;
  final SessionStore _store;

  AppUser? _currentUser;

  AppUser? get currentUser => _currentUser;
  bool get isSignedIn => _currentUser != null && _client.hasSession;
  UserRole? get role => _currentUser?.appRole;

  /// Signs in with a username or email and password.
  ///
  /// Throws [ApiException] with the server's message on failure (401 wrong
  /// credentials, 422 missing fields, 429 too many attempts), or when the
  /// account has none of the roles that open a dashboard.
  Future<AppUser> login({
    required String username,
    required String password,
  }) async {
    final response = await _client.post(
      ApiClient.mobile(_loginMethod),
      body: {'usr': username.trim(), 'pwd': password},
      authenticated: false,
    );

    final data = response.dataMap;
    final auth = data['auth'];
    final sid = auth is Map ? auth['sid']?.toString() : null;
    if (sid == null || sid.isEmpty) {
      throw const ApiException('Sign-in response did not include a session.');
    }

    final user = AppUser.fromJson(data);
    if (user.appRole == null) {
      // Signed in on the server but no dashboard fits: end that session.
      _client.setSession(sid);
      await _serverLogout();
      _client.clearSession();
      throw const ApiException(
        'Your account does not have access to the RR Enterprises app. '
        'Please contact the administrator.',
        statusCode: 403,
      );
    }

    _client.setSession(sid);
    await _store.write(StoredSession(sid: sid, user: user.toJson()));
    _setUser(user);
    return user;
  }

  /// Restores a stored session at app start and checks it with
  /// `auth.get_logged_user`. Returns the user, or null when the user must
  /// sign in again. A network failure keeps the stored session so the app
  /// can still open offline-tolerant screens; it is checked again on the
  /// next API call.
  Future<AppUser?> restoreSession() async {
    if (_client.usesApiToken) return _signInWithApiToken();

    final stored = await _store.read();
    if (stored == null) return null;

    _client.setSession(stored.sid);
    final storedUser = AppUser.fromJson(stored.user);

    try {
      final response = await _client.get(ApiClient.mobile(_loggedUserMethod));
      final data = response.dataMap;

      // Prefer the server's current roles when the response carries them.
      var user = storedUser;
      if (data['roles'] is List) {
        user = AppUser.fromJson({...storedUser.toJson(), ...data});
        await _store.write(StoredSession(sid: stored.sid, user: user.toJson()));
      }

      if (user.appRole == null) {
        await _clearLocal(notify: false);
        return null;
      }

      _setUser(user);
      return user;
    } on SessionExpiredException {
      await _clearLocal(notify: false);
      return null;
    } on ApiException catch (e) {
      if (e.isNetwork && storedUser.appRole != null) {
        _setUser(storedUser);
        return storedUser;
      }
      await _clearLocal(notify: false);
      return null;
    }
  }

  /// Development token mode: the token's user, with permissions from
  /// metadata.get_doctypes. DEV_ROLE picks the dashboard when set.
  Future<AppUser?> _signInWithApiToken() async {
    try {
      final response = await _client.get(ApiClient.mobile(_loggedUserMethod));
      var user = AppUser.fromJson(response.dataMap);
      try {
        final meta = await _client.get(ApiClient.mobile('metadata.get_doctypes'));
        final doctypes = meta.dataMap['doctypes'];
        if (doctypes is List) user = user.copyWith(doctypes: doctypes);
      } on ApiException {
        // Permissions stay empty; screens fall back to the server's checks.
      }
      final forced = _devRole();
      if (forced != null) user = user.copyWith(forcedRole: forced);
      if (user.appRole == null) return null;
      _setUser(user);
      return user;
    } on ApiException catch (e) {
      debugPrint('API token sign-in failed: $e');
      return null;
    }
  }

  static UserRole? _devRole() {
    for (final role in UserRole.values) {
      if (role.name == ApiConfig.devRole.trim().toLowerCase()) return role;
    }
    return null;
  }

  /// Refreshes the user from `auth.get_logged_user` (e.g. for profile pages).
  Future<Map<String, dynamic>> fetchLoggedUser() async {
    final response = await _client.get(ApiClient.mobile(_loggedUserMethod));
    return response.dataMap;
  }

  /// Ends the session on the server, then clears it locally. Local data is
  /// cleared even if the server call fails.
  Future<void> logout() async {
    await _serverLogout();
    await _clearLocal();
  }

  static String routeForRole(UserRole role) {
    switch (role) {
      case UserRole.admin:
        return '/admin';
      case UserRole.entrepreneur:
        return '/entrepreneur';
      case UserRole.logistics:
        return '/logistics';
    }
  }

  Future<void> _serverLogout() async {
    if (!_client.hasSession) return;
    try {
      await _client.post(ApiClient.mobile(_logoutMethod));
    } on ApiException {
      // Already ended on the server, or offline: local sign-out still wins.
    }
  }

  void _handleSessionExpired() {
    if (_currentUser == null) return;
    _clearLocal();
  }

  Future<void> _clearLocal({bool notify = true}) async {
    _client.clearSession();
    await _store.clear();
    _currentUser = null;
    if (notify) notifyListeners();
  }

  void _setUser(AppUser user) {
    _currentUser = user;
    notifyListeners();
  }
}
