/// Access roles for Cadence AI accounts.
enum UserRole {
  listener,
  creator,
  premiumSubscriber;

  static UserRole fromString(String? value) {
    return UserRole.values.firstWhere(
      (role) => role.name == value,
      orElse: () => UserRole.listener,
    );
  }
}
