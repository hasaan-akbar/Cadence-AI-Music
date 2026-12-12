/// Supported music catalog and lyric languages.
enum MusicLanguage {
  english('en', 'English'),
  urdu('ur', 'Urdu'),
  hindi('hi', 'Hindi'),
  punjabi('pa', 'Punjabi'),
  arabic('ar', 'Arabic'),
  spanish('es', 'Spanish'),
  korean('ko', 'Korean'),
  japanese('ja', 'Japanese'),
  instrumental('inst', 'Instrumental');

  const MusicLanguage(this.code, this.displayName);

  final String code;
  final String displayName;

  static MusicLanguage fromCode(String? code) {
    return MusicLanguage.values.firstWhere(
      (lang) => lang.code == code,
      orElse: () => MusicLanguage.english,
    );
  }
}
