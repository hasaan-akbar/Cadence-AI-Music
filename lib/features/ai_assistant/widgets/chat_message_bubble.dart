import 'package:flutter/material.dart';

import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/duration_utils.dart';
import '../../playlists/widgets/playlist_cover.dart';
import '../models/assistant_response_model.dart';
import '../models/chat_message_model.dart';

/// Renders a single user prompt bubble, assistant response (including optional
/// Playlist Proposal Card and Preview-Only Stem Matrix), or inline error card
/// matching Stitch `cadence_ai_ai_assistant` and `DESIGN.md`.
class ChatMessageBubble extends StatefulWidget {
  const ChatMessageBubble({
    super.key,
    required this.message,
    this.activeTrackId,
    this.isAudioPlaying = false,
    this.playbackProgress = 0.0,
    this.onPreviewTrack,
    this.onLoadQueue,
    this.onTuneStems,
    this.onSaveProposal,
    this.onRetry,
    this.onSignIn,
    this.isSessionExpired = false,
  });

  final ChatMessageModel message;
  final String? activeTrackId;
  final bool isAudioPlaying;
  final double playbackProgress;
  final ValueChanged<AssistantRecommendedTrack>? onPreviewTrack;
  final ValueChanged<AssistantPlaylistProposal>? onLoadQueue;
  final VoidCallback? onTuneStems;
  final void Function(
    ChatMessageModel message,
    AssistantPlaylistProposal proposal,
  )?
  onSaveProposal;
  final VoidCallback? onRetry;
  final VoidCallback? onSignIn;
  final bool isSessionExpired;

  @override
  State<ChatMessageBubble> createState() => _ChatMessageBubbleState();
}

class _ChatMessageBubbleState extends State<ChatMessageBubble> {
  int _selectedTrackIndex = 0;

  static const Color _surfaceLowest = Color(0xFF0D0D16);
  static const Color _surfaceLow = Color(0xFF1B1B24);
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _borderColor = Color(0xFF28283F);
  static const Color _outlineVariant = Color(0xFF494454);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _primaryContainer = Color(0xFFA078FF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _onPrimaryContainer = Color(0xFF340080);
  static const Color _secondaryBlue = Color(0xFFADC6FF);
  static const Color _tertiaryGreen = Color(0xFF4AE176);
  static const Color _errorContainer = Color(0xFF93000A);
  static const Color _onErrorContainer = Color(0xFFFFDAD6);
  static const Color _errorColor = Color(0xFFFFB4AB);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);

  static const List<double> _waveformHeights = <double>[
    8,
    12,
    20,
    16,
    24,
    13,
    9,
    17,
    21,
    14,
    19,
    23,
    15,
    9,
    13,
    20,
    10,
    16,
    12,
    7,
    11,
    15,
  ];

  @override
  Widget build(BuildContext context) {
    final msg = widget.message;
    if (msg.isUser) {
      return _buildUserBubble(msg);
    }
    if (msg.isError) {
      return _buildErrorBubble(msg);
    }
    return _buildAssistantResponse(msg);
  }

  Widget _buildUserBubble(ChatMessageModel msg) {
    return Padding(
      padding: const EdgeInsets.only(left: 36),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            decoration: BoxDecoration(
              color: _surfaceHigh,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(16),
                topRight: Radius.circular(4),
                bottomLeft: Radius.circular(16),
                bottomRight: Radius.circular(16),
              ),
              border: Border.all(color: _borderColor),
            ),
            child: Text(
              msg.content,
              style: const TextStyle(
                fontFamily: AppFonts.primary,
                fontSize: 14,
                height: 1.48,
                color: _textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Text(
              _formatTimestamp(msg.timestamp),
              style: const TextStyle(
                fontFamily: AppFonts.interactive,
                fontSize: 10,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.4,
                color: _textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBubble(ChatMessageModel msg) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildAssistantHeader(
          badgeLabel: 'Connection Issue',
          badgeColor: _errorColor,
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.only(left: 32),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _surfaceContainer,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _errorColor.withValues(alpha: 0.45)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      size: 18,
                      color: _errorColor,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        msg.content,
                        style: const TextStyle(
                          fontFamily: AppFonts.primary,
                          fontSize: 13.5,
                          height: 1.4,
                          color: _onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.isSessionExpired && widget.onSignIn != null)
                      FilledButton.icon(
                        key: Key('assistant_signin_${msg.id}'),
                        style: FilledButton.styleFrom(
                          backgroundColor: _primaryViolet,
                          foregroundColor: _onPrimary,
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: widget.onSignIn,
                        icon: const Icon(Icons.login_rounded, size: 16),
                        label: const Text('Sign In'),
                      )
                    else if (widget.onRetry != null)
                      FilledButton.icon(
                        key: Key('assistant_retry_${msg.id}'),
                        style: FilledButton.styleFrom(
                          backgroundColor: _surfaceHigh,
                          foregroundColor: _textPrimary,
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: widget.onRetry,
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: const Text('Retry'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAssistantResponse(ChatMessageModel msg) {
    final badge = msg.badgeLabel ?? _fallbackBadge(msg.intent);
    final badgeColor = msg.intent == 'stem_preview'
        ? _tertiaryGreen
        : _primaryViolet;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildAssistantHeader(badgeLabel: badge, badgeColor: badgeColor),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.only(left: 32),
          child: Text(
            msg.content,
            style: const TextStyle(
              fontFamily: AppFonts.primary,
              fontSize: 14,
              height: 1.5,
              color: _textSecondary,
            ),
          ),
        ),
        if (msg.proposal != null && msg.proposal!.tracks.isNotEmpty) ...[
          const SizedBox(height: 12),
          _buildProposalCard(msg, msg.proposal!),
        ],
        if (msg.stemPreview != null && msg.stemPreview!.stems.isNotEmpty) ...[
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(left: 32),
            child: _buildStemPreviewCard(msg.stemPreview!),
          ),
        ],
      ],
    );
  }

  Widget _buildAssistantHeader({
    required String badgeLabel,
    required Color badgeColor,
  }) {
    return Row(
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: const BoxDecoration(
            color: _primaryContainer,
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.auto_awesome,
            size: 14,
            color: _onPrimaryContainer,
          ),
        ),
        const SizedBox(width: 8),
        const Text(
          'Cadence AI',
          style: TextStyle(
            fontFamily: AppFonts.interactive,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: _textPrimary,
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: badgeColor.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            badgeLabel,
            style: TextStyle(
              fontFamily: AppFonts.interactive,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.4,
              color: badgeColor,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildProposalCard(
    ChatMessageModel msg,
    AssistantPlaylistProposal proposal,
  ) {
    final safeIdx = _selectedTrackIndex.clamp(0, proposal.tracks.length - 1);
    final previewTrack = proposal.tracks[safeIdx];
    final isPreviewActive =
        widget.activeTrackId != null && widget.activeTrackId == previewTrack.id;
    final isPreviewPlaying = isPreviewActive && widget.isAudioPlaying;
    final progressRatio = isPreviewActive
        ? widget.playbackProgress.clamp(0.0, 1.0)
        : 0.0;

    final durationLabel = proposal.totalDurationSeconds > 0
        ? '${DurationUtils.formatTrackDuration(proposal.totalDuration)}'
              '${proposal.hasApproximateDuration ? ' approx.' : ''}'
        : 'Duration varies';

    return Container(
      key: Key('assistant_proposal_card_${msg.id}'),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header banner with artwork scrim + metadata pills (Stitch reference)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[Color(0xFF29253B), Color(0xFF1F1F28)],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: _surfaceLowest.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        proposal.categoryLabel.toUpperCase(),
                        style: const TextStyle(
                          fontFamily: AppFonts.interactive,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.7,
                          color: _secondaryBlue,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: _surfaceLowest.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            msg.isSavedProposal
                                ? Icons.check_circle_rounded
                                : Icons.tune_rounded,
                            size: 13,
                            color: _tertiaryGreen,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            msg.isSavedProposal ? 'Saved' : 'Proposal',
                            style: const TextStyle(
                              fontFamily: AppFonts.interactive,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: _tertiaryGreen,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  proposal.title,
                  style: const TextStyle(
                    fontFamily: AppFonts.display,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                    color: _textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${proposal.trackCount} ${proposal.trackCount == 1 ? 'Track' : 'Tracks'}',
                      style: const TextStyle(
                        fontFamily: AppFonts.interactive,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _textSecondary,
                      ),
                    ),
                    const Text(
                      '•',
                      style: TextStyle(color: _textSecondary, fontSize: 12),
                    ),
                    Text(
                      durationLabel,
                      style: const TextStyle(
                        fontFamily: AppFonts.interactive,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _textSecondary,
                      ),
                    ),
                    if (proposal.subtitle != null &&
                        proposal.subtitle!.trim().isNotEmpty) ...[
                      const Text(
                        '•',
                        style: TextStyle(color: _textSecondary, fontSize: 12),
                      ),
                      Text(
                        proposal.subtitle!,
                        style: const TextStyle(
                          fontFamily: AppFonts.interactive,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _primaryViolet,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),

          // Interactive Acoustic Preview Strip (real track playback via PlayerProvider)
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _surfaceLow,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _borderColor),
                  ),
                  child: Row(
                    children: [
                      Material(
                        color: _primaryViolet,
                        shape: const CircleBorder(),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          key: Key('assistant_preview_play_${msg.id}'),
                          onTap: () =>
                              widget.onPreviewTrack?.call(previewTrack),
                          child: SizedBox(
                            width: 40,
                            height: 40,
                            child: Icon(
                              isPreviewPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: _onPrimary,
                              size: 22,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                PlaylistCover(
                                  coverUrl: previewTrack.artworkUrl,
                                  size: 32,
                                  borderRadius: 6,
                                  seedKey: previewTrack.id,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        previewTrack.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontFamily: AppFonts.interactive,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: _textPrimary,
                                        ),
                                      ),
                                      Text(
                                        previewTrack.artistName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontFamily: AppFonts.primary,
                                          fontSize: 11,
                                          color: _textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  previewTrack.bpm != null
                                      ? '${previewTrack.bpm} BPM'
                                      : DurationUtils.formatTrackDuration(
                                          previewTrack.duration,
                                        ),
                                  style: const TextStyle(
                                    fontFamily: AppFonts.interactive,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: _textSecondary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            SizedBox(
                              height: 24,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: List<Widget>.generate(
                                  _waveformHeights.length,
                                  (i) {
                                    final barFraction =
                                        (i + 1) / _waveformHeights.length;
                                    final filled = isPreviewActive
                                        ? barFraction <= progressRatio
                                        : i < 8;
                                    return Expanded(
                                      child: Center(
                                        child: Container(
                                          width: 3,
                                          height: _waveformHeights[i],
                                          decoration: BoxDecoration(
                                            color: filled
                                                ? _primaryViolet
                                                : _outlineVariant,
                                            borderRadius: BorderRadius.circular(
                                              999,
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Track list peek when proposal has multiple tracks
                if (proposal.tracks.length > 1) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 36,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: proposal.tracks.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 6),
                      itemBuilder: (context, index) {
                        final track = proposal.tracks[index];
                        final selected = index == safeIdx;
                        return InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () =>
                              setState(() => _selectedTrackIndex = index),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? _primaryViolet.withValues(alpha: 0.16)
                                  : _surfaceLow,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: selected ? _primaryViolet : _borderColor,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                PlaylistCover(
                                  coverUrl: track.artworkUrl,
                                  size: 18,
                                  borderRadius: 4,
                                  seedKey: track.id,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '${index + 1}. ${track.title}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: AppFonts.interactive,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: selected
                                        ? _primaryViolet
                                        : _textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],

                const SizedBox(height: 12),

                // 3-Button Action Cluster matching Stitch reference
                Row(
                  children: [
                    Expanded(
                      child: _ActionButton(
                        key: Key('assistant_load_queue_${msg.id}'),
                        icon: Icons.queue_music_rounded,
                        label: 'Load Queue',
                        isPrimary: true,
                        onTap: () => widget.onLoadQueue?.call(proposal),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _ActionButton(
                        key: Key('assistant_tune_stems_${msg.id}'),
                        icon: Icons.graphic_eq_rounded,
                        label: 'Tune Stems',
                        isPrimary: false,
                        onTap: widget.onTuneStems,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _ActionButton(
                        key: Key('assistant_save_proposal_${msg.id}'),
                        icon: msg.isSavedProposal
                            ? Icons.bookmark_added_rounded
                            : Icons.bookmark_add_outlined,
                        label: msg.isSavedProposal ? 'Saved' : 'Save Arc',
                        isPrimary: false,
                        onTap: msg.isSavedProposal
                            ? null
                            : () => widget.onSaveProposal?.call(msg, proposal),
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

  Widget _buildStemPreviewCard(AssistantStemPreview stemPreview) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surfaceContainer,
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
                'STEM BALANCE PREVIEW',
                style: TextStyle(
                  fontFamily: AppFonts.interactive,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.7,
                  color: _textSecondary,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: _secondaryBlue.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'PREVIEW ONLY',
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: _secondaryBlue,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: stemPreview.stems.map(_buildStemChip).toList(),
          ),
          const SizedBox(height: 10),
          Text(
            stemPreview.notice,
            style: const TextStyle(
              fontFamily: AppFonts.interactive,
              fontSize: 11,
              height: 1.35,
              color: _textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStemChip(AssistantStemControl stem) {
    final bool isBoosted = stem.status == 'boosted';
    final bool isMuted = stem.status == 'muted';
    final Color bg = isMuted
        ? _errorContainer
        : (isBoosted ? _primaryViolet : _surfaceHigh);
    final Color fg = isMuted
        ? _onErrorContainer
        : (isBoosted ? _onPrimary : _textPrimary);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isMuted) ...[
            Icon(Icons.mic_off_rounded, size: 13, color: fg),
            const SizedBox(width: 5),
          ] else if (isBoosted) ...[
            Icon(Icons.speaker_rounded, size: 13, color: fg),
            const SizedBox(width: 5),
          ],
          Text(
            stem.label,
            style: TextStyle(
              fontFamily: AppFonts.interactive,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }

  String _fallbackBadge(String intent) {
    switch (intent) {
      case 'playlist_proposal':
        return 'Playlist Proposal';
      case 'track_recommendation':
        return 'Catalogue Match';
      case 'stem_preview':
        return 'Stem Preview';
      case 'music_info':
        return 'Music Guide';
      case 'clarification':
        return 'Clarification';
      default:
        return 'Music Assistant';
    }
  }

  String _formatTimestamp(DateTime dt) {
    if (dt.millisecondsSinceEpoch <= 0) return '';
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final minute = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    return '${hour12.toString().padLeft(2, '0')}:$minute $period';
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.isPrimary,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final bool isPrimary;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bg = isPrimary ? const Color(0xFFD0BCFF) : const Color(0xFF292933);
    final fg = isPrimary ? const Color(0xFF3C0091) : const Color(0xFFE4E1EE);

    return Material(
      color: onTap == null ? bg.withValues(alpha: 0.5) : bg,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: fg),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: fg,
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
