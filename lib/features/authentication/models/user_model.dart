import '../../../shared/enums/user_role.dart';
import '../../../shared/models/app_user.dart';

/// Authentication user model extending the shared [AppUser] representation.
class UserModel extends AppUser {
  const UserModel({
    required super.id,
    required super.email,
    required super.displayName,
    super.avatarUrl,
    super.role = UserRole.listener,
    this.isEmailVerified = false,
    this.createdAt,
  });

  final bool isEmailVerified;
  final DateTime? createdAt;

  factory UserModel.fromMap(Map<String, dynamic> map) {
    return UserModel(
      id: map['id'] as String? ?? '',
      email: map['email'] as String? ?? '',
      displayName: map['displayName'] as String? ?? '',
      avatarUrl: map['avatarUrl'] as String?,
      role: UserRole.fromString(map['role'] as String?),
      isEmailVerified: map['isEmailVerified'] as bool? ?? false,
      createdAt: map['createdAt'] is String
          ? DateTime.tryParse(map['createdAt'] as String)
          : null,
    );
  }

  @override
  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      ...super.toMap(),
      'isEmailVerified': isEmailVerified,
      'createdAt': createdAt?.toIso8601String(),
    };
  }
}
