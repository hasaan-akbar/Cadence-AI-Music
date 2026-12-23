import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/duration_utils.dart';
import '../../../core/widgets/app_dialog.dart';
import '../../../core/widgets/app_error_widget.dart';
import '../../../shared/enums/playback_status.dart';
import '../../../shared/widgets/main_shell.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../library/providers/library_provider.dart';
import '../../local_music/providers/local_music_provider.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/providers/queue_provider.dart';
import '../../music_player/widgets/mini_player.dart';
import '../../online_music/providers/online_music_provider.dart';
import '../../playlists/providers/playlist_provider.dart';
import '../models/assistant_conversation_model.dart';
import '../models/assistant_response_model.dart';
import '../models/chat_message_model.dart';
import '../models/personalization_model.dart';
import '../providers/assistant_provider.dart';
import '../services/music_context_provider.dart';
import '../widgets/assistant_suggestion_card.dart';
import '../widgets/chat_input_field.dart';
import '../widgets/chat_message_bubble.dart';
import '../widgets/conversation_history_sheet.dart';
import '../widgets/typing_indicator.dart';

/// Cadence AI Assistant / Neural Co-Pilot screen (SRS Screen 01, FR-AI-01..04,
/// FR-PL-04, FR-SEC-01, BR-004, BR-011..013) matching Stitch
/// `cadence_ai_ai_assistant` and `DESIGN.md`.
class AiAssistantScreen extends StatefulWidget {
  const AiAssistantScreen({super.key, this.provider});

  /// Optional provider override for tests or isolated route injection.
  final AssistantProvider? provider;

  @override
  State<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends State<AiAssistantScreen> {
  static const Color _surfaceCanvas = Color(0xFF13121C);
  static const Color _surfaceLowest = Color(0xFF0D0D16);
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _borderColor = Color(0xFF28283F);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _primaryContainer = Color(0xFFA078FF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _secondaryBlue = Color(0xFFADC6FF);
  static const Color _tertiaryGreen = Color(0xFF4AE176);
  static const Color _errorColor = Color(0xFFFFB4AB);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);

  static const List<({String prompt, String subtitle, IconData icon})>
  _starterCards = <({String prompt, String subtitle, IconData icon})>[
    (
      prompt: 'Create a transitional playlist for late-night focus',
      subtitle: 'Curated proposal from the Cadence catalogue',
      icon: Icons.auto_awesome_rounded,
    ),
    (
      prompt: 'Recommend tracks similar to what I am playing',
      subtitle: 'Grounded in your active track & artist',
      icon: Icons.queue_music_rounded,
    ),
    (
      prompt: 'Build an upbeat workout mix',
      subtitle: 'Preview & confirm before loading your queue',
      icon: Icons.bolt_rounded,
    ),
    (
      prompt: 'Explain how Roman lyrics transliteration works',
      subtitle: 'English, Hindi, Urdu & Punjabi lyric modes',
      icon: Icons.subtitles_outlined,
    ),
  ];

  final TextEditingController _inputController = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();

  AssistantProvider? _ownedProvider;
  AssistantProvider? _activeProvider;
  String? _lastObservedUserId;
  bool _hasObservedAuth = false;
  bool _showSuggestionsRail = true;
  int _lastMessageCount = 0;
  bool _wasTyping = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = _maybeWatch<AuthProvider>(context);
    final currentUserId = auth?.user?.id;

    if (_activeProvider == null) {
      final inherited = _maybeRead<AssistantProvider>(context);
      if (widget.provider != null) {
        _activeProvider = widget.provider;
      } else if (inherited != null) {
        _activeProvider = inherited;
      } else {
        _ownedProvider = AssistantProvider(
          readAccessToken: auth?.getAccessToken,
        );
        _activeProvider = _ownedProvider;
      }
      _lastObservedUserId = currentUserId;
      _hasObservedAuth = auth != null;

      final provider = _activeProvider!;
      if (!provider.hasLoadedHistory && !provider.isLoadingHistory) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            unawaited(provider.loadHistory());
            unawaited(provider.loadConversations());
          }
        });
      }
      return;
    }

    // Re-sync owner-scoped conversation history whenever the signed-in user
    // changes or signs out (SRS FR-SEC-01, BR-002).
    if (_hasObservedAuth && currentUserId != _lastObservedUserId) {
      _lastObservedUserId = currentUserId;
      final provider = _activeProvider!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (currentUserId == null || currentUserId.isEmpty) {
          provider.clearForSignOut();
        } else {
          unawaited(provider.loadHistory(refresh: true));
        }
      });
    }
  }

  @override
  void dispose() {
    _inputController.dispose();
    _inputFocusNode.dispose();
    _scrollController.dispose();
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

  Map<String, dynamic>? _currentPlaybackContext() {
    final contextProvider = MusicContextProvider(
      playerProvider: _maybeRead<PlayerProvider>(context),
      queueProvider: _maybeRead<QueueProvider>(context),
      localMusicProvider: _maybeRead<LocalMusicProvider>(context),
      onlineMusicProvider: _maybeRead<OnlineMusicProvider>(context),
      playlistProvider: _maybeRead<PlaylistProvider>(context),
      libraryProvider: _maybeRead<LibraryProvider>(context),
    );
    return contextProvider.captureApiContext();
  }

  Future<void> _handleNewConversation(AssistantProvider provider) async {
    final created = await provider.createConversation();
    if (!mounted) return;
    if (created != null) {
      _showSnackBar('Started a new conversation.');
    } else if (provider.errorMessage != null) {
      _showSnackBar(provider.errorMessage!);
    }
  }

  Future<void> _openConversationsSheet(AssistantProvider provider) async {
    unawaited(provider.loadConversations());
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => ConversationHistorySheet(
        conversations: provider.conversations,
        activeConversationId: provider.activeConversationId,
        isLoading: provider.isLoadingConversations,
        onCreateNew: () => unawaited(_handleNewConversation(provider)),
        onSelectConversation: (id) =>
            unawaited(provider.selectConversation(id)),
        onDeleteConversation: (conv) =>
            unawaited(_confirmDeleteConversation(provider, conv)),
      ),
    );
  }

  Future<void> _confirmDeleteConversation(
    AssistantProvider provider,
    AssistantConversationModel conversation,
  ) async {
    final confirmed = await AppDialog.showConfirmation(
      context,
      title: 'Delete Conversation?',
      message:
          'Permanently delete "${conversation.title}" and all messages inside it?',
      confirmLabel: 'Delete',
      isDestructive: true,
      confirmButtonKey: const Key('assistant_delete_conversation_confirm'),
    );
    if (!mounted || !confirmed) return;
    final deleted = await provider.deleteConversation(conversation.id);
    if (!mounted) return;
    _showSnackBar(
      deleted
          ? 'Conversation deleted.'
          : (provider.errorMessage ?? 'Could not delete conversation.'),
    );
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final maxExtent = _scrollController.position.maxScrollExtent;
      _scrollController.animateTo(
        maxExtent,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    });
  }

  Future<void> _submitPrompt([String? explicitPrompt]) async {
    final provider = _activeProvider;
    if (provider == null) return;
    final text = (explicitPrompt ?? _inputController.text).trim();
    if (text.isEmpty) return;

    if (explicitPrompt == null) {
      _inputController.clear();
    }
    _inputFocusNode.unfocus();
    await provider.sendPrompt(text, playbackContext: _currentPlaybackContext());
    _scrollToBottom();
  }

  Future<void> _handlePreviewTrack(AssistantRecommendedTrack track) async {
    final player = _maybeRead<PlayerProvider>(context);
    if (player == null) return;

    final current = player.state.currentTrack;
    if (current != null && current.id == track.id) {
      await player.togglePlayPause();
      return;
    }
    await player.playTrack(
      track.toTrackModel(),
      contextLabel: 'AI Assistant Preview',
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
        ),
      ]),
    );
  }

  /// Prompts the user before modifying the active playback queue (SRS FR-AI-04,
  /// BR-004: append by default, explicit confirmation before replacing queue).
  Future<void> _handleLoadQueue(AssistantPlaylistProposal proposal) async {
    if (proposal.tracks.isEmpty) return;
    final queueProvider = _maybeRead<QueueProvider>(context);
    final playerProvider = _maybeRead<PlayerProvider>(context);
    if (queueProvider == null && playerProvider == null) return;

    final hasExistingQueue =
        (queueProvider != null && !queueProvider.isEmpty) ||
        playerProvider?.state.currentTrack != null;

    final existingCount = queueProvider?.length ?? 0;
    final choice = await AppDialog.showQueueOverwrite(
      context,
      title: 'Load Proposed Tracks',
      message: hasExistingQueue
          ? 'Choose whether to append ${proposal.trackCount} proposed '
                '${proposal.trackCount == 1 ? 'track' : 'tracks'} to your '
                'existing queue or replace the current playback queue.'
          : 'Load ${proposal.trackCount} proposed '
                '${proposal.trackCount == 1 ? 'track' : 'tracks'} from '
                '"${proposal.title}" into your playback queue?',
      hasExistingQueue: hasExistingQueue,
      statusTag: hasExistingQueue
          ? (existingCount > 0 ? '$existingCount in Queue' : 'Session Active')
          : null,
      artworkUrl: proposal.tracks.first.artworkUrl,
      appendLabel: 'Append to Queue',
      replaceLabel: 'Replace Queue',
      singleLoadLabel: 'Load Queue',
      appendButtonKey: const Key('assistant_queue_append_confirm'),
      replaceButtonKey: const Key('assistant_queue_replace_confirm'),
    );

    if (!mounted || choice == QueueOverwriteAction.cancel) return;

    final tracks = proposal.tracks
        .map((t) => t.toTrackModel())
        .toList(growable: false);

    if (choice == QueueOverwriteAction.append && queueProvider != null) {
      for (final track in tracks) {
        queueProvider.addToQueue(track);
      }
      _showSnackBar(
        'Appended ${tracks.length} ${tracks.length == 1 ? 'track' : 'tracks'} to your queue.',
      );
    } else if (playerProvider != null) {
      await playerProvider.playTrack(
        tracks.first,
        queue: tracks,
        queueIndex: 0,
        contextLabel: proposal.title,
      );
      if (mounted) {
        _showSnackBar('Loaded "${proposal.title}" into your queue.');
      }
    } else if (queueProvider != null) {
      queueProvider.setQueue(tracks, initialIndex: 0);
      _showSnackBar('Loaded "${proposal.title}" into your queue.');
    }
  }

  /// Opens Stem Isolation or explains conditional capability honestly
  /// (SRS Screen 01, FR-STUDIO-03).
  void _handleTuneStems() {
    Navigator.of(context).pushNamed(RouteNames.stemIsolation);
  }

  /// Confirms and persists an AI-proposed playlist via `POST /api/v1/playlists`
  /// (SRS FR-PL-04, BR-013, FR-AI-03).
  Future<void> _handleSaveProposal(
    ChatMessageModel message,
    AssistantPlaylistProposal proposal,
  ) async {
    final playlistProvider = _maybeRead<PlaylistProvider>(context);
    if (playlistProvider == null) {
      _showSnackBar('Playlist service is unavailable right now.');
      return;
    }

    final titleController = TextEditingController(text: proposal.title);
    final descController = TextEditingController(
      text: proposal.subtitle ?? 'Created with Cadence AI Assistant',
    );

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: _surfaceContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: _borderColor),
          ),
          title: const Text(
            'Save Proposed Playlist',
            style: TextStyle(
              fontFamily: AppFonts.display,
              color: _textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Confirm details before saving ${proposal.trackCount} '
                '${proposal.trackCount == 1 ? 'track' : 'tracks'} to your personal playlists.',
                style: const TextStyle(
                  fontFamily: AppFonts.primary,
                  fontSize: 13,
                  color: _textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('assistant_save_playlist_title'),
                controller: titleController,
                style: const TextStyle(color: _textPrimary),
                decoration: const InputDecoration(labelText: 'Playlist Title'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: descController,
                maxLines: 2,
                style: const TextStyle(color: _textPrimary),
                decoration: const InputDecoration(labelText: 'Description'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('assistant_save_playlist_confirm'),
              style: FilledButton.styleFrom(
                backgroundColor: _primaryViolet,
                foregroundColor: _onPrimary,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Save Playlist'),
            ),
          ],
        );
      },
    );

    final playlistName = titleController.text.trim();
    final description = descController.text.trim();
    titleController.dispose();
    descController.dispose();

    if (!mounted || confirmed != true) return;
    if (playlistName.isEmpty) {
      _showSnackBar('Playlist title cannot be empty.');
      return;
    }

    final created = await playlistProvider.createPlaylist(
      name: playlistName,
      description: description,
      visibility: 'private',
      trackIds: proposal.tracks.map((t) => t.id).toList(growable: false),
      isAiGenerated: true,
    );

    if (!mounted) return;

    if (created != null) {
      _activeProvider?.markProposalSaved(message.id);
      unawaited(
        _activeProvider?.recordListeningEvents(
          proposal.tracks
              .map(
                (t) => ListeningEventInput(
                  eventType: ListeningEventType.songAddedToPlaylist,
                  trackId: t.id,
                  trackTitle: t.title,
                  artistId: t.artistId,
                  artistName: t.artistName,
                  genres: t.genres,
                ),
              )
              .toList(growable: false),
        ),
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved "${created.title}" to your playlists.'),
          action: SnackBarAction(
            label: 'View',
            onPressed: () {
              Navigator.of(context)
                  .pushNamed(RouteNames.playlistDetails, arguments: created.id);
            },
          ),
        ),
      );
    } else {
      _showSnackBar(
        playlistProvider.errorMessage ??
            'Could not save playlist right now. Please try again.',
      );
    }
  }

  /// Confirms destructive clearing of persisted conversation history
  /// (SRS BR-017, FR-SEC-02).
  Future<void> _confirmClearHistory(AssistantProvider provider) async {
    final confirmed = await AppDialog.showConfirmation(
      context,
      title: 'Clear Conversation?',
      message: 'This permanently deletes your saved AI Assistant messages from your account history.',
      confirmLabel: 'Clear History',
      isDestructive: true,
      confirmButtonKey: const Key('assistant_clear_history_confirm'),
    );

    if (!mounted || !confirmed) return;
    final cleared = await provider.clearHistory();
    if (!mounted) return;
    _showSnackBar(
      cleared
          ? 'Conversation history cleared.'
          : (provider.errorMessage ?? 'Could not clear history.'),
    );
  }

  void _handleVoiceInputTap() {
    // Per SRS FR-SEARCH-04 / BR-018, never claim voice capture is active when
    // no speech recognition provider is configured.
    _showSnackBar(
      'Voice dictation requires microphone permission and an enabled speech provider. Type or tap a quick prompt instead.',
    );
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final provider = _activeProvider!;
    final isInsideMainShell =
        context.findAncestorWidgetOfExactType<MainShell>() != null;

    return ChangeNotifierProvider<AssistantProvider>.value(
      value: provider,
      child: Consumer<AssistantProvider>(
        builder: (context, assistant, _) {
          final auth = _maybeWatch<AuthProvider>(context);
          final player = _maybeWatch<PlayerProvider>(context);
          final activeTrack = player?.state.currentTrack;
          final isAudioPlaying = player?.state.status == PlaybackStatus.playing;
          final playbackProgress = player?.state.progress ?? 0.0;

          if (assistant.messages.length != _lastMessageCount ||
              assistant.isTyping != _wasTyping) {
            _lastMessageCount = assistant.messages.length;
            _wasTyping = assistant.isTyping;
            if (assistant.messages.isNotEmpty || assistant.isTyping) {
              _scrollToBottom();
            }
          }

          final canPop = Navigator.of(context).canPop();
          final showStandaloneMiniPlayer =
              !isInsideMainShell && activeTrack != null;

          return Scaffold(
            backgroundColor: _surfaceCanvas,
            body: SafeArea(
              bottom: !isInsideMainShell,
              child: Column(
                children: [
                  _buildTopBar(
                    context: context,
                    assistant: assistant,
                    auth: auth,
                    canPop: canPop,
                  ),
                  _buildStatusSubHeader(
                    assistant: assistant,
                    activeTrackTitle: activeTrack?.title,
                    activeTrackDuration: activeTrack?.duration,
                  ),
                  Expanded(
                    child: _buildBodyContent(
                      context: context,
                      assistant: assistant,
                      activeTrackId: activeTrack?.id,
                      isAudioPlaying: isAudioPlaying,
                      playbackProgress: playbackProgress,
                    ),
                  ),
                  if (!assistant.isUnauthenticated &&
                      !assistant.isSessionExpired &&
                      _showSuggestionsRail &&
                      assistant.suggestedPrompts.isNotEmpty)
                    _buildSuggestionsRail(assistant),
                  _buildBottomDock(
                    assistant: assistant,
                    showStandaloneMiniPlayer: showStandaloneMiniPlayer,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildTopBar({
    required BuildContext context,
    required AssistantProvider assistant,
    required AuthProvider? auth,
    required bool canPop,
  }) {
    final displayName = auth?.user?.displayName.trim() ?? '';
    final initial = displayName.isNotEmpty
        ? displayName[0].toUpperCase()
        : null;

    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: const BoxDecoration(
        color: _surfaceCanvas,
        border: Border(bottom: BorderSide(color: _borderColor, width: 1)),
      ),
      child: Row(
        children: [
          if (canPop)
            IconButton(
              key: const Key('assistant_back_button'),
              tooltip: 'Go Back',
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(
                Icons.arrow_back_rounded,
                color: _textPrimary,
                size: 22,
              ),
            )
          else
            Container(
              width: 34,
              height: 34,
              margin: const EdgeInsets.only(left: 4, right: 10),
              decoration: BoxDecoration(
                color: _primaryContainer.withValues(alpha: 0.2),
                shape: BoxShape.circle,
                border: Border.all(
                  color: _primaryViolet.withValues(alpha: 0.45),
                ),
              ),
              child: const Icon(
                Icons.auto_awesome,
                size: 18,
                color: _primaryViolet,
              ),
            ),
          const Expanded(
            child: Text(
              'AI Assistant',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppFonts.display,
                fontSize: 21,
                fontWeight: FontWeight.w700,
                color: _textPrimary,
                letterSpacing: -0.2,
              ),
            ),
          ),
          if (!assistant.isUnauthenticated && !assistant.isSessionExpired) ...[
            IconButton(
              key: const Key('assistant_conversations_button'),
              tooltip: 'Conversations',
              onPressed: () => unawaited(_openConversationsSheet(assistant)),
              icon: const Icon(
                Icons.history_rounded,
                color: _textSecondary,
                size: 21,
              ),
            ),
            IconButton(
              key: const Key('assistant_new_chat_button'),
              tooltip: 'New Conversation',
              onPressed: assistant.isTyping
                  ? null
                  : () => unawaited(_handleNewConversation(assistant)),
              icon: const Icon(
                Icons.add_comment_outlined,
                color: _primaryViolet,
                size: 20,
              ),
            ),
          ],
          PopupMenuButton<String>(
            key: const Key('assistant_more_menu'),
            tooltip: 'More Options',
            color: _surfaceHigh,
            icon: const Icon(
              Icons.more_vert_rounded,
              color: _textSecondary,
              size: 22,
            ),
            onSelected: (value) {
              switch (value) {
                case 'refresh':
                  unawaited(assistant.loadHistory(refresh: true));
                case 'clear':
                  unawaited(_confirmClearHistory(assistant));
                case 'mood_discovery':
                  Navigator.of(context)
                      .pushNamed(RouteNames.moodActivityDiscovery);
                case 'playlist_generator':
                  Navigator.of(context)
                      .pushNamed(RouteNames.aiPlaylistGenerator);
              }
            },
            itemBuilder: (_) => <PopupMenuEntry<String>>[
              const PopupMenuItem<String>(
                value: 'refresh',
                child: Row(
                  children: [
                    Icon(Icons.refresh_rounded, size: 18, color: _textPrimary),
                    SizedBox(width: 10),
                    Text(
                      'Refresh History',
                      style: TextStyle(color: _textPrimary),
                    ),
                  ],
                ),
              ),
              const PopupMenuItem<String>(
                value: 'mood_discovery',
                child: Row(
                  children: [
                    Icon(Icons.mood_rounded, size: 18, color: _secondaryBlue),
                    SizedBox(width: 10),
                    Text(
                      'Mood & Activity Discovery',
                      style: TextStyle(color: _textPrimary),
                    ),
                  ],
                ),
              ),
              const PopupMenuItem<String>(
                value: 'playlist_generator',
                child: Row(
                  children: [
                    Icon(
                      Icons.playlist_add_rounded,
                      size: 18,
                      color: _primaryViolet,
                    ),
                    SizedBox(width: 10),
                    Text(
                      'AI Playlist Generator',
                      style: TextStyle(color: _textPrimary),
                    ),
                  ],
                ),
              ),
              if (assistant.hasMessages)
                const PopupMenuItem<String>(
                  value: 'clear',
                  child: Row(
                    children: [
                      Icon(
                        Icons.delete_outline_rounded,
                        size: 18,
                        color: _errorColor,
                      ),
                      SizedBox(width: 10),
                      Text(
                        'Clear Conversation',
                        style: TextStyle(color: _errorColor),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(width: 2),
          Tooltip(
            message: auth?.isAuthenticated == true ? 'Profile' : 'Sign In',
            child: InkWell(
              key: const Key('assistant_profile_avatar'),
              customBorder: const CircleBorder(),
              onTap: () {
                Navigator.of(context).pushNamed(
                  auth?.isAuthenticated == true
                      ? RouteNames.profile
                      : RouteNames.signIn,
                );
              },
              child: CircleAvatar(
                radius: 16,
                backgroundColor: _primaryViolet,
                child: initial != null
                    ? Text(
                        initial,
                        style: const TextStyle(
                          fontFamily: AppFonts.interactive,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: _onPrimary,
                        ),
                      )
                    : const Icon(
                        Icons.person_rounded,
                        size: 18,
                        color: _onPrimary,
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Pinned status sub-header reflecting real session/provider/playback state
  /// (SRS §7.1 & §18.5: no fake BPM/frequency telemetry, pulse only while active).
  Widget _buildStatusSubHeader({
    required AssistantProvider assistant,
    required String? activeTrackTitle,
    required Duration? activeTrackDuration,
  }) {
    final bool isActiveTask = assistant.isTyping || assistant.isLoadingHistory;
    final bool hasIssue =
        assistant.isUnauthenticated ||
        assistant.isSessionExpired ||
        assistant.errorMessage != null;

    final Color dotColor = hasIssue
        ? _errorColor
        : (isActiveTask ? _primaryViolet : _tertiaryGreen);
    final String statusText = assistant.isTyping
        ? 'GENERATING REPLY'
        : (assistant.isUnauthenticated || assistant.isSessionExpired
              ? 'SIGN IN REQUIRED'
              : assistant.providerStatus.displayLabel.toUpperCase());

    final activeConvTitle = assistant.activeConversation?.title;
    final String contextText =
        activeTrackTitle != null && activeTrackTitle.isNotEmpty
        ? activeTrackTitle
        : (activeConvTitle != null && activeConvTitle.isNotEmpty
              ? activeConvTitle
              : (assistant.hasMessages
                    ? '${assistant.messages.length} ${assistant.messages.length == 1 ? 'message' : 'messages'}'
                    : 'Ready to assist'));

    final String pillText =
        activeTrackDuration != null && activeTrackDuration > Duration.zero
        ? DurationUtils.formatTrackDuration(activeTrackDuration)
        : (assistant.providerStatus.externalConfigured
              ? 'Live AI'
              : 'Catalogue');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: const BoxDecoration(
        color: _surfaceLowest,
        border: Border(bottom: BorderSide(color: _borderColor, width: 1)),
      ),
      child: Row(
        children: [
          _StatusDot(color: dotColor, animatePulse: isActiveTask),
          const SizedBox(width: 7),
          Flexible(
            flex: 0,
            child: Text(
              statusText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppFonts.interactive,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.7,
                color: dotColor,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              '•',
              style: TextStyle(
                color: _textSecondary.withValues(alpha: 0.45),
                fontSize: 10,
              ),
            ),
          ),
          Expanded(
            child: Text(
              contextText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: AppFonts.primary,
                fontSize: 12,
                color: _textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: _surfaceHigh,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              pillText,
              style: const TextStyle(
                fontFamily: AppFonts.interactive,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: _secondaryBlue,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBodyContent({
    required BuildContext context,
    required AssistantProvider assistant,
    required String? activeTrackId,
    required bool isAudioPlaying,
    required double playbackProgress,
  }) {
    if (assistant.isLoadingHistory && !assistant.hasMessages) {
      return _buildLoadingSkeleton();
    }

    if (assistant.isUnauthenticated ||
        (assistant.isSessionExpired && !assistant.hasMessages)) {
      return _buildAuthRequiredState(
        isExpired: assistant.isSessionExpired,
        onSignIn: () async {
          await Navigator.of(context).pushNamed(RouteNames.signIn);
          if (mounted) {
            unawaited(assistant.loadHistory(refresh: true));
          }
        },
      );
    }

    if (assistant.errorMessage != null && !assistant.hasMessages) {
      return AppErrorWidget(
        message: assistant.errorMessage!,
        onRetry: () => assistant.loadHistory(refresh: true),
      );
    }

    if (!assistant.hasMessages && !assistant.isTyping) {
      return _buildEmptyState(assistant);
    }

    return RefreshIndicator(
      color: _primaryViolet,
      backgroundColor: _surfaceContainer,
      onRefresh: () => assistant.loadHistory(refresh: true),
      child: ListView.separated(
        key: const Key('assistant_message_list'),
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
        itemCount: assistant.messages.length + (assistant.isTyping ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: 18),
        itemBuilder: (context, index) {
          if (index >= assistant.messages.length) {
            return const TypingIndicator(
              key: Key('assistant_typing_indicator'),
              statusLabel: 'Cadence AI is thinking...',
            );
          }
          final msg = assistant.messages[index];
          return ChatMessageBubble(
            key: Key('assistant_message_${msg.id}'),
            message: msg,
            activeTrackId: activeTrackId,
            isAudioPlaying: isAudioPlaying,
            playbackProgress: playbackProgress,
            isSessionExpired: assistant.isSessionExpired,
            onPreviewTrack: _handlePreviewTrack,
            onLoadQueue: _handleLoadQueue,
            onTuneStems: _handleTuneStems,
            onSaveProposal: _handleSaveProposal,
            onRetry: msg.isError
                ? () => assistant.retryFailedMessage(
                    msg,
                    playbackContext: _currentPlaybackContext(),
                  )
                : null,
            onSignIn: () async {
              await Navigator.of(context).pushNamed(RouteNames.signIn);
              if (mounted) {
                unawaited(assistant.loadHistory(refresh: true));
              }
            },
          );
        },
      ),
    );
  }

  Widget _buildLoadingSkeleton() {
    return ListView(
      key: const Key('assistant_loading_state'),
      padding: const EdgeInsets.all(16),
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: Container(
            width: 220,
            height: 54,
            decoration: BoxDecoration(
              color: _surfaceHigh.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
        const SizedBox(height: 18),
        Container(
          height: 132,
          decoration: BoxDecoration(
            color: _surfaceContainer,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _borderColor),
          ),
        ),
        const SizedBox(height: 18),
        const Center(
          child: CircularProgressIndicator(
            strokeWidth: 2.2,
            color: _primaryViolet,
          ),
        ),
      ],
    );
  }

  Widget _buildAuthRequiredState({
    required bool isExpired,
    required VoidCallback onSignIn,
  }) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Container(
          key: const Key('assistant_auth_required'),
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: _surfaceContainer,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _borderColor),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: _primaryContainer.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.lock_outline_rounded,
                  color: _primaryViolet,
                  size: 26,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                isExpired ? 'Session Expired' : 'Sign In to Use AI Assistant',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: AppFonts.display,
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  color: _textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                isExpired
                    ? 'Your session has expired. Sign in again to resume your private Cadence AI conversation history.'
                    : 'Your conversations, playlist proposals, and listening context are private to your account. Sign in to chat with Cadence AI.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: AppFonts.primary,
                  fontSize: 13.5,
                  height: 1.48,
                  color: _textSecondary,
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const Key('assistant_auth_signin_button'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _primaryViolet,
                    foregroundColor: _onPrimary,
                    minimumSize: const Size.fromHeight(46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: onSignIn,
                  icon: const Icon(Icons.login_rounded, size: 18),
                  label: const Text('Sign In'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(AssistantProvider assistant) {
    return ListView(
      key: const Key('assistant_empty_state'),
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: _surfaceContainer,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: const BoxDecoration(
                      color: _primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.auto_awesome,
                      size: 18,
                      color: Color(0xFF340080),
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Cadence Music Co-Pilot',
                      style: TextStyle(
                        fontFamily: AppFonts.display,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: _textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Text(
                'Ask for mood-based playlist proposals, tracks similar to your current song, music explanations, or lyrics transliteration guidance. Every playlist and queue update asks for your confirmation first.',
                style: TextStyle(
                  fontFamily: AppFonts.primary,
                  fontSize: 13.5,
                  height: 1.5,
                  color: _textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const Row(
          children: [
            Icon(Icons.bolt_rounded, size: 15, color: _primaryViolet),
            SizedBox(width: 6),
            Text(
              'SUGGESTED PROMPTS',
              style: TextStyle(
                fontFamily: AppFonts.interactive,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
                color: _textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < _starterCards.length; i++) ...[
          AssistantSuggestionCard(
            key: Key('assistant_starter_card_$i'),
            prompt: _starterCards[i].prompt,
            subtitle: _starterCards[i].subtitle,
            icon: _starterCards[i].icon,
            enabled: !assistant.isTyping,
            onTap: () => _submitPrompt(_starterCards[i].prompt),
          ),
          if (i < _starterCards.length - 1) const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildSuggestionsRail(AssistantProvider assistant) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      decoration: const BoxDecoration(
        color: _surfaceCanvas,
        border: Border(top: BorderSide(color: _borderColor, width: 1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.bolt_rounded, size: 14, color: _primaryViolet),
              SizedBox(width: 4),
              Text(
                'QUICK PROMPTS',
                style: TextStyle(
                  fontFamily: AppFonts.interactive,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.7,
                  color: _textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 36,
            child: ListView.separated(
              key: const Key('assistant_suggestions_rail'),
              scrollDirection: Axis.horizontal,
              itemCount: assistant.suggestedPrompts.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final prompt = assistant.suggestedPrompts[index];
                return AssistantSuggestionCard(
                  key: Key('assistant_suggestion_chip_$index'),
                  prompt: prompt,
                  compact: true,
                  enabled: !assistant.isTyping,
                  onTap: () => _submitPrompt(prompt),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomDock({
    required AssistantProvider assistant,
    required bool showStandaloneMiniPlayer,
  }) {
    final inputEnabled =
        !assistant.isUnauthenticated && !assistant.isSessionExpired;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      color: _surfaceCanvas,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ChatInputField(
            controller: _inputController,
            focusNode: _inputFocusNode,
            isSending: assistant.isTyping,
            enabled: inputEnabled,
            maxLength: AssistantProvider.maxPromptLength,
            onSend: () => _submitPrompt(),
            onToggleSuggestions: () {
              setState(() => _showSuggestionsRail = !_showSuggestionsRail);
            },
            onVoiceTap: _handleVoiceInputTap,
          ),
          if (showStandaloneMiniPlayer) ...[
            const SizedBox(height: 8),
            const MiniPlayer(floating: false),
          ],
        ],
      ),
    );
  }
}

/// Live status dot that animates a subtle pulse strictly when [animatePulse] is
/// true (SRS §18.5).
class _StatusDot extends StatefulWidget {
  const _StatusDot({required this.color, required this.animatePulse});

  final Color color;
  final bool animatePulse;

  @override
  State<_StatusDot> createState() => _StatusDotState();
}

class _StatusDotState extends State<_StatusDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    if (widget.animatePulse) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant _StatusDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animatePulse && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    } else if (!widget.animatePulse && _controller.isAnimating) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 10,
      height: 10,
      child: Center(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final haloOpacity = widget.animatePulse
                ? (0.15 + 0.45 * _controller.value)
                : 0.0;
            return Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: widget.color.withValues(alpha: haloOpacity),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: widget.color,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
