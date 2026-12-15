import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/duration_utils.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/widgets/mini_player.dart';
import '../models/listening_insights_model.dart';
import '../providers/insights_provider.dart';
import '../widgets/listening_chart.dart';
import '../widgets/listening_stat_card.dart';

/// Cadence AI Listening Insights screen (SRS Screen 22, FR-AN-01) matching
/// Stitch `cadence_ai_listening_insights` and `DESIGN.md`.
///
/// Displays strictly user-specific, backend-aggregated listening statistics,
/// 24-hour circadian and daily activity charts, genre spectrum, top artists,
/// top tracks, user AI Studio prompt tags, and JSON profile export. Avoids
/// unsupported medical/biometric claims per SRS Screen 22 & §12.2.
class ListeningInsightsScreen extends StatefulWidget {
  const ListeningInsightsScreen({
    super.key,
    this.provider,
    this.playerProvider,
  });

  /// Optional provider overrides for route-level injection or widget testing.
  final InsightsProvider? provider;
  final PlayerProvider? playerProvider;

  @override
  State<ListeningInsightsScreen> createState() =>
      _ListeningInsightsScreenState();
}

class _ListeningInsightsScreenState extends State<ListeningInsightsScreen> {
  static const Color _bgDark = Color(0xFF13121C);
  static const Color _surfaceLowest = Color(0xFF0D0D16);
  static const Color _surfaceLow = Color(0xFF1B1B24);
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _surfaceHighest = Color(0xFF34343E);
  static const Color _borderSubtle = Color(0xFF2E2E3F);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _primaryContainer = Color(0xFFA078FF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _electricBlue = Color(0xFFADC6FF);
  static const Color _signalGreen = Color(0xFF4AE176);
  static const Color _errorRose = Color(0xFFFFB4AB);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _textMuted = Color(0xFF958EA0);

  InsightsProvider? _ownedProvider;
  InsightsProvider? _activeProvider;
  String? _lastObservedUserId;
  bool _hasObservedAuth = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = _maybeWatch<AuthProvider>(context);
    final currentUserId = auth?.user?.id;

    if (_activeProvider == null) {
      final inherited = _maybeRead<InsightsProvider>(context);
      if (widget.provider != null) {
        _activeProvider = widget.provider;
      } else if (inherited != null) {
        _activeProvider = inherited;
      } else {
        _ownedProvider = InsightsProvider(
          readAccessToken: auth?.getAccessToken,
        );
        _activeProvider = _ownedProvider;
      }
      _lastObservedUserId = currentUserId;
      _hasObservedAuth = auth != null;

      final provider = _activeProvider!;
      if (!provider.hasLoadedOnce && !provider.isLoading) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) provider.loadInsights();
        });
      }
      return;
    }

    // Strictly isolate insights when signed-in user changes or signs out.
    if (_hasObservedAuth && currentUserId != _lastObservedUserId) {
      _lastObservedUserId = currentUserId;
      final provider = _activeProvider!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (currentUserId == null || currentUserId.isEmpty) {
          provider.clearForSignOut();
        } else {
          provider.loadInsights();
        }
      });
    }
  }

  @override
  void dispose() {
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

  PlayerProvider? _resolvePlayer(BuildContext context) =>
      widget.playerProvider ?? _maybeWatch<PlayerProvider>(context);

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _shareSummary(ListeningInsightsModel insights) async {
    final topGenre = insights.topGenres.isNotEmpty
        ? insights.topGenres.first
        : 'Mixed';
    final topArtist = insights.topArtists.isNotEmpty
        ? insights.topArtists.first.name
        : 'Various Artists';
    final summary =
        'Cadence AI Listening Insights (${insights.period.label}): '
        '${insights.formattedTotalDuration} listened across ${insights.totalPlays} plays '
        '(${insights.sessionsCount} sessions). Top genre: $topGenre • Top artist: $topArtist.';
    await Clipboard.setData(ClipboardData(text: summary));
    _showSnack('Copied listening summary to clipboard.');
  }

  Future<void> _exportJson(InsightsProvider provider) async {
    final jsonText = await provider.exportInsightsJson();
    if (jsonText == null || !mounted) return;
    await Clipboard.setData(ClipboardData(text: jsonText));
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: _surfaceContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
            side: const BorderSide(color: _borderSubtle),
          ),
          title: Text(
            'Exported Listening Profile (.json)',
            style: AppTextStyles.titleLarge.copyWith(color: _textPrimary),
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Copied to clipboard. Below is your user-scoped listening data export:',
                  style: AppTextStyles.bodySmall.copyWith(
                    color: _textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 240),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _surfaceLowest,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: _borderSubtle),
                    ),
                    child: SingleChildScrollView(
                      child: SelectableText(
                        jsonText,
                        key: const Key('insights_export_json_preview'),
                        style: AppTextStyles.bodySmall.copyWith(
                          color: _primaryViolet,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Done'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _playTopTrack(
    TopTrackInsight trackInsight,
    List<TopTrackInsight> allTopTracks,
  ) async {
    final player = widget.playerProvider ?? _maybeRead<PlayerProvider>(context);
    if (player == null) {
      _showSnack('Audio player is unavailable in this view.');
      return;
    }
    final queue = allTopTracks
        .where((t) => t.audioUrl.trim().isNotEmpty)
        .map((t) => t.toTrackModel())
        .toList(growable: false);
    final idx = queue.indexWhere((t) => t.id == trackInsight.trackId);
    if (idx >= 0) {
      await player.playTrack(
        queue[idx],
        queue: queue,
        queueIndex: idx,
        contextLabel: 'Listening Insights Top Tracks',
      );
    } else {
      await player.playTrack(
        trackInsight.toTrackModel(),
        contextLabel: 'Listening Insights Top Tracks',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = _activeProvider!;
    final player = _resolvePlayer(context);
    final listenables = <Listenable>[provider, ?player];

    return ListenableBuilder(
      listenable: Listenable.merge(listenables),
      builder: (context, _) {
        final insights = provider.insights;
        final activeTrackId = player?.state.currentTrack?.id;

        return Scaffold(
          backgroundColor: _bgDark,
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                _buildTopBar(provider, insights),
                Expanded(
                  child: RefreshIndicator(
                    color: _primaryViolet,
                    backgroundColor: _surfaceContainer,
                    onRefresh: provider.loadInsights,
                    child: CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 6, 16, 96),
                          sliver: SliverList(
                            delegate: SliverChildListDelegate([
                              _buildSubheaderBar(insights),
                              const SizedBox(height: 12),
                              _buildPeriodTabs(provider),
                              if (provider.errorMessage != null) ...[
                                const SizedBox(height: 12),
                                _InsightsBanner(
                                  message: provider.errorMessage!,
                                  isError: true,
                                  onDismiss: provider.clearMessages,
                                ),
                              ] else if (provider.statusMessage != null) ...[
                                const SizedBox(height: 12),
                                _InsightsBanner(
                                  message: provider.statusMessage!,
                                  isError: false,
                                  onDismiss: provider.clearMessages,
                                ),
                              ],
                              const SizedBox(height: 16),
                              if (provider.isUnauthenticated ||
                                  provider.isSessionExpired)
                                _buildSignInGate(provider.isSessionExpired)
                              else if (provider.isLoading && insights == null)
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 56),
                                  child: Center(
                                    child: CircularProgressIndicator(
                                      color: _primaryViolet,
                                    ),
                                  ),
                                )
                              else if (insights == null)
                                _buildRetryState(provider)
                              else if (!insights.hasListeningData) ...[
                                _buildExecutiveSummaryCard(insights),
                                const SizedBox(height: 16),
                                _buildEmptyHistoryCard(insights.period),
                              ] else ...[
                                _buildExecutiveSummaryCard(insights),
                                const SizedBox(height: 16),
                                _buildCircadianCard(provider, insights),
                                const SizedBox(height: 16),
                                _buildDailyTrendCard(insights),
                                const SizedBox(height: 16),
                                _buildGenreSpectrumCard(insights),
                                const SizedBox(height: 16),
                                _buildListeningHighlightsCard(insights),
                                const SizedBox(height: 16),
                                _buildTopArtistsCard(insights),
                                if (insights.topTracks.isNotEmpty) ...[
                                  const SizedBox(height: 16),
                                  _buildTopTracksCard(insights, activeTrackId),
                                ],
                                const SizedBox(height: 16),
                                _buildPromptMemoryCard(insights),
                                const SizedBox(height: 18),
                                _buildActionButtons(provider),
                              ],
                            ]),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SafeArea(top: false, child: MiniPlayer(floating: true)),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTopBar(
    InsightsProvider provider,
    ListeningInsightsModel? insights,
  ) {
    final canPop = Navigator.of(context).canPop();
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 12, 4),
      child: Row(
        children: [
          if (canPop)
            IconButton(
              tooltip: 'Go Back',
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(
                Icons.arrow_back_rounded,
                color: _textPrimary,
                size: 22,
              ),
            )
          else
            const Padding(
              padding: EdgeInsets.all(10),
              child: Icon(
                Icons.insights_rounded,
                color: _primaryViolet,
                size: 22,
              ),
            ),
          Expanded(
            child: Text(
              'Listening Insights',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.headlineSmall.copyWith(
                fontFamily: AppFonts.display,
                color: _textPrimary,
                fontSize: 22,
              ),
            ),
          ),
          PopupMenuButton<String>(
            key: const Key('insights_overflow_menu'),
            tooltip: 'More Options',
            icon: const Icon(Icons.more_vert_rounded, color: _textSecondary),
            color: _surfaceHigh,
            onSelected: (value) {
              switch (value) {
                case 'refresh':
                  provider.loadInsights();
                case 'export':
                  _exportJson(provider);
                case 'ai_playlist':
                  Navigator.of(context)
                      .pushNamed(RouteNames.aiPlaylistGenerator);
              }
            },
            itemBuilder: (context) => const <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                value: 'refresh',
                child: Row(
                  children: [
                    Icon(Icons.refresh_rounded, size: 18),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Refresh Insights',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuItem<String>(
                value: 'export',
                child: Row(
                  children: [
                    Icon(Icons.file_download_outlined, size: 18),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Export Profile (.json)',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuItem<String>(
                value: 'ai_playlist',
                child: Row(
                  children: [
                    Icon(Icons.auto_fix_high_rounded, size: 18),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'AI Playlist Generator',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          InkWell(
            onTap: () => Navigator.of(context).pushNamed(RouteNames.profile),
            borderRadius: BorderRadius.circular(999),
            child: Container(
              width: 34,
              height: 34,
              decoration: const BoxDecoration(
                color: _primaryViolet,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.person_rounded,
                color: _onPrimary,
                size: 18,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubheaderBar(ListeningInsightsModel? insights) {
    final canShare = insights != null && insights.hasListeningData;
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: canShare ? _signalGreen : _textMuted,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'PERSONAL LISTENING ANALYTICS',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.labelSmall.copyWith(
              color: _textSecondary,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
          ),
        ),
        const SizedBox(width: 8),
        InkWell(
          key: const Key('insights_share_button'),
          onTap: canShare ? () => _shareSummary(insights) : null,
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: _surfaceHigh,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.ios_share_rounded,
                  size: 15,
                  color: canShare ? _primaryViolet : _textMuted,
                ),
                const SizedBox(width: 5),
                Text(
                  'Share',
                  style: AppTextStyles.labelMedium.copyWith(
                    color: canShare ? _textPrimary : _textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPeriodTabs(InsightsProvider provider) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: _surfaceLow,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      ),
      child: Row(
        children: InsightsPeriod.values.map((period) {
          final selected = provider.selectedPeriod == period;
          return Expanded(
            child: InkWell(
              key: Key('insights_period_${period.apiValue}'),
              onTap: () => provider.setPeriod(period),
              borderRadius: BorderRadius.circular(8),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: selected ? _surfaceHighest : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                ),
                alignment: Alignment.center,
                child: Text(
                  period.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.labelMedium.copyWith(
                    color: selected ? _primaryViolet : _textSecondary,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildExecutiveSummaryCard(ListeningInsightsModel insights) {
    return Container(
      key: const Key('insights_executive_card'),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
        border: Border.all(color: _borderSubtle),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'LISTENING PROFILE',
                      style: AppTextStyles.labelSmall.copyWith(
                        color: _primaryViolet,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.0,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Acoustic Summary',
                      style: AppTextStyles.headlineSmall.copyWith(
                        fontFamily: AppFonts.display,
                        color: _textPrimary,
                        fontSize: 22,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: _primaryContainer.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.graphic_eq_rounded,
                  color: _primaryViolet,
                  size: 20,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: ListeningStatCard(
                  label: 'Track Diversity',
                  value: '${insights.discoveryDiversityPercent}%',
                  unit: 'Unique',
                  progress: insights.discoveryDiversityPercent / 100.0,
                  accentColor: _signalGreen,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ListeningStatCard(
                  label: 'Average Tempo',
                  value: insights.averageBpm != null
                      ? '${insights.averageBpm}'
                      : '—',
                  unit: 'BPM',
                  caption: 'Peak: ${insights.peakWindowLabel}',
                  accentColor: _primaryViolet,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: _surfaceLowest.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.history_rounded,
                  size: 16,
                  color: _electricBlue,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${insights.formattedTotalDuration} Total',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: _textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  '${insights.totalPlays} Plays',
                  style: AppTextStyles.bodySmall.copyWith(
                    color: _textSecondary,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '${insights.sessionsCount} Sessions',
                  style: AppTextStyles.bodySmall.copyWith(
                    color: _textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCircadianCard(
    InsightsProvider provider,
    ListeningInsightsModel insights,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
        border: Border.all(color: _borderSubtle),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Circadian Listening Arc',
                      style: AppTextStyles.titleMedium.copyWith(
                        color: _textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Hourly playback volume & average tempo across 24 hours',
                      style: AppTextStyles.bodySmall.copyWith(
                        color: _textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _primaryViolet.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '24-Hour Cycle',
                  style: AppTextStyles.labelSmall.copyWith(
                    color: _primaryViolet,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ListeningChart(
            hourlyActivity: insights.hourlyActivity,
            selectedHour: provider.selectedHour,
            onHourChanged: provider.setSelectedHour,
          ),
        ],
      ),
    );
  }

  Widget _buildDailyTrendCard(ListeningInsightsModel insights) {
    return Container(
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
        border: Border.all(color: _borderSubtle),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Daily Listening Trend',
                  style: AppTextStyles.titleMedium.copyWith(
                    color: _textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '${insights.activeDaysCount} Active ${insights.activeDaysCount == 1 ? 'Day' : 'Days'}',
                style: AppTextStyles.labelSmall.copyWith(color: _textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ListeningChart(dailyActivity: insights.dailyActivity),
        ],
      ),
    );
  }

  Widget _buildGenreSpectrumCard(ListeningInsightsModel insights) {
    const barColors = <Color>[
      _primaryViolet,
      _electricBlue,
      _signalGreen,
      _textMuted,
      _primaryContainer,
      Color(0xFF60A5FA),
    ];

    return Container(
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
        border: Border.all(color: _borderSubtle),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Acoustic Genre Spectrum',
                  style: AppTextStyles.titleMedium.copyWith(
                    color: _textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                'Top Density',
                style: AppTextStyles.labelSmall.copyWith(color: _textMuted),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (insights.genreBreakdown.isEmpty)
            Text(
              'Play more tracks with genre tags to build your spectrum.',
              style: AppTextStyles.bodySmall.copyWith(color: _textMuted),
            )
          else
            ...List<Widget>.generate(insights.genreBreakdown.length, (idx) {
              final item = insights.genreBreakdown[idx];
              final color = barColors[idx % barColors.length];
              return Padding(
                padding: EdgeInsets.only(
                  bottom: idx == insights.genreBreakdown.length - 1 ? 0 : 12,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.genre,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.bodySmall.copyWith(
                              color: _textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${item.percentage}% • ${item.minutes}m',
                          style: AppTextStyles.labelSmall.copyWith(
                            color: color,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: (item.percentage / 100.0).clamp(0.0, 1.0),
                        minHeight: 7,
                        backgroundColor: _surfaceHigh,
                        valueColor: AlwaysStoppedAnimation<Color>(color),
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildListeningHighlightsCard(ListeningInsightsModel insights) {
    final avgSessionMinutes = insights.sessionsCount > 0
        ? (insights.totalMinutesListened / insights.sessionsCount).round()
        : 0;
    return Container(
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
        border: Border.all(color: _borderSubtle),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.auto_graph_rounded,
                color: _electricBlue,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Listening Pattern Highlights',
                  style: AppTextStyles.titleMedium.copyWith(
                    color: _textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _HighlightRow(
            icon: Icons.schedule_rounded,
            accentColor: _primaryViolet,
            title: 'Peak Listening Window',
            badge: insights.peakWindowLabel,
            description:
                'Averaged ~$avgSessionMinutes min per listening session across ${insights.sessionsCount} ${insights.sessionsCount == 1 ? 'session' : 'sessions'}.',
          ),
          const SizedBox(height: 10),
          _HighlightRow(
            icon: Icons.favorite_rounded,
            accentColor: _signalGreen,
            title: '${insights.uniqueTracksCount} Unique Tracks Explored',
            badge: '${insights.likedTracksCount} Liked',
            description:
                'Spanning ${insights.uniqueArtistsCount} ${insights.uniqueArtistsCount == 1 ? 'artist' : 'artists'} over ${insights.activeDaysCount} active ${insights.activeDaysCount == 1 ? 'day' : 'days'}.',
          ),
        ],
      ),
    );
  }

  Widget _buildTopArtistsCard(ListeningInsightsModel insights) {
    return Container(
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
        border: Border.all(color: _borderSubtle),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Top Sonic Signatures',
                  style: AppTextStyles.titleMedium.copyWith(
                    color: _textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                'TOP ARTISTS',
                style: AppTextStyles.labelSmall.copyWith(
                  color: _primaryViolet,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.9,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (insights.topArtists.isEmpty)
            Text(
              'No artist listening stats recorded in this period yet.',
              style: AppTextStyles.bodySmall.copyWith(color: _textMuted),
            )
          else
            ...List<Widget>.generate(insights.topArtists.length, (idx) {
              final artist = insights.topArtists[idx];
              final rank = (idx + 1).toString().padLeft(2, '0');
              final hasArt =
                  artist.artworkUrl != null &&
                  artist.artworkUrl!.trim().startsWith('http');
              return Padding(
                padding: EdgeInsets.only(
                  bottom: idx == insights.topArtists.length - 1 ? 0 : 8,
                ),
                child: Material(
                  color: _surfaceHigh,
                  borderRadius: BorderRadius.circular(10),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: artist.artistId.isEmpty
                        ? null
                        : () => Navigator.of(context).pushNamed(
                            RouteNames.artistProfile,
                            arguments: artist.artistId,
                          ),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 24,
                            child: Text(
                              rank,
                              style: AppTextStyles.labelMedium.copyWith(
                                color: _textSecondary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: _surfaceHighest,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: hasArt
                                ? Image.network(
                                    artist.artworkUrl!,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => const Icon(
                                      Icons.person_rounded,
                                      color: _primaryViolet,
                                    ),
                                  )
                                : const Icon(
                                    Icons.person_rounded,
                                    color: _primaryViolet,
                                  ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  artist.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.bodyMedium.copyWith(
                                    color: _textPrimary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  artist.formattedDuration,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.bodySmall.copyWith(
                                    color: _textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '${artist.sharePercent}% Share',
                                style: AppTextStyles.labelMedium.copyWith(
                                  color: idx == 0
                                      ? _primaryViolet
                                      : _electricBlue,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${artist.playCount} ${artist.playCount == 1 ? 'play' : 'plays'}',
                                style: AppTextStyles.labelSmall.copyWith(
                                  color: _textMuted,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildTopTracksCard(
    ListeningInsightsModel insights,
    String? activeTrackId,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
        border: Border.all(color: _borderSubtle),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Most Played Tracks',
                  style: AppTextStyles.titleMedium.copyWith(
                    color: _textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                'TAP TO PLAY',
                style: AppTextStyles.labelSmall.copyWith(
                  color: _textMuted,
                  fontSize: 10,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...List<Widget>.generate(insights.topTracks.length, (idx) {
            final track = insights.topTracks[idx];
            final isPlaying = activeTrackId == track.trackId;
            return Padding(
              padding: EdgeInsets.only(
                bottom: idx == insights.topTracks.length - 1 ? 0 : 8,
              ),
              child: Material(
                color: isPlaying
                    ? _primaryContainer.withValues(alpha: 0.18)
                    : _surfaceHigh,
                borderRadius: BorderRadius.circular(10),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: Key('insights_top_track_${track.trackId}'),
                  onTap: () => _playTopTrack(track, insights.topTracks),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Row(
                      children: [
                        Icon(
                          isPlaying
                              ? Icons.equalizer_rounded
                              : Icons.play_circle_outline_rounded,
                          color: isPlaying ? _primaryViolet : _textSecondary,
                          size: 22,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                track.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.bodyMedium.copyWith(
                                  color: isPlaying
                                      ? _primaryViolet
                                      : _textPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                '${track.artistName}'
                                '${track.durationSeconds > 0 ? ' • ${DurationUtils.formatTrackDuration(Duration(seconds: track.durationSeconds))}' : ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.bodySmall.copyWith(
                                  color: _textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${track.playCount}x',
                          style: AppTextStyles.labelMedium.copyWith(
                            color: _primaryViolet,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildPromptMemoryCard(ListeningInsightsModel insights) {
    return Container(
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
        border: Border.all(color: _borderSubtle),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'AI Prompt Memory & Stems',
                  style: AppTextStyles.titleMedium.copyWith(
                    color: _textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                'AI STUDIO',
                style: AppTextStyles.labelSmall.copyWith(
                  color: _textMuted,
                  fontSize: 10,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (insights.promptHighlights.isEmpty)
            Text(
              'Prompts you create in AI Studio will appear here as your synthesis history.',
              style: AppTextStyles.bodySmall.copyWith(color: _textMuted),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: insights.promptHighlights.map((tag) {
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: _surfaceHigh,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.tag_rounded,
                        size: 14,
                        color: _primaryViolet,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          tag.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.bodySmall.copyWith(
                            color: _textPrimary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'x${tag.count}',
                        style: AppTextStyles.labelSmall.copyWith(
                          color: _textMuted,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildActionButtons(InsightsProvider provider) {
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            key: const Key('insights_generate_mix_button'),
            onPressed: () =>
                Navigator.of(context).pushNamed(RouteNames.aiPlaylistGenerator),
            style: FilledButton.styleFrom(
              backgroundColor: _primaryViolet,
              foregroundColor: _onPrimary,
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
              ),
            ),
            icon: const Icon(Icons.auto_fix_high_rounded, size: 20),
            label: Text(
              'Generate Recalibration Mix',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.titleSmall.copyWith(
                color: _onPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            key: const Key('insights_export_json_button'),
            onPressed: provider.isExporting
                ? null
                : () => _exportJson(provider),
            style: FilledButton.styleFrom(
              backgroundColor: _surfaceHigh,
              foregroundColor: _textPrimary,
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
              ),
            ),
            icon: provider.isExporting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: _primaryViolet,
                    ),
                  )
                : const Icon(
                    Icons.file_download_outlined,
                    size: 19,
                    color: _primaryViolet,
                  ),
            label: Text(
              provider.isExporting
                  ? 'Exporting Listening Profile...'
                  : 'Export Listening Profile (.json)',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.titleSmall.copyWith(color: _textPrimary),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSignInGate(bool sessionExpired) {
    return Container(
      key: const Key('insights_auth_gate'),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 30),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
        border: Border.all(color: _borderSubtle),
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: _primaryContainer.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.lock_person_outlined,
              color: _primaryViolet,
              size: 28,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            sessionExpired
                ? 'Session Expired'
                : 'Sign In for Personal Insights',
            textAlign: TextAlign.center,
            style: AppTextStyles.titleMedium.copyWith(
              color: _textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Listening Insights are strictly private to your account and computed from your own listening history.',
            textAlign: TextAlign.center,
            style: AppTextStyles.bodySmall.copyWith(color: _textSecondary),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => Navigator.of(context).pushNamed(RouteNames.signIn),
            style: FilledButton.styleFrom(
              backgroundColor: _primaryViolet,
              foregroundColor: _onPrimary,
            ),
            child: const Text('Sign In'),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyHistoryCard(InsightsPeriod period) {
    return Container(
      key: const Key('insights_empty_history'),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
        border: Border.all(color: _borderSubtle),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.headphones_outlined,
            color: _primaryViolet,
            size: 36,
          ),
          const SizedBox(height: 12),
          Text(
            'No Listening Activity for ${period.label}',
            textAlign: TextAlign.center,
            style: AppTextStyles.titleMedium.copyWith(
              color: _textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Play tracks across Cadence AI to populate your hourly patterns, genre spectrum, and top artists.',
            textAlign: TextAlign.center,
            style: AppTextStyles.bodySmall.copyWith(color: _textSecondary),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).pushNamed(RouteNames.home),
            style: OutlinedButton.styleFrom(
              foregroundColor: _primaryViolet,
              side: const BorderSide(color: _primaryViolet),
            ),
            icon: const Icon(Icons.explore_outlined, size: 18),
            label: const Text('Explore Music'),
          ),
        ],
      ),
    );
  }

  Widget _buildRetryState(InsightsProvider provider) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
        border: Border.all(color: _borderSubtle),
      ),
      child: Column(
        children: [
          const Icon(Icons.cloud_off_rounded, color: _errorRose, size: 32),
          const SizedBox(height: 12),
          Text(
            'Unable to Load Listening Insights',
            style: AppTextStyles.titleMedium.copyWith(color: _textPrimary),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: provider.loadInsights,
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}

class _HighlightRow extends StatelessWidget {
  const _HighlightRow({
    required this.icon,
    required this.accentColor,
    required this.title,
    required this.badge,
    required this.description,
  });

  final IconData icon;
  final Color accentColor;
  final String title;
  final String badge;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF292933),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 18, color: accentColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      title,
                      style: AppTextStyles.labelMedium.copyWith(
                        color: accentColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF34343E),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        badge,
                        style: AppTextStyles.labelSmall.copyWith(
                          color: const Color(0xFFCBC3D7),
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: const Color(0xFFCBC3D7),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InsightsBanner extends StatelessWidget {
  const _InsightsBanner({
    required this.message,
    required this.isError,
    required this.onDismiss,
  });

  final String message;
  final bool isError;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final accent = isError ? const Color(0xFFFFB4AB) : const Color(0xFF4AE176);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          Icon(
            isError
                ? Icons.error_outline_rounded
                : Icons.check_circle_outline_rounded,
            size: 18,
            color: accent,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: AppTextStyles.bodySmall.copyWith(
                color: const Color(0xFFE4E1EE),
              ),
            ),
          ),
          IconButton(
            onPressed: onDismiss,
            icon: Icon(Icons.close_rounded, size: 16, color: accent),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}
