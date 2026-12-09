import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../models/search_result_model.dart';

/// Cadence AI Search Filters (`Filter & Refine Flow`, SRS Screen 37 &
/// FR-SEARCH-03) matching the Stitch `cadence_ai_search_filters` reference.
///
/// Supports filter selection, application (`Apply Calibration`), reset
/// (`Clear`), and cancellation (back/close returns `null` without mutating
/// active search state or writing to the database).
class SearchFilterScreen extends StatefulWidget {
  const SearchFilterScreen({
    super.key,
    this.initialFilters,
    this.availableGenres,
    this.activeQuery,
    this.currentResultCount,
  });

  final SearchFilterOptions? initialFilters;
  final List<String>? availableGenres;
  final String? activeQuery;
  final int? currentResultCount;

  @override
  State<SearchFilterScreen> createState() => _SearchFilterScreenState();
}

class _SearchFilterScreenState extends State<SearchFilterScreen> {
  static const List<({int hz, String title, String subtitle, String label})>
  _tuningOptions = <({int hz, String title, String subtitle, String label})>[
    (hz: 440, title: 'Standard', subtitle: 'Concert Pitch', label: '440 Hz'),
    (hz: 432, title: 'Harmonic', subtitle: 'Pythagorean', label: '432 Hz'),
    (hz: 6, title: 'Binaural', subtitle: 'Theta State', label: '6 Hz'),
    (hz: 528, title: 'Solfeggio', subtitle: 'DNA Repair', label: '528 Hz'),
  ];

  static const List<
    ({String id, String title, String subtitle, IconData icon, Color accent})
  >
  _moodOptions =
      <
        ({
          String id,
          String title,
          String subtitle,
          IconData icon,
          Color accent,
        })
      >[
        (
          id: 'Dark / Gritty',
          title: 'Dark / Gritty',
          subtitle: 'Distorted basses & noise',
          icon: Icons.grain,
          accent: Color(0xFFD0BCFF),
        ),
        (
          id: 'High Energy',
          title: 'High Energy',
          subtitle: 'Driving arpeggios & kick',
          icon: Icons.bolt,
          accent: Color(0xFFADC6FF),
        ),
        (
          id: 'Melancholic',
          title: 'Melancholic',
          subtitle: '80s VHS drift & tape flutter',
          icon: Icons.nightlight_round,
          accent: Color(0xFFD0BCFF),
        ),
        (
          id: 'Ambient',
          title: 'Ambient',
          subtitle: 'Vast soundscapes',
          icon: Icons.waves,
          accent: Color(0xFF4AE176),
        ),
        (
          id: 'Euphoric',
          title: 'Euphoric',
          subtitle: 'Bright brass & leads',
          icon: Icons.flare,
          accent: Color(0xFFADC6FF),
        ),
        (
          id: 'Aggressive',
          title: 'Aggressive',
          subtitle: 'Cyberpunk industrial pulse',
          icon: Icons.smart_toy_outlined,
          accent: Color(0xFFD0BCFF),
        ),
      ];

  static const List<({String value, String label})> _timelineOptions =
      <({String value, String label})>[
        (value: 'anytime', label: 'Anytime'),
        (value: 'this_year', label: 'This Year'),
        (value: 'last_30d', label: 'Last 30d'),
        (value: '2020_2023', label: '2020–23'),
      ];

  static const List<({String value, String label})> _sortOptions =
      <({String value, String label})>[
        (value: 'relevance', label: 'Relevance'),
        (value: 'popular', label: 'Most Popular'),
        (value: 'title', label: 'Title A–Z'),
      ];

  late SearchFilterOptions _draft;
  String _activeQuery = '';
  int? _currentResultCount;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;

    final args = ModalRoute.of(context)?.settings.arguments;
    SearchFilterOptions? routeFilters;
    String? routeQuery;
    int? routeCount;

    if (args is SearchFilterOptions) {
      routeFilters = args;
    } else if (args is Map<String, Object?>) {
      if (args['filters'] is SearchFilterOptions) {
        routeFilters = args['filters'] as SearchFilterOptions;
      }
      if (args['query'] is String) {
        routeQuery = args['query'] as String;
      }
      if (args['resultCount'] is int) {
        routeCount = args['resultCount'] as int;
      }
    }

    _draft =
        widget.initialFilters ?? routeFilters ?? const SearchFilterOptions();
    _activeQuery = (widget.activeQuery ?? routeQuery ?? '').trim();
    _currentResultCount = widget.currentResultCount ?? routeCount;
  }

  void _toggleContentType(String label) {
    final next = Set<String>.from(_draft.contentTypes);
    if (!next.add(label)) {
      next.remove(label);
    }
    setState(() => _draft = _draft.copyWith(contentTypes: next));
  }

  void _toggleMood(String moodId) {
    final next = Set<String>.from(_draft.moods);
    if (!next.add(moodId)) {
      next.remove(moodId);
    }
    setState(() => _draft = _draft.copyWith(moods: next));
  }

  void _toggleTuning(int hz) {
    if (_draft.tuningHz == hz) {
      setState(() => _draft = _draft.copyWith(clearTuning: true));
    } else {
      setState(() => _draft = _draft.copyWith(tuningHz: hz));
    }
  }

  void _updateBpmRange(RangeValues values) {
    final minVal = values.start.round();
    final maxVal = values.end.round();
    if (minVal <= SearchFilterOptions.bpmMinBound &&
        maxVal >= SearchFilterOptions.bpmMaxBound) {
      setState(() => _draft = _draft.copyWith(clearBpm: true));
    } else {
      setState(() => _draft = _draft.copyWith(minBpm: minVal, maxBpm: maxVal));
    }
  }

  void _clearAll() {
    setState(() {
      _draft = const SearchFilterOptions();
    });
  }

  void _cancel() {
    Navigator.of(context).pop<SearchFilterOptions?>(null);
  }

  void _apply() {
    Navigator.of(context).pop<SearchFilterOptions>(_draft);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final canvasColor = isDark
        ? const Color(0xFF13121C)
        : theme.scaffoldBackgroundColor;
    final barColor = isDark
        ? const Color(0xFF0D0D16)
        : theme.colorScheme.surface;
    final surfaceCard = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;
    final surfaceHigh = isDark
        ? const Color(0xFF292933)
        : AppColors.surfaceLight;
    final surfaceLow = isDark ? const Color(0xFF1B1B24) : AppColors.cardLight;

    final startBpm = (_draft.minBpm ?? SearchFilterOptions.bpmMinBound)
        .toDouble();
    final endBpm = (_draft.maxBpm ?? SearchFilterOptions.bpmMaxBound)
        .toDouble();
    final bpmBadgeLabel = _draft.hasBpmFilter
        ? '${startBpm.round()} – ${endBpm.round()} BPM'
        : 'Any Tempo';

    return Scaffold(
      backgroundColor: canvasColor,
      appBar: AppBar(
        backgroundColor: barColor,
        leading: IconButton(
          tooltip: 'Go back',
          onPressed: _cancel,
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text('Filter & Refine Flow'),
        actions: [
          IconButton(
            tooltip: 'Close',
            onPressed: _cancel,
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppDimensions.md,
            AppDimensions.sm,
            AppDimensions.md,
            120,
          ),
          children: [
            // Active Query Context Banner
            Container(
              padding: const EdgeInsets.all(AppDimensions.md),
              decoration: BoxDecoration(
                color: surfaceCard,
                borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFFA078FF).withValues(alpha: 0.2),
                    ),
                    child: const Icon(
                      Icons.graphic_eq,
                      size: 20,
                      color: Color(0xFFD0BCFF),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ACTIVE SEARCH QUERY',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            letterSpacing: 1.0,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                _activeQuery.isNotEmpty
                                    ? _activeQuery
                                    : 'All Catalog',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (_currentResultCount != null &&
                                (_activeQuery.isNotEmpty ||
                                    _draft.hasQueryableFilters)) ...[
                              const SizedBox(width: 6),
                              Text(
                                '($_currentResultCount results)',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.tune_rounded,
                    size: 20,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppDimensions.lg),

            // Section 1: Content Types
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Content Types',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  _draft.contentTypes.isEmpty
                      ? 'All'
                      : '${_draft.contentTypes.length} Selected',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: const Color(0xFFD0BCFF),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppDimensions.sm + 2),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: SearchFilterOptions.supportedContentTypes
                  .map((label) {
                    final selected = _draft.contentTypes.contains(label);
                    final isAiStems = label == 'AI Stems';
                    return Material(
                      color: selected ? const Color(0xFFD0BCFF) : surfaceCard,
                      borderRadius: BorderRadius.circular(
                        AppDimensions.radiusFull,
                      ),
                      child: InkWell(
                        onTap: () => _toggleContentType(label),
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusFull,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (selected) ...[
                                Icon(
                                  isAiStems ? Icons.auto_awesome : Icons.check,
                                  size: 16,
                                  color: const Color(0xFF3C0091),
                                ),
                                const SizedBox(width: 6),
                              ],
                              Text(
                                label,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: selected
                                      ? const Color(0xFF3C0091)
                                      : theme.colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  })
                  .toList(growable: false),
            ),
            const SizedBox(height: AppDimensions.lg),

            // Section 2: Acoustic Calibration (Tempo BPM + Harmonic Resonator)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Acoustic Calibration',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  'SPATIAL DSP',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: const Color(0xFFADC6FF),
                    letterSpacing: 1.0,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppDimensions.sm + 4),

            // Tempo Cadence Card
            Container(
              padding: const EdgeInsets.all(AppDimensions.md),
              decoration: BoxDecoration(
                color: surfaceCard,
                borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.speed_rounded,
                        size: 20,
                        color: Color(0xFFD0BCFF),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Tempo Cadence',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFD0BCFF)
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(
                            AppDimensions.radiusSm,
                          ),
                        ),
                        child: Text(
                          bpmBadgeLabel,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: const Color(0xFFD0BCFF),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppDimensions.xs),
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      activeTrackColor: const Color(0xFFD0BCFF),
                      inactiveTrackColor: const Color(0xFF34343E),
                      thumbColor: const Color(0xFFD0BCFF),
                      overlayColor: const Color(0xFFD0BCFF)
                          .withValues(alpha: 0.18),
                      trackHeight: 5,
                    ),
                    child: RangeSlider(
                      values: RangeValues(startBpm, endBpm),
                      min: SearchFilterOptions.bpmMinBound.toDouble(),
                      max: SearchFilterOptions.bpmMaxBound.toDouble(),
                      divisions: 24,
                      labels: RangeLabels(
                        '${startBpm.round()} BPM',
                        '${endBpm.round()} BPM',
                      ),
                      onChanged: _updateBpmRange,
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '60 BPM (Ambient)',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 10,
                        ),
                      ),
                      Text(
                        '120 BPM',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 10,
                        ),
                      ),
                      Text(
                        '180+ BPM',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppDimensions.md),

            // Harmonic Resonator (Base Tuning)
            Container(
              padding: const EdgeInsets.all(AppDimensions.md),
              decoration: BoxDecoration(
                color: surfaceCard,
                borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Harmonic Resonator',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        'Base Tuning',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppDimensions.sm + 2),
                  for (var r = 0; r < _tuningOptions.length; r += 2) ...[
                    if (r > 0) const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _TuningOptionTile(
                            option: _tuningOptions[r],
                            selected: _draft.tuningHz == _tuningOptions[r].hz,
                            unselectedBg: surfaceHigh,
                            onTap: () => _toggleTuning(_tuningOptions[r].hz),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _TuningOptionTile(
                            option: _tuningOptions[r + 1],
                            selected:
                                _draft.tuningHz == _tuningOptions[r + 1].hz,
                            unselectedBg: surfaceHigh,
                            onTap: () =>
                                _toggleTuning(_tuningOptions[r + 1].hz),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppDimensions.lg),

            // Section 3: Synthesis & Fidelity
            Text(
              'Synthesis & Fidelity',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppDimensions.sm + 2),
            _FidelitySwitchCard(
              title: 'AI-Generated Syntheses',
              badgeLabel: 'Neural',
              badgeColor: const Color(0xFFD0BCFF),
              subtitle:
                  'Filter compositions created via natural acoustic prompts',
              value: _draft.aiOnly,
              cardColor: surfaceCard,
              onChanged: (v) =>
                  setState(() => _draft = _draft.copyWith(aiOnly: v)),
            ),
            const SizedBox(height: 8),
            _FidelitySwitchCard(
              title: 'Lossless 24-bit / 96kHz Only',
              badgeLabel: 'Hi-Res',
              badgeColor: const Color(0xFFADC6FF),
              subtitle: 'Filter strictly for uncompressed studio master audio',
              value: _draft.losslessOnly,
              cardColor: surfaceCard,
              onChanged: (v) =>
                  setState(() => _draft = _draft.copyWith(losslessOnly: v)),
            ),
            const SizedBox(height: 8),
            _FidelitySwitchCard(
              title: 'Instrumental Only',
              subtitle: 'Suppress vocals, ad-libs, and choral textures',
              value: _draft.instrumentalOnly,
              cardColor: surfaceCard,
              onChanged: (v) =>
                  setState(() => _draft = _draft.copyWith(instrumentalOnly: v)),
            ),
            const SizedBox(height: AppDimensions.lg),

            // Section 4: Emotional Valence
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Emotional Valence',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  'Tap to combine',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppDimensions.sm + 2),
            for (var r = 0; r < _moodOptions.length; r += 2) ...[
              if (r > 0) const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _MoodValenceCard(
                      option: _moodOptions[r],
                      selected: _draft.moods.contains(_moodOptions[r].id),
                      selectedBg: surfaceHigh,
                      unselectedBg: surfaceLow,
                      onTap: () => _toggleMood(_moodOptions[r].id),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _MoodValenceCard(
                      option: _moodOptions[r + 1],
                      selected: _draft.moods.contains(_moodOptions[r + 1].id),
                      selectedBg: surfaceHigh,
                      unselectedBg: surfaceLow,
                      onTap: () => _toggleMood(_moodOptions[r + 1].id),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: AppDimensions.lg),

            // Section 5: Timeline & Archive
            Text(
              'Timeline & Archive',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppDimensions.sm + 2),
            _SegmentedBar(
              backgroundColor: surfaceCard,
              options: _timelineOptions,
              selectedValue: _draft.timeline,
              onSelected: (value) =>
                  setState(() => _draft = _draft.copyWith(timeline: value)),
            ),
            const SizedBox(height: AppDimensions.lg),

            // Section 6: Sort Order (SRS FR-SEARCH-03)
            Text(
              'Sort Results',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppDimensions.sm + 2),
            _SegmentedBar(
              backgroundColor: surfaceCard,
              options: _sortOptions,
              selectedValue: _draft.sort,
              onSelected: (value) =>
                  setState(() => _draft = _draft.copyWith(sort: value)),
            ),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: barColor.withValues(alpha: 0.96),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: 16,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppDimensions.md,
              12,
              AppDimensions.md,
              12,
            ),
            child: Row(
              children: [
                Material(
                  color: surfaceCard,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                  child: InkWell(
                    onTap: _clearAll,
                    borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                    child: SizedBox(
                      height: 52,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.refresh_rounded,
                              size: 19,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Clear',
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Material(
                    color: const Color(0xFFD0BCFF),
                    borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                    child: InkWell(
                      onTap: _apply,
                      borderRadius: BorderRadius.circular(
                        AppDimensions.radiusMd,
                      ),
                      child: SizedBox(
                        height: 52,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(
                                child: Text(
                                  'Apply Calibration',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    color: const Color(0xFF3C0091),
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF3C0091)
                                      .withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(
                                    AppDimensions.radiusFull,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      _draft.totalActiveCount > 0
                                          ? '${_draft.totalActiveCount} Active'
                                          : 'All',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: const Color(0xFF3C0091),
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    const SizedBox(width: 4),
                                    const Icon(
                                      Icons.arrow_forward_rounded,
                                      size: 15,
                                      color: Color(0xFF3C0091),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TuningOptionTile extends StatelessWidget {
  const _TuningOptionTile({
    required this.option,
    required this.selected,
    required this.unselectedBg,
    required this.onTap,
  });

  final ({int hz, String title, String subtitle, String label}) option;
  final bool selected;
  final Color unselectedBg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fg = selected ? const Color(0xFF340080) : theme.colorScheme.onSurface;
    final subFg = selected
        ? const Color(0xFF340080).withValues(alpha: 0.8)
        : theme.colorScheme.onSurfaceVariant;

    return Material(
      color: selected ? const Color(0xFFA078FF) : unselectedBg,
      borderRadius: BorderRadius.circular(AppDimensions.radiusSm + 2),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppDimensions.radiusSm + 2),
        child: Padding(
          padding: const EdgeInsets.all(11),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      option.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: fg,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      option.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: subFg,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    option.label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: selected ? fg : subFg,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (selected)
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.check_circle_outline_rounded,
                        size: 15,
                        color: Color(0xFF340080),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FidelitySwitchCard extends StatelessWidget {
  const _FidelitySwitchCard({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.cardColor,
    required this.onChanged,
    this.badgeLabel,
    this.badgeColor,
  });

  final String title;
  final String subtitle;
  final bool value;
  final Color cardColor;
  final ValueChanged<bool> onChanged;
  final String? badgeLabel;
  final Color? badgeColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: cardColor,
      borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      child: InkWell(
        onTap: () => onChanged(!value),
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppDimensions.md,
            vertical: 12,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (badgeLabel != null) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: (badgeColor ?? const Color(0xFFD0BCFF))
                                  .withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              badgeLabel!,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: badgeColor ?? const Color(0xFFD0BCFF),
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Switch.adaptive(
                value: value,
                activeThumbColor: const Color(0xFF3C0091),
                activeTrackColor: const Color(0xFFD0BCFF),
                onChanged: onChanged,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MoodValenceCard extends StatelessWidget {
  const _MoodValenceCard({
    required this.option,
    required this.selected,
    required this.selectedBg,
    required this.unselectedBg,
    required this.onTap,
  });

  final ({
    String id,
    String title,
    String subtitle,
    IconData icon,
    Color accent,
  })
  option;
  final bool selected;
  final Color selectedBg;
  final Color unselectedBg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: selected ? selectedBg : unselectedBg,
      borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
            border: Border.all(
              color: selected
                  ? const Color(0xFFD0BCFF).withValues(alpha: 0.45)
                  : Colors.transparent,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(
                    option.icon,
                    size: 22,
                    color: selected ? option.accent : const Color(0xFF958EA0),
                  ),
                  Icon(
                    selected
                        ? Icons.check_circle_outline_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 19,
                    color: selected
                        ? const Color(0xFFD0BCFF)
                        : const Color(0xFF958EA0),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                option.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                option.subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 10,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SegmentedBar extends StatelessWidget {
  const _SegmentedBar({
    required this.backgroundColor,
    required this.options,
    required this.selectedValue,
    required this.onSelected,
  });

  final Color backgroundColor;
  final List<({String value, String label})> options;
  final String selectedValue;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      ),
      child: Row(
        children: options
            .map((opt) {
              final selected = opt.value == selectedValue;
              return Expanded(
                child: Material(
                  color: selected
                      ? const Color(0xFFD0BCFF)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(
                    AppDimensions.radiusSm + 2,
                  ),
                  child: InkWell(
                    onTap: () => onSelected(opt.value),
                    borderRadius: BorderRadius.circular(
                      AppDimensions.radiusSm + 2,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 10,
                        horizontal: 4,
                      ),
                      child: Text(
                        opt.label,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: selected
                              ? const Color(0xFF3C0091)
                              : theme.colorScheme.onSurfaceVariant,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            })
            .toList(growable: false),
      ),
    );
  }
}
