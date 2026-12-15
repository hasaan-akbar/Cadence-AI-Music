import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/enums/playback_status.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/widgets/mini_player.dart';
import '../../playlists/widgets/playlist_cover.dart';
import '../models/playlist_generation_model.dart';
import '../providers/ai_playlist_provider.dart';
import '../widgets/mood_selector.dart';

/// Cadence AI Mood & Acoustic Selection screen (SRS Screen 25, US-12,
/// Screen 02, FR-PL-04, BR-013) matching Stitch
/// `cadence_ai_mood_acoustic_selection` and `DESIGN.md`.
///
/// Reuses [MoodSelector] (in rich card-blending mode) and shares live state
/// with [AiPlaylistGeneratorScreen] and [PlaylistGenerationResultScreen] via
/// [AiPlaylistProvider], sending explicit user-selected moods, harmonic
/// warmth, spatial stage, room atmosphere, target tempo, and listening context
/// to `POST /api/v1/playlists/ai-proposals`.
class MoodAcousticSelectionScreen extends StatefulWidget {
  const MoodAcousticSelectionScreen({
    super.key,
    this.provider,
    this.applyOnly = false,
  });

  /// Optional provider override for isolated widget testing.
  final AiPlaylistProvider? provider;

  /// When true, the primary CTA applies selections and pops back to the caller
  /// without immediately triggering a network proposal request.
  final bool applyOnly;

  @override
  State<MoodAcousticSelectionScreen> createState() =>
      _MoodAcousticSelectionScreenState();
}

class _MoodAcousticSelectionScreenState
    extends State<MoodAcousticSelectionScreen>
    with SingleTickerProviderStateMixin {
  static const Color _surfaceCanvas = Color(0xFF13121C);
  static const Color _surfaceLowest = Color(0xFF0D0D16);
  static const Color _surfaceLow = Color(0xFF1B1B24);
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _surfaceHighest = Color(0xFF34343E);
  static const Color _borderColor = Color(0xFF28283F);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _primaryContainer = Color(0xFFA078FF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _secondaryBlue = Color(0xFFADC6FF);
  static const Color _secondaryContainer = Color(0xFF0566D9);
  static const Color _tertiaryGreen = Color(0xFF4AE176);
  static const Color _tertiaryFixed = Color(0xFF6BFF8F);
  static const Color _errorColor = Color(0xFFFFB4AB);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);

  static const List<({String label, IconData icon, int suggestedBpm})>
  _contextProfiles = <({String label, IconData icon, int suggestedBpm})>[
    (label: 'Deep Work', icon: Icons.headphones_rounded, suggestedBpm: 108),
    (
      label: 'Midnight Sprint',
      icon: Icons.directions_run_rounded,
      suggestedBpm: 142,
    ),
    (label: 'Rainy Commute', icon: Icons.water_drop_rounded, suggestedBpm: 92),
    (label: 'Stargazing', icon: Icons.auto_awesome_rounded, suggestedBpm: 78),
    (label: 'Quiet Espresso', icon: Icons.local_cafe_rounded, suggestedBpm: 88),
  ];

  late final AnimationController _pulseController;
  AiPlaylistProvider? _ownedProvider;
  AiPlaylistProvider? _activeProvider;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_activeProvider != null) return;

    final inherited = _maybeRead<AiPlaylistProvider>(context);
    if (widget.provider != null) {
      _activeProvider = widget.provider;
    } else if (inherited != null) {
      _activeProvider = inherited;
    } else {
      final auth = _maybeRead<AuthProvider>(context);
      _ownedProvider = AiPlaylistProvider(
        readAccessToken: auth?.getAccessToken,
      );
      _activeProvider = _ownedProvider;
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _ownedProvider?.dispose();
    super.dispose();
  }

  static T? _maybeRead<T>(BuildContext context) {
    try {
      return Provider.of<T>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
  }

  static T? _maybeWatch<T>(BuildContext context) {
    try {
      return Provider.of<T>(context, listen: true);
    } on ProviderNotFoundException {
      return null;
    }
  }

  void _syncPulseAnimation(bool isGenerating) {
    if (isGenerating && !_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    } else if (!isGenerating && _pulseController.isAnimating) {
      _pulseController.stop();
      _pulseController.value = 0;
    }
  }

  String _saturationLabel(int value) {
    if (value <= 35) return '$value% Clean Acoustic';
    if (value <= 70) return '$value% Warm Analog';
    return '$value% Gritty Drive';
  }

  Future<void> _handleApplyAndGenerate(AiPlaylistProvider generator) async {
    if (widget.applyOnly) {
      if (mounted) Navigator.of(context).pop(true);
      return;
    }

    final ok = await generator.generateFromMoodAndAcoustics();
    if (!mounted) return;
    if (ok && generator.result != null && generator.result!.tracks.isNotEmpty) {
      await Navigator.of(context)
          .pushNamed(RouteNames.playlistGenerationResult);
    }
  }

  Future<void> _handlePreviewTrack(GeneratedTrackItem track) async {
    final player = _maybeRead<PlayerProvider>(context);
    if (player == null) return;
    final current = player.state.currentTrack;
    if (current != null && current.id == track.id) {
      await player.togglePlayPause();
      return;
    }
    await player.playTrack(
      track.toTrackModel(),
      contextLabel: 'Mood & Acoustic Preview',
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = _activeProvider!;

    return ChangeNotifierProvider<AiPlaylistProvider>.value(
      value: provider,
      child: Consumer<AiPlaylistProvider>(
        builder: (context, generator, _) {
          _syncPulseAnimation(generator.isGenerating);

          final player = _maybeWatch<PlayerProvider>(context);
          final activeTrack = player?.state.currentTrack;
          final isAudioPlaying = player?.state.status == PlaybackStatus.playing;

          return Scaffold(
            backgroundColor: _surfaceCanvas,
            body: SafeArea(
              child: Column(
                children: [
                  _buildTopBar(context),
                  Expanded(
                    child: ListView(
                      key: const Key('mood_acoustic_scroll_view'),
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                      children: [
                        _buildHeaderSection(generator),
                        const SizedBox(height: 16),
                        _buildCalibrationVisualizerCard(generator),
                        const SizedBox(height: 20),
                        _buildMoodMatrixSection(generator),
                        const SizedBox(height: 22),
                        _buildAcousticTextureSection(generator),
                        const SizedBox(height: 22),
                        _buildListeningContextSection(generator),
                        const SizedBox(height: 22),
                        _buildMatchedInspirationSection(
                          context: context,
                          generator: generator,
                          activeTrackId: activeTrack?.id,
                          isAudioPlaying: isAudioPlaying,
                        ),
                        if (generator.errorMessage != null ||
                            generator.isUnauthenticated ||
                            generator.isSessionExpired) ...[
                          const SizedBox(height: 16),
                          _buildFeedbackBanner(context, generator),
                        ],
                        if (generator.result != null &&
                            generator.result!.tracks.isEmpty &&
                            !generator.isGenerating) ...[
                          const SizedBox(height: 16),
                          _buildEmptyMatchCard(generator),
                        ],
                      ],
                    ),
                  ),
                  if (activeTrack != null) const MiniPlayer(),
                  _buildStickyFooter(generator),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildTopBar(BuildContext context) {
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: const BoxDecoration(
        color: _surfaceLowest,
        border: Border(bottom: BorderSide(color: _borderColor)),
      ),
      child: Row(
        children: [
          IconButton(
            key: const Key('mood_acoustic_back_button'),
            tooltip: 'Go back',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(
              Icons.arrow_back_rounded,
              color: _textSecondary,
              size: 22,
            ),
          ),
          const Expanded(
            child: Text(
              'Mood & Acoustic Selection',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppFonts.interactive,
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: _textPrimary,
              ),
            ),
          ),
          IconButton(
            key: const Key('mood_acoustic_close_button'),
            tooltip: 'Close',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(
              Icons.close_rounded,
              color: _textSecondary,
              size: 22,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderSection(AiPlaylistProvider generator) {
    final bpmChipText = generator.targetBpm != null
        ? 'Target: ${generator.targetBpm} BPM'
        : 'Tempo: Adaptive';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: _surfaceHigh,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: _borderColor),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: generator.isGenerating
                          ? _primaryViolet
                          : _tertiaryGreen,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    generator.isGenerating
                        ? 'CURATING PLAYLIST'
                        : 'ACOUSTIC CALIBRATION',
                    style: const TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                      color: _tertiaryFixed,
                    ),
                  ),
                ],
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.graphic_eq_rounded,
                  size: 14,
                  color: _primaryViolet,
                ),
                const SizedBox(width: 4),
                Text(
                  bpmChipText,
                  key: const Key('mood_acoustic_bpm_readout'),
                  style: const TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: _textSecondary,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        const Text(
          'Sonic Valence Calibration',
          style: TextStyle(
            fontFamily: AppFonts.display,
            fontSize: 24,
            fontWeight: FontWeight.w600,
            height: 1.25,
            letterSpacing: -0.25,
            color: _textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Select target listening moods and acoustic preferences to steer your next AI playlist proposal.',
          style: TextStyle(
            fontFamily: AppFonts.primary,
            fontSize: 13.5,
            height: 1.4,
            color: _textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _buildCalibrationVisualizerCard(AiPlaylistProvider generator) {
    final moodCount = generator.selectedMoods.length;
    final spatialLabel = generator.spatialMode == 'binaural_3d'
        ? 'Spatial: 3D Binaural Stage'
        : 'Spatial: Nearfield Studio';
    final roomLabel = generator.atmosphereSpace == 'ethereal_cathedral'
        ? 'Room: Ethereal Cathedral'
        : 'Room: Punchy Drum Room';

    const baseHeights = <double>[
      12,
      22,
      34,
      26,
      38,
      18,
      30,
      38,
      26,
      16,
      30,
      36,
      22,
      12,
    ];
    final saturationFactor =
        0.65 + (generator.harmonicSaturation / 100.0) * 0.4;

    return Container(
      key: const Key('mood_acoustic_visualizer_card'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surfaceLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _borderColor),
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            _primaryContainer.withValues(alpha: 0.12),
            _surfaceLow,
            _secondaryContainer.withValues(alpha: 0.12),
          ],
        ),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.all_inclusive_rounded,
                    size: 18,
                    color: _primaryViolet,
                  ),
                  SizedBox(width: 8),
                  Text(
                    'Active Acoustic Profile',
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: _textPrimary,
                    ),
                  ),
                ],
              ),
              Text(
                '$moodCount ${moodCount == 1 ? 'Mood' : 'Moods'} Blended',
                key: const Key('mood_acoustic_blend_count'),
                style: const TextStyle(
                  fontFamily: AppFonts.interactive,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _primaryViolet,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          AnimatedBuilder(
            animation: _pulseController,
            builder: (context, _) {
              final pulseOffset = generator.isGenerating
                  ? _pulseController.value
                  : 0.0;
              return SizedBox(
                height: 40,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: List<Widget>.generate(baseHeights.length, (i) {
                    final wave = ((i % 3) == 0 ? 1.0 : -0.6) * pulseOffset * 6;
                    final h = (baseHeights[i] * saturationFactor + wave).clamp(
                      8.0,
                      40.0,
                    );
                    final color = i == 9
                        ? _tertiaryFixed
                        : (i == 5 || i == 6 || i == 12
                              ? _secondaryBlue
                              : (i == 3 || i == 8
                                    ? _primaryContainer
                                    : _primaryViolet));
                    return Container(
                      width: 4,
                      height: h,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    );
                  }),
                ),
              );
            },
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  spatialLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: _textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  roomLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: _textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMoodMatrixSection(AiPlaylistProvider generator) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(Icons.psychology_rounded, size: 20, color: _primaryViolet),
                SizedBox(width: 8),
                Text(
                  'Mood & Listening State',
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: _textPrimary,
                  ),
                ),
              ],
            ),
            Text(
              'Tap to blend nodes',
              style: TextStyle(
                fontFamily: AppFonts.interactive,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: _textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        MoodSelector(
          selectedMood: generator.mood,
          selectedMoods: generator.selectedMoods,
          layout: MoodSelectorLayout.cards,
          enabled: !generator.isGenerating,
          onMoodToggled: generator.toggleMood,
        ),
      ],
    );
  }

  Widget _buildAcousticTextureSection(AiPlaylistProvider generator) {
    final isBinaural = generator.spatialMode == 'binaural_3d';
    final isCathedral = generator.atmosphereSpace == 'ethereal_cathedral';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Row(
              children: [
                Icon(Icons.equalizer_rounded, size: 20, color: _primaryViolet),
                SizedBox(width: 8),
                Text(
                  'Acoustic Texture & Space',
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: _textPrimary,
                  ),
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: _surfaceHighest,
                borderRadius: BorderRadius.circular(999),
              ),
              child: const Text(
                'Preference Target',
                style: TextStyle(
                  fontFamily: AppFonts.interactive,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: _tertiaryFixed,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // 1. Harmonic Saturation Slider
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _surfaceLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Harmonic Saturation',
                    style: TextStyle(
                      fontFamily: AppFonts.primary,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: _textPrimary,
                    ),
                  ),
                  Text(
                    _saturationLabel(generator.harmonicSaturation),
                    key: const Key('mood_acoustic_saturation_value'),
                    style: const TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _primaryViolet,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 6,
                  activeTrackColor: _primaryContainer,
                  inactiveTrackColor: _surfaceHighest,
                  thumbColor: _primaryViolet,
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 9,
                  ),
                  overlayShape: const RoundSliderOverlayShape(
                    overlayRadius: 16,
                  ),
                ),
                child: Slider(
                  key: const Key('mood_acoustic_saturation_slider'),
                  value: generator.harmonicSaturation.toDouble(),
                  min: 0,
                  max: 100,
                  divisions: 20,
                  label: '${generator.harmonicSaturation}%',
                  onChanged: generator.isGenerating
                      ? null
                      : (v) => generator.setHarmonicSaturation(v.round()),
                ),
              ),
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '0% Clean',
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 10,
                      color: _textSecondary,
                    ),
                  ),
                  Text(
                    '50% Warm Analog',
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 10,
                      color: _textSecondary,
                    ),
                  ),
                  Text(
                    '100% Gritty Drive',
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 10,
                      color: _textSecondary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. Spatial Presentation Segmented Toggle
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _surfaceLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Spatial Stage Preference',
                    style: TextStyle(
                      fontFamily: AppFonts.primary,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: _textPrimary,
                    ),
                  ),
                  Text(
                    'Curation Weight',
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: _secondaryBlue,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: _surfaceHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _SpatialOptionButton(
                        key: const Key('mood_acoustic_spatial_binaural'),
                        label: '3D Binaural Stage',
                        icon: Icons.spatial_audio_rounded,
                        selected: isBinaural,
                        enabled: !generator.isGenerating,
                        onTap: () => generator.setSpatialMode('binaural_3d'),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _SpatialOptionButton(
                        key: const Key('mood_acoustic_spatial_studio'),
                        label: 'Nearfield Studio',
                        icon: Icons.speaker_rounded,
                        selected: !isBinaural,
                        enabled: !generator.isGenerating,
                        onTap: () =>
                            generator.setSpatialMode('nearfield_studio'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 3. Atmosphere & Room Space Dual Cards
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _surfaceLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Atmosphere & Space',
                    style: TextStyle(
                      fontFamily: AppFonts.primary,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: _textPrimary,
                    ),
                  ),
                  Text(
                    'Room Character',
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 10.5,
                      color: _textSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _AtmosphereCard(
                      key: const Key('mood_acoustic_space_cathedral'),
                      title: 'Ethereal Cathedral',
                      subtitle: 'Spacious • Lush Decay',
                      icon: Icons.account_balance_rounded,
                      selected: isCathedral,
                      enabled: !generator.isGenerating,
                      onTap: () =>
                          generator.setAtmosphereSpace('ethereal_cathedral'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _AtmosphereCard(
                      key: const Key('mood_acoustic_space_drum_room'),
                      title: 'Punchy Drum Room',
                      subtitle: 'Dry & Tight • Rhythmic',
                      icon: Icons.square_foot_rounded,
                      selected: !isCathedral,
                      enabled: !generator.isGenerating,
                      onTap: () =>
                          generator.setAtmosphereSpace('punchy_drum_room'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 4. Target Tempo Anchor (SRS Screen 25: target tempo control)
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _surfaceLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Target Tempo Anchor',
                    style: TextStyle(
                      fontFamily: AppFonts.primary,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: _textPrimary,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        generator.targetBpm != null
                            ? '${generator.targetBpm} BPM'
                            : 'Adaptive (Auto)',
                        key: const Key('mood_acoustic_tempo_value'),
                        style: const TextStyle(
                          fontFamily: AppFonts.interactive,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _primaryViolet,
                        ),
                      ),
                      if (generator.targetBpm != null) ...[
                        const SizedBox(width: 8),
                        InkWell(
                          key: const Key('mood_acoustic_tempo_clear'),
                          onTap: generator.isGenerating
                              ? null
                              : () => generator.setTargetBpm(null),
                          child: const Text(
                            'Auto',
                            style: TextStyle(
                              fontFamily: AppFonts.interactive,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: _secondaryBlue,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 5,
                  activeTrackColor: _primaryContainer,
                  inactiveTrackColor: _surfaceHighest,
                  thumbColor: _primaryViolet,
                ),
                child: Slider(
                  key: const Key('mood_acoustic_bpm_slider'),
                  value: (generator.targetBpm ?? 110).toDouble(),
                  min: 60,
                  max: 180,
                  divisions: 24,
                  label: '${generator.targetBpm ?? 110} BPM',
                  onChanged: generator.isGenerating
                      ? null
                      : (v) => generator.setTargetBpm(v.round()),
                ),
              ),
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '60 BPM Slow',
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 10,
                      color: _textSecondary,
                    ),
                  ),
                  Text(
                    '120 BPM Mid',
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 10,
                      color: _textSecondary,
                    ),
                  ),
                  Text(
                    '180 BPM High Drive',
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 10,
                      color: _textSecondary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildListeningContextSection(AiPlaylistProvider generator) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Activity & Listening Context',
              style: TextStyle(
                fontFamily: AppFonts.interactive,
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: _textPrimary,
              ),
            ),
            Text(
              'Adaptive tempo anchor',
              style: TextStyle(
                fontFamily: AppFonts.interactive,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: _textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 38,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _contextProfiles.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final item = _contextProfiles[index];
              final selected =
                  generator.listeningContext.toLowerCase() ==
                  item.label.toLowerCase();
              final slug = item.label.toLowerCase().replaceAll(' ', '_');

              return Material(
                color: selected ? _primaryContainer : _surfaceContainer,
                borderRadius: BorderRadius.circular(999),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: Key('mood_acoustic_context_$slug'),
                  onTap: generator.isGenerating
                      ? null
                      : () => generator.setListeningContext(
                          item.label,
                          suggestedBpm: item.suggestedBpm,
                        ),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: selected ? _primaryContainer : _borderColor,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          item.icon,
                          size: 16,
                          color: selected ? _onPrimary : _primaryViolet,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          item.label,
                          style: TextStyle(
                            fontFamily: AppFonts.interactive,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: selected ? _onPrimary : _textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildMatchedInspirationSection({
    required BuildContext context,
    required AiPlaylistProvider generator,
    required String? activeTrackId,
    required bool isAudioPlaying,
  }) {
    final topTrack =
        (generator.result != null && generator.result!.tracks.isNotEmpty)
        ? generator.result!.tracks.first
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Matched Aesthetic Inspiration',
              style: TextStyle(
                fontFamily: AppFonts.interactive,
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: _textPrimary,
              ),
            ),
            if (topTrack != null)
              TextButton(
                key: const Key('mood_acoustic_open_result_button'),
                style: TextButton.styleFrom(
                  foregroundColor: _primaryViolet,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () {
                  Navigator.of(context)
                      .pushNamed(RouteNames.playlistGenerationResult);
                },
                child: const Text(
                  'View Proposal',
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (topTrack != null)
          Container(
            key: const Key('mood_acoustic_matched_track_card'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _surfaceContainer,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _borderColor),
            ),
            child: Row(
              children: [
                PlaylistCover(
                  coverUrl: topTrack.artworkUrl,
                  size: 60,
                  borderRadius: 10,
                  seedKey: topTrack.id,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'TOP CATALOGUE MATCH',
                        style: TextStyle(
                          fontFamily: AppFonts.interactive,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                          color: _primaryViolet,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        topTrack.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: AppFonts.interactive,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: _textPrimary,
                        ),
                      ),
                      Text(
                        topTrack.matchReason.isNotEmpty
                            ? '${topTrack.artistName} • ${topTrack.matchReason}'
                            : topTrack.artistName,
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
                const SizedBox(width: 8),
                IconButton(
                  key: const Key('mood_acoustic_audition_button'),
                  tooltip: 'Audition matched track',
                  style: IconButton.styleFrom(
                    backgroundColor: _surfaceHigh,
                    foregroundColor: _primaryViolet,
                  ),
                  onPressed: () => _handlePreviewTrack(topTrack),
                  icon: Icon(
                    activeTrackId == topTrack.id && isAudioPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                  ),
                ),
              ],
            ),
          )
        else
          Container(
            key: const Key('mood_acoustic_seed_preview'),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _surfaceContainer,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _borderColor),
            ),
            child: Row(
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color: _surfaceHigh,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _primaryViolet.withValues(alpha: 0.3),
                    ),
                  ),
                  child: const Icon(
                    Icons.auto_awesome_rounded,
                    color: _primaryViolet,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'CALIBRATION SEED READY',
                        style: TextStyle(
                          fontFamily: AppFonts.interactive,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                          color: _primaryViolet,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${generator.selectedMoods.join(' + ')} • ${generator.listeningContext}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: AppFonts.interactive,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: _textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Apply calibration to match verified catalogue tracks.',
                        style: const TextStyle(
                          fontFamily: AppFonts.primary,
                          fontSize: 12,
                          color: _textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildFeedbackBanner(
    BuildContext context,
    AiPlaylistProvider generator,
  ) {
    final isAuthIssue =
        generator.isUnauthenticated || generator.isSessionExpired;
    return Container(
      key: Key(
        isAuthIssue ? 'mood_acoustic_auth_error' : 'mood_acoustic_error_banner',
      ),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _errorColor.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isAuthIssue
                    ? Icons.lock_outline_rounded
                    : Icons.error_outline_rounded,
                size: 18,
                color: _errorColor,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  generator.errorMessage ??
                      (isAuthIssue
                          ? 'Sign in to curate a personalized mood playlist.'
                          : 'Could not generate playlist right now.'),
                  style: const TextStyle(
                    fontFamily: AppFonts.primary,
                    fontSize: 13,
                    color: _textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: isAuthIssue
                ? FilledButton(
                    key: const Key('mood_acoustic_signin_button'),
                    style: FilledButton.styleFrom(
                      backgroundColor: _primaryContainer,
                      foregroundColor: _onPrimary,
                    ),
                    onPressed: () {
                      Navigator.of(context).pushNamed(RouteNames.signIn);
                    },
                    child: const Text('Sign In'),
                  )
                : OutlinedButton.icon(
                    key: const Key('mood_acoustic_retry_button'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _primaryViolet,
                      side: const BorderSide(color: _borderColor),
                    ),
                    onPressed: generator.isGenerating
                        ? null
                        : () => _handleApplyAndGenerate(generator),
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('Retry'),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyMatchCard(AiPlaylistProvider generator) {
    return Container(
      key: const Key('mood_acoustic_empty_match'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'No Matching Catalogue Tracks',
            style: TextStyle(
              fontFamily: AppFonts.interactive,
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: _textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            generator.result?.warnings.isNotEmpty == true
                ? generator.result!.warnings.first
                : 'Try relaxing strict acoustic filters or selecting another mood blend.',
            style: const TextStyle(
              fontFamily: AppFonts.primary,
              fontSize: 12.5,
              color: _textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            key: const Key('mood_acoustic_relax_filters_button'),
            onPressed: generator.isGenerating
                ? null
                : () => generator.relaxFiltersAndRetry(),
            child: const Text('Relax Filters & Retry'),
          ),
        ],
      ),
    );
  }

  Widget _buildStickyFooter(AiPlaylistProvider generator) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: const BoxDecoration(
        color: _surfaceLowest,
        border: Border(top: BorderSide(color: _borderColor)),
      ),
      child: Row(
        children: [
          TextButton.icon(
            key: const Key('mood_acoustic_reset_button'),
            style: TextButton.styleFrom(
              foregroundColor: _textSecondary,
              minimumSize: const Size(88, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: generator.isGenerating
                ? null
                : () => generator.resetAcousticSelection(),
            icon: const Icon(Icons.restart_alt_rounded, size: 18),
            label: const Text(
              'Reset',
              style: TextStyle(
                fontFamily: AppFonts.interactive,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SizedBox(
              height: 48,
              child: FilledButton.icon(
                key: const Key('mood_acoustic_apply_button'),
                style: FilledButton.styleFrom(
                  backgroundColor: _primaryContainer,
                  foregroundColor: _onPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: generator.isGenerating
                    ? null
                    : () => _handleApplyAndGenerate(generator),
                icon: generator.isGenerating
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: _onPrimary,
                        ),
                      )
                    : const Icon(Icons.tune_rounded, size: 20),
                label: Text(
                  generator.isGenerating
                      ? 'Generating...'
                      : (widget.applyOnly
                            ? 'Apply Calibration'
                            : 'Apply & Generate'),
                  style: const TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SpatialOptionButton extends StatelessWidget {
  const _SpatialOptionButton({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? const Color(0xFF1B1B24) : Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: SizedBox(
          height: 40,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 17,
                color: selected
                    ? const Color(0xFFD0BCFF)
                    : const Color(0xFFCBC3D7),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: selected
                        ? const Color(0xFFE4E1EE)
                        : const Color(0xFFCBC3D7),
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

class _AtmosphereCard extends StatelessWidget {
  const _AtmosphereCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: selected
                ? const Color(0xFF1F1F28)
                : const Color(0xFF34343E).withValues(alpha: 0.45),
            gradient: selected
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      const Color(0xFFA078FF).withValues(alpha: 0.18),
                      const Color(0xFF1F1F28),
                    ],
                  )
                : null,
            border: Border.all(
              color: selected
                  ? const Color(0xFFD0BCFF).withValues(alpha: 0.5)
                  : const Color(0xFF28283F),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(
                    icon,
                    size: 20,
                    color: selected
                        ? const Color(0xFFD0BCFF)
                        : const Color(0xFFCBC3D7),
                  ),
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected
                          ? const Color(0xFFD0BCFF)
                          : const Color(0xFF34343E),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: AppFonts.interactive,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFE4E1EE),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: AppFonts.primary,
                  fontSize: 11,
                  color: Color(0xFFCBC3D7),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
