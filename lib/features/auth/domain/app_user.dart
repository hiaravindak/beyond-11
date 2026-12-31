import 'user_role.dart';

/// Authenticated BEYOND 11 user session model.
class AppUser {
  const AppUser({
    required this.uid,
    required this.email,
    required this.displayName,
    required this.role,
    this.phoneNumber,
    this.jerseyNumber,
    this.isActive = true,
    this.isAccountStatusVerified = true,
    this.photoUrl,
    this.mustChangePassword = false,
  });

  final String uid;
  final String email;
  final String displayName;
  final UserRole role;
  final String? phoneNumber;
  final int? jerseyNumber;
  final bool isActive;
  final bool isAccountStatusVerified;
  final String? photoUrl;
  final bool mustChangePassword;

  AppUser copyWith({
    String? uid,
    String? email,
    String? displayName,
    UserRole? role,
    String? phoneNumber,
    int? jerseyNumber,
    bool? isActive,
    bool? isAccountStatusVerified,
    String? photoUrl,
    bool? mustChangePassword,
  }) {
    return AppUser(
      uid: uid ?? this.uid,
      email: email ?? this.email,
      displayName: displayName ?? this.displayName,
      role: role ?? this.role,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      jerseyNumber: jerseyNumber ?? this.jerseyNumber,
      isActive: isActive ?? this.isActive,
      isAccountStatusVerified:
          isAccountStatusVerified ?? this.isAccountStatusVerified,
      photoUrl: photoUrl ?? this.photoUrl,
      mustChangePassword: mustChangePassword ?? this.mustChangePassword,
    );
  }
}
