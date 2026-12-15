import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/duration_utils.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../music_player/models/track_model.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/widgets/player_background.dart';
import '../../playlists/widgets/playlist_cover.dart';
import '../models/lyrics_line_model.dart';
import '../models/lyrics_model.dart';
import '../models/lyrics_version_model.dart';
import '../providers/lyrics_provider.dart';
import '../widgets/lyrics_sync_indicator.dart';
import '../widgets/lyrics_translation_button.dart';

/// Cadence AI Lyrics Details screen (SRS FR-LYR-04..11, US-06..08) matching the
/// `cadence_ai_synchronized_lyrics` visual system and `DESIGN.md`.
///
/// Displays complete lyrics text, provenance/AI labels, low-confidence segment
/// flags, supported script/translation modes, and personal version management
/// (reopen, rename, delete) alongside the preserved canonical lyrics record.
class LyricsDetailsScreen extends StatefulWidget {
  const LyricsDetailsScreen({super.key, this.trackId});

  /// Optional explicit track ID override (falls back to route arguments or
  /// active track in [PlayerProvider]).
  final String? trackId;

  @override
  State<LyricsDetailsScreen> createState() => _LyricsDetailsScreenState();
}

class _LyricsDetailsScreenState extends State<LyricsDetailsScreen> {
  static const Color _bgLowest = Color(0xFF0D0D16);
  static const Color _surfaceCanvas = Color(0xFF13121C);
  static const Color _surfaceLow = Color(0xFF1B1B24);
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _surfaceVariant = Color(0xFF34343E);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _secondaryBlue = Color(0xFFADC6FF);
  static const Color _tertiaryGreen = Color(0xFF4AE176);
  static const Color _warningAmber = Color(0xFFF59E0B);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _outline = Color(0xFF958EA0);

  String? _loadedTrackId;

  void _ensureLoaded({
    required String? resolvedTrackId,
    required LyricsProvider lyricsProvider,
    required PlayerProvider? playerProvider,
  }) {
    if (resolvedTrackId == null || resolvedTrackId.isEmpty) return;
    if (_loadedTrackId == resolvedTrackId) return;
    _loadedTrackId = resolvedTrackId;

    final activePos = playerProvider?.state.currentTrack?.id == resolvedTrackId
        ? playerProvider?.state.position
        : null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        lyricsProvider.loadLyrics(resolvedTrackId, initialPosition: activePos),
      );
      unawaited(lyricsProvider.loadPersonalVersions(resolvedTrackId));
    });
  }

  @override
  Widget build(BuildContext context) {
    final lyricsProvider = context.watch<LyricsProvider>();
    final playerProvider = _watchOptional<PlayerProvider>(context);
    final authProvider = _watchOptional<AuthProvider>(context);
    final activeTrack = playerProvider?.state.currentTrack;

    final routeArg = ModalRoute.of(context)?.settings.arguments;
    final routeTrackId = routeArg is String && routeArg.trim().isNotEmpty
        ? routeArg.trim()
        : null;

    final resolvedTrackId = widget.trackId?.trim().isNotEmpty == true
        ? widget.trackId!.trim()
        : (routeTrackId ??
              (activeTrack?.id.isNotEmpty == true ? activeTrack!.id : null));

    _ensureLoaded(
      resolvedTrackId: resolvedTrackId,
      lyricsProvider: lyricsProvider,
      playerProvider: playerProvider,
    );

    final lyrics = lyricsProvider.lyrics;
    final lyricsMatchTrack =
        lyrics != null &&
        resolvedTrackId != null &&
        lyrics.trackId == resolvedTrackId &&
        lyrics.lines.isNotEmpty;

    final matchingTrack =
        (activeTrack != null && activeTrack.id == resolvedTrackId)
        ? activeTrack
        : null;
    final isSignedIn =
        (authProvider?.isAuthenticated ?? false) ||
        lyricsProvider.readAccessToken != null;

    return Scaffold(
      backgroundColor: _surfaceCanvas,
      appBar: _buildAppBar(
        context,
        resolvedTrackId: resolvedTrackId,
        track: matchingTrack,
      ),
      body: PlayerBackground(
        child: SafeArea(
          top: false,
          child: _buildBody(
            context,
            resolvedTrackId: resolvedTrackId,
            matchingTrack: matchingTrack,
            lyricsProvider: lyricsProvider,
            playerProvider: playerProvider,
            lyrics: lyricsMatchTrack ? lyrics : null,
            isSignedIn: isSignedIn,
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(
    BuildContext context, {
    required String? resolvedTrackId,
    required TrackModel? track,
  }) {
    return AppBar(
      backgroundColor: _bgLowest.withValues(alpha: 0.90),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      toolbarHeight: 60,
      titleSpacing: 0,
      leading: IconButton(
        key: const Key('lyrics_details_back_button'),
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).maybePop(),
        icon: const Icon(Icons.arrow_back_rounded, color: _textPrimary),
      ),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'LYRICS DETAILS',
            style: TextStyle(
              color: _primaryViolet,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
            ),
          ),
          Text(
            track?.title.isNotEmpty == true
                ? track!.title
                : 'Credits & Versions',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: _textPrimary,
              fontSize: 15.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
      actions: [
        if (resolvedTrackId != null) ...[
          IconButton(
            key: const Key('lyrics_details_open_synced_button'),
            tooltip: 'Synchronized lyrics view',
            onPressed: () => Navigator.of(context).pushNamed(
              RouteNames.synchronizedLyrics,
              arguments: resolvedTrackId,
            ),
            icon: const Icon(Icons.graphic_eq_rounded, color: _primaryViolet),
          ),
          IconButton(
            key: const Key('lyrics_details_open_editor_button'),
            tooltip: 'Edit lyrics',
            onPressed: () => Navigator.of(context)
                .pushNamed(RouteNames.lyricsEditor, arguments: resolvedTrackId),
            icon: const Icon(Icons.edit_note_rounded, color: _textSecondary),
          ),
        ],
      ],
    );
  }

  Widget _buildBody(
    BuildContext context, {
    required String? resolvedTrackId,
    required TrackModel? matchingTrack,
    required LyricsProvider lyricsProvider,
    required PlayerProvider? playerProvider,
    required LyricsModel? lyrics,
    required bool isSignedIn,
  }) {
    if (resolvedTrackId == null || resolvedTrackId.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: AppEmptyState(
            title: 'No Track Selected',
            subtitle: 'Play a track or open lyrics from a song to inspect metadata, language script modes, and saved versions.',
            icon: Icons.lyrics_outlined,
            action: FilledButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Back'),
            ),
          ),
        ),
      );
    }

    if (lyricsProvider.isLoading && lyrics == null) {
      return const Center(
        key: Key('lyrics_details_loading'),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: _primaryViolet),
            SizedBox(height: 14),
            Text(
              'Loading lyrics metadata and versions...',
              style: TextStyle(color: _textSecondary, fontSize: 13.5),
            ),
          ],
        ),
      );
    }

    if (lyricsProvider.errorMessage != null && lyrics == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: AppEmptyState(
            title: lyricsProvider.isSessionExpired
                ? 'Session Expired'
                : 'Could Not Load Lyrics Details',
            subtitle: lyricsProvider.errorMessage!,
            icon: Icons.cloud_off_rounded,
            action: Wrap(
              spacing: 10,
              children: [
                FilledButton.icon(
                  key: const Key('lyrics_details_retry_button'),
                  onPressed: () {
                    unawaited(
                      lyricsProvider.loadLyrics(resolvedTrackId, force: true),
                    );
                    unawaited(
                      lyricsProvider.loadPersonalVersions(
                        resolvedTrackId,
                        force: true,
                      ),
                    );
                  },
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Retry'),
                ),
                if (lyricsProvider.isSessionExpired)
                  OutlinedButton(
                    onPressed: () =>
                        Navigator.of(context).pushNamed(RouteNames.signIn),
                    child: const Text('Sign In'),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    if (lyrics == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: AppEmptyState(
            title: 'No Lyrics Available',
            subtitle:
                'No lyrics document is stored for "${matchingTrack?.title ?? resolvedTrackId}" yet. Create a personal lyrics version in the editor.',
            icon: Icons.lyrics_outlined,
            action: Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.icon(
                  key: const Key('lyrics_details_empty_edit_button'),
                  onPressed: () => Navigator.of(context).pushNamed(
                    RouteNames.lyricsEditor,
                    arguments: resolvedTrackId,
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: _primaryViolet,
                    foregroundColor: _onPrimary,
                  ),
                  icon: const Icon(Icons.edit_note_rounded, size: 18),
                  label: const Text('Create Lyrics'),
                ),
                OutlinedButton(
                  key: const Key('lyrics_details_empty_refresh_button'),
                  onPressed: () =>
                      lyricsProvider.loadLyrics(resolvedTrackId, force: true),
                  child: const Text('Refresh'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final lowConfidenceLines = lyrics.lines
        .where((l) => l.isLowConfidence)
        .length;

    return RefreshIndicator(
      color: _primaryViolet,
      onRefresh: () async {
        await lyricsProvider.loadLyrics(resolvedTrackId, force: true);
        await lyricsProvider.loadPersonalVersions(resolvedTrackId, force: true);
      },
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildOverviewCard(
              context,
              lyrics: lyrics,
              track: matchingTrack,
              lowConfidenceCount: lowConfidenceLines,
            ),
            const SizedBox(height: 14),
            _buildOutputModeControls(
              lyricsProvider: lyricsProvider,
              lyrics: lyrics,
            ),
            const SizedBox(height: 14),
            _buildVersionsSection(
              context,
              resolvedTrackId: resolvedTrackId,
              lyrics: lyrics,
              lyricsProvider: lyricsProvider,
              playerProvider: playerProvider,
              isSignedIn: isSignedIn,
            ),
            const SizedBox(height: 14),
            _buildLyricsTranscriptCard(
              context,
              lyrics: lyrics,
              lyricsProvider: lyricsProvider,
              playerProvider: playerProvider,
              matchingTrack: matchingTrack,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOverviewCard(
    BuildContext context, {
    required LyricsModel lyrics,
    required TrackModel? track,
    required int lowConfidenceCount,
  }) {
    final activeLabel = lyrics.hasPersonalVersion
        ? (lyrics.versionName?.trim().isNotEmpty == true
              ? lyrics.versionName!.trim()
              : 'Personal Edit v${lyrics.versionNumber}')
        : 'Original Lyrics';

    return Container(
      key: const Key('lyrics_details_overview_card'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surfaceHigh,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF28283F)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PlaylistCover(
                coverUrl: track?.artworkUrl,
                size: 54,
                borderRadius: 12,
                seedKey: lyrics.trackId,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track?.title.isNotEmpty == true
                          ? track!.title
                          : activeLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppFonts.display,
                        color: _textPrimary,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      track?.artistName.isNotEmpty == true
                          ? '${track!.artistName} • $activeLabel'
                          : activeLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              LyricsSyncIndicator(isSynced: lyrics.hasReliableTimestamps),
              _MetadataChip(
                icon: Icons.language_rounded,
                label: lyrics.language.displayName,
                accentColor: _secondaryBlue,
              ),
              if (lyrics.isAiGenerated)
                const _MetadataChip(
                  key: Key('lyrics_details_ai_badge'),
                  icon: Icons.auto_awesome_rounded,
                  label: 'AI-Generated',
                  accentColor: _primaryViolet,
                ),
              if (lyrics.hasPersonalVersion)
                _MetadataChip(
                  icon: Icons.bookmark_rounded,
                  label: 'Personal v${lyrics.versionNumber}',
                  accentColor: _tertiaryGreen,
                ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(color: Color(0xFF34343E), height: 1),
          const SizedBox(height: 12),
          _MetadataRow(label: 'Source', value: lyrics.sourceLabel),
          _MetadataRow(label: 'Active Revision', value: activeLabel),
          _MetadataRow(label: 'Display Mode', value: lyrics.outputMode.label),
          _MetadataRow(label: 'Lines', value: '${lyrics.lines.length} lines'),
          if (lyrics.updatedAt != null)
            _MetadataRow(
              label: 'Last Updated',
              value: _formatDate(lyrics.updatedAt!),
            ),
          if (lyrics.narrativeSummary?.trim().isNotEmpty == true) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _surfaceContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                lyrics.narrativeSummary!.trim(),
                style: const TextStyle(
                  color: _textSecondary,
                  fontSize: 12.5,
                  height: 1.42,
                ),
              ),
            ),
          ],
          if (lowConfidenceCount > 0) ...[
            const SizedBox(height: 10),
            Container(
              key: const Key('lyrics_details_low_confidence_banner'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: _warningAmber.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _warningAmber.withValues(alpha: 0.38),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    size: 18,
                    color: _warningAmber,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '$lowConfidenceCount lyric line${lowConfidenceCount == 1 ? '' : 's'} flagged as low confidence. Review or edit in a personal version.',
                      style: const TextStyle(
                        color: _textPrimary,
                        fontSize: 12,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildOutputModeControls({
    required LyricsProvider lyricsProvider,
    required LyricsModel lyrics,
  }) {
    final modes = <LyricsOutputMode>[
      LyricsOutputMode.source,
      if (lyrics.hasRomanTransliteration) LyricsOutputMode.roman,
      if (lyrics.hasTranslations) LyricsOutputMode.translation,
    ];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'SCRIPT & TRANSLATION OPTIONS',
                  style: TextStyle(
                    color: _textSecondary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
              LyricsTranslationButton(
                key: const Key('lyrics_details_translate_toggle'),
                isEnabled: lyricsProvider.showDualTranslation,
                isAvailable: lyrics.hasTranslations,
                onPressed: () => lyricsProvider.toggleDualTranslation(),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: modes
                .map((mode) {
                  final selected = lyricsProvider.outputMode == mode;
                  return ChoiceChip(
                    key: Key('lyrics_details_mode_${mode.apiValue}'),
                    label: Text(mode.label),
                    selected: selected,
                    onSelected: (_) => lyricsProvider.setOutputMode(mode),
                    selectedColor: _primaryViolet.withValues(alpha: 0.25),
                    backgroundColor: _surfaceLow,
                    labelStyle: TextStyle(
                      color: selected ? _primaryViolet : _textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                    side: BorderSide(
                      color: selected
                          ? _primaryViolet.withValues(alpha: 0.65)
                          : const Color(0xFF28283F),
                    ),
                  );
                })
                .toList(growable: false),
          ),
          if (modes.length == 1) ...[
            const SizedBox(height: 6),
            const Text(
              'Only the source script is stored for this track.',
              style: TextStyle(color: _outline, fontSize: 11.5),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildVersionsSection(
    BuildContext context, {
    required String resolvedTrackId,
    required LyricsModel lyrics,
    required LyricsProvider lyricsProvider,
    required PlayerProvider? playerProvider,
    required bool isSignedIn,
  }) {
    final versions = lyricsProvider.personalVersions;

    return Container(
      key: const Key('lyrics_details_versions_card'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.history_rounded,
                size: 18,
                color: _primaryViolet,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'SAVED VERSIONS',
                  style: TextStyle(
                    color: _textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
              if (lyrics.hasPersonalVersion)
                TextButton(
                  key: const Key('lyrics_details_view_original_button'),
                  onPressed: () => lyricsProvider.viewCanonicalLyrics(
                    resolvedTrackId,
                    currentPosition: playerProvider?.state.position,
                  ),
                  child: const Text('View Original'),
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (!isSignedIn)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Text(
                'Sign in to save, reopen, rename, and manage personal lyric versions while preserving the original lyrics.',
                style: TextStyle(color: _textSecondary, fontSize: 12.5),
              ),
            )
          else if (lyricsProvider.isLoadingVersions && versions.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: _primaryViolet,
                  ),
                ),
              ),
            )
          else if (versions.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'No personal edits saved for this track yet.',
                      style: TextStyle(color: _textSecondary, fontSize: 12.5),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pushNamed(
                      RouteNames.lyricsEditor,
                      arguments: resolvedTrackId,
                    ),
                    child: const Text('Edit Now'),
                  ),
                ],
              ),
            )
          else
            Column(
              children: versions
                  .map((version) {
                    final isSelected = lyrics.lyricsId == version.versionId;
                    return Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Material(
                        color: isSelected
                            ? _primaryViolet.withValues(alpha: 0.14)
                            : _surfaceLow,
                        borderRadius: BorderRadius.circular(12),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          key: Key('lyrics_version_item_${version.versionId}'),
                          onTap: () => lyricsProvider.selectPersonalVersion(
                            version,
                            currentPosition: playerProvider?.state.position,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              version.versionName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: isSelected
                                                    ? _primaryViolet
                                                    : _textPrimary,
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            'v${version.versionNumber}',
                                            style: const TextStyle(
                                              color: _outline,
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${version.lineCount} lines • ${_formatDate(version.updatedAt)}',
                                        style: const TextStyle(
                                          color: _textSecondary,
                                          fontSize: 11.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  key: Key(
                                    'lyrics_version_rename_${version.versionId}',
                                  ),
                                  tooltip: 'Rename version',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: lyricsProvider.isMutatingVersion
                                      ? null
                                      : () => _openRenameDialog(
                                          context,
                                          trackId: resolvedTrackId,
                                          version: version,
                                          lyricsProvider: lyricsProvider,
                                        ),
                                  icon: const Icon(
                                    Icons.drive_file_rename_outline_rounded,
                                    size: 19,
                                    color: _textSecondary,
                                  ),
                                ),
                                IconButton(
                                  key: Key(
                                    'lyrics_version_delete_${version.versionId}',
                                  ),
                                  tooltip: 'Delete version',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: lyricsProvider.isMutatingVersion
                                      ? null
                                      : () => _confirmDeleteVersion(
                                          context,
                                          trackId: resolvedTrackId,
                                          version: version,
                                          lyricsProvider: lyricsProvider,
                                        ),
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                    size: 19,
                                    color: Color(0xFFFFB4AB),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  })
                  .toList(growable: false),
            ),
        ],
      ),
    );
  }

  Widget _buildLyricsTranscriptCard(
    BuildContext context, {
    required LyricsModel lyrics,
    required LyricsProvider lyricsProvider,
    required PlayerProvider? playerProvider,
    required TrackModel? matchingTrack,
  }) {
    final isSyncedWithActiveTrack =
        lyrics.hasReliableTimestamps &&
        matchingTrack != null &&
        playerProvider != null;

    return Container(
      key: const Key('lyrics_details_transcript_card'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'FULL LYRICS TRANSCRIPT',
                  style: TextStyle(
                    color: _primaryViolet,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                  ),
                ),
              ),
              TextButton.icon(
                key: const Key('lyrics_details_copy_excerpt_button'),
                onPressed: () {
                  final excerpt = lyrics.lines
                      .take(4)
                      .map(
                        (l) => _lineTextForMode(l, lyricsProvider.outputMode),
                      )
                      .join('\n');
                  final attribution = matchingTrack != null
                      ? '${matchingTrack.title} — ${matchingTrack.artistName}'
                      : 'Cadence AI Lyrics';
                  unawaited(
                    Clipboard.setData(
                      ClipboardData(text: '$excerpt\n— $attribution'),
                    ).catchError((Object _) {}),
                  );
                  _showSnack(context, 'Copied lyric excerpt to clipboard.');
                },
                icon: const Icon(Icons.content_copy_rounded, size: 15),
                label: const Text('Copy Excerpt'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < lyrics.lines.length; i++)
            _buildTranscriptLine(
              context,
              index: i,
              line: lyrics.lines[i],
              outputMode: lyricsProvider.outputMode,
              showDualTranslation: lyricsProvider.showDualTranslation,
              isActive:
                  isSyncedWithActiveTrack &&
                  lyricsProvider.activeLineIndex == i,
              onSeek: isSyncedWithActiveTrack
                  ? () => playerProvider.seek(lyrics.lines[i].startDuration)
                  : null,
            ),
        ],
      ),
    );
  }

  Widget _buildTranscriptLine(
    BuildContext context, {
    required int index,
    required LyricsLineModel line,
    required LyricsOutputMode outputMode,
    required bool showDualTranslation,
    required bool isActive,
    required VoidCallback? onSeek,
  }) {
    final primary = _lineTextForMode(line, outputMode);
    final secondary = _secondaryLineText(
      line,
      outputMode: outputMode,
      showDualTranslation: showDualTranslation,
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: isActive
            ? _primaryViolet.withValues(alpha: 0.14)
            : _surfaceLow.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: Key('lyrics_details_line_$index'),
          onTap: onSeek,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (line.hasTimestamp || line.isLowConfidence) ...[
                  Row(
                    children: [
                      if (line.hasTimestamp)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: _surfaceVariant,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            DurationUtils.formatTrackDuration(
                              line.startDuration,
                            ),
                            style: TextStyle(
                              color: isActive ? _primaryViolet : _textSecondary,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      if (line.isLowConfidence) ...[
                        if (line.hasTimestamp) const SizedBox(width: 8),
                        Text(
                          'Uncertain • ${(line.confidence! * 100).round()}%',
                          style: const TextStyle(
                            color: _warningAmber,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                ],
                Text(
                  primary,
                  style: TextStyle(
                    fontFamily: AppFonts.display,
                    color: isActive ? _primaryViolet : _textPrimary,
                    fontSize: 16.5,
                    fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
                    height: 1.38,
                  ),
                ),
                if (secondary != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    secondary,
                    style: const TextStyle(
                      color: _secondaryBlue,
                      fontSize: 12.5,
                      height: 1.35,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _lineTextForMode(LyricsLineModel line, LyricsOutputMode mode) {
    switch (mode) {
      case LyricsOutputMode.roman:
        return line.hasRoman ? line.romanText! : line.text;
      case LyricsOutputMode.translation:
        return line.hasTranslation ? line.translation! : line.text;
      case LyricsOutputMode.source:
        return line.text;
    }
  }

  String? _secondaryLineText(
    LyricsLineModel line, {
    required LyricsOutputMode outputMode,
    required bool showDualTranslation,
  }) {
    if (outputMode == LyricsOutputMode.source &&
        showDualTranslation &&
        line.hasTranslation) {
      return line.translation;
    }
    if (outputMode == LyricsOutputMode.roman &&
        showDualTranslation &&
        line.hasTranslation) {
      return line.translation;
    }
    if (outputMode == LyricsOutputMode.translation && line.hasTranslation) {
      return line.text;
    }
    return null;
  }

  Future<void> _openRenameDialog(
    BuildContext context, {
    required String trackId,
    required LyricsVersionModel version,
    required LyricsProvider lyricsProvider,
  }) async {
    final renamed = await showDialog<bool>(
      context: context,
      builder: (_) => _RenameVersionDialog(
        initialName: version.versionName,
        onSubmit: (newName) => lyricsProvider.renamePersonalVersion(
          trackId: trackId,
          lyricsId: version.versionId,
          newName: newName,
        ),
      ),
    );
    if (!context.mounted) return;
    if (renamed == true) {
      _showSnack(context, 'Renamed lyric version.');
    } else if (renamed == false) {
      _showSnack(
        context,
        lyricsProvider.versionErrorMessage ?? 'Could not rename lyric version.',
      );
    }
  }

  Future<void> _confirmDeleteVersion(
    BuildContext context, {
    required String trackId,
    required LyricsVersionModel version,
    required LyricsProvider lyricsProvider,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _surfaceContainer,
        title: const Text(
          'Delete Personal Version?',
          style: TextStyle(color: _textPrimary),
        ),
        content: Text(
          'Delete "${version.versionName}"? Original track lyrics will remain preserved.',
          style: const TextStyle(color: _textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('lyrics_version_confirm_delete_button'),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF93000A),
              foregroundColor: const Color(0xFFFFDAD6),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final ok = await lyricsProvider.deletePersonalVersion(
      trackId: trackId,
      lyricsId: version.versionId,
    );
    if (!context.mounted) return;
    _showSnack(
      context,
      ok
          ? 'Deleted "${version.versionName}".'
          : (lyricsProvider.versionErrorMessage ??
                'Could not delete lyric version.'),
    );
  }

  String _formatDate(DateTime dt) {
    final local = dt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  void _showSnack(BuildContext context, String message) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  static T? _watchOptional<T>(BuildContext context) {
    try {
      return Provider.of<T>(context, listen: true);
    } on ProviderNotFoundException {
      return null;
    }
  }
}

class _RenameVersionDialog extends StatefulWidget {
  const _RenameVersionDialog({
    required this.initialName,
    required this.onSubmit,
  });

  final String initialName;
  final Future<bool> Function(String newName) onSubmit;

  @override
  State<_RenameVersionDialog> createState() => _RenameVersionDialogState();
}

class _RenameVersionDialogState extends State<_RenameVersionDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() => _saving = true);
    final ok = await widget.onSubmit(_controller.text.trim());
    if (!mounted) return;
    Navigator.of(context).pop(ok);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: _LyricsDetailsScreenState._surfaceContainer,
      title: const Text(
        'Rename Lyric Version',
        style: TextStyle(color: _LyricsDetailsScreenState._textPrimary),
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: TextFormField(
            key: const Key('lyrics_version_rename_field'),
            controller: _controller,
            enabled: !_saving,
            maxLength: 80,
            decoration: const InputDecoration(
              labelText: 'Version name',
              hintText: 'Enter version name',
            ),
            validator: (value) {
              final trimmed = value?.trim() ?? '';
              if (trimmed.length < 2) {
                return 'Name must be at least 2 characters.';
              }
              return null;
            },
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('lyrics_version_rename_confirm_button'),
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save'),
        ),
      ],
    );
  }
}

class _MetadataChip extends StatelessWidget {
  const _MetadataChip({
    super.key,
    required this.icon,
    required this.label,
    required this.accentColor,
  });

  final IconData icon;
  final String label;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF1F1F28),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: accentColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: accentColor),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFFE4E1EE),
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetadataRow extends StatelessWidget {
  const _MetadataRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: Color(0xFFCBC3D7), fontSize: 13),
            ),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFFE4E1EE),
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
