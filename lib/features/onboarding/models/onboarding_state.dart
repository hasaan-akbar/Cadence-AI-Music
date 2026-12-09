import '../../../shared/enums/music_language.dart';

/// Collected user preferences from the Cadence AI onboarding experience.
class OnboardingPreferences {
  const OnboardingPreferences({
    this.favoriteGenres = const <String>[],
    this.preferredLanguage = MusicLanguage.english,
    this.onboardingCompleted = true,
  });

  final List<String> favoriteGenres;
  final MusicLanguage preferredLanguage;
  final bool onboardingCompleted;

  Map<String, dynamic> toPayload() => <String, dynamic>{
    'favoriteGenres': favoriteGenres,
    'preferredLanguage': preferredLanguage.code,
    'onboardingCompleted': onboardingCompleted,
  };
}

/// Immutable UI state for [OnboardingScreen].
class OnboardingState {
  const OnboardingState({
    this.currentPage = 0,
    this.selectedGenres = const <String>{},
    this.preferredLanguage = MusicLanguage.english,
    this.isSubmitting = false,
    this.isCompleted = false,
    this.errorMessage,
  });

  final int currentPage;
  final Set<String> selectedGenres;
  final MusicLanguage preferredLanguage;
  final bool isSubmitting;
  final bool isCompleted;
  final String? errorMessage;

  OnboardingState copyWith({
    int? currentPage,
    Set<String>? selectedGenres,
    MusicLanguage? preferredLanguage,
    bool? isSubmitting,
    bool? isCompleted,
    String? errorMessage,
    bool clearError = false,
  }) {
    return OnboardingState(
      currentPage: currentPage ?? this.currentPage,
      selectedGenres: selectedGenres ?? this.selectedGenres,
      preferredLanguage: preferredLanguage ?? this.preferredLanguage,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      isCompleted: isCompleted ?? this.isCompleted,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}
