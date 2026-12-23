/// Canonical definition of a user-selectable mood or activity profile used for
/// intelligent music matching (Phase 7.4).
class MoodActivityProfile {
  const MoodActivityProfile({
    required this.id,
    required this.type,
    required this.label,
    required this.description,
    required this.collectionTitle,
    required this.suggestedGenres,
    required this.minBpm,
    required this.maxBpm,
    required this.keywords,
  });

  final String id;
  final String type; // 'mood' | 'activity'
  final String label;
  final String description;
  final String collectionTitle;
  final List<String> suggestedGenres;
  final int minBpm;
  final int maxBpm;
  final List<String> keywords;

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id,
      'type': type,
      'label': label,
      'description': description,
      'collectionTitle': collectionTitle,
      'suggestedGenres': suggestedGenres,
      'minBpm': minBpm,
      'maxBpm': maxBpm,
    };
  }
}

/// Registry of the 8 canonical moods and 8 canonical activities for Phase 7.4
/// AI Mood-Based and Activity-Based Music Discovery.
abstract final class MoodActivityProfiles {
  static const List<MoodActivityProfile> moods = <MoodActivityProfile>[
    MoodActivityProfile(
      id: 'happy',
      type: 'mood',
      label: 'Happy',
      description: 'Bright, uplifting melodies to elevate your spirits.',
      collectionTitle: 'Feel-Good Uplift',
      suggestedGenres: <String>['Pop', 'Indie', 'Funk', 'Electronic'],
      minBpm: 108,
      maxBpm: 138,
      keywords: <String>[
        'happy',
        'joy',
        'joyful',
        'cheerful',
        'uplifting',
        'bright',
        'good mood',
      ],
    ),
    MoodActivityProfile(
      id: 'sad',
      type: 'mood',
      label: 'Sad',
      description: 'Reflective, emotional tracks for quiet introspection.',
      collectionTitle: 'Quiet Reflections',
      suggestedGenres: <String>['Acoustic', 'Indie', 'Ballad', 'Sufi'],
      minBpm: 60,
      maxBpm: 96,
      keywords: <String>[
        'sad',
        'heartbreak',
        'melancholy',
        'lonely',
        'down',
        'blue',
        'emotional',
      ],
    ),
    MoodActivityProfile(
      id: 'relaxed',
      type: 'mood',
      label: 'Relaxed',
      description: 'Warm, unhurried grooves to help you unwind.',
      collectionTitle: 'Easy Unwind',
      suggestedGenres: <String>['Chill', 'Lo-Fi', 'Ambient', 'Acoustic'],
      minBpm: 65,
      maxBpm: 102,
      keywords: <String>[
        'relaxed',
        'relax',
        'unwind',
        'chill',
        'laid back',
        'easygoing',
      ],
    ),
    MoodActivityProfile(
      id: 'energetic',
      type: 'mood',
      label: 'Energetic',
      description: 'High-tempo, driving rhythms built for momentum.',
      collectionTitle: 'High-Voltage Momentum',
      suggestedGenres: <String>['Electronic', 'Techno', 'Dance', 'Rock'],
      minBpm: 120,
      maxBpm: 160,
      keywords: <String>[
        'energetic',
        'energy',
        'hype',
        'pumped',
        'upbeat',
        'fast',
        'power',
      ],
    ),
    MoodActivityProfile(
      id: 'romantic',
      type: 'mood',
      label: 'Romantic',
      description: 'Intimate, soulful tracks with warm melodic texture.',
      collectionTitle: 'Midnight Romance',
      suggestedGenres: <String>['Acoustic', 'Soul', 'R&B', 'Sufi'],
      minBpm: 68,
      maxBpm: 105,
      keywords: <String>[
        'romantic',
        'romance',
        'love',
        'date night',
        'intimate',
        'soulful',
      ],
    ),
    MoodActivityProfile(
      id: 'focused',
      type: 'mood',
      label: 'Focused',
      description:
          'Minimal, steady textures engineered for deep concentration.',
      collectionTitle: 'Deep Concentration Flow',
      suggestedGenres: <String>['Ambient', 'Lo-Fi', 'Instrumental', 'Modular'],
      minBpm: 75,
      maxBpm: 122,
      keywords: <String>[
        'focused',
        'focus',
        'concentration',
        'concentrate',
        'deep work',
        'flow state',
      ],
    ),
    MoodActivityProfile(
      id: 'motivated',
      type: 'mood',
      label: 'Motivated',
      description: 'Confident, forward-moving anthems to keep you pushing.',
      collectionTitle: 'Peak Drive & Ambition',
      suggestedGenres: <String>['Hip-Hop', 'Electronic', 'Rock', 'Pop'],
      minBpm: 115,
      maxBpm: 152,
      keywords: <String>[
        'motivated',
        'motivation',
        'inspire',
        'inspired',
        'ambitious',
        'grind',
      ],
    ),
    MoodActivityProfile(
      id: 'calm',
      type: 'mood',
      label: 'Calm',
      description: 'Gentle, grounding soundscapes to ease stress and tension.',
      collectionTitle: 'Stillness & Relief',
      suggestedGenres: <String>['Ambient', 'Classical', 'Acoustic', 'Chill'],
      minBpm: 55,
      maxBpm: 92,
      keywords: <String>[
        'calm',
        'stressed',
        'stress',
        'anxious',
        'overwhelmed',
        'peaceful',
        'soothing',
        'serene',
      ],
    ),
  ];

  static const List<MoodActivityProfile> activities = <MoodActivityProfile>[
    MoodActivityProfile(
      id: 'studying',
      type: 'activity',
      label: 'Studying',
      description: 'Distraction-free instrumentals and warm lo-fi loops.',
      collectionTitle: 'Study Session Focus',
      suggestedGenres: <String>[
        'Lo-Fi',
        'Ambient',
        'Classical',
        'Instrumental',
      ],
      minBpm: 70,
      maxBpm: 108,
      keywords: <String>[
        'studying',
        'study',
        'exam',
        'reading',
        'homework',
        'revision',
      ],
    ),
    MoodActivityProfile(
      id: 'working',
      type: 'activity',
      label: 'Working',
      description: 'Steady rhythmic flow to sustain productive work blocks.',
      collectionTitle: 'Productive Workday',
      suggestedGenres: <String>['Ambient', 'Lo-Fi', 'Electronic', 'Modular'],
      minBpm: 85,
      maxBpm: 120,
      keywords: <String>[
        'working',
        'work',
        'coding',
        'office',
        'desk',
        'deep concentration',
      ],
    ),
    MoodActivityProfile(
      id: 'gym',
      type: 'activity',
      label: 'Gym & Workouts',
      description: 'Punchy, high-energy tracks to power through every set.',
      collectionTitle: 'Workout Power Mix',
      suggestedGenres: <String>['Electronic', 'Techno', 'Hip-Hop', 'Rock'],
      minBpm: 122,
      maxBpm: 165,
      keywords: <String>[
        'gym',
        'workout',
        'workouts',
        'training',
        'cardio',
        'running',
        'exercise',
      ],
    ),
    MoodActivityProfile(
      id: 'driving',
      type: 'activity',
      label: 'Driving',
      description: 'Cruising rhythms and panoramic melodies for the open road.',
      collectionTitle: 'Open Road Cruise',
      suggestedGenres: <String>['Indie', 'Rock', 'Electronic', 'Pop'],
      minBpm: 100,
      maxBpm: 136,
      keywords: <String>[
        'driving',
        'drive',
        'road trip',
        'highway',
        'commute',
        'car',
      ],
    ),
    MoodActivityProfile(
      id: 'walking',
      type: 'activity',
      label: 'Walking',
      description: 'Breezy mid-tempo tracks matched to a comfortable stride.',
      collectionTitle: 'City Stride',
      suggestedGenres: <String>['Indie', 'Pop', 'Chill', 'Acoustic'],
      minBpm: 92,
      maxBpm: 122,
      keywords: <String>[
        'walking',
        'walk',
        'stroll',
        'evening walk',
        'morning walk',
      ],
    ),
    MoodActivityProfile(
      id: 'sleeping',
      type: 'activity',
      label: 'Sleeping',
      description: 'Ultra-gentle ambient textures designed for restful sleep.',
      collectionTitle: 'Deep Sleep Drift',
      suggestedGenres: <String>['Ambient', 'Classical', 'Acoustic', 'Chill'],
      minBpm: 50,
      maxBpm: 80,
      keywords: <String>[
        'sleeping',
        'sleep',
        'bedtime',
        'insomnia',
        'nighttime rest',
      ],
    ),
    MoodActivityProfile(
      id: 'relaxing',
      type: 'activity',
      label: 'Relaxing',
      description: 'Soft acoustic and chill vibes for downtime at home.',
      collectionTitle: 'Afternoon Lounge',
      suggestedGenres: <String>['Chill', 'Lo-Fi', 'Acoustic', 'Jazz'],
      minBpm: 62,
      maxBpm: 98,
      keywords: <String>[
        'relaxing',
        'lounge',
        'rest',
        'resting',
        'coffee',
        'decompress',
      ],
    ),
    MoodActivityProfile(
      id: 'traveling',
      type: 'activity',
      label: 'Traveling',
      description:
          'Atmospheric journeys and uplifting discoveries for transit.',
      collectionTitle: 'Transit & Horizons',
      suggestedGenres: <String>['Indie', 'Electronic', 'Acoustic', 'Ambient'],
      minBpm: 88,
      maxBpm: 126,
      keywords: <String>[
        'traveling',
        'travelling',
        'travel',
        'flight',
        'train',
        'journey',
      ],
    ),
  ];

  static MoodActivityProfile? findMood(String? rawId) {
    if (rawId == null || rawId.trim().isEmpty) return null;
    final normalized = rawId.trim().toLowerCase();
    for (final profile in moods) {
      if (profile.id == normalized ||
          profile.label.toLowerCase() == normalized) {
        return profile;
      }
    }
    return null;
  }

  static MoodActivityProfile? findActivity(String? rawId) {
    if (rawId == null || rawId.trim().isEmpty) return null;
    final normalized = rawId.trim().toLowerCase();
    for (final profile in activities) {
      if (profile.id == normalized ||
          profile.label.toLowerCase() == normalized) {
        return profile;
      }
    }
    if (normalized == 'workout' || normalized == 'workouts') {
      return findActivity('gym');
    }
    return null;
  }

  /// Detects explicit mood and/or activity cues from a natural-language prompt
  /// (e.g., "I feel stressed today", "deep concentration", "workout").
  static ({MoodActivityProfile? mood, MoodActivityProfile? activity})
  detectFromPrompt(String prompt) {
    final lower = prompt.toLowerCase();
    MoodActivityProfile? matchedMood;
    MoodActivityProfile? matchedActivity;

    for (final mood in moods) {
      if (mood.keywords.any(lower.contains)) {
        matchedMood = mood;
        break;
      }
    }
    for (final activity in activities) {
      if (activity.keywords.any(lower.contains)) {
        matchedActivity = activity;
        break;
      }
    }
    return (mood: matchedMood, activity: matchedActivity);
  }
}
