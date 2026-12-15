import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../music_player/models/track_model.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/providers/queue_provider.dart';
import '../models/sponsored_audio_model.dart';
import '../providers/sponsored_audio_provider.dart';

/// Cadence AI Sponsored Audio Experience screen (SRS Screen 44, §2.2, OD-08,
/// FR-SUB-02, BR-016; Stitch `cadence_ai_sponsored_audio_experience`).
///
/// Truthful behavior aligned with the SRS and existing playback architecture:
/// - Active Pro / Studio members (verified server-side) receive an ad-free
///   exemption (`adFreeEntitled: true`) with zero sponsored breaks.
/// - When no advertising provider (`AD_PROVIDER`) is configured on the server,
///   clearly reports the dependency and continues uninterrupted playback without
///   simulating ads, fake spatial audio demos, or fake monetization.
/// - Manages explicit ad-disclosure consent in MongoDB (`PATCH /consent`).
/// - Reuses [PlayerProvider] and [QueueProvider] directly for any real
///   server-delivered sponsored audio slot and live "Up Next in Queue" context.
class SponsoredAudioScreen extends StatefulWidget {
  const SponsoredAudioScreen({
    super.key,
    this.sponsoredProvider,
    this.authProvider,
    this.playerProvider,
    this.queueProvider,
  });

  final SponsoredAudioProvider? sponsoredProvider;
  final AuthProvider? authProvider;
  final PlayerProvider? playerProvider;
  final QueueProvider? queueProvider;

  @override
  State<SponsoredAudioScreen> createState() => _SponsoredAudioScreenState();
}

class _SponsoredAudioScreenState extends State<SponsoredAudioScreen> {
  SponsoredAudioProvider? _ownedProvider;
  SponsoredAudioProvider? _activeProvider;
  AuthProvider? _activeAuthProvider;
  PlayerProvider? _activePlayerProvider;
  QueueProvider? _activeQueueProvider;

  TrackModel? _interruptedTrack;
  String? _loadedCampaignId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    _activeAuthProvider =
        widget.authProvider ?? _maybeRead<AuthProvider>(context);
    _activePlayerProvider =
        widget.playerProvider ?? _maybeRead<PlayerProvider>(context);
    _activeQueueProvider =
        widget.queueProvider ?? _maybeRead<QueueProvider>(context);

    if (_activeProvider == null) {
      final inherited = _maybeRead<SponsoredAudioProvider>(context);
      if (widget.sponsoredProvider != null) {
        _activeProvider = widget.sponsoredProvider;
      } else if (inherited != null) {
        _activeProvider = inherited;
      } else {
        _ownedProvider = SponsoredAudioProvider(
          readAccessToken: _activeAuthProvider?.getAccessToken,
        );
        _activeProvider = _ownedProvider;
      }

      final provider = _activeProvider!;
      if (!provider.hasLoadedOnce && !provider.isLoading) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            provider.loadStatus();
          }
        });
      }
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

  void _showFeedback(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// Reuses the existing [PlayerProvider] to play a real backend-served
  /// sponsored audio asset while preserving the listener's interrupted track.
  Future<void> _playOrToggleCampaignAudio(SponsoredCampaignModel slot) async {
    final player = _activePlayerProvider;
    if (player == null) return;

    if (_loadedCampaignId == slot.campaignId &&
        player.state.currentTrack?.id == 'sponsored_${slot.campaignId}') {
      await player.togglePlayPause();
      return;
    }

    _interruptedTrack ??= player.state.currentTrack;
    _loadedCampaignId = slot.campaignId;
    await player.playTrack(
      TrackModel(
        id: 'sponsored_${slot.campaignId}',
        title: slot.headline,
        artistId: 'sponsor_${slot.campaignId}',
        artistName: slot.sponsorName,
        audioUrl: slot.audioUrl,
        durationSeconds: slot.durationSeconds,
      ),
      contextLabel: slot.disclosureLabel,
    );
  }

  Future<void> _rewindTenSeconds() async {
    final player = _activePlayerProvider;
    if (player == null) return;
    final nextSec = (player.state.position.inSeconds - 10).clamp(
      0,
      player.state.duration.inSeconds,
    );
    await player.seek(Duration(seconds: nextSec));
  }

  Future<void> _handleSkipOrResume() async {
    final player = _activePlayerProvider;
    final resumeTrack =
        _interruptedTrack ??
        (_activeQueueProvider?.upcomingTracks.isNotEmpty == true
            ? _activeQueueProvider!.upcomingTracks.first
            : null);

    if (player != null && _loadedCampaignId != null && resumeTrack != null) {
      _loadedCampaignId = null;
      await player.playTrack(resumeTrack);
    }

    if (mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _handleConsentToggle(
    SponsoredAudioProvider provider,
    bool value,
  ) async {
    final ok = await provider.setConsent(value);
    if (!mounted) return;
    if (ok) {
      _showFeedback(
        value
            ? 'Ad-disclosure consent saved.'
            : 'Ad-disclosure consent withdrawn.',
      );
    } else if (provider.errorMessage != null) {
      _showFeedback(provider.errorMessage!);
    }
  }

  Future<void> _handleSaveOffer(
    SponsoredAudioProvider provider,
    SponsoredCampaignModel slot,
  ) async {
    final saved = provider.isOfferSaved(slot.campaignId);
    final ok = saved
        ? await provider.removeOffer(slot.campaignId)
        : await provider.saveOffer(slot.campaignId);
    if (!mounted) return;
    if (ok) {
      _showFeedback(
        saved ? 'Offer removed from profile.' : 'Offer saved to your profile.',
      );
    } else if (provider.errorMessage != null) {
      _showFeedback(provider.errorMessage!);
    }
  }

  Future<void> _copyOfferCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    _showFeedback('Offer code "$code" copied.');
  }

  @override
  Widget build(BuildContext context) {
    final provider = _activeProvider!;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final scaffoldBg = isDark
        ? const Color(0xFF13121C)
        : theme.scaffoldBackgroundColor;

    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable?>[
        provider,
        _activePlayerProvider,
        _activeQueueProvider,
      ]),
      builder: (BuildContext context, _) {
        return Scaffold(
          backgroundColor: scaffoldBg,
          appBar: AppBar(
            backgroundColor: scaffoldBg,
            elevation: 0,
            scrolledUnderElevation: 0,
            title: Text(
              'Sponsored Audio',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            actions: <Widget>[
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: IconButton(
                  tooltip: provider.isAuthenticated ? 'Profile' : 'Sign In',
                  onPressed: () {
                    Navigator.of(context).pushNamed(
                      provider.isAuthenticated
                          ? RouteNames.profile
                          : RouteNames.signIn,
                    );
                  },
                  icon: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFFD0BCFF)
                          : AppColors.primary,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.person_rounded,
                      size: 18,
                      color: isDark ? const Color(0xFF3C0091) : Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
          body: SafeArea(child: _buildBody(context, provider)),
        );
      },
    );
  }

  Widget _buildBody(BuildContext context, SponsoredAudioProvider provider) {
    if (provider.isLoading && !provider.hasLoadedOnce) {
      return const Center(child: CircularProgressIndicator());
    }

    final status = provider.status;
    final slot = status.activeSlot;

    return RefreshIndicator(
      onRefresh: () => provider.loadStatus(silent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 32),
        children: <Widget>[
          _buildTopUtilityBar(context, provider, status, slot),
          if (provider.errorMessage != null) ...<Widget>[
            const SizedBox(height: 12),
            _buildNoticeBanner(context, provider.errorMessage!, isError: true),
          ],
          const SizedBox(height: 14),
          if (status.adFreeEntitled)
            _buildAdFreeHeroCard(context, status)
          else if (slot != null) ...<Widget>[
            _buildActiveSponsorCard(context, provider, slot),
            const SizedBox(height: 14),
            _buildPlayerControlsCard(context, slot),
          ] else
            _buildUnavailableHeroCard(context, status),
          const SizedBox(height: 16),
          _buildConsentDisclosureCard(context, provider, status),
          if (!status.adFreeEntitled) ...<Widget>[
            const SizedBox(height: 16),
            _buildProUpgradeCard(context),
          ],
          if (status.savedOffers.isNotEmpty) ...<Widget>[
            const SizedBox(height: 16),
            _buildSavedOffersSection(context, provider, status.savedOffers),
          ],
          const SizedBox(height: 16),
          _buildUpNextQueueBar(context),
        ],
      ),
    );
  }

  Widget _buildTopUtilityBar(
    BuildContext context,
    SponsoredAudioProvider provider,
    SponsoredAudioStatusModel status,
    SponsoredCampaignModel? slot,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final pillBg = isDark
        ? const Color(0xFF292933)
        : theme.colorScheme.surfaceContainerHighest;

    final String statusLabel;
    final Color dotColor;
    if (status.adFreeEntitled) {
      statusLabel = 'AD-FREE MEMBERSHIP';
      dotColor = isDark ? const Color(0xFF4AE176) : AppColors.success;
    } else if (slot != null) {
      statusLabel = slot.disclosureLabel.toUpperCase();
      dotColor = isDark ? const Color(0xFF4AE176) : AppColors.success;
    } else {
      statusLabel = status.adProviderConfigured
          ? 'NO ACTIVE BREAK'
          : 'AD PROVIDER UNCONFIGURED';
      dotColor = AppColors.warning;
    }

    final bool canTapSkip = slot == null || provider.canSkipNow;
    final String skipLabel = slot == null
        ? 'Resume'
        : (provider.canSkipNow
              ? 'Skip'
              : 'Skip in 0:${provider.remainingSkipSeconds.toString().padLeft(2, '0')}s');

    return Row(
      children: <Widget>[
        IconButton(
          tooltip: 'Minimize',
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            }
          },
          style: IconButton.styleFrom(
            backgroundColor: isDark
                ? const Color(0xFF1F1F28)
                : theme.colorScheme.surfaceContainerHigh,
          ),
          icon: const Icon(Icons.expand_more_rounded),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: pillBg,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    statusLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: dotColor,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        FilledButton.tonal(
          key: const ValueKey<String>('sponsored_skip_resume_btn'),
          onPressed: canTapSkip ? _handleSkipOrResume : null,
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            shape: const StadiumBorder(),
          ),
          child: Text(skipLabel),
        ),
      ],
    );
  }

  Widget _buildAdFreeHeroCard(
    BuildContext context,
    SponsoredAudioStatusModel status,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = isDark ? const Color(0xFF4AE176) : AppColors.success;

    return Container(
      key: const ValueKey<String>('sponsored_ad_free_card'),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1B1B24) : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.verified_user_rounded, color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Ad-Free Listening Active',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Verified ${status.currentTier.toUpperCase()} entitlement',
                      style: theme.textTheme.bodySmall?.copyWith(color: accent),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            status.statusMessage,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: isDark
                  ? const Color(0xFFCBC3D7)
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _handleSkipOrResume,
              child: const Text('Return to Playback'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUnavailableHeroCard(
    BuildContext context,
    SponsoredAudioStatusModel status,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = isDark
        ? const Color(0xFFCBC3D7)
        : theme.colorScheme.onSurfaceVariant;

    return Container(
      key: const ValueKey<String>('sponsored_unavailable_card'),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1B1B24) : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? const Color(0xFF2C2B3B)
              : theme.colorScheme.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.headphones_rounded,
                  color: isDark ? const Color(0xFFD0BCFF) : AppColors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      status.adProviderConfigured
                          ? 'No Active Sponsored Audio'
                          : 'No Advertising Provider Configured',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Provider: ${status.adProvider}',
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            status.statusMessage.isNotEmpty ? status.statusMessage : 'No advertising provider is configured on this server. Playback continues uninterrupted.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: muted,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _handleSkipOrResume,
              child: const Text('Continue Listening'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveSponsorCard(
    BuildContext context,
    SponsoredAudioProvider provider,
    SponsoredCampaignModel slot,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = isDark
        ? const Color(0xFFCBC3D7)
        : theme.colorScheme.onSurfaceVariant;
    final offerSaved = provider.isOfferSaved(slot.campaignId);

    return Container(
      key: ValueKey<String>('sponsored_slot_${slot.campaignId}'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1B1B24) : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? const Color(0xFFD0BCFF).withValues(alpha: 0.35)
              : AppColors.primary.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF34343E)
                      : theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.headphones_rounded,
                  color: isDark ? const Color(0xFFD0BCFF) : AppColors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      slot.sponsorName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      slot.disclosureLabel,
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF34343E)
                      : theme.colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'AD',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: isDark
                        ? const Color(0xFFADC6FF)
                        : theme.colorScheme.onSecondaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            slot.headline,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            slot.description,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: muted,
              height: 1.4,
            ),
          ),
          if (slot.offerTitle != null &&
              slot.offerTitle!.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF292933)
                    : theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    slot.offerTitle!,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (slot.offerCode != null &&
                      slot.offerCode!.trim().isNotEmpty) ...<Widget>[
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            slot.offerCode!,
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: isDark
                                  ? const Color(0xFFD0BCFF)
                                  : AppColors.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        OutlinedButton(
                          onPressed: () => _copyOfferCode(slot.offerCode!),
                          child: const Text('Copy'),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      key: const ValueKey<String>('sponsored_save_offer_btn'),
                      onPressed: provider.isMutating
                          ? null
                          : () => _handleSaveOffer(provider, slot),
                      child: Text(
                        offerSaved
                            ? 'Saved to Profile (Remove)'
                            : 'Save Offer to Profile',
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

  Widget _buildPlayerControlsCard(
    BuildContext context,
    SponsoredCampaignModel slot,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final player = _activePlayerProvider;
    final isCurrentSlot =
        player?.state.currentTrack?.id == 'sponsored_${slot.campaignId}';
    final isPlaying = isCurrentSlot && (player?.state.isPlaying ?? false);
    final position = isCurrentSlot
        ? (player?.state.position ?? Duration.zero)
        : Duration.zero;
    final duration =
        isCurrentSlot && (player?.state.duration.inSeconds ?? 0) > 0
        ? player!.state.duration
        : Duration(seconds: slot.durationSeconds);
    final progress = duration.inMilliseconds > 0
        ? (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1F1F28) : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? const Color(0xFF2C2B3B)
              : theme.colorScheme.outlineVariant,
        ),
      ),
      child: Column(
        children: <Widget>[
          LinearProgressIndicator(
            value: progress,
            minHeight: 5,
            borderRadius: BorderRadius.circular(999),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Text(
                _formatDuration(position),
                style: theme.textTheme.labelSmall,
              ),
              Text(
                _formatDuration(duration),
                style: theme.textTheme.labelSmall,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: <Widget>[
              IconButton(
                tooltip: 'Rewind 10 seconds',
                onPressed: isCurrentSlot ? _rewindTenSeconds : null,
                icon: const Icon(Icons.replay_10_rounded),
              ),
              FilledButton(
                key: const ValueKey<String>('sponsored_play_pause_btn'),
                onPressed: () => _playOrToggleCampaignAudio(slot),
                style: FilledButton.styleFrom(
                  shape: const CircleBorder(),
                  padding: const EdgeInsets.all(16),
                ),
                child: Icon(
                  isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  size: 28,
                ),
              ),
              IconButton(
                tooltip: 'Audio settings',
                onPressed: () =>
                    Navigator.of(context).pushNamed(RouteNames.audioSettings),
                icon: const Icon(Icons.tune_rounded),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildConsentDisclosureCard(
    BuildContext context,
    SponsoredAudioProvider provider,
    SponsoredAudioStatusModel status,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = isDark
        ? const Color(0xFFCBC3D7)
        : theme.colorScheme.onSurfaceVariant;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1F1F28) : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? const Color(0xFF2C2B3B)
              : theme.colorScheme.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'AD DISCLOSURE & CONSENT',
            style: theme.textTheme.labelSmall?.copyWith(
              color: isDark ? const Color(0xFFD0BCFF) : AppColors.primary,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            status.disclosureText.isNotEmpty ? status.disclosureText : 'Sponsored audio interludes require explicit disclosure consent and a configured advertising provider, and are never shown to active Pro or Studio members.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: muted,
              height: 1.45,
            ),
          ),
          if (!status.adFreeEntitled) ...<Widget>[
            const SizedBox(height: 12),
            if (provider.isAuthenticated)
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'Allow Sponsored Audio Disclosures',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Switch.adaptive(
                    key: const ValueKey<String>('sponsored_consent_switch'),
                    value: status.consentAccepted,
                    onChanged: provider.isMutating
                        ? null
                        : (bool value) => _handleConsentToggle(provider, value),
                  ),
                ],
              )
            else
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton(
                  onPressed: () =>
                      Navigator.of(context).pushNamed(RouteNames.signIn),
                  child: const Text('Sign In to Manage Consent'),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildProUpgradeCard(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = isDark
        ? const Color(0xFFCBC3D7)
        : theme.colorScheme.onSurfaceVariant;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF292933) : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? const Color(0xFFD0BCFF).withValues(alpha: 0.35)
              : AppColors.primary.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.workspace_premium_rounded,
                  color: isDark ? const Color(0xFFD0BCFF) : AppColors.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Tired of audio interruptions?',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Cadence Pro Membership',
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Upgrade to Cadence Pro for server-verified ad-free listening, Hi-Res audio streaming, and unlimited AI Studio stem isolation.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: muted,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: FilledButton(
              key: const ValueKey<String>('sponsored_upgrade_pro_btn'),
              onPressed: () =>
                  Navigator.of(context).pushNamed(RouteNames.membership),
              style: FilledButton.styleFrom(
                backgroundColor: isDark
                    ? const Color(0xFFD0BCFF)
                    : AppColors.primary,
                foregroundColor: isDark
                    ? const Color(0xFF3C0091)
                    : Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Explore Cadence Pro',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSavedOffersSection(
    BuildContext context,
    SponsoredAudioProvider provider,
    List<SavedSponsoredOfferModel> offers,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'Saved Sponsor Offers',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        for (final offer in offers)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF1F1F28)
                  : theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF2C2B3B)
                    : theme.colorScheme.outlineVariant,
              ),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        offer.offerTitle,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        offer.offerCode != null
                            ? '${offer.sponsorName} • Code: ${offer.offerCode}'
                            : offer.sponsorName,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Remove offer',
                  onPressed: provider.isMutating
                      ? null
                      : () => provider.removeOffer(offer.campaignId),
                  icon: const Icon(Icons.close_rounded, size: 18),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildUpNextQueueBar(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final upcoming = _activeQueueProvider?.upcomingTracks;
    final TrackModel? nextTrack = (upcoming != null && upcoming.isNotEmpty)
        ? upcoming.first
        : (_interruptedTrack ?? _activePlayerProvider?.state.currentTrack);

    return Material(
      color: isDark
          ? const Color(0xFF0D0D16)
          : theme.colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isDark
              ? const Color(0xFF2C2B3B)
              : theme.colorScheme.outlineVariant,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).pushNamed(RouteNames.playingQueue),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF292933)
                      : theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.queue_music_rounded,
                  color: isDark ? const Color(0xFFA078FF) : AppColors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'UP NEXT IN QUEUE',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: isDark
                            ? const Color(0xFFADC6FF)
                            : AppColors.secondary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      nextTrack != null
                          ? '${nextTrack.title} • ${nextTrack.artistName}'
                          : 'No upcoming track queued',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNoticeBanner(
    BuildContext context,
    String message, {
    bool isError = false,
  }) {
    final color = isError ? AppColors.error : AppColors.warning;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.info_outline_rounded, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
    );
  }

  static String _formatDuration(Duration duration) {
    final total = duration.inSeconds.clamp(0, 3599);
    final minutes = total ~/ 60;
    final seconds = total % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }
}
