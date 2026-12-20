/// Distinguishes where a playable audio track originates.
enum AudioSourceType {
  online('online', 'Online'),
  local('local', 'Local'),
  jamendo('jamendo', 'Jamendo');

  const AudioSourceType(this.code, this.label);

  final String code;
  final String label;

  static AudioSourceType fromCode(String? raw) {
    final normalized = raw?.trim().toLowerCase();
    if (normalized == 'local') {
      return AudioSourceType.local;
    }
    if (normalized == 'jamendo') {
      return AudioSourceType.jamendo;
    }
    return AudioSourceType.online;
  }
}

/// Alias matching the MusicSource domain terminology (`local` / `jamendo` / `online`).
typedef MusicSource = AudioSourceType;
