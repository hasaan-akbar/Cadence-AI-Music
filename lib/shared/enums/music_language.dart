/// Supported music catalog and lyric languages (Phase 10 Stage 10.2).
enum MusicLanguage {
  english('en', 'English', nativeName: 'English', isRtl: false),
  urdu('ur', 'Urdu', nativeName: 'اردو', isRtl: true),
  romanUrdu('roman_ur', 'Roman Urdu', nativeName: 'Roman Urdu', isRtl: false),
  hindi('hi', 'Hindi', nativeName: 'हिन्दी', isRtl: false),
  punjabi('pa', 'Punjabi', nativeName: 'ਪੰਜਾਬੀ / پنجابی', isRtl: false),
  pashto('ps', 'Pashto', nativeName: 'پښتو', isRtl: true),
  arabic('ar', 'Arabic', nativeName: 'العربية', isRtl: true),
  spanish('es', 'Spanish', nativeName: 'Español', isRtl: false),
  french('fr', 'French', nativeName: 'Français', isRtl: false),
  german('de', 'German', nativeName: 'Deutsch', isRtl: false),
  turkish('tr', 'Turkish', nativeName: 'Türkçe', isRtl: false),
  portuguese('pt', 'Portuguese', nativeName: 'Português', isRtl: false),
  korean('ko', 'Korean', nativeName: '한국어', isRtl: false),
  japanese('ja', 'Japanese', nativeName: '日本語', isRtl: false),
  instrumental('inst', 'Instrumental', nativeName: 'Instrumental', isRtl: false);

  const MusicLanguage(
    this.code,
    this.displayName, {
    required this.nativeName,
    required this.isRtl,
  });

  final String code;
  final String displayName;
  final String nativeName;

  /// True for right-to-left scripts (Urdu, Pashto, Arabic).
  final bool isRtl;

  /// Resolves [code] or a common alias without silently falling back to English;
  /// returns `null` when unknown or empty.
  static MusicLanguage? tryFromCode(String? code) {
    final normalized = code?.trim().toLowerCase();
    if (normalized == null || normalized.isEmpty) return null;
    final alias = _aliases[normalized] ?? normalized;
    for (final lang in MusicLanguage.values) {
      if (lang.code == alias || lang.displayName.toLowerCase() == alias) {
        return lang;
      }
    }
    return null;
  }

  /// Backward-compatible resolver defaulting to [MusicLanguage.english] when
  /// [code] is null or unrecognized.
  static MusicLanguage fromCode(String? code) {
    return tryFromCode(code) ?? MusicLanguage.english;
  }

  static const Map<String, String> _aliases = <String, String>{
    'eng': 'en',
    'urd': 'ur',
    'roman-ur': 'roman_ur',
    'roman_urdu': 'roman_ur',
    'romanurdu': 'roman_ur',
    'hin': 'hi',
    'pan': 'pa',
    'pus': 'ps',
    'pbt': 'ps',
    'pakhto': 'ps',
    'ara': 'ar',
    'spa': 'es',
    'fra': 'fr',
    'fre': 'fr',
    'deu': 'de',
    'ger': 'de',
    'tur': 'tr',
    'por': 'pt',
  };
}
