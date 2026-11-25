import '../models/user_model.dart';
import '../services/auth_service.dart';

/// Repository coordinating Firebase Auth and user profile persistence.
class AuthRepository {
  AuthRepository({AuthService? authService})
    : _authService = authService ?? AuthService();

  final AuthService _authService;

  UserModel? get currentUser {
    final user = _authService.currentUser;
    if (user == null) return null;
    return UserModel(
      id: user.uid,
      email: user.email ?? '',
      displayName: user.displayName ?? '',
      avatarUrl: user.photoURL,
      isEmailVerified: user.emailVerified,
    );
  }

  Future<UserModel?> signIn({
    required String email,
    required String password,
  }) async {
    await _authService.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
    return currentUser;
  }

  Future<UserModel?> register({
    required String email,
    required String password,
  }) async {
    await _authService.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    return currentUser;
  }

  Future<void> sendPasswordReset(String email) {
    return _authService.sendPasswordResetEmail(email);
  }

  Future<void> signOut() {
    return _authService.signOut();
  }
}
