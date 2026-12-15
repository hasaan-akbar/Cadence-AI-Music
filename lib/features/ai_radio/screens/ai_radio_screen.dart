import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_error_widget.dart';
import '../../../shared/enums/playback_status.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/providers/queue_provider.dart';
import '../../music_player/widgets/mini_player.dart';
import '../models/radio_station_model.dart';
import '../providers/radio_provider.dart';
import '../widgets/radio_category_section.dart';

/// Cadence AI Radio Stations screen (SRS Screen 03: Harmonic AI Radio,
/// FR-PLAY-01..06, §18.5) matching Stitch `cadence_ai_ai_radio_stations` and
/// `DESIGN.md`.
///
/// Displays category filters, featured station hero card, custom prompt
/// station synthesizer, curated stations, and artist/seed radio carousel
/// backed by `/api/v1/radio/stations` and connected to [PlayerProvider].
class AiRadioScreen extends StatefulWidget {
  const AiRadioScreen({super.key, this.provider});

  /// Optional provider override for tests or isolated route injection.
  final RadioProvider? provider;

  @override
  State<AiRadioScreen> createState() => _AiRadioScreenState();
}

class _AiRadioScreenState extends State<AiRadioScreen>
    with SingleTickerProviderStateMixin {
  static const Color _surfaceCanvas = Color(0xFF13121C);
  static const Color _surfaceLowest = Color(0xFF0D0D16);
  static const Color _surfaceLow = Color(0xFF1B1B24);
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _surfaceVariant = Color(0xFF34343E);
  static const Color _borderColor = Color(0xFF28283F);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _primaryContainer = Color(0xFFA078FF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _secondaryBlue = Color(0xFFADC6FF);
  static const Color _tertiaryGreen = Color(0xFF4AE176);
  static const Color _errorColor = Color(0xFFFFB4AB);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _outline = Color(0xFF958EA0);

  static const List<RadioCategorySummary>
  _fallbackCategories = <RadioCategorySummary>[
    RadioCategorySummary(key: 'all', label: 'All Stations', count: 0),
    RadioCategorySummary(
      key: 'curated',
      label: 'Curated Frequencies',
      count: 0,
    ),
    RadioCategorySummary(key: 'artist_radio', label: 'Artist Radios', count: 0),
    RadioCategorySummary(key: 'focus', label: 'Focus & Ambient', count: 0),
    RadioCategorySummary(key: 'generative', label: 'Live Generative', count: 0),
  ];

  final TextEditingController _promptController = TextEditingController();
  final FocusNode _promptFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();

  late final AnimationController _pulseController;

  RadioProvider? _ownedProvider;
  RadioProvider? _activeProvider;
  String? _lastAuthUserId;
  bool _hasObservedAuth = false;

  double _noveltyRatio = 68;
  RangeValues _bpmRange = const RangeValues(90, 130);
  String? _promptValidationError;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = _maybeWatch<AuthProvider>(context);
    final currentUserId = auth?.user?.id;

    if (_activeProvider == null) {
      final inherited = _maybeRead<RadioProvider>(context);
      if (widget.provider != null) {
        _activeProvider = widget.provider;
      } else if (inherited != null) {
        _activeProvider = inherited;
      } else {
        _ownedProvider = RadioProvider(readAccessToken: auth?.getAccessToken);
        _activeProvider = _ownedProvider;
      }

      _lastAuthUserId = currentUserId;
      _hasObservedAuth = true;

      if (!_activeProvider!.hasLoaded && !_activeProvider!.isLoading) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          unawaited(_activeProvider?.loadStations());
        });
      }
      return;
    }

    if (_hasObservedAuth && _lastAuthUserId != currentUserId) {
      final previous = _lastAuthUserId;
      _lastAuthUserId = currentUserId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final provider = _activeProvider;
        if (provider == null) return;
        if (previous != null && currentUserId == null) {
          provider.clearForSignOut();
        }
        unawaited(provider.loadStations(refresh: provider.hasLoaded));
      });
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _promptController.dispose();
    _promptFocusNode.dispose();
    _scrollController.dispose();
    _ownedProvider?.dispose();
    super.dispose();
  }

  void _syncPulseAnimation(bool shouldPulse) {
    if (shouldPulse && !_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    } else if (!shouldPulse && _pulseController.isAnimating) {
      _pulseController.stop();
      _pulseController.value = 0;
    }
  }

  Future<void> _handleTuneIn(
    RadioProvider provider,
    RadioStationModel station,
  ) async {
    final playerProvider = _maybeRead<PlayerProvider>(context);
    final queueProvider = _maybeRead<QueueProvider>(context);

    final isSameActiveStation =
        provider.activeStation?.id == station.id &&
        playerProvider?.state.currentTrack != null &&
        playerProvider?.state.contextLabel == station.name;

    if (isSameActiveStation && playerProvider != null) {
      await playerProvider.togglePlayPause();
      return;
    }

    final payload = await provider.tuneInStation(station);
    if (!mounted) return;
    if (payload == null) {
      final message = provider.actionErrorMessage;
      if (message != null && message.isNotEmpty) {
        _showFeedbackSnackBar(message, isError: true);
      }
      return;
    }

    if (payload.tracks.isEmpty) {
      _showFeedbackSnackBar(
        'No playable tracks are currently available for "${payload.station.name}".',
        isError: true,
      );
      return;
    }

    if (playerProvider != null) {
      if (playerProvider.queueProvider == null && queueProvider != null) {
        playerProvider.attachCoordinators(queueProvider: queueProvider);
      }
      await playerProvider.playTrack(
        payload.tracks.first,
        queue: payload.tracks,
        queueIndex: 0,
        contextLabel: payload.station.name,
      );
    } else if (queueProvider != null) {
      queueProvider.setQueue(payload.tracks, initialIndex: 0);
    }

    if (!mounted) return;
    _showFeedbackSnackBar(
      'Tuned into ${payload.station.name} (${payload.tracks.length} tracks)',
    );
  }

  Future<void> _handleSynthesizeStation(RadioProvider provider) async {
    final prompt = _promptController.text.trim();
    if (prompt.length < 3) {
      setState(() {
        _promptValidationError =
            'Describe a mood, genre, or texture (at least 3 characters).';
      });
      return;
    }
    if (_promptValidationError != null) {
      setState(() => _promptValidationError = null);
    }

    FocusScope.of(context).unfocus();

    final payload = await provider.createCustomStation(
      prompt: prompt,
      noveltyRatio: _noveltyRatio.round(),
      minBpm: _bpmRange.start.round(),
      maxBpm: _bpmRange.end.round(),
    );
    if (!mounted) return;

    if (payload == null) {
      final message = provider.actionErrorMessage;
      if (message != null && message.isNotEmpty) {
        _showFeedbackSnackBar(message, isError: true);
      }
      return;
    }

    _promptController.clear();

    if (payload.tracks.isNotEmpty) {
      final playerProvider = _maybeRead<PlayerProvider>(context);
      final queueProvider = _maybeRead<QueueProvider>(context);
      if (playerProvider != null) {
        if (playerProvider.queueProvider == null && queueProvider != null) {
          playerProvider.attachCoordinators(queueProvider: queueProvider);
        }
        await playerProvider.playTrack(
          payload.tracks.first,
          queue: payload.tracks,
          queueIndex: 0,
          contextLabel: payload.station.name,
        );
      } else if (queueProvider != null) {
        queueProvider.setQueue(payload.tracks, initialIndex: 0);
      }
    }

    if (!mounted) return;
    _showFeedbackSnackBar(
      'Synthesized "${payload.station.name}" (${payload.tracks.length} tracks)',
    );
  }

  Future<void> _handleDeleteStation(
    RadioProvider provider,
    RadioStationModel station,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _surfaceHigh,
        title: const Text(
          'Delete Custom Station',
          style: TextStyle(color: _textPrimary),
        ),
        content: Text(
          'Remove "${station.name}" from your AI Radio stations?',
          style: const TextStyle(color: _textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: _errorColor,
              foregroundColor: const Color(0xFF690005),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final deleted = await provider.deleteCustomStation(station.id);
    if (!mounted) return;
    if (deleted) {
      _showFeedbackSnackBar('Deleted "${station.name}".');
    } else if (provider.actionErrorMessage != null) {
      _showFeedbackSnackBar(provider.actionErrorMessage!, isError: true);
    }
  }

  void _openStationDetails(RadioStationModel station) {
    Navigator.of(context)
        .pushNamed(RouteNames.radioStation, arguments: station);
  }

  void _focusSynthesizer({String? prefill}) {
    if (prefill != null && prefill.trim().isNotEmpty) {
      _promptController.text = prefill.trim();
      _promptController.selection = TextSelection.fromPosition(
        TextPosition(offset: _promptController.text.length),
      );
    }
    _promptFocusNode.requestFocus();
  }

  void _showFeedbackSnackBar(String message, {bool isError = false}) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: TextStyle(
            color: isError ? const Color(0xFFFFDAD6) : _textPrimary,
          ),
        ),
        backgroundColor: isError ? const Color(0xFF690005) : _surfaceHigh,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = _activeProvider;
    if (provider == null) {
      return const Scaffold(
        backgroundColor: _surfaceCanvas,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final playerProvider = _maybeWatch<PlayerProvider>(context);
    final authProvider = _maybeWatch<AuthProvider>(context);
    final hasActiveTrack = playerProvider?.state.currentTrack != null;

    return AnimatedBuilder(
      animation: provider,
      builder: (context, _) {
        final playbackState = playerProvider?.state;
        final isPlayerPlaying =
            playbackState?.status == PlaybackStatus.playing ||
            playbackState?.status == PlaybackStatus.buffering;
        final activeStation = provider.activeStation;
        final isRadioPlaying =
            activeStation != null &&
            isPlayerPlaying &&
            playbackState?.contextLabel == activeStation.name;

        _syncPulseAnimation(isRadioPlaying || provider.isTuning);

        final categories = provider.categories.isNotEmpty
            ? provider.categories
            : _fallbackCategories;

        final featured = _resolveFeaturedForCategory(provider);
        final curated = provider.curatedStations
            .where((s) => featured == null || s.id != featured.id)
            .toList(growable: false);
        final artists = provider.artistStations;
        final custom = provider.customStations;

        return Scaffold(
          backgroundColor: _surfaceCanvas,
          appBar: _buildAppBar(context, authProvider),
          body: SafeArea(
            top: false,
            child: RefreshIndicator(
              color: _primaryViolet,
              backgroundColor: _surfaceHigh,
              onRefresh: () => provider.loadStations(refresh: true),
              child: ListView(
                key: const Key('ai_radio_scroll_view'),
                controller: _scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
                children: [
                  _buildStatusSubBar(
                    provider: provider,
                    isRadioPlaying: isRadioPlaying,
                    isPlayerPaused:
                        activeStation != null &&
                        playbackState?.status == PlaybackStatus.paused &&
                        playbackState?.contextLabel == activeStation.name,
                  ),
                  const SizedBox(height: 14),
                  _buildEditorialHeader(),
                  if (provider.isSessionExpired) ...[
                    const SizedBox(height: 12),
                    _buildSessionExpiredBanner(context),
                  ],
                  if (provider.actionErrorMessage != null &&
                      provider.actionErrorMessage!.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    _buildActionErrorBanner(context, provider),
                  ],
                  const SizedBox(height: 14),
                  _buildCategoryFilterRow(provider, categories),
                  const SizedBox(height: 18),
                  if (provider.isLoading && !provider.hasLoaded) ...[
                    _buildLoadingSkeleton(),
                  ] else if (provider.errorMessage != null &&
                      provider.stations.isEmpty) ...[
                    AppErrorWidget(
                      message: provider.errorMessage!,
                      onRetry: () => provider.loadStations(),
                    ),
                  ] else ...[
                    if (featured != null) ...[
                      _buildFeaturedHeroCard(
                        provider: provider,
                        station: featured,
                        isActive: activeStation?.id == featured.id,
                        isPlaying:
                            activeStation?.id == featured.id && isRadioPlaying,
                        isTuning: provider.tuningStationId == featured.id,
                        currentTrackTitle:
                            activeStation?.id == featured.id &&
                                playbackState?.currentTrack != null
                            ? '${playbackState!.currentTrack!.title} • ${playbackState.currentTrack!.artistName}'
                            : null,
                      ),
                      const SizedBox(height: 22),
                    ],
                    _buildSynthesizerCard(provider),
                    const SizedBox(height: 22),
                    if (provider.stations.isEmpty) ...[
                      AppEmptyState(
                        icon: Icons.radio_rounded,
                        title: 'No radio stations in this category',
                        subtitle: 'Try another frequency filter or synthesize a custom station from a prompt above.',
                        action: provider.activeCategory != 'all'
                            ? OutlinedButton(
                                onPressed: () => provider.selectCategory('all'),
                                child: const Text('Show All Stations'),
                              )
                            : null,
                      ),
                    ] else ...[
                      if (custom.isNotEmpty) ...[
                        RadioCategorySection(
                          title: 'Your Custom Stations',
                          icon: Icons.auto_awesome_rounded,
                          iconColor: _tertiaryGreen,
                          stations: custom,
                          activeStationId: activeStation?.id,
                          isPlayerPlaying: isRadioPlaying,
                          tuningStationId: provider.tuningStationId,
                          onPlayTap: (s) => _handleTuneIn(provider, s),
                          onStationTap: _openStationDetails,
                          onDeleteTap: (s) => _handleDeleteStation(provider, s),
                        ),
                        const SizedBox(height: 22),
                      ],
                      if (curated.isNotEmpty) ...[
                        RadioCategorySection(
                          title: _sectionTitleForCategory(
                            provider.activeCategory,
                          ),
                          icon: Icons.sensors_rounded,
                          iconColor: _secondaryBlue,
                          stations: curated,
                          activeStationId: activeStation?.id,
                          isPlayerPlaying: isRadioPlaying,
                          tuningStationId: provider.tuningStationId,
                          onPlayTap: (s) => _handleTuneIn(provider, s),
                          onStationTap: _openStationDetails,
                        ),
                        const SizedBox(height: 22),
                      ],
                      if (artists.isNotEmpty) ...[
                        RadioCategorySection(
                          title: 'Artist & Seed Radios',
                          icon: Icons.radio_rounded,
                          iconColor: _primaryViolet,
                          stations: artists,
                          horizontal: provider.activeCategory == 'all',
                          actionLabel: provider.activeCategory == 'all'
                              ? 'View All'
                              : null,
                          onActionTap: provider.activeCategory == 'all'
                              ? () => provider.selectCategory('artist_radio')
                              : null,
                          activeStationId: activeStation?.id,
                          isPlayerPlaying: isRadioPlaying,
                          tuningStationId: provider.tuningStationId,
                          onPlayTap: (s) => _handleTuneIn(provider, s),
                          onStationTap: _openStationDetails,
                        ),
                      ],
                    ],
                  ],
                ],
              ),
            ),
          ),
          bottomNavigationBar: hasActiveTrack
              ? const SafeArea(top: false, child: MiniPlayer(floating: true))
              : null,
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar(
    BuildContext context,
    AuthProvider? authProvider,
  ) {
    final canPop = Navigator.of(context).canPop();
    final isSignedIn = authProvider?.isAuthenticated ?? false;

    return AppBar(
      backgroundColor: _surfaceCanvas,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      automaticallyImplyLeading: false,
      titleSpacing: canPop ? 4 : 16,
      leading: canPop
          ? IconButton(
              tooltip: 'Back',
              icon: const Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 19,
                color: _textPrimary,
              ),
              onPressed: () => Navigator.of(context).pop(),
            )
          : null,
      title: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: _surfaceContainer,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _borderColor),
            ),
            child: const Icon(
              Icons.graphic_eq_rounded,
              color: _primaryViolet,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Cadence',
                style: TextStyle(
                  fontFamily: AppFonts.display,
                  color: _textPrimary,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  height: 1.05,
                ),
              ),
              Text(
                'AI RADIO',
                style: TextStyle(
                  fontFamily: AppFonts.interactive,
                  color: _textSecondary,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                ),
              ),
            ],
          ),
        ],
      ),
      actions: [
        IconButton(
          tooltip: 'Search catalog',
          onPressed: () => Navigator.of(context).pushNamed(RouteNames.search),
          icon: const Icon(Icons.search_rounded, color: _textSecondary),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Tooltip(
            message: isSignedIn ? 'Profile' : 'Sign In',
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => Navigator.of(
                context,
              ).pushNamed(isSignedIn ? RouteNames.profile : RouteNames.signIn),
              child: Container(
                width: 32,
                height: 32,
                decoration: const BoxDecoration(
                  color: _primaryViolet,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.person_rounded,
                  size: 18,
                  color: _onPrimary,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStatusSubBar({
    required RadioProvider provider,
    required bool isRadioPlaying,
    required bool isPlayerPaused,
  }) {
    final activeStation = provider.activeStation;
    final String statusLabel;
    final String detailText;
    final String badgeText;
    final Color accentColor;

    if (provider.isTuning) {
      statusLabel = 'TUNING STREAM';
      detailText = 'Resolving catalog queue...';
      badgeText = 'SYNCING';
      accentColor = _primaryViolet;
    } else if (isRadioPlaying && activeStation != null) {
      statusLabel = 'BROADCAST ACTIVE';
      detailText = activeStation.name;
      badgeText = 'LIVE';
      accentColor = _tertiaryGreen;
    } else if (isPlayerPaused && activeStation != null) {
      statusLabel = 'STATION PAUSED';
      detailText = activeStation.name;
      badgeText = 'PAUSED';
      accentColor = _secondaryBlue;
    } else {
      statusLabel = 'CADENCE RADIO';
      detailText = provider.stations.isNotEmpty
          ? '${provider.stations.length} stations ready'
          : 'Continuous catalog streams';
      badgeText = 'READY';
      accentColor = _primaryViolet;
    }

    return Container(
      key: const Key('ai_radio_status_bar'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: _surfaceLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _borderColor.withValues(alpha: 0.7)),
      ),
      child: Row(
        children: [
          AnimatedBuilder(
            animation: _pulseController,
            builder: (context, _) {
              final pulsing = isRadioPlaying || provider.isTuning;
              final haloAlpha = pulsing
                  ? 0.14 + (_pulseController.value * 0.28)
                  : 0.0;
              return SizedBox(
                width: 20,
                height: 20,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (pulsing)
                      Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: accentColor.withValues(alpha: haloAlpha),
                        ),
                      ),
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: accentColor,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Row(
              children: [
                Text(
                  statusLabel,
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    color: accentColor,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Text('•', style: TextStyle(color: _outline)),
                ),
                Expanded(
                  child: Text(
                    detailText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: AppFonts.interactive,
                      color: _textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: _surfaceVariant,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.sensors_rounded, size: 13, color: accentColor),
                const SizedBox(width: 4),
                Text(
                  badgeText,
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    color: accentColor,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEditorialHeader() {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                'Harmonic AI Radio',
                style: TextStyle(
                  fontFamily: AppFonts.display,
                  color: _textPrimary,
                  fontSize: 25,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                ),
              ),
            ),
            SizedBox(width: 8),
            Icon(Icons.podcasts_rounded, color: _primaryViolet, size: 22),
          ],
        ),
        SizedBox(height: 4),
        Text(
          'Continuous AI-curated channels, artist radios, and prompt-seeded streams built from your Cadence catalog.',
          style: TextStyle(
            fontFamily: AppFonts.primary,
            color: _textSecondary,
            fontSize: 12.5,
            height: 1.4,
          ),
        ),
      ],
    );
  }

  Widget _buildCategoryFilterRow(
    RadioProvider provider,
    List<RadioCategorySummary> categories,
  ) {
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: categories.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final category = categories[index];
          final isSelected = provider.activeCategory == category.key;
          final label = category.count > 0
              ? '${category.label} (${category.count})'
              : category.label;

          return Material(
            color: isSelected ? _primaryViolet : _surfaceContainer,
            borderRadius: BorderRadius.circular(999),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: Key('radio_category_chip_${category.key}'),
              onTap: () => provider.selectCategory(category.key),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 13),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: isSelected
                        ? _primaryViolet
                        : _borderColor.withValues(alpha: 0.7),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _categoryChipIcon(category.key),
                      size: 15,
                      color: isSelected
                          ? _onPrimary
                          : _categoryChipIconColor(category.key),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      label,
                      style: TextStyle(
                        fontFamily: AppFonts.interactive,
                        color: isSelected ? _onPrimary : _textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildFeaturedHeroCard({
    required RadioProvider provider,
    required RadioStationModel station,
    required bool isActive,
    required bool isPlaying,
    required bool isTuning,
    String? currentTrackTitle,
  }) {
    final bpmLabel = station.bpmRangeLabel;
    final trackCount = station.resolvedTrackCount;

    return Container(
      key: Key('featured_radio_card_${station.id}'),
      decoration: BoxDecoration(
        color: _surfaceHigh,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isActive
              ? _primaryViolet.withValues(alpha: 0.6)
              : _borderColor,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.36),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            top: -54,
            right: -46,
            child: IgnorePointer(
              child: Container(
                width: 170,
                height: 170,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: <Color>[
                      _primaryContainer.withValues(alpha: 0.24),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -60,
            left: -46,
            child: IgnorePointer(
              child: Container(
                width: 170,
                height: 170,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: <Color>[
                      _secondaryBlue.withValues(alpha: 0.16),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _primaryViolet.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.stream_rounded,
                            size: 13,
                            color: _primaryViolet,
                          ),
                          SizedBox(width: 5),
                          Text(
                            'FEATURED STATION',
                            style: TextStyle(
                              fontFamily: AppFonts.interactive,
                              color: _primaryViolet,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (bpmLabel != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _surfaceLowest.withValues(alpha: 0.78),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          bpmLabel,
                          style: const TextStyle(
                            fontFamily: AppFonts.interactive,
                            color: _tertiaryGreen,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    const Spacer(),
                    Tooltip(
                      message: 'Seed a custom station from this vibe',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => _focusSynthesizer(
                          prefill: station.seedPrompt ?? station.name,
                        ),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: _surfaceLowest.withValues(alpha: 0.78),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.tune_rounded,
                            size: 19,
                            color: _textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                InkWell(
                  key: Key('featured_radio_details_link_${station.id}'),
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => _openStationDetails(station),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        station.name,
                        style: const TextStyle(
                          fontFamily: AppFonts.display,
                          color: _textPrimary,
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                        ),
                      ),
                      if (station.description != null &&
                          station.description!.trim().isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text(
                          station.description!.trim(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: AppFonts.primary,
                            color: _textSecondary,
                            fontSize: 12.5,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _buildSpectrumPreview(
                  station: station,
                  isPlaying: isPlaying,
                  currentTrackTitle: currentTrackTitle,
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Material(
                      color: _primaryViolet,
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        key: const Key('featured_station_play_button'),
                        onTap: isTuning
                            ? null
                            : () => _handleTuneIn(provider, station),
                        child: SizedBox(
                          width: 52,
                          height: 52,
                          child: Center(
                            child: isTuning
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.4,
                                      color: _onPrimary,
                                    ),
                                  )
                                : Icon(
                                    isActive && isPlaying
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                    size: 30,
                                    color: _onPrimary,
                                  ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isTuning
                                ? 'Tuning Station...'
                                : (isActive && isPlaying
                                      ? 'Pause Broadcast'
                                      : 'Tune In Now'),
                            style: const TextStyle(
                              fontFamily: AppFonts.primary,
                              color: _textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            trackCount > 0
                                ? '$trackCount playable ${trackCount == 1 ? 'track' : 'tracks'}'
                                : station.displayCategoryLabel,
                            style: const TextStyle(
                              fontFamily: AppFonts.primary,
                              color: _textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Material(
                      color: _surfaceContainer,
                      borderRadius: BorderRadius.circular(12),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        key: const Key('featured_seed_prompt_button'),
                        onTap: () => _focusSynthesizer(
                          prefill: station.seedPrompt ?? station.name,
                        ),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.auto_awesome_rounded,
                                size: 16,
                                color: _primaryViolet,
                              ),
                              SizedBox(width: 6),
                              Text(
                                'Seed Prompt',
                                style: TextStyle(
                                  fontFamily: AppFonts.interactive,
                                  color: _textPrimary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSpectrumPreview({
    required RadioStationModel station,
    required bool isPlaying,
    String? currentTrackTitle,
  }) {
    const baseHeights = <double>[
      0.32,
      0.56,
      0.80,
      0.64,
      0.88,
      0.96,
      0.72,
      0.48,
      0.86,
      0.78,
      0.56,
      0.70,
      0.86,
      0.62,
      0.42,
      0.28,
    ];
    final tag = (station.tagLabel?.trim().isNotEmpty == true)
        ? station.tagLabel!.trim()
        : station.displayCategoryLabel;
    final footerText = currentTrackTitle != null
        ? 'Now Playing: $currentTrackTitle'
        : (station.genres.isNotEmpty
              ? 'Palette: ${station.genres.take(3).join(' • ')}'
              : 'Catalog rotation ready');

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _surfaceLowest.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(
                Icons.graphic_eq_rounded,
                size: 14,
                color: _primaryViolet,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  tag,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: AppFonts.interactive,
                    color: _primaryViolet,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                station.resolvedTrackCount > 0
                    ? '${station.resolvedTrackCount} tracks'
                    : 'AI Queue',
                style: const TextStyle(
                  fontFamily: AppFonts.interactive,
                  color: _outline,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 36,
            child: AnimatedBuilder(
              animation: _pulseController,
              builder: (context, _) {
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: List<Widget>.generate(baseHeights.length, (i) {
                    final waveOffset = isPlaying
                        ? (((i.isEven ? 1 : -1) *
                              (_pulseController.value - 0.5) *
                              0.26))
                        : 0.0;
                    final factor = (baseHeights[i] + waveOffset).clamp(
                      0.18,
                      1.0,
                    );
                    final Color barColor;
                    if (i == 7) {
                      barColor = _tertiaryGreen;
                    } else if (i == 3 || i == 4 || i == 9 || i == 12) {
                      barColor = _secondaryBlue;
                    } else {
                      barColor = _primaryViolet.withValues(
                        alpha: isPlaying ? 0.92 : 0.62,
                      );
                    }
                    return Container(
                      width: 6,
                      height: 36 * factor,
                      decoration: BoxDecoration(
                        color: barColor,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    );
                  }),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  footerText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: AppFonts.primary,
                    color: _textSecondary,
                    fontSize: 11,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                isPlaying ? 'STREAMING' : 'CONTINUOUS',
                style: TextStyle(
                  fontFamily: AppFonts.interactive,
                  color: isPlaying ? _tertiaryGreen : _primaryViolet,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSynthesizerCard(RadioProvider provider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Row(
          children: [
            Icon(Icons.auto_awesome_rounded, color: _primaryViolet, size: 20),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'AI Station Synthesizer',
                style: TextStyle(
                  fontFamily: AppFonts.primary,
                  color: _textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              'PROMPT RADIO',
              style: TextStyle(
                fontFamily: AppFonts.interactive,
                color: _primaryViolet,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.0,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _surfaceContainer,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _borderColor.withValues(alpha: 0.8)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Harmonic Prompt Descriptor',
                style: TextStyle(
                  fontFamily: AppFonts.interactive,
                  color: _textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('ai_radio_prompt_input'),
                controller: _promptController,
                focusNode: _promptFocusNode,
                textInputAction: TextInputAction.done,
                style: const TextStyle(
                  fontFamily: AppFonts.primary,
                  color: _textPrimary,
                  fontSize: 14,
                ),
                onChanged: (_) {
                  if (_promptValidationError != null) {
                    setState(() => _promptValidationError = null);
                  }
                },
                onSubmitted: (_) => _handleSynthesizeStation(provider),
                decoration: InputDecoration(
                  hintText: 'e.g., Chill late-night synthwave mixed with ambient lo-fi...',
                  hintStyle: const TextStyle(color: _outline, fontSize: 13),
                  filled: true,
                  fillColor: _surfaceLow,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  suffixIcon: const Icon(
                    Icons.auto_awesome_rounded,
                    color: _outline,
                    size: 19,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                      color: _primaryViolet,
                      width: 1.2,
                    ),
                  ),
                ),
              ),
              if (_promptValidationError != null) ...[
                const SizedBox(height: 6),
                Text(
                  _promptValidationError!,
                  key: const Key('ai_radio_prompt_error'),
                  style: const TextStyle(
                    fontFamily: AppFonts.interactive,
                    color: _errorColor,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
                      decoration: BoxDecoration(
                        color: _surfaceLow,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Discovery',
                                style: TextStyle(
                                  fontFamily: AppFonts.interactive,
                                  color: _textSecondary,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                '${_noveltyRatio.round()}%',
                                style: const TextStyle(
                                  fontFamily: AppFonts.interactive,
                                  color: _primaryViolet,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 3,
                              activeTrackColor: _primaryViolet,
                              inactiveTrackColor: _surfaceVariant,
                              thumbColor: _primaryViolet,
                              thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 6,
                              ),
                              overlayShape: const RoundSliderOverlayShape(
                                overlayRadius: 12,
                              ),
                            ),
                            child: Slider(
                              key: const Key('ai_radio_novelty_slider'),
                              value: _noveltyRatio,
                              min: 0,
                              max: 100,
                              divisions: 20,
                              onChanged: (value) =>
                                  setState(() => _noveltyRatio = value),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
                      decoration: BoxDecoration(
                        color: _surfaceLow,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Tempo',
                                style: TextStyle(
                                  fontFamily: AppFonts.interactive,
                                  color: _textSecondary,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                '${_bpmRange.start.round()}–${_bpmRange.end.round()}',
                                style: const TextStyle(
                                  fontFamily: AppFonts.interactive,
                                  color: _secondaryBlue,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 3,
                              activeTrackColor: _secondaryBlue,
                              inactiveTrackColor: _surfaceVariant,
                              thumbColor: _secondaryBlue,
                              rangeThumbShape: const RoundRangeSliderThumbShape(
                                enabledThumbRadius: 6,
                              ),
                              overlayShape: const RoundSliderOverlayShape(
                                overlayRadius: 12,
                              ),
                            ),
                            child: RangeSlider(
                              key: const Key('ai_radio_bpm_slider'),
                              values: _bpmRange,
                              min: 60,
                              max: 180,
                              divisions: 24,
                              onChanged: (values) =>
                                  setState(() => _bpmRange = values),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 48,
                child: FilledButton.icon(
                  key: const Key('ai_radio_synthesize_button'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _primaryViolet,
                    foregroundColor: _onPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: provider.isCreating
                      ? null
                      : () => _handleSynthesizeStation(provider),
                  icon: provider.isCreating
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: _onPrimary,
                          ),
                        )
                      : const Icon(Icons.bolt_rounded, size: 20),
                  label: Text(
                    provider.isCreating
                        ? 'Synthesizing Station...'
                        : 'Synthesize Custom Station',
                    style: const TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSessionExpiredBanner(BuildContext context) {
    return Container(
      key: const Key('ai_radio_session_expired_banner'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF3A1D28),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _errorColor.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          const Icon(Icons.lock_clock_rounded, color: _errorColor, size: 20),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Your session expired. Sign in again to access or create private radio stations.',
              style: TextStyle(color: _textPrimary, fontSize: 12),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pushNamed(RouteNames.signIn),
            child: const Text('Sign In'),
          ),
        ],
      ),
    );
  }

  Widget _buildActionErrorBanner(BuildContext context, RadioProvider provider) {
    final message = provider.actionErrorMessage!;
    final suggestsSignIn = message.toLowerCase().contains('sign in');
    return Container(
      key: const Key('ai_radio_action_error_banner'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _errorColor.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: _errorColor, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: _textPrimary, fontSize: 12),
            ),
          ),
          if (suggestsSignIn)
            TextButton(
              onPressed: () =>
                  Navigator.of(context).pushNamed(RouteNames.signIn),
              child: const Text('Sign In'),
            ),
        ],
      ),
    );
  }

  Widget _buildLoadingSkeleton() {
    return Column(
      key: const Key('ai_radio_loading'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 210,
          decoration: BoxDecoration(
            color: _surfaceContainer,
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        const SizedBox(height: 16),
        ...List<Widget>.generate(
          3,
          (_) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Container(
              height: 92,
              decoration: BoxDecoration(
                color: _surfaceContainer,
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
      ],
    );
  }

  RadioStationModel? _resolveFeaturedForCategory(RadioProvider provider) {
    final featured = provider.featuredStation;
    if (featured == null) return null;
    if (provider.activeCategory == 'all') return featured;
    if (featured.category == provider.activeCategory) return featured;
    return null;
  }

  String _sectionTitleForCategory(String categoryKey) {
    switch (categoryKey) {
      case 'focus':
        return 'Focus & Ambient Frequencies';
      case 'generative':
        return 'Live Generative Channels';
      default:
        return 'Curated Neural Frequencies';
    }
  }

  IconData _categoryChipIcon(String key) {
    switch (key) {
      case 'all':
        return Icons.all_inclusive_rounded;
      case 'curated':
        return Icons.psychology_rounded;
      case 'artist_radio':
        return Icons.radio_rounded;
      case 'focus':
        return Icons.self_improvement_rounded;
      case 'generative':
        return Icons.waves_rounded;
      case 'custom':
        return Icons.auto_awesome_rounded;
      default:
        return Icons.sensors_rounded;
    }
  }

  Color _categoryChipIconColor(String key) {
    switch (key) {
      case 'artist_radio':
        return _secondaryBlue;
      case 'focus':
      case 'custom':
        return _tertiaryGreen;
      default:
        return _primaryViolet;
    }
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
}
