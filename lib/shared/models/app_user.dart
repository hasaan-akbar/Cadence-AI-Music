import '../enums/user_role.dart';

/// Shared lightweight representation of an authenticated Cadence AI user.
class AppUser {
  const AppUser({
    required this.id,
    required this.email,
    required this.displayName,
    this.avatarUrl,
    this.role = UserRole.listener,
  });

  final String id;
  final String email;
  final String displayName;
  final String? avatarUrl;
  final UserRole role;

  factory AppUser.fromMap(Map<String, dynamic> map) {
    return AppUser(
      id: map['id'] as String? ?? '',
      email: map['email'] as String? ?? '',
      displayName: map['displayName'] as String? ?? '',
      avatarUrl: map['avatarUrl'] as String?,
      role: UserRole.fromString(map['role'] as String?),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'email': email,
      'displayName': displayName,
      'avatarUrl': avatarUrl,
      'role': role.name,
    };
  }
}
