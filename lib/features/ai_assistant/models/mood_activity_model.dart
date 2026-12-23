import 'package:flutter/material.dart';

import 'assistant_recommendation_model.dart';

/// User-selectable mood option for Phase 7.4 Mood-Based Music Discovery.
class MoodDiscoveryOption {
  const MoodDiscoveryOption({
    required this.id,
    required this.label,
    required this.icon,
    required this.accentColor,
  });

  final String id;
  final String label;
  final IconData icon;
  final Color accentColor;

  static const List<MoodDiscoveryOption> all = <MoodDiscoveryOption>[
    MoodDiscoveryOption(
      id: 'happy',
      label: 'Happy',
      icon: Icons.wb_sunny_rounded,
      accentColor: Color(0xFFFFD166),
    ),
    MoodDiscoveryOption(
      id: 'sad',
      label: 'Sad',
      icon: Icons.water_drop_outlined,
      accentColor: Color(0xFFADC6FF),
    ),
    MoodDiscoveryOption(
      id: 'relaxed',
      label: 'Relaxed',
      icon: Icons.weekend_rounded,
      accentColor: Color(0xFF4AE176),
    ),
    MoodDiscoveryOption(
      id: 'energetic',
      label: 'Energetic',
      icon: Icons.bolt_rounded,
      accentColor: Color(0xFFFF8C69),
    ),
    MoodDiscoveryOption(
      id: 'romantic',
      label: 'Romantic',
      icon: Icons.favorite_outline_rounded,
      accentColor: Color(0xFFF48FB1),
    ),
    MoodDiscoveryOption(
      id: 'focused',
      label: 'Focused',
      icon: Icons.center_focus_strong_rounded,
      accentColor: Color(0xFFD0BCFF),
    ),
    MoodDiscoveryOption(
      id: 'motivated',
      label: 'Motivated',
      icon: Icons.trending_up_rounded,
      accentColor: Color(0xFF6BFF8F),
    ),
    MoodDiscoveryOption(
      id: 'calm',
      label: 'Calm',
      icon: Icons.spa_outlined,
      accentColor: Color(0xFF80DEEA),
    ),
  ];
}

/// User-selectable activity option for Phase 7.4 Activity-Based Music Discovery.
class ActivityDiscoveryOption {
  const ActivityDiscoveryOption({
    required this.id,
    required this.label,
    required this.icon,
  });

  final String id;
  final String label;
  final IconData icon;

  static const List<ActivityDiscoveryOption> all = <ActivityDiscoveryOption>[
    ActivityDiscoveryOption(
      id: 'studying',
      label: 'Studying',
      icon: Icons.menu_book_rounded,
    ),
    ActivityDiscoveryOption(
      id: 'working',
      label: 'Working',
      icon: Icons.laptop_mac_rounded,
    ),
    ActivityDiscoveryOption(
      id: 'gym',
      label: 'Gym & Workouts',
      icon: Icons.fitness_center_rounded,
    ),
    ActivityDiscoveryOption(
      id: 'driving',
      label: 'Driving',
      icon: Icons.directions_car_rounded,
    ),
    ActivityDiscoveryOption(
      id: 'walking',
      label: 'Walking',
      icon: Icons.directions_walk_rounded,
    ),
    ActivityDiscoveryOption(
      id: 'sleeping',
      label: 'Sleeping',
      icon: Icons.bedtime_outlined,
    ),
    ActivityDiscoveryOption(
      id: 'relaxing',
      label: 'Relaxing',
      icon: Icons.self_improvement_rounded,
    ),
    ActivityDiscoveryOption(
      id: 'traveling',
      label: 'Traveling',
      icon: Icons.flight_takeoff_rounded,
    ),
  ];
}

/// Response payload returned by
/// `GET /api/v1/assistant/recommendations/mood-activity` (Phase 7.4).
class MoodActivityDiscoveryResult {
  const MoodActivityDiscoveryResult({
    this.selectedMoodId,
    this.selectedActivityId,
    required this.collectionTitle,
    required this.collectionSubtitle,
    this.suggestedGenres = const <String>[],
    this.targetBpmMin,
    this.targetBpmMax,
    this.items = const <AssistantRecommendationItem>[],
    this.totalCount = 0,
    this.page = 1,
    this.limit = 10,
    this.hasMore = false,
    this.personalizationApplied = false,
    this.isFallback = false,
    this.emptyMessage,
  });

  final String? selectedMoodId;
  final String? selectedActivityId;
  final String collectionTitle;
  final String collectionSubtitle;
  final List<String> suggestedGenres;
  final int? targetBpmMin;
  final int? targetBpmMax;
  final List<AssistantRecommendationItem> items;
  final int totalCount;
  final int page;
  final int limit;
  final bool hasMore;
  final bool personalizationApplied;
  final bool isFallback;
  final String? emptyMessage;

  factory MoodActivityDiscoveryResult.fromMap(Map<String, dynamic> map) {
    final rawItems = map['items'];
    final rawGenres = map['suggestedGenres'];
    final rawMood = map['selectedMood'];
    final rawActivity = map['selectedActivity'];
    final parsedItems = rawItems is List
        ? rawItems
              .whereType<Map>()
              .map(
                (item) => AssistantRecommendationItem.fromMap(
                  Map<String, dynamic>.from(item),
                ),
              )
              .toList(growable: false)
        : const <AssistantRecommendationItem>[];
    return MoodActivityDiscoveryResult(
      selectedMoodId: rawMood is Map ? rawMood['id'] as String? : null,
      selectedActivityId:
          rawActivity is Map ? rawActivity['id'] as String? : null,
      collectionTitle:
          (map['collectionTitle'] as String?) ?? 'Mood & Activity Mix',
      collectionSubtitle: (map['collectionSubtitle'] as String?) ?? '',
      suggestedGenres: rawGenres is List
          ? rawGenres.whereType<String>().toList(growable: false)
          : const <String>[],
      targetBpmMin: (map['targetBpmMin'] as num?)?.toInt(),
      targetBpmMax: (map['targetBpmMax'] as num?)?.toInt(),
      items: parsedItems,
      totalCount: (map['totalCount'] as num?)?.toInt() ?? parsedItems.length,
      page: (map['page'] as num?)?.toInt() ?? 1,
      limit: (map['limit'] as num?)?.toInt() ?? 10,
      hasMore: (map['hasMore'] as bool?) ?? false,
      personalizationApplied: (map['personalizationApplied'] as bool?) ?? false,
      isFallback: (map['isFallback'] as bool?) ?? false,
      emptyMessage: map['emptyMessage'] as String?,
    );
  }
}
