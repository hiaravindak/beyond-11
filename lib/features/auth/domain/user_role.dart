/// Authorized roles in BEYOND 11.
///
/// Only AK holds [UserRole.superAdmin] via Firebase Auth Custom Claims.
enum UserRole {
  superAdmin,
  player;

  bool get isSuperAdmin => this == UserRole.superAdmin;
  bool get isPlayer => this == UserRole.player;

  String get displayLabel => switch (this) {
        UserRole.superAdmin => 'Super Admin',
        UserRole.player => 'Team Player',
      };

  /// Parses role strictly from verified Firebase Auth custom claims.
  static UserRole fromClaim(Object? claim) {
    if (claim == 'super_admin') {
      return UserRole.superAdmin;
    }
    return UserRole.player;
  }
}
