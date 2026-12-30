import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// A stored sign-in: the Frappe session id and the user it belongs to.
/// The password is never stored.
class StoredSession {
  const StoredSession({required this.sid, required this.user});

  final String sid;
  final Map<String, dynamic> user;
}

abstract class SessionStore {
  Future<StoredSession?> read();
  Future<void> write(StoredSession session);
  Future<void> clear();
}

/// Keeps the session in the platform keystore (Android Keystore, iOS
/// Keychain, Windows Credential Manager).
class SecureSessionStore implements SessionStore {
  SecureSessionStore([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  static const _sidKey = 'rr_session_sid';
  static const _userKey = 'rr_session_user';

  final FlutterSecureStorage _storage;

  @override
  Future<StoredSession?> read() async {
    try {
      final sid = await _storage.read(key: _sidKey);
      if (sid == null || sid.isEmpty) return null;

      final rawUser = await _storage.read(key: _userKey);
      final user = rawUser == null ? null : jsonDecode(rawUser);
      return StoredSession(
        sid: sid,
        user: user is Map<String, dynamic> ? user : const {},
      );
    } catch (_) {
      // Unreadable keystore entry (e.g. after a backup restore): start over.
      await clear();
      return null;
    }
  }

  @override
  Future<void> write(StoredSession session) async {
    await _storage.write(key: _sidKey, value: session.sid);
    await _storage.write(key: _userKey, value: jsonEncode(session.user));
  }

  @override
  Future<void> clear() async {
    try {
      await _storage.delete(key: _sidKey);
      await _storage.delete(key: _userKey);
    } catch (_) {
      // Nothing left to clear.
    }
  }
}

/// In-memory store for tests.
class MemorySessionStore implements SessionStore {
  StoredSession? session;

  @override
  Future<StoredSession?> read() async => session;

  @override
  Future<void> write(StoredSession value) async => session = value;

  @override
  Future<void> clear() async => session = null;
}
