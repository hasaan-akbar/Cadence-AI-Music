import 'package:flutter/foundation.dart';

import '../../../core/errors/error_handler.dart';
import '../../../core/network/network_exceptions.dart';
import '../../../core/routing/route_names.dart';
import '../../../shared/enums/music_language.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../settings/models/settings_model.dart';
import '../../settings/providers/settings_provider.dart';
import '../models/onboarding_state.dart';
import '../repositories/onboarding_repository.dart';

/// Manages multi-step onboarding progress, preference selection, and completion
/// routing for first-time and returning users.
class OnboardingProvider extends ChangeNotifier {
  OnboardingProvider({
    OnboardingRepository? repository,
    this.authProvider,
    this.settingsProvider,
  }) : _repository = repository ?? OnboardingRepository();

  static const int totalPages = 3;

  final OnboardingRepository _repository;
  final AuthProvider? authProvider;
  final SettingsProvider? settingsProvider;

  OnboardingState _state = const OnboardingState();

  OnboardingState get state => _state;
  int get currentPage => _state.currentPage;
  bool get isFirstPage => _state.currentPage == 0;
  bool get isLastPage => _state.currentPage == totalPages - 1;
  double get progress => (_state.currentPage + 1) / totalPages;
  bool get isAuthenticated => authProvider?.isAuthenticated ?? false;

  void setPage(int index) {
    final clamped = index.clamp(0, totalPages - 1);
    if (clamped == _state.currentPage) return;
    _state = _state.copyWith(currentPage: clamped, clearError: true);
    notifyListeners();
  }

  void toggleGenre(String genre) {
    final next = Set<String>.from(_state.selectedGenres);
    if (!next.add(genre)) {
      next.remove(genre);
    }
    _state = _state.copyWith(selectedGenres: next, clearError: true);
    notifyListeners();
  }

  void setPreferredLanguage(MusicLanguage language) {
    if (language == _state.preferredLanguage) return;
    _state = _state.copyWith(preferredLanguage: language, clearError: true);
    notifyListeners();
  }

  void clearError() {
    if (_state.errorMessage == null) return;
    _state = _state.copyWith(clearError: true);
    notifyListeners();
  }

  /// Persists selected preferences (locally to [SettingsProvider] and remotely
  /// via `PATCH /api/v1/users/me/preferences` when authenticated with a token),
  /// returning the destination route on success or `null` on failure.
  Future<String?> completeOnboarding() async {
    return _finish(skipped: false);
  }

  /// Skips remaining onboarding steps, recording completion for authenticated
  /// users so returning sessions go straight to Home, and returns the next route.
  Future<String?> skipOnboarding() async {
    return _finish(skipped: true);
  }

  Future<String?> _finish({required bool skipped}) async {
    if (_state.isSubmitting) return null;
    _state = _state.copyWith(isSubmitting: true, clearError: true);
    notifyListeners();

    final preferences = OnboardingPreferences(
      favoriteGenres: _state.selectedGenres.toList(growable: false),
      preferredLanguage: _state.preferredLanguage,
      onboardingCompleted: true,
    );

    try {
      // Sync language preference with existing SettingsProvider data structure.
      final settings = settingsProvider;
      if (settings != null) {
        final current = settings.settings;
        await settings.update(
          SettingsModel(
            darkMode: current.darkMode,
            preferredLanguage: preferences.preferredLanguage,
            privateSession: current.privateSession,
            pushNotificationsEnabled: current.pushNotificationsEnabled,
          ),
        );
      }

      final accessToken = isAuthenticated
          ? await authProvider?.getAccessToken()
          : null;

      await _repository.persistOnboarding(
        preferences: preferences,
        accessToken: accessToken,
      );

      if (isAuthenticated) {
        authProvider?.markOnboardingCompleted();
      }

      _state = _state.copyWith(isSubmitting: false, isCompleted: true);
      notifyListeners();

      if (isAuthenticated) {
        return RouteNames.home;
      }
      return skipped ? RouteNames.signIn : RouteNames.createAccount;
    } on UnauthorizedNetworkException {
      _state = _state.copyWith(
        isSubmitting: false,
        errorMessage: 'Your session expired. Please sign in again.',
      );
      notifyListeners();
      return RouteNames.signIn;
    } catch (e) {
      final failure = ErrorHandler.handle(e);
      _state = _state.copyWith(
        isSubmitting: false,
        errorMessage: failure.message,
      );
      notifyListeners();
      return null;
    }
  }
}
