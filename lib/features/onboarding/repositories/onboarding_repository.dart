import '../models/onboarding_state.dart';
import '../services/onboarding_service.dart';

/// Coordinates onboarding preference persistence for authenticated and guest flows.
class OnboardingRepository {
  OnboardingRepository({OnboardingService? service})
    : _service = service ?? OnboardingService();

  final OnboardingService _service;
  bool _hasCompletedLocally = false;

  bool get hasCompletedLocally => _hasCompletedLocally;

  /// Persists onboarding preferences to the Dart backend when [accessToken] is
  /// present; skips remote persistence for unauthenticated/guest visitors.
  Future<void> persistOnboarding({
    required OnboardingPreferences preferences,
    String? accessToken,
  }) async {
    final token = accessToken?.trim();
    if (token != null && token.isNotEmpty) {
      await _service.saveUserPreferences(
        accessToken: token,
        preferences: preferences,
      );
    }
    _hasCompletedLocally = true;
  }
}
