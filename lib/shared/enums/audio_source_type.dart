/// Distinguishes where a playable audio track originates.
enum AudioSourceType {
  online('online', 'Online'),
  local('local', 'Local'),
  jamendo('jamendo', 'Jamendo'),
  audius('audius', 'Audius');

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
    if (normalized == 'audius') {
      return AudioSourceType.audius;
    }
    return AudioSourceType.online;
  }
}

/// Alias matching the MusicSource domain terminology (`local` / `jamendo` / `audius` / `online`).
typedef MusicSource = AudioSourceType;
