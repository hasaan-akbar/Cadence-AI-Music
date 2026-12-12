import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_error_widget.dart';
import '../../../shared/enums/playback_status.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../library/providers/library_provider.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/widgets/mini_player.dart';
import '../models/playlist_model.dart';
import '../providers/playlist_provider.dart';
import '../widgets/playlist_card.dart';
import '../widgets/playlist_cover.dart';

/// Cadence AI Playlists Hub screen (SRS FR-PL-01..04, FR-LIB-01, BR-001,
/// BR-002) implementing the Stitch `cadence_ai_playlists_hub` visual system and
/// backed by `GET/POST/DELETE /api/v1/playlists`.
class PlaylistsScreen extends StatefulWidget {
  const PlaylistsScreen({super.key, this.provider});

  /// Optional provider override for widget tests or scoped injection.
  final PlaylistProvider? provider;

  @override
  State<PlaylistsScreen> createState() => _PlaylistsScreenState();
}

class _PlaylistsScreenState extends State<PlaylistsScreen> {
  static const Color _bgCanvas = Color(0xFF0D0D16);
  static const Color _surfaceLow = Color(0xFF15151E);
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _surfaceLowest = Color(0xFF080811);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _onPrimaryDark = Color(0xFF181822);
  static const Color _textPrimary = Color(0xFFE4E0EE);
  static const Color _textSecondary = Color(0xFFC9C4D6);
  static const Color _outlineMuted = Color(0xFF484554);

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final TextEditingController _aiPromptController = TextEditingController();

  PlaylistProvider? _activeProvider;
  bool _hasObservedAuth = false;
  String? _lastObservedUserId;
  bool _showSearchBar = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provider = widget.provider ?? context.read<PlaylistProvider>();
    final authUserId = _readAuthUserIdSafely();

    final providerChanged = _activeProvider != provider;
    final authChanged = _hasObservedAuth && authUserId != _lastObservedUserId;

    _activeProvider = provider;
    _hasObservedAuth = true;
    _lastObservedUserId = authUserId;

    if (providerChanged) {
      if (!provider.hasLoaded && !provider.isLoading) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            provider.loadPlaylists();
          }
        });
      }
    } else if (authChanged) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (authUserId == null) {
          provider.clearForSignOut();
        }
        provider.loadPlaylists();
      });
    }
  }

  @override
  void didUpdateWidget(covariant PlaylistsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.provider != oldWidget.provider) {
      final provider = widget.provider ?? context.read<PlaylistProvider>();
      _activeProvider = provider;
      if (!provider.hasLoaded && !provider.isLoading) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            provider.loadPlaylists();
          }
        });
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    _aiPromptController.dispose();
    super.dispose();
  }

  String? _readAuthUserIdSafely() {
    try {
      final auth = context.watch<AuthProvider>();
      return auth.isAuthenticated ? auth.user?.id : null;
    } catch (_) {
      return null;
    }
  }

  bool _isSignedIn(PlaylistProvider provider) {
    try {
      final auth = context.read<AuthProvider>();
      return auth.isAuthenticated || provider.isAuthenticated;
    } catch (_) {
      return provider.isAuthenticated;
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = _activeProvider ?? context.read<PlaylistProvider>();
    final playerProvider = _watchPlayerProvider(context);
    final activeTrack = playerProvider?.state.currentTrack;

    return AnimatedBuilder(
      animation: provider,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: _bgCanvas,
          appBar: _buildAppBar(context, provider),
          body: SafeArea(
            top: false,
            child: _buildBody(context, provider, activeTrack != null),
          ),
          bottomNavigationBar: activeTrack == null
              ? null
              : MiniPlayer(
                  title: activeTrack.title,
                  artistName: activeTrack.artistName,
                  onTap: () =>
                      Navigator.of(context).pushNamed(RouteNames.fullPlayer),
                  onPlayPause: () {
                    final activePlayer = playerProvider;
                    if (activePlayer == null) return;
                    if (activePlayer.state.status == PlaybackStatus.playing) {
                      activePlayer.pause();
                    } else {
                      activePlayer.playTrack(activeTrack);
                    }
                  },
                ),
        );
      },
    );
  }

  PlayerProvider? _watchPlayerProvider(BuildContext context) {
    try {
      return context.watch<PlayerProvider>();
    } catch (_) {
      return null;
    }
  }

  PreferredSizeWidget _buildAppBar(
    BuildContext context,
    PlaylistProvider provider,
  ) {
    final canPop = Navigator.of(context).canPop();
    return AppBar(
      backgroundColor: _bgCanvas,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      leading: canPop
          ? IconButton(
              tooltip: 'Back',
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 20,
                color: _textPrimary,
              ),
            )
          : const Padding(
              padding: EdgeInsets.only(left: 16),
              child: Icon(
                Icons.library_music_rounded,
                color: _primaryViolet,
                size: 22,
              ),
            ),
      title: const Text(
        'Playlists',
        style: TextStyle(
          color: _textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      ),
      actions: [
        IconButton(
          key: const Key('playlists_search_toggle'),
          tooltip: _showSearchBar ? 'Close search' : 'Search playlists',
          onPressed: () => _toggleSearchBar(provider),
          icon: Icon(
            _showSearchBar ? Icons.close_rounded : Icons.search_rounded,
            color: _showSearchBar ? _primaryViolet : _textPrimary,
          ),
        ),
        IconButton(
          key: const Key('playlists_sort_button'),
          tooltip: 'Sort playlists',
          onPressed: () => _openSortSheet(context, provider),
          icon: const Icon(Icons.tune_rounded, color: _textPrimary),
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  Widget _buildBody(
    BuildContext context,
    PlaylistProvider provider,
    bool hasMiniPlayer,
  ) {
    if (provider.isLoading && !provider.hasLoaded) {
      return _buildLoadingSkeleton();
    }

    if (provider.isSessionExpired && !provider.hasLoaded) {
      return _buildSessionExpiredState(context, provider);
    }

    if (provider.errorMessage != null && !provider.hasLoaded) {
      return AppErrorWidget(
        message: provider.errorMessage!,
        onRetry: () => provider.loadPlaylists(),
      );
    }

    final bottomPadding = hasMiniPlayer ? 24.0 : 40.0;

    return RefreshIndicator(
      color: _primaryViolet,
      backgroundColor: _surfaceHigh,
      onRefresh: () => provider.loadPlaylists(refresh: true),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildEditorialHeader(),
                  const SizedBox(height: 18),
                  _buildQuickActionLaunchpad(context, provider),
                  if (_showSearchBar) ...[
                    const SizedBox(height: 14),
                    _buildInlineSearchBar(provider),
                  ],
                  if (provider.isSessionExpired && provider.hasLoaded) ...[
                    const SizedBox(height: 14),
                    _buildInlineSessionBanner(context),
                  ] else if (provider.errorMessage != null &&
                      provider.hasLoaded) ...[
                    const SizedBox(height: 14),
                    _buildInlineErrorBanner(provider),
                  ],
                  const SizedBox(height: 18),
                  _buildFilterChips(provider),
                  if (provider.featuredPlaylist != null &&
                      !provider.hasActiveFilters) ...[
                    const SizedBox(height: 22),
                    _buildFeaturedHeroCard(context, provider.featuredPlaylist!),
                  ],
                  const SizedBox(height: 24),
                  _buildSectionHeader(context, provider),
                  const SizedBox(height: 14),
                ],
              ),
            ),
          ),
          if (provider.playlists.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverToBoxAdapter(
                child: _buildEmptyPlaylistsSection(context, provider),
              ),
            )
          else if (provider.isGridView)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 14,
                  crossAxisSpacing: 14,
                  childAspectRatio: 0.72,
                ),
                delegate: SliverChildBuilderDelegate((context, index) {
                  final playlist = provider.playlists[index];
                  return PlaylistCard(
                    key: Key('playlist_card_${playlist.id}'),
                    playlist: playlist,
                    isDeleting: provider.isDeleting(playlist.id),
                    onTap: () => _openPlaylistDetails(context, playlist),
                    onMorePressed: () =>
                        _openPlaylistOptionsSheet(context, provider, playlist),
                  );
                }, childCount: provider.playlists.length),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate((context, index) {
                  final playlist = provider.playlists[index];
                  return Padding(
                    padding: EdgeInsets.only(
                      bottom: index == provider.playlists.length - 1 ? 0 : 10,
                    ),
                    child: PlaylistListTile(
                      key: Key('playlist_list_tile_${playlist.id}'),
                      playlist: playlist,
                      isDeleting: provider.isDeleting(playlist.id),
                      onTap: () => _openPlaylistDetails(context, playlist),
                      onMorePressed: () => _openPlaylistOptionsSheet(
                        context,
                        provider,
                        playlist,
                      ),
                    ),
                  );
                }, childCount: provider.playlists.length),
              ),
            ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(20, 26, 20, bottomPadding),
            sliver: SliverToBoxAdapter(child: _buildAiPromptCard(context)),
          ),
        ],
      ),
    );
  }

  Widget _buildEditorialHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: const [
        Text(
          'SOUND ARCHITECTURE',
          style: TextStyle(
            color: _primaryViolet,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.6,
          ),
        ),
        SizedBox(height: 6),
        Text(
          'Playlists & Syntheses',
          style: TextStyle(
            color: _textPrimary,
            fontSize: 28,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
            height: 1.15,
          ),
        ),
      ],
    );
  }

  Widget _buildQuickActionLaunchpad(
    BuildContext context,
    PlaylistProvider provider,
  ) {
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            key: const Key('playlists_new_playlist_button'),
            onPressed: () => _handleCreatePlaylist(context, provider),
            style: FilledButton.styleFrom(
              backgroundColor: _primaryViolet,
              foregroundColor: _onPrimaryDark,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            icon: const Icon(Icons.add_circle_outline_rounded, size: 19),
            label: const Text(
              'New Playlist',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FilledButton.icon(
            key: const Key('playlists_ai_synthesize_button'),
            onPressed: () => _openAiPlaylistGenerator(context),
            style: FilledButton.styleFrom(
              backgroundColor: _surfaceHigh,
              foregroundColor: _textPrimary,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: _outlineMuted.withValues(alpha: 0.35)),
              ),
            ),
            icon: const Icon(
              Icons.auto_awesome_rounded,
              size: 18,
              color: _primaryViolet,
            ),
            label: const Text(
              'AI Synthesize',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildInlineSearchBar(PlaylistProvider provider) {
    return TextField(
      key: const Key('playlists_search_input'),
      controller: _searchController,
      focusNode: _searchFocusNode,
      textInputAction: TextInputAction.search,
      style: const TextStyle(color: _textPrimary, fontSize: 14),
      onChanged: (value) => provider.setSearchQuery(value),
      onSubmitted: (value) => provider.setSearchQuery(value),
      decoration: InputDecoration(
        hintText: 'Filter playlists by title or description...',
        hintStyle: const TextStyle(color: _textSecondary, fontSize: 13.5),
        filled: true,
        fillColor: _surfaceLowest,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        prefixIcon: const Icon(
          Icons.search_rounded,
          size: 20,
          color: _textSecondary,
        ),
        suffixIcon: _searchController.text.isNotEmpty
            ? IconButton(
                tooltip: 'Clear search',
                onPressed: () {
                  _searchController.clear();
                  provider.setSearchQuery('');
                },
                icon: const Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: _textSecondary,
                ),
              )
            : null,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: _outlineMuted.withValues(alpha: 0.35)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: _outlineMuted.withValues(alpha: 0.35)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _primaryViolet),
        ),
      ),
    );
  }

  Widget _buildFilterChips(PlaylistProvider provider) {
    final filters = PlaylistsFilter.values;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < filters.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            _FilterPill(
              key: Key('playlists_filter_${filters[i].apiValue}'),
              label:
                  '${filters[i].label} (${provider.counts.countFor(filters[i])})',
              selected: provider.activeFilter == filters[i],
              onTap: () => provider.selectFilter(filters[i]),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFeaturedHeroCard(BuildContext context, PlaylistModel featured) {
    final duration = featured.formattedDuration;
    final stats = duration == null
        ? featured.trackCountLabel
        : '${featured.trackCountLabel} • $duration';

    return Container(
      key: Key('playlists_featured_card_${featured.id}'),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFF2E2942), _surfaceHigh],
        ),
        border: Border.all(color: _primaryViolet.withValues(alpha: 0.22)),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _openPlaylistDetails(context, featured),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                PlaylistCover(
                  coverUrl: featured.coverUrl,
                  size: 96,
                  borderRadius: 16,
                  isAiGenerated: featured.isAiGenerated,
                  seedKey: featured.id,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            featured.isAiGenerated
                                ? Icons.auto_awesome_rounded
                                : Icons.star_rounded,
                            size: 13,
                            color: _primaryViolet,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              featured.isAiGenerated
                                  ? 'AI CURATED HIGHLIGHT'
                                  : 'FEATURED PLAYLIST',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _primaryViolet,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.1,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        featured.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                          height: 1.2,
                        ),
                      ),
                      if (featured.description != null &&
                          featured.description!.trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          featured.description!.trim(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _textSecondary,
                            fontSize: 12.5,
                            height: 1.3,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              stats,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _textSecondary,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Container(
                            width: 36,
                            height: 36,
                            decoration: const BoxDecoration(
                              color: _primaryViolet,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.play_arrow_rounded,
                              color: _onPrimaryDark,
                              size: 22,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(BuildContext context, PlaylistProvider provider) {
    return Row(
      children: [
        const Expanded(
          child: Text(
            'Playlists & Collections',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: _textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
            ),
          ),
        ),
        const SizedBox(width: 8),
        InkWell(
          key: const Key('playlists_sort_pill'),
          borderRadius: BorderRadius.circular(999),
          onTap: () => _openSortSheet(context, provider),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: _surfaceContainer,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.swap_vert_rounded,
                  size: 14,
                  color: _primaryViolet,
                ),
                const SizedBox(width: 4),
                Text(
                  provider.activeSort.label,
                  style: const TextStyle(
                    color: _textSecondary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          decoration: BoxDecoration(
            color: _surfaceContainer,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _ViewModeIconButton(
                key: const Key('playlists_grid_toggle'),
                icon: Icons.grid_view_rounded,
                selected: provider.isGridView,
                tooltip: 'Grid view',
                onTap: () => provider.setGridView(true),
              ),
              _ViewModeIconButton(
                key: const Key('playlists_list_toggle'),
                icon: Icons.view_list_rounded,
                selected: !provider.isGridView,
                tooltip: 'List view',
                onTap: () => provider.setGridView(false),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyPlaylistsSection(
    BuildContext context,
    PlaylistProvider provider,
  ) {
    if (provider.hasActiveFilters) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
        decoration: BoxDecoration(
          color: _surfaceLow,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          children: [
            const Icon(
              Icons.filter_list_off_rounded,
              size: 40,
              color: _textSecondary,
            ),
            const SizedBox(height: 12),
            const Text(
              'No Matching Playlists',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              provider.activeFilter == PlaylistsFilter.owned &&
                      !_isSignedIn(provider)
                  ? 'Sign in to view and manage playlists you create.'
                  : 'Try another filter or clear your search query.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: _textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 16),
            if (provider.activeFilter == PlaylistsFilter.owned &&
                !_isSignedIn(provider))
              FilledButton(
                onPressed: () =>
                    Navigator.of(context).pushNamed(RouteNames.signIn),
                style: FilledButton.styleFrom(
                  backgroundColor: _primaryViolet,
                  foregroundColor: _onPrimaryDark,
                ),
                child: const Text('Sign In'),
              )
            else
              OutlinedButton(
                key: const Key('playlists_clear_filters_button'),
                onPressed: () {
                  _searchController.clear();
                  provider.clearFilters();
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: _primaryViolet,
                  side: const BorderSide(color: _primaryViolet),
                ),
                child: const Text('Clear Filters'),
              ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
      decoration: BoxDecoration(
        color: _surfaceLow,
        borderRadius: BorderRadius.circular(20),
      ),
      child: AppEmptyState(
        title: 'No Playlists Yet',
        subtitle: 'Create your first custom playlist or draft a personalized mix with Cadence AI.',
        icon: Icons.queue_music_rounded,
        action: FilledButton.icon(
          onPressed: () => _handleCreatePlaylist(context, provider),
          style: FilledButton.styleFrom(
            backgroundColor: _primaryViolet,
            foregroundColor: _onPrimaryDark,
          ),
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Create Playlist'),
        ),
      ),
    );
  }

  Widget _buildAiPromptCard(BuildContext context) {
    return Container(
      key: const Key('playlists_ai_prompt_card'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _surfaceHigh,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _primaryViolet.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(Icons.auto_awesome_rounded, size: 18, color: _primaryViolet),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'AI Playlist Prompt',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _textPrimary,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Describe a mood, tempo, or scene to generate a playlist draft with Cadence AI.',
            style: TextStyle(
              color: _textSecondary,
              fontSize: 12.5,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('playlists_ai_prompt_input'),
                  controller: _aiPromptController,
                  textInputAction: TextInputAction.send,
                  style: const TextStyle(color: _textPrimary, fontSize: 13.5),
                  onSubmitted: (_) => _submitAiPrompt(context),
                  decoration: InputDecoration(
                    hintText: 'Late-night synthwave drive at 110 BPM...',
                    hintStyle: const TextStyle(
                      color: _textSecondary,
                      fontSize: 13,
                    ),
                    filled: true,
                    fillColor: _surfaceLowest,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 46,
                height: 46,
                child: FilledButton(
                  key: const Key('playlists_ai_prompt_submit'),
                  onPressed: () => _submitAiPrompt(context),
                  style: FilledButton.styleFrom(
                    padding: EdgeInsets.zero,
                    backgroundColor: _primaryViolet,
                    foregroundColor: _onPrimaryDark,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Icon(Icons.arrow_forward_rounded, size: 20),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSessionExpiredState(
    BuildContext context,
    PlaylistProvider provider,
  ) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.lock_clock_rounded,
              size: 48,
              color: _primaryViolet,
            ),
            const SizedBox(height: 16),
            const Text(
              'Session Expired',
              style: TextStyle(
                color: _textPrimary,
                fontSize: 19,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              provider.errorMessage ??
                  'Please sign in again to load your personal playlists.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: _textSecondary, fontSize: 14),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () =>
                  Navigator.of(context).pushNamed(RouteNames.signIn),
              style: FilledButton.styleFrom(
                backgroundColor: _primaryViolet,
                foregroundColor: _onPrimaryDark,
              ),
              child: const Text('Sign In'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInlineSessionBanner(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: _surfaceHigh,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _primaryViolet.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(Icons.lock_clock_rounded, size: 18, color: _primaryViolet),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Your session expired. Sign in to sync personal playlists.',
              style: TextStyle(color: _textPrimary, fontSize: 12.5),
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

  Widget _buildInlineErrorBanner(PlaylistProvider provider) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF331D24),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 18,
            color: Color(0xFFFFB4AB),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              provider.errorMessage ?? 'Unable to refresh playlists.',
              style: const TextStyle(color: _textPrimary, fontSize: 12.5),
            ),
          ),
          TextButton(
            onPressed: () => provider.loadPlaylists(refresh: true),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingSkeleton() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        _skeletonBox(height: 12, width: 130, radius: 6),
        const SizedBox(height: 10),
        _skeletonBox(height: 30, width: 220, radius: 10),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(child: _skeletonBox(height: 48, radius: 16)),
            const SizedBox(width: 12),
            Expanded(child: _skeletonBox(height: 48, radius: 16)),
          ],
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            _skeletonBox(height: 34, width: 76, radius: 999),
            const SizedBox(width: 10),
            _skeletonBox(height: 34, width: 90, radius: 999),
            const SizedBox(width: 10),
            _skeletonBox(height: 34, width: 102, radius: 999),
          ],
        ),
        const SizedBox(height: 22),
        _skeletonBox(height: 128, radius: 24),
        const SizedBox(height: 24),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 14,
          crossAxisSpacing: 14,
          childAspectRatio: 0.72,
          children: List<Widget>.generate(
            4,
            (_) => _skeletonBox(height: 200, radius: 18),
          ),
        ),
      ],
    );
  }

  Widget _skeletonBox({
    required double height,
    double? width,
    double radius = 12,
  }) {
    return Container(
      height: height,
      width: width,
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }

  void _toggleSearchBar(PlaylistProvider provider) {
    setState(() {
      _showSearchBar = !_showSearchBar;
    });
    if (_showSearchBar) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocusNode.requestFocus();
      });
    } else if (_searchController.text.isNotEmpty ||
        provider.searchQuery.isNotEmpty) {
      _searchController.clear();
      provider.setSearchQuery('');
    }
  }

  Future<void> _handleCreatePlaylist(
    BuildContext context,
    PlaylistProvider provider,
  ) async {
    if (!_isSignedIn(provider)) {
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: const Text('Sign in to create and save personal playlists.'),
          action: SnackBarAction(
            label: 'Sign In',
            onPressed: () {
              Navigator.of(context).pushNamed(RouteNames.signIn);
            },
          ),
        ),
      );
      return;
    }

    final navigator = Navigator.of(context);
    await navigator.pushNamed(RouteNames.createPlaylist);
    if (!mounted) return;
    await provider.loadPlaylists(refresh: true);
    _refreshLibraryIfAvailable();
  }

  Future<void> _openAiPlaylistGenerator(BuildContext context) async {
    await Navigator.of(context).pushNamed(RouteNames.aiPlaylistGenerator);
    if (!mounted) return;
    final provider = _activeProvider;
    if (provider != null && provider.hasLoaded) {
      await provider.loadPlaylists(refresh: true);
    }
  }

  Future<void> _submitAiPrompt(BuildContext context) async {
    final prompt = _aiPromptController.text.trim();
    await Navigator.of(context).pushNamed(
      RouteNames.aiPlaylistGenerator,
      arguments: prompt.isNotEmpty ? prompt : null,
    );
    if (!mounted) return;
    final provider = _activeProvider;
    if (provider != null && provider.hasLoaded) {
      await provider.loadPlaylists(refresh: true);
    }
  }

  Future<void> _openPlaylistDetails(
    BuildContext context,
    PlaylistModel playlist,
  ) async {
    await Navigator.of(context)
        .pushNamed(RouteNames.playlistDetails, arguments: playlist.id);
    if (!mounted) return;
    final provider = _activeProvider;
    if (provider != null && provider.hasLoaded) {
      await provider.loadPlaylists(refresh: true);
    }
  }

  Future<void> _openSortSheet(
    BuildContext context,
    PlaylistProvider provider,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: _outlineMuted,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Sort Playlists',
                  style: TextStyle(
                    color: _textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                for (final sort in PlaylistsSort.values)
                  ListTile(
                    key: Key('playlists_sort_option_${sort.apiValue}'),
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      provider.activeSort == sort
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                      color: provider.activeSort == sort
                          ? _primaryViolet
                          : _textSecondary,
                    ),
                    title: Text(
                      sort.label,
                      style: TextStyle(
                        color: provider.activeSort == sort
                            ? _primaryViolet
                            : _textPrimary,
                        fontWeight: provider.activeSort == sort
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      provider.selectSort(sort);
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _openPlaylistOptionsSheet(
    BuildContext context,
    PlaylistProvider provider,
    PlaylistModel playlist,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: _outlineMuted,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    PlaylistCover(
                      coverUrl: playlist.coverUrl,
                      size: 48,
                      borderRadius: 10,
                      isAiGenerated: playlist.isAiGenerated,
                      seedKey: playlist.id,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            playlist.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${playlist.originLabel} • ${playlist.trackCountLabel}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _textSecondary,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ListTile(
                  key: const Key('playlist_option_open'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.playlist_play_rounded,
                    color: _primaryViolet,
                  ),
                  title: const Text(
                    'Open Playlist',
                    style: TextStyle(color: _textPrimary),
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openPlaylistDetails(context, playlist);
                  },
                ),
                if (playlist.isOwned)
                  ListTile(
                    key: const Key('playlist_option_delete'),
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.delete_outline_rounded,
                      color: Color(0xFFFFB4AB),
                    ),
                    title: const Text(
                      'Delete Playlist',
                      style: TextStyle(color: Color(0xFFFFB4AB)),
                    ),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      _confirmDeletePlaylist(context, provider, playlist);
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _confirmDeletePlaylist(
    BuildContext context,
    PlaylistProvider provider,
    PlaylistModel playlist,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: _surfaceContainer,
          title: const Text(
            'Delete Playlist?',
            style: TextStyle(color: _textPrimary, fontWeight: FontWeight.w700),
          ),
          content: Text(
            'Are you sure you want to permanently delete "${playlist.title}"?',
            style: const TextStyle(color: _textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('playlist_confirm_delete_button'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF93000A),
                foregroundColor: const Color(0xFFFFDAD6),
              ),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !context.mounted) return;

    final deleted = await provider.deletePlaylist(playlist.id);
    if (!context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    if (deleted) {
      _refreshLibraryIfAvailable();
      messenger.showSnackBar(
        SnackBar(content: Text('Deleted "${playlist.title}".')),
      );
    } else {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            provider.errorMessage ?? 'Could not delete "${playlist.title}".',
          ),
        ),
      );
    }
  }

  void _refreshLibraryIfAvailable() {
    try {
      final library = context.read<LibraryProvider>();
      if (library.hasLoadedOnce) {
        library.loadLibrary();
      }
    } catch (_) {
      // LibraryProvider is optional in isolated widget tests.
    }
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? const Color(0xFFD0BCFF) : const Color(0xFF1F1F28),
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Text(
            label,
            style: TextStyle(
              color: selected
                  ? const Color(0xFF181822)
                  : const Color(0xFFC9C4D6),
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _ViewModeIconButton extends StatelessWidget {
  const _ViewModeIconButton({
    super.key,
    required this.icon,
    required this.selected,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final bool selected;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: selected
                ? const Color(0xFFD0BCFF).withValues(alpha: 0.2)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            icon,
            size: 17,
            color: selected ? const Color(0xFFD0BCFF) : const Color(0xFFC9C4D6),
          ),
        ),
      ),
    );
  }
}
