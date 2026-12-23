import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/user_lyrics_model.dart';
import '../providers/lyrics_provider.dart';
import 'personal_lyrics_editor_screen.dart';

/// Cadence AI Personal Lyrics Library screen (Phase 5, Stage 6).
///
/// Displays the authenticated user's saved lyrics from MongoDB (`user_lyrics`)
/// with search by title/artist, favorites filtering, incremental pagination,
/// open/edit navigation, favorite toggles, and delete confirmation.
class PersonalLyricsLibraryScreen extends StatefulWidget {
  const PersonalLyricsLibraryScreen({super.key});

  @override
  State<PersonalLyricsLibraryScreen> createState() =>
      _PersonalLyricsLibraryScreenState();
}

class _PersonalLyricsLibraryScreenState
    extends State<PersonalLyricsLibraryScreen> {
  static const Color _bgLowest = Color(0xFF0D0D16);
  static const Color _surfaceCanvas = Color(0xFF13121C);
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _secondaryBlue = Color(0xFFADC6FF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _errorColor = Color(0xFFFFB4AB);

  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<LyricsProvider>().loadSavedLyrics();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openEditor({UserLyricsModel? existing}) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => PersonalLyricsEditorScreen(existingLyrics: existing),
      ),
    );
  }

  Future<void> _confirmDelete(
    LyricsProvider provider,
    UserLyricsModel item,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _surfaceContainer,
        title: const Text(
          'Delete Saved Lyrics?',
          style: TextStyle(color: _textPrimary),
        ),
        content: Text(
          'Delete "${item.title}" from your personal lyrics library?',
          style: const TextStyle(color: _textSecondary),
        ),
        actions: [
          TextButton(
            key: const Key('personal_library_delete_cancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('personal_library_delete_confirm'),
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
    if (confirmed == true && mounted) {
      await provider.deleteUserLyrics(item.id);
    }
  }

  String _formatDate(DateTime dt) {
    final local = dt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<LyricsProvider>(
      builder: (context, provider, _) {
        return Scaffold(
          backgroundColor: _bgLowest,
          appBar: AppBar(
            backgroundColor: _surfaceCanvas,
            foregroundColor: _textPrimary,
            elevation: 0,
            title: const Text(
              'Personal Lyrics Library',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
            ),
          ),
          floatingActionButton: FloatingActionButton.extended(
            key: const Key('personal_library_new_fab'),
            backgroundColor: _primaryViolet,
            foregroundColor: _onPrimary,
            onPressed: () => _openEditor(),
            icon: const Icon(Icons.edit_note_rounded),
            label: const Text(
              'New Lyrics',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          body: SafeArea(
            child: Column(
              children: [
                _buildSearchAndFilters(provider),
                Expanded(child: _buildBody(provider)),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSearchAndFilters(LyricsProvider provider) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        children: [
          TextField(
            key: const Key('personal_library_search_input'),
            controller: _searchController,
            style: const TextStyle(color: _textPrimary, fontSize: 14),
            textInputAction: TextInputAction.search,
            onSubmitted: (value) => provider.loadSavedLyrics(search: value),
            decoration: InputDecoration(
              hintText: 'Search saved lyrics by title or artist...',
              hintStyle: TextStyle(
                color: _textSecondary.withValues(alpha: 0.7),
              ),
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: _textSecondary,
              ),
              suffixIcon: IconButton(
                key: const Key('personal_library_search_submit'),
                tooltip: 'Search',
                icon: const Icon(
                  Icons.arrow_forward_rounded,
                  color: _primaryViolet,
                ),
                onPressed: () =>
                    provider.loadSavedLyrics(search: _searchController.text),
              ),
              filled: true,
              fillColor: _surfaceContainer,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              FilterChip(
                key: const Key('personal_library_favorites_filter'),
                label: const Text('Favorites'),
                selected: provider.favoritesOnlyFilter,
                onSelected: (selected) =>
                    provider.loadSavedLyrics(favoritesOnly: selected),
                selectedColor: _primaryViolet.withValues(alpha: 0.25),
                backgroundColor: _surfaceContainer,
                labelStyle: TextStyle(
                  color: provider.favoritesOnlyFilter
                      ? _primaryViolet
                      : _textSecondary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              Text(
                '${provider.savedLyricsTotal} saved',
                style: const TextStyle(color: _textSecondary, fontSize: 12),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBody(LyricsProvider provider) {
    if (provider.isLoadingSavedLyrics) {
      return const Center(
        key: Key('personal_library_loading_state'),
        child: CircularProgressIndicator(color: _primaryViolet),
      );
    }

    if (provider.savedLyricsErrorMessage != null &&
        provider.savedLyrics.isEmpty) {
      return Center(
        key: const Key('personal_library_error_state'),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                color: _errorColor,
                size: 36,
              ),
              const SizedBox(height: 12),
              Text(
                provider.savedLyricsErrorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _textSecondary, fontSize: 14),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const Key('personal_library_retry_button'),
                onPressed: () => provider.loadSavedLyrics(),
                style: FilledButton.styleFrom(
                  backgroundColor: _primaryViolet,
                  foregroundColor: _onPrimary,
                ),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (provider.savedLyrics.isEmpty) {
      return Center(
        key: const Key('personal_library_empty_state'),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.lyrics_outlined,
                color: _primaryViolet,
                size: 40,
              ),
              const SizedBox(height: 12),
              const Text(
                'No Saved Lyrics Yet',
                style: TextStyle(
                  color: _textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Write your own lyrics or save original AI-generated songs to build your personal library.',
                textAlign: TextAlign.center,
                style: TextStyle(color: _textSecondary, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: _primaryViolet,
      onRefresh: () => provider.loadSavedLyrics(),
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
        itemCount:
            provider.savedLyrics.length + (provider.hasMoreSavedLyrics ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == provider.savedLyrics.length) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: OutlinedButton(
                  key: const Key('personal_library_load_more_button'),
                  onPressed: provider.isLoadingMoreSavedLyrics
                      ? null
                      : () => provider.loadMoreSavedLyrics(),
                  child: Text(
                    provider.isLoadingMoreSavedLyrics
                        ? 'Loading more...'
                        : 'Load More',
                  ),
                ),
              ),
            );
          }

          final item = provider.savedLyrics[index];
          return _buildLyricsCard(provider, item);
        },
      ),
    );
  }

  Widget _buildLyricsCard(LyricsProvider provider, UserLyricsModel item) {
    return Card(
      key: Key('personal_library_item_${item.id}'),
      color: _surfaceCanvas,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: _primaryViolet.withValues(alpha: 0.18)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openEditor(existing: item),
        child: Padding(
          padding: const EdgeInsets.all(14),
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
                          item.title,
                          style: const TextStyle(
                            color: _textPrimary,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (item.artist.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            item.artist,
                            style: const TextStyle(
                              color: _textSecondary,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  IconButton(
                    key: Key('personal_library_fav_${item.id}'),
                    tooltip: item.isFavorite ? 'Unfavorite' : 'Favorite',
                    onPressed: () => provider.toggleUserLyricsFavorite(
                      item.id,
                      isFavorite: !item.isFavorite,
                    ),
                    icon: Icon(
                      item.isFavorite
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      color: item.isFavorite ? _primaryViolet : _textSecondary,
                      size: 20,
                    ),
                  ),
                  IconButton(
                    key: Key('personal_library_delete_${item.id}'),
                    tooltip: 'Delete',
                    onPressed: () => _confirmDelete(provider, item),
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      color: _errorColor,
                      size: 20,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _chip(
                    '${item.nativeLanguageName} • ${item.script}',
                    _secondaryBlue,
                  ),
                  if (item.hasTransliteration)
                    _chip('Roman Urdu', _primaryViolet),
                  if (item.hasSyncedTimestamps)
                    _chip('LRC Synced', _secondaryBlue),
                  if (item.isAiGenerated) _chip('AI Original', _primaryViolet),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Updated ${_formatDate(item.updatedAt)}',
                style: TextStyle(
                  color: _textSecondary.withValues(alpha: 0.75),
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
