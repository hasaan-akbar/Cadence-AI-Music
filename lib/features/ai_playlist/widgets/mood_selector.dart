import 'package:flutter/material.dart';

import '../../../core/theme/app_text_styles.dart';

/// Visual layout variants for [MoodSelector].
enum MoodSelectorLayout {
  /// Compact pill chips used inside [PlaylistGenerationOptions].
  chips,

  /// Rich interactive mood selection cards matching Stitch
  /// `cadence_ai_mood_acoustic_selection` (SRS Screen 25 / US-12).
  cards,
}

/// Metadata descriptor for each backend-validated mood option.
class MoodOptionSpec {
  const MoodOptionSpec({
    required this.apiMood,
    required this.cardTitle,
    required this.tag,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
    required this.onAccentColor,
    required this.suggestedBpm,
  });

  final String apiMood;
  final String cardTitle;
  final String tag;
  final String subtitle;
  final IconData icon;
  final Color accentColor;
  final Color onAccentColor;
  final int suggestedBpm;
}

/// Reusable mood selector matching Cadence AI dark-first design tokens
/// (`DESIGN.md`, SRS Screen 02, Screen 25, US-12).
///
/// Supports both compact pill selection ([MoodSelectorLayout.chips], default)
/// and rich multi-mood blend cards ([MoodSelectorLayout.cards]) without
/// diagnostic or biometric claims.
class MoodSelector extends StatelessWidget {
  const MoodSelector({
    super.key,
    required this.selectedMood,
    this.selectedMoods,
    this.onMoodSelected,
    this.onMoodToggled,
    this.layout = MoodSelectorLayout.chips,
    this.enabled = true,
  });

  /// Primary selected mood (used in single-select chips mode and as fallback).
  final String selectedMood;

  /// Optional multi-mood selection set (used when blending moods in cards mode).
  final List<String>? selectedMoods;

  /// Callback for single-select mood taps.
  final ValueChanged<String>? onMoodSelected;

  /// Callback for multi-mood toggle taps (falls back to [onMoodSelected] if null).
  final ValueChanged<String>? onMoodToggled;

  /// Display mode (`chips` for inline generator options, `cards` for full
  /// Mood & Acoustic Selection screen).
  final MoodSelectorLayout layout;

  final bool enabled;

  /// Compact mood labels preserved for `PlaylistGenerationOptions` & existing tests.
  static const List<String> moods = <String>[
    'Focus',
    'Chill',
    'Energetic',
    'Melancholic',
    'Workout',
    'Late Night',
  ];

  /// Six interactive Mood & Listening State nodes matching Stitch
  /// `cadence_ai_mood_acoustic_selection`, mapped strictly to backend-validated
  /// `AiPlaylistProposalDto.allowedMoods`.
  static const List<MoodOptionSpec> cardSpecs = <MoodOptionSpec>[
    MoodOptionSpec(
      apiMood: 'Focus',
      cardTitle: 'Deep Focus',
      tag: 'Steady Flow',
      subtitle: 'Target: Sustained attention & clear melodic pacing',
      icon: Icons.center_focus_strong_rounded,
      accentColor: Color(0xFFA078FF),
      onAccentColor: Color(0xFF3C0091),
      suggestedBpm: 108,
    ),
    MoodOptionSpec(
      apiMood: 'Late Night',
      cardTitle: 'Nocturnal Solitude',
      tag: 'Late Night',
      subtitle: 'Target: Creative flow, logic & midnight sessions',
      icon: Icons.bedtime_rounded,
      accentColor: Color(0xFF0566D9),
      onAccentColor: Color(0xFFE6ECFF),
      suggestedBpm: 96,
    ),
    MoodOptionSpec(
      apiMood: 'Energetic',
      cardTitle: 'Euphoric Uplift',
      tag: 'High Energy',
      subtitle: 'Target: Upbeat momentum, drive & bright dynamics',
      icon: Icons.bolt_rounded,
      accentColor: Color(0xFFA078FF),
      onAccentColor: Color(0xFF3C0091),
      suggestedBpm: 128,
    ),
    MoodOptionSpec(
      apiMood: 'Chill',
      cardTitle: 'Circadian Recovery',
      tag: 'Calm Drift',
      subtitle: 'Target: Unwinding, gentle cadence & warm decay',
      icon: Icons.nights_stay_rounded,
      accentColor: Color(0xFF0566D9),
      onAccentColor: Color(0xFFE6ECFF),
      suggestedBpm: 82,
    ),
    MoodOptionSpec(
      apiMood: 'Workout',
      cardTitle: 'Cyberpunk Grit',
      tag: '140+ BPM',
      subtitle: 'Target: High-velocity cadence & driving pulse',
      icon: Icons.electric_meter_rounded,
      accentColor: Color(0xFFD0BCFF),
      onAccentColor: Color(0xFF23005C),
      suggestedBpm: 142,
    ),
    MoodOptionSpec(
      apiMood: 'Ambient',
      cardTitle: 'Organic Ambient',
      tag: 'Acoustic Air',
      subtitle: 'Target: Raw acoustic wood, rain & atmospheric space',
      icon: Icons.forest_rounded,
      accentColor: Color(0xFF4AE176),
      onAccentColor: Color(0xFF003915),
      suggestedBpm: 76,
    ),
  ];

  static const Color _surfaceLow = Color(0xFF1B1B24);
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _surfaceHighest = Color(0xFF34343E);
  static const Color _borderColor = Color(0xFF28283F);
  static const Color _primaryContainer = Color(0xFFA078FF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);

  bool _isMoodSelected(String mood) {
    final lower = mood.toLowerCase();
    final multi = selectedMoods;
    if (multi != null && multi.isNotEmpty) {
      return multi.any((m) => m.toLowerCase() == lower);
    }
    return selectedMood.toLowerCase() == lower;
  }

  void _handleTap(String mood) {
    if (!enabled) return;
    if (onMoodToggled != null) {
      onMoodToggled!(mood);
    } else {
      onMoodSelected?.call(mood);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (layout == MoodSelectorLayout.cards) {
      return _buildCards();
    }
    return _buildChips();
  }

  Widget _buildChips() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: moods
          .map((mood) {
            final isSelected = _isMoodSelected(mood);
            return Material(
              color: isSelected ? _primaryContainer : _surfaceHigh,
              borderRadius: BorderRadius.circular(999),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: Key(
                  'ai_playlist_mood_${mood.toLowerCase().replaceAll(' ', '_')}',
                ),
                onTap: enabled ? () => _handleTap(mood) : null,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: isSelected ? _primaryContainer : _borderColor,
                    ),
                  ),
                  child: Text(
                    mood,
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 12,
                      fontWeight: isSelected
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: isSelected ? _onPrimary : _textSecondary,
                    ),
                  ),
                ),
              ),
            );
          })
          .toList(growable: false),
    );
  }

  Widget _buildCards() {
    return Column(
      children: [
        for (var i = 0; i < cardSpecs.length; i++) ...[
          _buildMoodCard(cardSpecs[i]),
          if (i < cardSpecs.length - 1) const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _buildMoodCard(MoodOptionSpec spec) {
    final isSelected = _isMoodSelected(spec.apiMood);
    final slug = spec.apiMood.toLowerCase().replaceAll(' ', '_');

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('mood_acoustic_card_$slug'),
        onTap: enabled ? () => _handleTap(spec.apiMood) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: isSelected ? _surfaceContainer : _surfaceLow,
            gradient: isSelected
                ? LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      spec.accentColor.withValues(alpha: 0.2),
                      _surfaceContainer,
                    ],
                  )
                : null,
            border: Border.all(
              color: isSelected
                  ? spec.accentColor.withValues(alpha: 0.55)
                  : _borderColor,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: isSelected ? spec.accentColor : _surfaceHigh,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  spec.icon,
                  size: 22,
                  color: isSelected ? spec.onAccentColor : _textSecondary,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            spec.cardTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: AppFonts.interactive,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w600,
                              color: _textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: _surfaceHighest,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            spec.tag,
                            style: TextStyle(
                              fontFamily: AppFonts.interactive,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.4,
                              color: isSelected
                                  ? const Color(0xFFE9DDFF)
                                  : _textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      spec.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppFonts.primary,
                        fontSize: 12,
                        color: _textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isSelected ? spec.accentColor : _surfaceHigh,
                ),
                child: Icon(
                  isSelected ? Icons.check_rounded : Icons.add_rounded,
                  size: 18,
                  color: isSelected
                      ? spec.onAccentColor
                      : _textSecondary.withValues(alpha: 0.55),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
