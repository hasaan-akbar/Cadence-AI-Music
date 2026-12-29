import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/duration_utils.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../shared/enums/music_language.dart';
import '../../../shared/enums/playback_status.dart';
import '../../music_player/models/playback_state_model.dart';
import '../../music_player/models/track_model.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/widgets/player_background.dart';
import '../../playlists/widgets/playlist_cover.dart';
import '../models/lyrics_generation_models.dart';
import '../models/lyrics_line_model.dart';
import '../models/lyrics_model.dart';
import '../providers/lyrics_provider.dart';
import '../services/track_lyrics_context_analyzer.dart';
import '../widgets/lyrics_line_widget.dart';
import '../widgets/lyrics_sync_indicator.dart';
import '../widgets/lyrics_translation_button.dart';

/// Cadence AI Synchronized Lyrics screen (SRS FR-LYR-01..11, US-06..08)
/// matching Stitch `cadence_ai_synchronized_lyrics` and `DESIGN.md`.
///
/// Synchronizes active lyric highlighting and auto-scroll directly with the
/// live audio playback position from [PlayerProvider] via [LyricsProvider] and
/// [LyricsSyncService], handles seeking and track changes seamlessly, supports
/// Roman transliteration & dual translation options, and degrades cleanly to
/// static display when reliable timestamps are unavailable.
class SynchronizedLyricsScreen extends StatefulWidget {
  const SynchronizedLyricsScreen({super.key, this.trackId});

  /// Optional explicit track ID override (falls back to route arguments or
  /// active track in [PlayerProvider]).
  final String? trackId;

  @override
  State<SynchronizedLyricsScreen> createState() =>
      _SynchronizedLyricsScreenState();
}

class _SynchronizedLyricsScreenState extends State<SynchronizedLyricsScreen> {
  static const Color _bgLowest = Color(0xFF0D0D16);
  static const Color _surfaceCanvas = Color(0xFF13121C);
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _surfaceVariant = Color(0xFF34343E);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _primaryFixed = Color(0xFFE9DDFF);
  static const Color _secondaryBlue = Color(0xFFADC6FF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _outline = Color(0xFF958EA0);

  final ScrollController _scrollController = ScrollController();
  List<GlobalKey> _lineKeys = const <GlobalKey>[];

  String? _boundTrackId;
  int _lastScrolledIndex = -1;
  int _autoScrollToken = 0;
  int _activeTabIndex = 0; // 0 = Lyrics, 1 = Track & Notes
  bool _userManualScroll = false;
  bool _isProgrammaticScroll = false;
  double? _draggingSliderMs;
  Duration? _lastSyncedPosition;
  PlaybackStatus? _lastSyncedStatus;

  @override
  void dispose() {
    _autoScrollToken++;
    _scrollController.dispose();
    super.dispose();
  }

  void _ensureLoadedAndSynced({
    required String? resolvedTrackId,
    required PlayerProvider? playerProvider,
    required LyricsProvider lyricsProvider,
  }) {
    if (resolvedTrackId == null || resolvedTrackId.isEmpty) return;

    final position = playerProvider?.state.position ?? Duration.zero;
    final activeTrackMatches =
        playerProvider?.state.currentTrack?.id == resolvedTrackId;

    if (_boundTrackId != resolvedTrackId) {
      _boundTrackId = resolvedTrackId;
      _lastScrolledIndex = -1;
      _lastSyncedPosition = null;
      _lastSyncedStatus = null;
      _autoScrollToken++;
      _userManualScroll = false;
      _isProgrammaticScroll = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_scrollController.hasClients && _scrollController.offset > 0) {
          _scrollController.jumpTo(0.0);
        }
        final currentTrack = playerProvider?.state.currentTrack;
        if (activeTrackMatches && currentTrack != null) {
          unawaited(
            lyricsProvider.loadLyricsForTrack(
              currentTrack,
              initialPosition: position,
            ),
          );
        } else {
          unawaited(
            lyricsProvider.loadLyrics(
              resolvedTrackId,
              initialPosition: activeTrackMatches ? position : null,
            ),
          );
        }
      });
      return;
    }

    if (activeTrackMatches &&
        lyricsProvider.hasLyrics &&
        lyricsProvider.lyrics!.trackId == resolvedTrackId &&
        lyricsProvider.isSynchronized) {
      final status = playerProvider?.state.status;
      if (_lastSyncedPosition != position || _lastSyncedStatus != status) {
        _lastSyncedPosition = position;
        _lastSyncedStatus = status;
        // Keep active line and playback status synchronized without scheduling
        // redundant post-frame callbacks when playback state has not changed.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (status != null) {
            lyricsProvider.onPlaybackStatusChanged(status);
          }
          lyricsProvider.syncToPosition(position);
        });
      }
    }
  }

  void _syncLineKeys(int lineCount) {
    if (_lineKeys.length != lineCount) {
      _lineKeys = List<GlobalKey>.generate(lineCount, (_) => GlobalKey());
    }
  }

  void _scheduleAutoScrollIfNeeded(
    int activeLineIndex,
    bool isSynced, {
    bool isPaused = false,
    bool force = false,
  }) {
    if (!isSynced ||
        _activeTabIndex != 0 ||
        (_userManualScroll && !force) ||
        activeLineIndex < 0 ||
        activeLineIndex >= _lineKeys.length) {
      return;
    }

    // Avoid repeated animations when the active line has not changed.
    // While paused, steady-state updates keep activeLineIndex unchanged so
    // scrolling never re-animates; an explicit seek to a new line still moves
    // smoothly to that line once.
    if (!force && activeLineIndex == _lastScrolledIndex) {
      return;
    }

    _lastScrolledIndex = activeLineIndex;
    final token = ++_autoScrollToken;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          token != _autoScrollToken ||
          (_userManualScroll && !force) ||
          activeLineIndex >= _lineKeys.length ||
          !_scrollController.hasClients) {
        return;
      }

      final targetContext = _lineKeys[activeLineIndex].currentContext;
      if (targetContext == null) return;

      final renderObject = targetContext.findRenderObject();
      final viewport = RenderAbstractViewport.maybeOf(renderObject);
      if (renderObject == null || viewport == null) return;

      final position = _scrollController.position;
      // Align the active lyric comfortably near the center of the viewport
      // (44% from top) and clamp strictly within valid scroll extents.
      final revealed = viewport.getOffsetToReveal(renderObject, 0.44);
      final targetOffset = revealed.offset.clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );

      if ((position.pixels - targetOffset).abs() < 2.0) {
        return;
      }

      _isProgrammaticScroll = true;
      unawaited(
        _scrollController
            .animateTo(
              targetOffset,
              duration: const Duration(milliseconds: 340),
              curve: Curves.easeOutCubic,
            )
            .whenComplete(() {
              if (token == _autoScrollToken) {
                _isProgrammaticScroll = false;
              }
            }),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final lyricsProvider = context.watch<LyricsProvider>();
    final playerProvider = _watchOptional<PlayerProvider>(context);
    final playback = playerProvider?.state ?? const PlaybackStateModel();
    final activeTrack = playback.currentTrack;

    // Attach lyrics coordinator so real-time audio engine ticks sync directly.
    playerProvider?.attachCoordinators(lyricsProvider: lyricsProvider);

    final routeArg = ModalRoute.of(context)?.settings.arguments;
    final routeTrackId = routeArg is String && routeArg.trim().isNotEmpty
        ? routeArg.trim()
        : null;

    // Follow active track changes seamlessly when playing; fall back to
    // explicit widget/route trackId when player is idle.
    final resolvedTrackId = activeTrack?.id.isNotEmpty == true
        ? activeTrack!.id
        : (widget.trackId?.trim().isNotEmpty == true
              ? widget.trackId!.trim()
              : routeTrackId);

    _ensureLoadedAndSynced(
      resolvedTrackId: resolvedTrackId,
      playerProvider: playerProvider,
      lyricsProvider: lyricsProvider,
    );

    final lyrics = lyricsProvider.lyrics;
    final lyricsMatchTrack =
        lyrics != null &&
        resolvedTrackId != null &&
        lyrics.trackId == resolvedTrackId &&
        lyrics.lines.isNotEmpty;

    if (lyricsMatchTrack) {
      _syncLineKeys(lyrics.lines.length);
      _scheduleAutoScrollIfNeeded(
        lyricsProvider.activeLineIndex,
        lyrics.hasReliableTimestamps,
        isPaused: lyricsProvider.isPlaybackPaused,
      );
    }

    return Scaffold(
      backgroundColor: _surfaceCanvas,
      appBar: _buildAppBar(
        context,
        track: activeTrack,
        resolvedTrackId: resolvedTrackId,
        lyricsProvider: lyricsProvider,
      ),
      body: PlayerBackground(
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              if (resolvedTrackId != null)
                _buildTopControls(
                  context,
                  resolvedTrackId: resolvedTrackId,
                  lyricsProvider: lyricsProvider,
                  lyrics: lyricsMatchTrack ? lyrics : null,
                  track: activeTrack,
                ),
              Expanded(
                child: _buildMainContent(
                  context,
                  resolvedTrackId: resolvedTrackId,
                  activeTrack: activeTrack,
                  playerProvider: playerProvider,
                  lyricsProvider: lyricsProvider,
                  lyrics: lyricsMatchTrack ? lyrics : null,
                ),
              ),
              if (activeTrack != null && playerProvider != null)
                _buildDockedTransportCard(
                  context,
                  playerProvider: playerProvider,
                  playback: playback,
                  track: activeTrack,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _triggerOneClickAiGenerate({
    required String resolvedTrackId,
    required TrackModel? activeTrack,
    required LyricsProvider lyricsProvider,
    String? displayLanguage,
  }) async {
    final effectiveLang =
        displayLanguage ??
        lyricsProvider.displayLanguageOverrideForTrack(resolvedTrackId) ??
        lyricsProvider.defaultDisplayLanguagePreference;
    if (lyricsProvider.isGeneratingForTrack(
      resolvedTrackId,
      displayLanguage: effectiveLang,
    )) {
      return;
    }
    final targetTrack =
        (activeTrack != null && activeTrack.id == resolvedTrackId)
        ? activeTrack
        : TrackModel(
            id: resolvedTrackId,
            title: 'Untitled Track',
            artistId: '',
            artistName: 'Unknown Artist',
            audioUrl: '',
          );
    await lyricsProvider.generateLyricsForTrack(
      targetTrack,
      displayLanguage: effectiveLang,
    );
  }

  Future<void> _openGenerationLanguageSheet(
    BuildContext context, {
    required String resolvedTrackId,
    required TrackModel? activeTrack,
    required LyricsProvider lyricsProvider,
  }) async {
    final currentCode =
        lyricsProvider.displayLanguageOverrideForTrack(resolvedTrackId) ??
        lyricsProvider.displayLanguageCode ??
        lyricsProvider.lyrics?.displayLanguage ??
        lyricsProvider.lyrics?.language.code;

    final selectedCode = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: _surfaceHigh,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.language_rounded,
                      size: 18,
                      color: _primaryViolet,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Lyrics Language',
                        style: TextStyle(
                          color: _textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: LyricsGenerationPresets.languages.length,
                    separatorBuilder: (_, _) => const Divider(
                      color: Color(0xFF28283F),
                      height: 1,
                    ),
                    itemBuilder: (_, index) {
                      final lang = LyricsGenerationPresets.languages[index];
                      final isSelected = lang.code == currentCode;
                      return ListTile(
                        key: Key('lyrics_gen_lang_option_${lang.code}'),
                        dense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8,
                        ),
                        title: Text(
                          lang.displayLabel,
                          style: TextStyle(
                            color: isSelected ? _primaryViolet : _textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          lang.defaultScript,
                          style: const TextStyle(
                            color: _textSecondary,
                            fontSize: 11.5,
                          ),
                        ),
                        trailing: isSelected
                            ? const Icon(
                                Icons.check_circle_rounded,
                                color: _primaryViolet,
                                size: 18,
                              )
                            : null,
                        onTap: () => Navigator.of(sheetContext).pop(lang.code),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (selectedCode == null || !mounted) return;
    await lyricsProvider.setDisplayLanguageOverride(
      trackId: resolvedTrackId,
      languageCode: selectedCode,
    );
    if (!mounted) return;
    await _triggerOneClickAiGenerate(
      resolvedTrackId: resolvedTrackId,
      activeTrack: activeTrack,
      lyricsProvider: lyricsProvider,
      displayLanguage: selectedCode,
    );
  }

  PreferredSizeWidget _buildAppBar(
    BuildContext context, {
    required TrackModel? track,
    required String? resolvedTrackId,
    required LyricsProvider lyricsProvider,
  }) {
    return AppBar(
      backgroundColor: _bgLowest.withValues(alpha: 0.90),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      toolbarHeight: 64,
      titleSpacing: 0,
      leading: IconButton(
        key: const Key('lyrics_dismiss_button'),
        tooltip: 'Close lyrics',
        onPressed: () => Navigator.of(context).maybePop(),
        icon: const Icon(
          Icons.keyboard_arrow_down_rounded,
          size: 26,
          color: _textPrimary,
        ),
      ),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'NOW PLAYING',
                style: TextStyle(
                  color: _primaryViolet,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                ),
              ),
              if (lyricsProvider.lyrics != null) ...[
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    lyricsProvider.isShowingTranslatedVariant
                        ? '${lyricsProvider.lyrics!.language.displayName} • Translated'
                        : lyricsProvider.lyrics!.language.displayName,
                    key: const Key('lyrics_header_language'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _secondaryBlue,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
          Text(
            track?.title.isNotEmpty == true
                ? track!.title
                : 'Lyrics',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: _textPrimary,
              fontSize: 15.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (track != null && track.artistName.trim().isNotEmpty)
            Text(
              track.artistName.trim(),
              key: const Key('lyrics_header_artist'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: _textSecondary,
                fontSize: 11.5,
                fontWeight: FontWeight.w400,
              ),
            ),
        ],
      ),
      actions: [
        if (resolvedTrackId != null)
          IconButton(
            key: const Key('lyrics_edit_button'),
            tooltip: 'Edit lyrics',
            onPressed: () => Navigator.of(context)
                .pushNamed(RouteNames.lyricsEditor, arguments: resolvedTrackId),
            icon: const Icon(Icons.edit_note_rounded, color: _textSecondary),
          ),
        PopupMenuButton<String>(
          key: const Key('lyrics_more_button'),
          tooltip: 'Lyrics options',
          icon: const Icon(Icons.more_vert_rounded, color: _textSecondary),
          color: _surfaceHigh,
          onSelected: (value) async {
            switch (value) {
              case 'larger':
                lyricsProvider.setFontScale(lyricsProvider.fontScale + 0.12);
                break;
              case 'smaller':
                lyricsProvider.setFontScale(lyricsProvider.fontScale - 0.12);
                break;
              case 'details':
                if (resolvedTrackId != null && context.mounted) {
                  await Navigator.of(context).pushNamed(
                    RouteNames.lyricsDetails,
                    arguments: resolvedTrackId,
                  );
                }
                break;
              case 'queue':
                if (context.mounted) {
                  await Navigator.of(context)
                      .pushNamed(RouteNames.playingQueue);
                }
                break;
              case 'ai_generate':
                if (resolvedTrackId != null) {
                  await _triggerOneClickAiGenerate(
                    resolvedTrackId: resolvedTrackId,
                    activeTrack: track,
                    lyricsProvider: lyricsProvider,
                  );
                }
                break;
              case 'refresh':
                if (resolvedTrackId != null) {
                  if (track != null && track.id == resolvedTrackId) {
                    await lyricsProvider.loadLyricsForTrack(
                      track,
                      force: true,
                    );
                  } else {
                    await lyricsProvider.loadLyrics(
                      resolvedTrackId,
                      force: true,
                    );
                  }
                }
                break;
            }
          },
          itemBuilder: (_) => const <PopupMenuEntry<String>>[
            PopupMenuItem<String>(
              value: 'ai_generate',
              child: Text('AI Generate Lyrics'),
            ),
            PopupMenuItem<String>(
              value: 'refresh',
              child: Text('Refresh Lyrics'),
            ),
            PopupMenuItem<String>(
              value: 'larger',
              child: Text('Increase Text Size'),
            ),
            PopupMenuItem<String>(
              value: 'smaller',
              child: Text('Decrease Text Size'),
            ),
            PopupMenuItem<String>(
              value: 'details',
              child: Text('Lyrics Details & Versions'),
            ),
            PopupMenuItem<String>(
              value: 'queue',
              child: Text('Open Playing Queue'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTopControls(
    BuildContext context, {
    required String resolvedTrackId,
    required LyricsProvider lyricsProvider,
    required LyricsModel? lyrics,
    required TrackModel? track,
  }) {
    final hasTranslations = lyrics?.hasTranslations ?? false;
    final canAiTranslate = lyricsProvider.canTranslateCurrentLyrics;
    final isShowingAiTranslation = lyricsProvider.isShowingTranslatedVariant;
    final isUrduTrack = lyrics?.language.code == 'ur';
    final hasRoman = (lyrics?.hasRomanTransliteration ?? false) || isUrduTrack;
    final translationLang =
        lyrics?.translationLanguage?.trim().toUpperCase() ?? 'DUAL';
    final translateButtonLabel = lyricsProvider.isTranslatingLyrics
        ? 'Translating...'
        : (isShowingAiTranslation && lyrics != null
              ? lyrics.language.displayName
              : 'Translate');
    final activeLangCode =
        lyricsProvider.displayLanguageOverrideForTrack(resolvedTrackId) ??
        lyricsProvider.displayLanguageCode ??
        lyrics?.displayLanguage ??
        lyrics?.language.code;
    final activeLangLabel = activeLangCode != null
        ? LyricsGenerationPresets.findLanguage(activeLangCode).name
        : 'Language';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ActionChip(
                    key: const Key('lyrics_language_selector_button'),
                    avatar: const Icon(
                      Icons.language_rounded,
                      size: 15,
                      color: _primaryViolet,
                    ),
                    label: Text(activeLangLabel),
                    onPressed: lyricsProvider.isGenerating
                        ? null
                        : () => _openGenerationLanguageSheet(
                            context,
                            resolvedTrackId: resolvedTrackId,
                            activeTrack: track,
                            lyricsProvider: lyricsProvider,
                          ),
                    backgroundColor: _surfaceContainer,
                    labelStyle: const TextStyle(
                      color: _textPrimary,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                    side: BorderSide(
                      color: _primaryViolet.withValues(alpha: 0.35),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                  LyricsTranslationButton(
                    key: const Key('lyrics_translate_toggle'),
                    isEnabled:
                        lyricsProvider.showDualTranslation ||
                        isShowingAiTranslation,
                    isAvailable: hasTranslations || canAiTranslate,
                    label: translateButtonLabel,
                    onPressed: () {
                      if (hasTranslations) {
                        lyricsProvider.toggleDualTranslation();
                      } else if (lyrics != null &&
                          !lyricsProvider.isTranslatingLyrics) {
                        _openTranslateLanguageSheet(
                          context,
                          lyricsProvider: lyricsProvider,
                          lyrics: lyrics,
                        );
                      }
                    },
                  ),
                  if (lyricsProvider.showDualTranslation && hasTranslations)
                    Container(
                      key: const Key('lyrics_translation_badge'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _surfaceContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '$translationLang • Dual',
                        style: const TextStyle(
                          color: _secondaryBlue,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  if (isShowingAiTranslation &&
                      lyrics != null &&
                      lyrics.hasEstimatedTimestamps)
                    Container(
                      key: const Key('lyrics_estimated_sync_badge'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _surfaceContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'Estimated sync',
                        style: TextStyle(
                          color: _outline,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  if (isShowingAiTranslation &&
                      lyricsProvider.originalLyricsBeforeTranslation != null)
                    ActionChip(
                      key: const Key('lyrics_switch_original_button'),
                      label: const Text('Original'),
                      onPressed: () =>
                          lyricsProvider.switchBackToOriginalLyrics(),
                      backgroundColor: _surfaceContainer,
                      labelStyle: const TextStyle(
                        color: _secondaryBlue,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                      side: BorderSide(
                        color: _secondaryBlue.withValues(alpha: 0.45),
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
              Material(
                color: _surfaceContainer,
                borderRadius: BorderRadius.circular(999),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: const Key('lyrics_share_clip_button'),
                  onTap: lyrics != null
                      ? () => _openShareSnippetSheet(
                          context,
                          lyrics: lyrics,
                          activeIndex: lyricsProvider.activeLineIndex,
                          track: track,
                        )
                      : null,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.format_quote_rounded,
                          size: 16,
                          color: lyrics != null
                              ? _textSecondary
                              : _textSecondary.withValues(alpha: 0.4),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Share Clip',
                          style: TextStyle(
                            color: lyrics != null
                                ? _textPrimary
                                : _textSecondary.withValues(alpha: 0.4),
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
          if (lyricsProvider.isTranslatingLyrics) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(
              key: Key('lyrics_translating_progress'),
              minHeight: 2,
              color: _primaryViolet,
              backgroundColor: _surfaceContainer,
            ),
          ],
          if (lyricsProvider.lyricsTranslationError != null) ...[
            const SizedBox(height: 8),
            Container(
              key: const Key('lyrics_translation_error_banner'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: _surfaceHigh,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: const Color(0xFFFFB4AB).withValues(alpha: 0.45),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    size: 16,
                    color: Color(0xFFFFB4AB),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      lyricsProvider.lyricsTranslationError!,
                      style: const TextStyle(
                        color: _textPrimary,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: _textSecondary,
                    ),
                    onPressed: lyricsProvider.clearTranslationError,
                  ),
                ],
              ),
            ),
          ],
          if (hasRoman || hasTranslations) ...[
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children:
                    <LyricsOutputMode>[
                          LyricsOutputMode.source,
                          if (hasRoman) LyricsOutputMode.roman,
                          if (hasTranslations) LyricsOutputMode.translation,
                        ]
                        .map((mode) {
                          final selected = lyricsProvider.outputMode == mode;
                          final chipLabel = isUrduTrack
                              ? (mode == LyricsOutputMode.source
                                    ? 'اردو'
                                    : (mode == LyricsOutputMode.roman
                                          ? 'Roman Urdu'
                                          : mode.label))
                              : mode.label;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              key: Key('lyrics_mode_${mode.apiValue}'),
                              label: Text(chipLabel),
                              selected: selected,
                              onSelected: (_) {
                                if (isUrduTrack &&
                                    (mode == LyricsOutputMode.source ||
                                        mode == LyricsOutputMode.roman)) {
                                  unawaited(
                                    lyricsProvider.setUrduSynchronizedScript(
                                      useRomanUrdu:
                                          mode == LyricsOutputMode.roman,
                                    ),
                                  );
                                } else {
                                  lyricsProvider.setOutputMode(mode);
                                }
                              },
                              selectedColor: _primaryViolet.withValues(
                                alpha: 0.25,
                              ),
                              backgroundColor: _surfaceContainer,
                              labelStyle: TextStyle(
                                color: selected
                                    ? _primaryViolet
                                    : _textSecondary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                              side: BorderSide(
                                color: selected
                                    ? _primaryViolet.withValues(alpha: 0.6)
                                    : const Color(0xFF28283F),
                              ),
                              visualDensity: VisualDensity.compact,
                            ),
                          );
                        })
                        .toList(growable: false),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: _bgLowest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _ModeTabButton(
                    key: const Key('lyrics_tab_synced'),
                    icon: Icons.graphic_eq_rounded,
                    label: (lyrics?.hasReliableTimestamps ?? true)
                        ? 'Synced Lyrics'
                        : 'Lyrics',
                    selected: _activeTabIndex == 0,
                    onTap: () => setState(() => _activeTabIndex = 0),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _ModeTabButton(
                    key: const Key('lyrics_tab_context'),
                    icon: Icons.psychology_outlined,
                    label: 'Track & Notes',
                    selected: _activeTabIndex == 1,
                    onTap: () => setState(() => _activeTabIndex = 1),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMainContent(
    BuildContext context, {
    required String? resolvedTrackId,
    required TrackModel? activeTrack,
    required PlayerProvider? playerProvider,
    required LyricsProvider lyricsProvider,
    required LyricsModel? lyrics,
  }) {
    if (resolvedTrackId == null || resolvedTrackId.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: AppEmptyState(
            title: 'No Track Playing',
            subtitle: 'Start playing a track to load synchronized lyrics and transliteration.',
            icon: Icons.lyrics_outlined,
            action: FilledButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Back'),
            ),
          ),
        ),
      );
    }

    if (lyricsProvider.isGenerating && lyrics == null) {
      final trackLabel = activeTrack?.title.trim().isNotEmpty == true
          ? '"${activeTrack!.title.trim()}"'
          : 'this song';
      return Center(
        key: const Key('lyrics_ai_generating_indicator'),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(color: _primaryViolet),
              const SizedBox(height: 16),
              Text(
                'Analyzing $trackLabel...',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: _textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Generating original lyrics tailored to the track.',
                textAlign: TextAlign.center,
                style: TextStyle(color: _textSecondary, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    if (lyricsProvider.isLoading && lyrics == null) {
      return const Center(
        key: Key('lyrics_loading_indicator'),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: _primaryViolet),
            SizedBox(height: 14),
            Text(
              'Loading synchronized lyrics...',
              style: TextStyle(color: _textSecondary, fontSize: 13.5),
            ),
          ],
        ),
      );
    }

    if (lyricsProvider.generationErrorMessage != null && lyrics == null) {
      final String genTitle;
      if (lyricsProvider.isSessionExpired) {
        genTitle = 'Session Expired';
      } else if (lyricsProvider.isGenerationProviderUnavailable) {
        genTitle = 'AI Provider Unavailable';
      } else if (lyricsProvider.isGenerationRateLimited) {
        genTitle = 'Rate Limit Reached';
      } else {
        genTitle = 'Could Not Generate Lyrics';
      }
      return Center(
        key: const Key('lyrics_ai_generation_error_state'),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: AppEmptyState(
            title: genTitle,
            subtitle: lyricsProvider.generationErrorMessage!,
            icon: Icons.auto_awesome_outlined,
            action: Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.icon(
                  key: const Key('lyrics_ai_retry_button'),
                  onPressed: () => _triggerOneClickAiGenerate(
                    resolvedTrackId: resolvedTrackId,
                    activeTrack: activeTrack,
                    lyricsProvider: lyricsProvider,
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: _primaryViolet,
                    foregroundColor: _onPrimary,
                  ),
                  icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                  label: const Text('Retry AI Generate'),
                ),
                OutlinedButton.icon(
                  key: const Key('lyrics_gen_error_refresh_button'),
                  onPressed: () {
                    if (activeTrack != null &&
                        activeTrack.id == resolvedTrackId) {
                      lyricsProvider.loadLyricsForTrack(
                        activeTrack,
                        initialPosition: playerProvider?.state.position,
                        force: true,
                      );
                    } else {
                      lyricsProvider.loadLyrics(
                        resolvedTrackId,
                        initialPosition: playerProvider?.state.position,
                        force: true,
                      );
                    }
                  },
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Refresh Lyrics'),
                ),
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).pushNamed(
                    RouteNames.lyricsEditor,
                    arguments: resolvedTrackId,
                  ),
                  icon: const Icon(Icons.edit_note_rounded, size: 18),
                  label: const Text('Add / Edit Lyrics'),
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

    if (lyricsProvider.errorMessage != null && lyrics == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: AppEmptyState(
            title: lyricsProvider.isSessionExpired
                ? 'Session Expired'
                : (lyricsProvider.isProviderUnavailable
                      ? 'Lyrics Provider Unavailable'
                      : 'Could Not Load Lyrics'),
            subtitle: lyricsProvider.errorMessage!,
            icon: Icons.cloud_off_rounded,
            action: Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.icon(
                  key: const Key('lyrics_retry_button'),
                  onPressed: () {
                    if (activeTrack != null &&
                        activeTrack.id == resolvedTrackId) {
                      lyricsProvider.loadLyricsForTrack(
                        activeTrack,
                        initialPosition: playerProvider?.state.position,
                        force: true,
                      );
                    } else {
                      lyricsProvider.loadLyrics(
                        resolvedTrackId,
                        initialPosition: playerProvider?.state.position,
                        force: true,
                      );
                    }
                  },
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Retry'),
                ),
                if (!lyricsProvider.isSessionExpired)
                  OutlinedButton.icon(
                    key: const Key('lyrics_error_ai_generate_button'),
                    onPressed: () => _triggerOneClickAiGenerate(
                      resolvedTrackId: resolvedTrackId,
                      activeTrack: activeTrack,
                      lyricsProvider: lyricsProvider,
                    ),
                    icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                    label: const Text('AI Generate Lyrics'),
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

    if (lyrics == null || lyrics.lines.isEmpty) {
      final isIncomplete = lyricsProvider.isInsufficientMetadata;
      final emptyTitle = isIncomplete
          ? 'Incomplete Song Metadata'
          : 'No Lyrics Available';
      final emptySubtitle =
          lyricsProvider.identificationMessage ??
          'Lyrics have not been added for "${activeTrack?.title ?? 'this track'}" yet. Generate original AI lyrics in one tap or add your own.';
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: AppEmptyState(
            title: emptyTitle,
            subtitle: emptySubtitle,
            icon: Icons.lyrics_outlined,
            action: Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.icon(
                  key: const Key('lyrics_empty_generate_button'),
                  onPressed: lyricsProvider.isGenerating
                      ? null
                      : () => _triggerOneClickAiGenerate(
                          resolvedTrackId: resolvedTrackId,
                          activeTrack: activeTrack,
                          lyricsProvider: lyricsProvider,
                        ),
                  style: FilledButton.styleFrom(
                    backgroundColor: _primaryViolet,
                    foregroundColor: _onPrimary,
                  ),
                  icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                  label: const Text('AI Generate Lyrics'),
                ),
                OutlinedButton.icon(
                  key: const Key('lyrics_empty_edit_button'),
                  onPressed: () => Navigator.of(context).pushNamed(
                    RouteNames.lyricsEditor,
                    arguments: resolvedTrackId,
                  ),
                  icon: const Icon(Icons.edit_note_rounded, size: 18),
                  label: const Text('Add / Edit Lyrics'),
                ),
                OutlinedButton(
                  key: const Key('lyrics_empty_retry_button'),
                  onPressed: () {
                    if (activeTrack != null &&
                        activeTrack.id == resolvedTrackId) {
                      lyricsProvider.loadLyricsForTrack(
                        activeTrack,
                        initialPosition: playerProvider?.state.position,
                        force: true,
                      );
                    } else {
                      lyricsProvider.loadLyrics(
                        resolvedTrackId,
                        initialPosition: playerProvider?.state.position,
                        force: true,
                      );
                    }
                  },
                  child: const Text('Refresh Lyrics'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_activeTabIndex == 1) {
      return _buildTrackAndNotesTab(
        context,
        lyrics: lyrics,
        track: activeTrack,
        resolvedTrackId: resolvedTrackId,
      );
    }

    final isSynced = lyrics.hasReliableTimestamps;
    final activeIdx = lyricsProvider.activeLineIndex;
    final nextIdx = lyricsProvider.nextLineIndex;

    return Stack(
      children: [
        NotificationListener<UserScrollNotification>(
          onNotification: (notification) {
            if (notification.direction != ScrollDirection.idle &&
                isSynced &&
                !_isProgrammaticScroll) {
              if (!_userManualScroll) {
                setState(() => _userManualScroll = true);
              }
            }
            return false;
          },
          child: SingleChildScrollView(
            key: const Key('synchronized_lyrics_scroll_view'),
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 140),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (lyrics.narrativeSummary != null ||
                        lyrics.isAiGenerated ||
                        !isSynced) ...[
                      _buildNarrativeBanner(lyrics: lyrics, isSynced: isSynced),
                      const SizedBox(height: 16),
                    ],
                    for (var i = 0; i < lyrics.lines.length; i++)
                      KeyedSubtree(
                        key: _lineKeys[i],
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: LyricsLineWidget(
                            key: Key('lyrics_line_$i'),
                            line: lyrics.lines[i],
                            isActive: isSynced && i == activeIdx,
                            isUpcoming:
                                isSynced && i == nextIdx && i != activeIdx,
                            isPast: isSynced && activeIdx >= 0 && i < activeIdx,
                            isSynchronized: isSynced,
                            showTranslation: lyricsProvider.showDualTranslation,
                            outputMode: lyricsProvider.outputMode,
                            lineProgress: (isSynced && i == activeIdx)
                                ? lyricsProvider.activeLineProgress
                                : 0.0,
                            fontScale: lyricsProvider.fontScale,
                            overrideRomanText:
                                lyricsProvider.derivedRomanLineAt(i),
                            textDirection:
                                (lyricsProvider.outputMode ==
                                        LyricsOutputMode.source &&
                                    lyrics.language.isRtl)
                                ? TextDirection.rtl
                                : TextDirection.ltr,
                            onTap: (isSynced && playerProvider != null)
                                ? () {
                                    setState(() => _userManualScroll = false);
                                    _lastScrolledIndex = -1;
                                    playerProvider.seek(
                                      lyrics.lines[i].startDuration,
                                    );
                                    _scheduleAutoScrollIfNeeded(
                                      i,
                                      true,
                                      force: true,
                                    );
                                  }
                                : null,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (_userManualScroll && isSynced && activeIdx >= 0)
          Positioned(
            right: 16,
            bottom: 12,
            child: FilledButton.tonalIcon(
              key: const Key('lyrics_resume_auto_scroll_button'),
              onPressed: () {
                setState(() {
                  _userManualScroll = false;
                  _lastScrolledIndex = -1;
                });
                _scheduleAutoScrollIfNeeded(activeIdx, true, force: true);
              },
              style: FilledButton.styleFrom(
                backgroundColor: _surfaceHigh,
                foregroundColor: _primaryViolet,
              ),
              icon: const Icon(Icons.my_location_rounded, size: 16),
              label: const Text('Resume Auto-Scroll'),
            ),
          ),
      ],
    );
  }

  Widget _buildNarrativeBanner({
    required LyricsModel lyrics,
    required bool isSynced,
  }) {
    final title = lyrics.isAiGenerated
        ? 'AI-GENERATED LYRICS'
        : (lyrics.hasPersonalVersion
              ? 'PERSONAL LYRICS VERSION v${lyrics.versionNumber}'
              : 'LYRICS CONTEXT');
    final body = lyrics.narrativeSummary?.trim().isNotEmpty == true
        ? lyrics.narrativeSummary!.trim()
        : (!isSynced
              ? 'Synchronization timestamps are unavailable for this track. Displaying plain lyrics.'
              : (lyrics.hasEstimatedTimestamps
                    ? 'Synchronization timing is estimated from the original lyrics timeline.'
                    : (lyrics.isAiGenerated
                          ? 'Generated automatically — you can edit and save a personal corrected version anytime.'
                          : 'Tap any lyric line to jump playback directly to that timestamp.')));

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surfaceHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: const Color(0xFF0566D9).withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(
              lyrics.isAiGenerated
                  ? Icons.auto_awesome_rounded
                  : Icons.flare_rounded,
              size: 17,
              color: _secondaryBlue,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          color: _secondaryBlue,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                        ),
                      ),
                    ),
                    Text(
                      lyrics.language.displayName,
                      style: const TextStyle(
                        color: _outline,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: const TextStyle(
                    color: _textSecondary,
                    fontSize: 12.5,
                    height: 1.38,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTrackAndNotesTab(
    BuildContext context, {
    required LyricsModel lyrics,
    required TrackModel? track,
    required String resolvedTrackId,
  }) {
    final lowConfidenceCount = lyrics.lines
        .where((l) => l.isLowConfidence)
        .length;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _surfaceHigh,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Lyrics Provenance & Sync',
                        style: TextStyle(
                          color: _textPrimary,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    LyricsSyncIndicator(
                      isSynced: lyrics.hasReliableTimestamps,
                      isEstimated: lyrics.hasEstimatedTimestamps,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _MetaRow(label: 'Source', value: lyrics.sourceLabel),
                _MetaRow(label: 'Language', value: lyrics.language.displayName),
                _MetaRow(label: 'Display Mode', value: lyrics.outputMode.label),
                _MetaRow(label: 'Total Lines', value: '${lyrics.lines.length}'),
                _MetaRow(
                  label: 'AI-Generated',
                  value: lyrics.isAiGenerated ? 'Yes (Editable)' : 'No',
                ),
                if (lowConfidenceCount > 0)
                  _MetaRow(
                    label: 'Low-Confidence Lines',
                    value: '$lowConfidenceCount flagged for review',
                  ),
              ],
            ),
          ),
          if (lyrics.narrativeSummary?.trim().isNotEmpty == true) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _surfaceContainer,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.lightbulb_outline_rounded,
                        size: 18,
                        color: _secondaryBlue,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'TRACK NOTES',
                        style: TextStyle(
                          color: _secondaryBlue,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    lyrics.narrativeSummary!.trim(),
                    style: const TextStyle(
                      color: _textSecondary,
                      fontSize: 13.5,
                      height: 1.48,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => Navigator.of(context).pushNamed(
                    RouteNames.lyricsEditor,
                    arguments: resolvedTrackId,
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: _primaryViolet,
                    foregroundColor: _onPrimary,
                  ),
                  icon: const Icon(Icons.edit_note_rounded, size: 18),
                  label: const Text('Edit Personal Version'),
                ),
              ),
            ],
          ),
          if (track != null && track.artistId.isNotEmpty) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(
                context,
              ).pushNamed(RouteNames.artistProfile, arguments: track.artistId),
              icon: const Icon(Icons.person_outline_rounded, size: 18),
              label: Text('View ${track.artistName}'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDockedTransportCard(
    BuildContext context, {
    required PlayerProvider playerProvider,
    required PlaybackStateModel playback,
    required TrackModel track,
  }) {
    final totalMs = playback.duration.inMilliseconds;
    final maxMs = totalMs > 0 ? totalMs.toDouble() : 1.0;
    final isPlaying = playback.status.isActive;
    final isLoading = playback.isLoadingOrBuffering;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
      child: Container(
        key: const Key('lyrics_docked_transport'),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        decoration: BoxDecoration(
          color: _surfaceHigh.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFF28283F)),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.55),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ValueListenableBuilder<Duration>(
              valueListenable: playerProvider.positionListenable,
              builder: (context, livePosition, _) {
                final effectiveMs =
                    (_draggingSliderMs ??
                            livePosition.inMilliseconds.toDouble())
                        .clamp(0.0, totalMs > 0 ? totalMs.toDouble() : 0.0);
                final effectivePos = Duration(milliseconds: effectiveMs.round());
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 4,
                        activeTrackColor: _primaryViolet,
                        inactiveTrackColor: _surfaceVariant,
                        thumbColor: _primaryFixed,
                        overlayColor: _primaryViolet.withValues(alpha: 0.16),
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 6,
                        ),
                        overlayShape: const RoundSliderOverlayShape(
                          overlayRadius: 12,
                        ),
                      ),
                      child: Slider(
                        key: const Key('lyrics_seek_slider'),
                        value: effectiveMs.clamp(0.0, maxMs),
                        min: 0.0,
                        max: maxMs,
                        onChangeStart: totalMs > 0
                            ? (v) => setState(() => _draggingSliderMs = v)
                            : null,
                        onChanged: totalMs > 0
                            ? (v) => setState(() => _draggingSliderMs = v)
                            : null,
                        onChangeEnd: totalMs > 0
                            ? (v) {
                                setState(() {
                                  _draggingSliderMs = null;
                                  _userManualScroll = false;
                                  _lastScrolledIndex = -1;
                                });
                                playerProvider.seek(
                                  Duration(milliseconds: v.round()),
                                );
                              }
                            : null,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            DurationUtils.formatTrackDuration(effectivePos),
                            style: const TextStyle(
                              color: _textSecondary,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              fontFeatures: <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          Text(
                            DurationUtils.formatTrackDuration(
                              playback.duration,
                            ),
                            style: const TextStyle(
                              color: _outline,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              fontFeatures: <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () =>
                        Navigator.of(context).pushNamed(RouteNames.fullPlayer),
                    child: Row(
                      children: [
                        PlaylistCover(
                          coverUrl: track.artworkUrl,
                          size: 40,
                          borderRadius: 8,
                          seedKey: track.id.isNotEmpty ? track.id : track.title,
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
                                style: const TextStyle(
                                  color: _textPrimary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                track.artistName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: _textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('lyrics_prev_button'),
                  tooltip: 'Previous track',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => playerProvider.skipToPrevious(),
                  icon: const Icon(
                    Icons.skip_previous_rounded,
                    color: _textSecondary,
                    size: 24,
                  ),
                ),
                Material(
                  color: _primaryViolet,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: const Key('lyrics_play_pause_button'),
                    onTap: () => playerProvider.togglePlayPause(),
                    child: SizedBox(
                      width: 46,
                      height: 46,
                      child: Center(
                        child: isLoading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: _onPrimary,
                                ),
                              )
                            : Icon(
                                isPlaying
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                size: 28,
                                color: _onPrimary,
                              ),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('lyrics_next_button'),
                  tooltip: 'Next track',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => playerProvider.skipToNext(),
                  icon: const Icon(
                    Icons.skip_next_rounded,
                    color: _textSecondary,
                    size: 24,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openShareSnippetSheet(
    BuildContext context, {
    required LyricsModel lyrics,
    required int activeIndex,
    required TrackModel? track,
  }) async {
    final safeIdx = activeIndex >= 0 && activeIndex < lyrics.lines.length
        ? activeIndex
        : 0;
    final LyricsLineModel line = lyrics.lines[safeIdx];
    final excerpt = line.text;
    final attribution = track != null
        ? '${track.title} — ${track.artistName}'
        : 'Cadence AI Lyrics';

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _surfaceHigh,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.auto_stories_rounded,
                      size: 20,
                      color: _primaryViolet,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Lyric Snippet Card',
                        style: TextStyle(
                          color: _textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: _textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: <Color>[Color(0xFF34343E), Color(0xFF1F1F28)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'CADENCE AI • LYRIC EXCERPT',
                        style: TextStyle(
                          color: _primaryViolet,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '"$excerpt"',
                        style: const TextStyle(
                          fontFamily: AppFonts.display,
                          color: _textPrimary,
                          fontSize: 19,
                          fontStyle: FontStyle.italic,
                          fontWeight: FontWeight.w600,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              attribution,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          if (line.hasTimestamp)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0566D9)
                                    .withValues(alpha: 0.25),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                DurationUtils.formatTrackDuration(
                                  line.startDuration,
                                ),
                                style: const TextStyle(
                                  color: _secondaryBlue,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  key: const Key('lyrics_copy_snippet_button'),
                  onPressed: () {
                    unawaited(
                      Clipboard.setData(
                        ClipboardData(text: '"$excerpt"\n— $attribution'),
                      ).catchError((Object _) {}),
                    );
                    Navigator.of(sheetContext).pop();
                    if (!context.mounted) return;
                    final messenger = ScaffoldMessenger.of(context);
                    messenger.hideCurrentSnackBar();
                    messenger.showSnackBar(
                      const SnackBar(
                        content: Text('Copied lyric excerpt to clipboard.'),
                      ),
                    );
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: _primaryViolet,
                    foregroundColor: _onPrimary,
                  ),
                  icon: const Icon(Icons.content_copy_rounded, size: 18),
                  label: const Text('Copy Excerpt'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _openTranslateLanguageSheet(
    BuildContext context, {
    required LyricsProvider lyricsProvider,
    required LyricsModel lyrics,
  }) async {
    final currentDisplayCode = (lyrics.displayLanguage ?? lyrics.language.code)
        .trim()
        .toLowerCase();
    final targetLanguages = TrackLyricsContextAnalyzer.supportedLanguageCodes
        .where((code) => code != currentDisplayCode)
        .map(MusicLanguage.tryFromCode)
        .whereType<MusicLanguage>()
        .toList(growable: false);

    final selectedCode = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: _surfaceHigh,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.translate_rounded,
                      size: 18,
                      color: _primaryViolet,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Translate Lyrics',
                        style: TextStyle(
                          color: _textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      lyrics.language.displayName,
                      style: const TextStyle(
                        color: _outline,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (lyricsProvider.isShowingTranslatedVariant &&
                    lyricsProvider.originalLyricsBeforeTranslation != null) ...[
                  ListTile(
                    key: const Key('translate_option_original'),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    leading: const Icon(
                      Icons.undo_rounded,
                      color: _secondaryBlue,
                    ),
                    title: const Text(
                      'Switch back to Original',
                      style: TextStyle(
                        color: _secondaryBlue,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onTap: () => Navigator.of(sheetContext).pop('__original__'),
                  ),
                  const Divider(color: Color(0xFF34343E), height: 12),
                ],
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: targetLanguages.length,
                    separatorBuilder: (_, _) => const Divider(
                      color: Color(0xFF28283F),
                      height: 1,
                    ),
                    itemBuilder: (_, index) {
                      final lang = targetLanguages[index];
                      return ListTile(
                        key: Key('translate_option_${lang.code}'),
                        dense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8,
                        ),
                        title: Text(
                          lang.displayName,
                          style: const TextStyle(
                            color: _textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: lang.nativeName != lang.displayName
                            ? Text(
                                lang.nativeName,
                                style: const TextStyle(
                                  color: _textSecondary,
                                  fontSize: 12,
                                ),
                              )
                            : null,
                        trailing: lang.isRtl
                            ? const Text(
                                'RTL',
                                style: TextStyle(
                                  color: _outline,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              )
                            : null,
                        onTap: () => Navigator.of(sheetContext).pop(lang.code),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (selectedCode == null || !mounted) return;
    if (selectedCode == '__original__') {
      lyricsProvider.switchBackToOriginalLyrics();
      return;
    }
    unawaited(lyricsProvider.translateCurrentLyrics(selectedCode));
  }

  static T? _watchOptional<T>(BuildContext context) {
    try {
      return Provider.of<T>(context, listen: true);
    } on ProviderNotFoundException {
      return null;
    }
  }
}

class _ModeTabButton extends StatelessWidget {
  const _ModeTabButton({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? const Color(0xFF1F1F28) : Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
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
                    color: selected
                        ? const Color(0xFFE4E1EE)
                        : const Color(0xFFCBC3D7),
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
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

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: Color(0xFFCBC3D7), fontSize: 13),
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              color: Color(0xFFE4E1EE),
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
