enum UserRole {
  admin,
  entrepreneur,
  logistics,
}

/// Frappe roles that open each dashboard, checked in this order.
///
/// From "Role routing (proposed)" in the Screen, API & ERP Mapping document.
/// The document lists "Which role is Admin?" as an open question; change the
/// lists here once that is settled.
const Map<UserRole, List<String>> frappeRolesForAppRole = {
  UserRole.admin: ['System Manager', 'Sales Manager'],
  UserRole.entrepreneur: ['Entrepreneur'],
  UserRole.logistics: ['Stock User', 'Stock Manager'],
};

/// The signed-in Frappe user, as returned by `auth.login`.
class AppUser {
  const AppUser({
    required this.user,
    required this.fullName,
    required this.roles,
    this.modules = const [],
    this.doctypes = const [],
    this.forcedRole,
  });

  /// Development only: dashboard chosen with DEV_ROLE in token mode.
  final UserRole? forcedRole;

  /// Frappe user id (usually the email address).
  final String user;
  final String fullName;
  final List<String> roles;
  final List<dynamic> modules;
  final List<dynamic> doctypes;

  /// The app dashboard this user's Frappe roles open, or null if none match.
  UserRole? get appRole {
    if (forcedRole != null) return forcedRole;
    for (final entry in frappeRolesForAppRole.entries) {
      if (entry.value.any(roles.contains)) return entry.key;
    }
    return null;
  }

  String get displayName => fullName.isNotEmpty ? fullName : user;

  /// Permissions for [doctype] from the login response, e.g. `{read: true}`.
  Map<String, dynamic> permissionsFor(String doctype) {
    for (final entry in doctypes) {
      if (entry is Map && entry['doctype'] == doctype) {
        final perms = entry['permissions'];
        if (perms is Map<String, dynamic>) return perms;
      }
    }
    return const {};
  }

  bool can(String doctype, String permission) =>
      permissionsFor(doctype)[permission] == true;

  AppUser copyWith({List<dynamic>? doctypes, UserRole? forcedRole}) => AppUser(
        user: user,
        fullName: fullName,
        roles: roles,
        modules: modules,
        doctypes: doctypes ?? this.doctypes,
        forcedRole: forcedRole ?? this.forcedRole,
      );

  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      user: json['user']?.toString() ?? '',
      fullName: json['full_name']?.toString() ?? '',
      roles: (json['roles'] as List?)?.map((r) => r.toString()).toList() ??
          const [],
      modules: json['modules'] as List? ?? const [],
      doctypes: json['doctypes'] as List? ?? const [],
    );
  }

  Map<String, dynamic> toJson() => {
        'user': user,
        'full_name': fullName,
        'roles': roles,
        'modules': modules,
        'doctypes': doctypes,
      };
}
