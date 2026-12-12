import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';

/// Result returned when the user submits the Radar Acoustic Filters &
/// Preferences modal sheet.
class RadarFilterSheetResult {
  const RadarFilterSheetResult({
    required this.selectedGenres,
    required this.genresChanged,
    this.minBpm,
    this.maxBpm,
  });

  final List<String> selectedGenres;
  final bool genresChanged;
  final int? minBpm;
  final int? maxBpm;
}

/// Bottom sheet allowing listeners to tune their favorite genres (persisted to
/// MongoDB `users.preferences.favoriteGenres` when signed in) and apply BPM
/// range filters on the Sonic Discovery Radar.
class RadarFilterSheet extends StatefulWidget {
  const RadarFilterSheet({
    super.key,
    required this.availableGenres,
    required this.selectedGenres,
    required this.isAuthenticated,
    this.minBpm,
    this.maxBpm,
  });

  final List<String> availableGenres;
  final List<String> selectedGenres;
  final bool isAuthenticated;
  final int? minBpm;
  final int? maxBpm;

  @override
  State<RadarFilterSheet> createState() => _RadarFilterSheetState();
}

class _RadarFilterSheetState extends State<RadarFilterSheet> {
  static const List<String> _fallbackGenres = <String>[
    'Ambient & Lo-Fi',
    'Tape Lo-Fi',
    'Synthwave',
    'Glitch Ambient',
    'Deep Focus',
    'Electronic',
    'Acoustic Soul',
  ];

  late final List<String> _allGenres;
  late final Set<String> _selected;
  late final Set<String> _initialNormalized;
  late bool _enableBpmFilter;
  late RangeValues _bpmRange;

  @override
  void initState() {
    super.initState();
    final seen = <String>{};
    _allGenres = <String>[];
    for (final g in <String>[
      ...widget.selectedGenres,
      ...widget.availableGenres,
      ..._fallbackGenres,
    ]) {
      final trimmed = g.trim();
      if (trimmed.isNotEmpty && seen.add(trimmed.toLowerCase())) {
        _allGenres.add(trimmed);
      }
    }
    _selected = widget.selectedGenres.toSet();
    _initialNormalized = widget.selectedGenres
        .map((g) => g.toLowerCase())
        .toSet();
    _enableBpmFilter = widget.minBpm != null || widget.maxBpm != null;
    _bpmRange = RangeValues(
      (widget.minBpm ?? 70).toDouble().clamp(40, 200),
      (widget.maxBpm ?? 140).toDouble().clamp(40, 200),
    );
  }

  bool get _hasGenreChanges {
    final current = _selected.map((g) => g.toLowerCase()).toSet();
    if (current.length != _initialNormalized.length) return true;
    return !current.containsAll(_initialNormalized);
  }

  void _toggleGenre(String genre) {
    setState(() {
      if (_selected.contains(genre)) {
        _selected.remove(genre);
      } else if (_selected.length < 20) {
        _selected.add(genre);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final sheetBg = isDark
        ? const Color(0xFF1B1B24)
        : theme.colorScheme.surface;

    return Container(
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppDimensions.radiusLg),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppDimensions.md,
            AppDimensions.sm + 4,
            AppDimensions.md,
            AppDimensions.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.outline,
                    borderRadius: BorderRadius.circular(
                      AppDimensions.radiusFull,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppDimensions.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Acoustic Filters & Taste',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _enableBpmFilter = false;
                        _bpmRange = const RangeValues(70, 140);
                      });
                    },
                    child: const Text('Reset BPM'),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                widget.isAuthenticated
                    ? 'Favorite genres are saved to your Cadence AI preferences '
                          'and immediately recalibrate your radar.'
                    : 'Sign in to save favorite genres across devices. You can '
                          'still filter the catalog by tempo below.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppDimensions.md),

              // Favorite Genres Selector
              Row(
                children: [
                  Text(
                    'Favorite Genres',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF292933),
                      borderRadius: BorderRadius.circular(
                        AppDimensions.radiusFull,
                      ),
                    ),
                    child: Text(
                      widget.isAuthenticated ? 'Synced' : 'Sign in to sync',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        color: widget.isAuthenticated
                            ? const Color(0xFF4AE176)
                            : const Color(0xFFADC6FF),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppDimensions.sm),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final genre in _allGenres)
                    FilterChip(
                      label: Text(genre),
                      selected: _selected.contains(genre),
                      onSelected: widget.isAuthenticated
                          ? (_) => _toggleGenre(genre)
                          : null,
                      selectedColor: const Color(0xFFA078FF),
                      checkmarkColor: const Color(0xFF3C0091),
                      labelStyle: theme.textTheme.labelMedium?.copyWith(
                        color: _selected.contains(genre)
                            ? const Color(0xFF3C0091)
                            : theme.colorScheme.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppDimensions.lg),

              // Tempo (BPM) Range Filter
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Tempo Range (BPM)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          _enableBpmFilter
                              ? '${_bpmRange.start.round()} – '
                                    '${_bpmRange.end.round()} BPM'
                              : 'All tempos included',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: _enableBpmFilter
                                ? const Color(0xFFD0BCFF)
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: _enableBpmFilter,
                    activeThumbColor: const Color(0xFFD0BCFF),
                    onChanged: (value) {
                      setState(() => _enableBpmFilter = value);
                    },
                  ),
                ],
              ),
              if (_enableBpmFilter)
                RangeSlider(
                  values: _bpmRange,
                  min: 40,
                  max: 200,
                  divisions: 32,
                  activeColor: const Color(0xFFD0BCFF),
                  inactiveColor: isDark
                      ? const Color(0xFF34343E)
                      : AppColors.borderLight,
                  labels: RangeLabels(
                    '${_bpmRange.start.round()} BPM',
                    '${_bpmRange.end.round()} BPM',
                  ),
                  onChanged: (values) {
                    setState(() => _bpmRange = values);
                  },
                ),
              const SizedBox(height: AppDimensions.md),

              // Submit CTA
              SizedBox(
                height: 48,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).pop(
                      RadarFilterSheetResult(
                        selectedGenres: _selected.toList(growable: false),
                        genresChanged:
                            widget.isAuthenticated && _hasGenreChanges,
                        minBpm: _enableBpmFilter
                            ? _bpmRange.start.round()
                            : null,
                        maxBpm: _enableBpmFilter ? _bpmRange.end.round() : null,
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFD0BCFF),
                    foregroundColor: const Color(0xFF3C0091),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        AppDimensions.radiusMd,
                      ),
                    ),
                  ),
                  child: Text(
                    'Apply & Recalibrate',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: const Color(0xFF3C0091),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
