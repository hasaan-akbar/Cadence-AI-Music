import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/duration_utils.dart';
import '../../../core/widgets/app_error_widget.dart';
import '../../../shared/enums/playback_status.dart';
import '../../music_player/providers/player_provider.dart';
import '../../playlists/providers/playlist_provider.dart';
import '../../playlists/widgets/playlist_cover.dart';
import '../models/assistant_recommendation_model.dart';
import '../models/assistant_response_model.dart';
import '../models/mood_activity_model.dart';
import '../models/personalization_model.dart';
import '../providers/assistant_provider.dart';

/// User-controlled AI Mood-Based and Activity-Based Music Discovery screen
/// (Phase 7.4). Strictly user-driven (no camera/microphone emotion detection).
class MoodActivityDiscoveryScreen extends StatefulWidget {
  const MoodActivityDiscoveryScreen({
    super.key,
    this.provider,
    this.initialMoodId,
    this.initialActivityId,
  });

  final AssistantProvider? provider;
  final String? initialMoodId;
  final String? initialActivityId;

  @override
  State<MoodActivityDiscoveryScreen> createState() =>
      _MoodActivityDiscoveryScreenState();
}

class _MoodActivityDiscoveryScreenState
    extends State<MoodActivityDiscoveryScreen> {
  static const Color _surfaceCanvas = Color(0xFF13121C);
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _borderColor = Color(0xFF28283F);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _secondaryBlue = Color(0xFFADC6FF);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);

  String? _selectedMoodId;
  String? _selectedActivityId;
  AssistantProvider? _activeProvider;

  @override
  void initState() {
    super.initState();
    _selectedMoodId = widget.initialMoodId ?? MoodDiscoveryOption.all.first.id;
    _selectedActivityId = widget.initialActivityId;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_activeProvider == null) {
      _activeProvider =
          widget.provider ?? _maybeRead<AssistantProvider>(context);
      if (_activeProvider != null &&
          (_selectedMoodId != null || _selectedActivityId != null)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            unawaited(_loadDiscovery());
          }
        });
      }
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

  Future<void> _loadDiscovery() async {
    final provider = _activeProvider;
    if (provider == null) return;
    if (_selectedMoodId == null && _selectedActivityId == null) return;
    await provider.loadMoodActivityDiscovery(
      mood: _selectedMoodId,
      activity: _selectedActivityId,
    );
  }

  void _selectMood(String moodId) {
    setState(() {
      _selectedMoodId =
          (_selectedMoodId == moodId && _selectedActivityId != null)
          ? null
          : moodId;
    });
    unawaited(_loadDiscovery());
  }

  void _selectActivity(String activityId) {
    setState(() {
      _selectedActivityId =
          (_selectedActivityId == activityId && _selectedMoodId != null)
          ? null
          : activityId;
    });
    unawaited(_loadDiscovery());
  }

  Future<void> _playTrack(AssistantRecommendedTrack track) async {
    final player = _maybeRead<PlayerProvider>(context);
    if (player == null) return;
    final current = player.state.currentTrack;
    if (current != null && current.id == track.id) {
      await player.togglePlayPause();
      return;
    }
    await player.playTrack(
      track.toTrackModel(),
      contextLabel:
          _activeProvider?.moodActivityResult?.collectionTitle ??
          'Mood Discovery',
    );
    unawaited(
      _activeProvider?.recordListeningEvents(<ListeningEventInput>[
        ListeningEventInput(
          eventType: ListeningEventType.songPlayed,
          trackId: track.id,
          trackTitle: track.title,
          artistId: track.artistId,
          artistName: track.artistName,
          genres: track.genres,
          category: _selectedMoodId ?? _selectedActivityId,
        ),
      ]),
    );
  }

  Future<void> _addTrackToPlaylist(
    AssistantRecommendedTrack track,
    String collectionTitle,
  ) async {
    final playlistProvider = _maybeRead<PlaylistProvider>(context);
    if (playlistProvider == null) {
      _showSnackBar('Playlist service is unavailable right now.');
      return;
    }

    final playlists = playlistProvider.playlists;
    if (playlists.isNotEmpty) {
      final selectedId = await showModalBottomSheet<String>(
        context: context,
        backgroundColor: _surfaceContainer,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        ),
        builder: (sheetCtx) {
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Text(
                    'Add "${track.title}" to Playlist',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: AppFonts.display,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: _textPrimary,
                    ),
                  ),
                ),
                const Divider(height: 1, color: _borderColor),
                for (final pl in playlists.take(8))
                  ListTile(
                    key: Key('mood_add_to_playlist_${pl.id}'),
                    leading: const Icon(
                      Icons.playlist_add_rounded,
                      color: _primaryViolet,
                    ),
                    title: Text(
                      pl.title,
                      style: const TextStyle(color: _textPrimary),
                    ),
                    subtitle: Text(
                      '${pl.trackCount} tracks',
                      style: const TextStyle(
                        color: _textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    onTap: () => Navigator.of(sheetCtx).pop(pl.id),
                  ),
                const SizedBox(height: 8),
              ],
            ),
          );
        },
      );
      if (!mounted || selectedId == null) return;
      final added = await playlistProvider.addTrackToPlaylist(
        playlistId: selectedId,
        trackId: track.id,
      );
      if (!mounted) return;
      if (added) {
        unawaited(
          _activeProvider?.recordListeningEvents(<ListeningEventInput>[
            ListeningEventInput(
              eventType: ListeningEventType.songAddedToPlaylist,
              trackId: track.id,
              trackTitle: track.title,
              artistId: track.artistId,
              artistName: track.artistName,
              genres: track.genres,
              category: _selectedMoodId ?? _selectedActivityId,
            ),
          ]),
        );
      }
      _showSnackBar(
        added
            ? 'Added "${track.title}" to playlist.'
            : (playlistProvider.errorMessage ?? 'Could not add track.'),
      );
      return;
    }

    final created = await playlistProvider.createPlaylist(
      name: collectionTitle,
      description: 'Created from Mood & Activity Discovery',
      visibility: 'private',
      trackIds: <String>[track.id],
      isAiGenerated: true,
    );
    if (!mounted) return;
    if (created != null) {
      unawaited(
        _activeProvider?.recordListeningEvents(<ListeningEventInput>[
          ListeningEventInput(
            eventType: ListeningEventType.songAddedToPlaylist,
            trackId: track.id,
            trackTitle: track.title,
            artistId: track.artistId,
            artistName: track.artistName,
            genres: track.genres,
            category: _selectedMoodId ?? _selectedActivityId,
          ),
        ]),
      );
    }
    _showSnackBar(
      created != null
          ? 'Saved "${track.title}" to new playlist "${created.title}".'
          : (playlistProvider.errorMessage ?? 'Could not create playlist.'),
    );
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final provider = _activeProvider;
    if (provider == null) {
      return const Scaffold(
        backgroundColor: _surfaceCanvas,
        body: Center(
          child: Text(
            'Mood discovery is unavailable.',
            style: TextStyle(color: _textSecondary),
          ),
        ),
      );
    }

    return ChangeNotifierProvider<AssistantProvider>.value(
      value: provider,
      child: Consumer<AssistantProvider>(
        builder: (context, assistant, _) {
          final player = _maybeWatch<PlayerProvider>(context);
          final activeTrackId = player?.state.currentTrack?.id;
          final isAudioPlaying = player?.state.status == PlaybackStatus.playing;
          final result = assistant.moodActivityResult;

          return Scaffold(
            backgroundColor: _surfaceCanvas,
            appBar: AppBar(
              backgroundColor: _surfaceCanvas,
              foregroundColor: _textPrimary,
              elevation: 0,
              title: const Text(
                'Mood & Activity Discovery',
                style: TextStyle(
                  fontFamily: AppFonts.display,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            body: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                const Text(
                  'HOW ARE YOU FEELING?',
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: _textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: MoodDiscoveryOption.all.map((mood) {
                    final selected = _selectedMoodId == mood.id;
                    return InkWell(
                      key: Key('mood_chip_${mood.id}'),
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _selectMood(mood.id),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? mood.accentColor.withValues(alpha: 0.2)
                              : _surfaceContainer,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selected ? mood.accentColor : _borderColor,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              mood.icon,
                              size: 16,
                              color: selected
                                  ? mood.accentColor
                                  : _textSecondary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              mood.label,
                              style: TextStyle(
                                fontFamily: AppFonts.interactive,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: selected ? _textPrimary : _textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),
                const Text(
                  'WHAT ARE YOU DOING?',
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: _textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: ActivityDiscoveryOption.all.map((activity) {
                    final selected = _selectedActivityId == activity.id;
                    return InkWell(
                      key: Key('activity_chip_${activity.id}'),
                      borderRadius: BorderRadius.circular(999),
                      onTap: () => _selectActivity(activity.id),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? _primaryViolet.withValues(alpha: 0.2)
                              : _surfaceHigh,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: selected ? _primaryViolet : _borderColor,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              activity.icon,
                              size: 15,
                              color: selected ? _primaryViolet : _textSecondary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              activity.label,
                              style: TextStyle(
                                fontFamily: AppFonts.interactive,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: selected ? _primaryViolet : _textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),
                if (assistant.isLoadingMoodActivity)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: Center(
                      child: CircularProgressIndicator(
                        key: Key('mood_discovery_loading'),
                        color: _primaryViolet,
                        strokeWidth: 2.2,
                      ),
                    ),
                  )
                else if (assistant.errorMessage != null && result == null)
                  AppErrorWidget(
                    message: assistant.errorMessage!,
                    onRetry: _loadDiscovery,
                  )
                else if (result != null)
                  _buildResultSection(
                    result: result,
                    activeTrackId: activeTrackId,
                    isAudioPlaying: isAudioPlaying,
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildResultSection({
    required MoodActivityDiscoveryResult result,
    required String? activeTrackId,
    required bool isAudioPlaying,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          key: const Key('mood_collection_header'),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _surfaceContainer,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                result.collectionTitle,
                style: const TextStyle(
                  fontFamily: AppFonts.display,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: _textPrimary,
                ),
              ),
              if (result.collectionSubtitle.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  result.collectionSubtitle,
                  style: const TextStyle(
                    fontFamily: AppFonts.primary,
                    fontSize: 13,
                    color: _textSecondary,
                  ),
                ),
              ],
              if (result.suggestedGenres.isNotEmpty ||
                  (result.targetBpmMin != null &&
                      result.targetBpmMax != null)) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (result.targetBpmMin != null &&
                        result.targetBpmMax != null)
                      _metaPill(
                        '${result.targetBpmMin}–${result.targetBpmMax} BPM',
                        _secondaryBlue,
                      ),
                    for (final genre in result.suggestedGenres.take(4))
                      _metaPill(genre, _primaryViolet),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (result.items.isEmpty)
          Container(
            key: const Key('mood_discovery_empty_state'),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: _surfaceContainer,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _borderColor),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.music_off_rounded,
                  size: 32,
                  color: _textSecondary,
                ),
                const SizedBox(height: 8),
                Text(
                  result.emptyMessage ??
                      'No playable tracks matched this selection right now.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: AppFonts.primary,
                    fontSize: 13,
                    color: _textSecondary,
                  ),
                ),
              ],
            ),
          )
        else
          for (final item in result.items) ...[
            _buildTrackTile(
              item: item,
              collectionTitle: result.collectionTitle,
              isActive: activeTrackId == item.track.id,
              isPlaying: activeTrackId == item.track.id && isAudioPlaying,
            ),
            const SizedBox(height: 8),
          ],
      ],
    );
  }

  Widget _buildTrackTile({
    required AssistantRecommendationItem item,
    required String collectionTitle,
    required bool isActive,
    required bool isPlaying,
  }) {
    final track = item.track;
    return Container(
      key: Key('mood_track_card_${track.id}'),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: isActive ? _primaryViolet : _borderColor),
      ),
      child: Row(
        children: [
          PlaylistCover(
            coverUrl: track.artworkUrl,
            size: 46,
            borderRadius: 8,
            seedKey: track.id,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: _textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${track.artistName} • ${track.bpm != null ? "${track.bpm} BPM" : DurationUtils.formatTrackDuration(track.duration)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: AppFonts.primary,
                    fontSize: 11.5,
                    color: _textSecondary,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            key: Key('mood_add_playlist_${track.id}'),
            tooltip: 'Add to Playlist',
            onPressed: () => _addTrackToPlaylist(track, collectionTitle),
            icon: const Icon(
              Icons.playlist_add_rounded,
              color: _textSecondary,
              size: 20,
            ),
          ),
          Material(
            color: _primaryViolet,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: Key('mood_play_track_${track.id}'),
              onTap: () => _playTrack(track),
              child: SizedBox(
                width: 36,
                height: 36,
                child: Icon(
                  isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: _onPrimary,
                  size: 20,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _metaPill(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: AppFonts.interactive,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
