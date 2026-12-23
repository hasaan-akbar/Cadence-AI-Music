import 'dart:async';

import 'package:flutter/material.dart';

import '../../playlists/models/playlist_model.dart';
import '../../playlists/providers/playlist_provider.dart';
import '../../playlists/widgets/playlist_cover.dart';
import '../models/track_model.dart';
import '../providers/player_provider.dart';
import '../providers/queue_provider.dart';

/// Modal dialog for saving the current playing queue as a persisted playlist.
class SaveQueueAsPlaylistDialog extends StatefulWidget {
  const SaveQueueAsPlaylistDialog({
    super.key,
    required this.playlistProvider,
    required this.trackIds,
  });

  final PlaylistProvider playlistProvider;
  final List<String> trackIds;

  @override
  State<SaveQueueAsPlaylistDialog> createState() =>
      _SaveQueueAsPlaylistDialogState();
}

class _SaveQueueAsPlaylistDialogState extends State<SaveQueueAsPlaylistDialog> {
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  String _visibility = 'private';
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: 'Queued Mix');
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final created = await widget.playlistProvider.createPlaylist(
      name: _nameController.text.trim(),
      visibility: _visibility,
      trackIds: widget.trackIds,
    );
    if (!mounted) return;
    if (created != null) {
      Navigator.of(context).pop(created);
    } else {
      setState(() {
        _saving = false;
        _error =
            widget.playlistProvider.errorMessage ??
            'Could not save playlist right now.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: _surfaceContainer,
      title: const Text(
        'Save Queue as Playlist',
        style: TextStyle(color: _textPrimary),
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Creates a new playlist with ${widget.trackIds.length} queued track${widget.trackIds.length == 1 ? '' : 's'}.',
                style: const TextStyle(color: _textSecondary, fontSize: 12.5),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('save_queue_playlist_name_field'),
                controller: _nameController,
                enabled: !_saving,
                maxLength: 80,
                decoration: const InputDecoration(
                  labelText: 'Playlist name',
                  hintText: 'Enter playlist title',
                ),
                validator: (value) {
                  final trimmed = value?.trim() ?? '';
                  if (trimmed.length < 2) {
                    return 'Name must be at least 2 characters.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: const <ButtonSegment<String>>[
                  ButtonSegment<String>(
                    value: 'private',
                    label: Text('Private'),
                    icon: Icon(Icons.lock_outline_rounded, size: 16),
                  ),
                  ButtonSegment<String>(
                    value: 'public',
                    label: Text('Public'),
                    icon: Icon(Icons.public_rounded, size: 16),
                  ),
                ],
                selected: <String>{_visibility},
                onSelectionChanged: _saving
                    ? null
                    : (selection) {
                        if (selection.isNotEmpty) {
                          setState(() => _visibility = selection.first);
                        }
                      },
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(
                    color: Color(0xFFFFB4AB),
                    fontSize: 12.5,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('save_queue_confirm_button'),
          onPressed: _saving ? null : _submit,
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

/// Modal bottom sheet allowing the user to search and append tracks to the queue.
class AddTracksToQueueSheet extends StatefulWidget {
  const AddTracksToQueueSheet({
    super.key,
    required this.playlistProvider,
    required this.playerProvider,
    required this.queueProvider,
    required this.onFeedback,
  });

  final PlaylistProvider playlistProvider;
  final PlayerProvider playerProvider;
  final QueueProvider queueProvider;
  final ValueChanged<String> onFeedback;

  @override
  State<AddTracksToQueueSheet> createState() => _AddTracksToQueueSheetState();
}

class _AddTracksToQueueSheetState extends State<AddTracksToQueueSheet> {
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _outlineMuted = Color(0xFF494454);

  final TextEditingController _queryController = TextEditingController();
  List<PlaylistTrackItem> _results = const <PlaylistTrackItem>[];
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_search(''));
  }

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  Future<void> _search(String query) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await widget.playlistProvider.searchTracksToAdd(query);
      if (!mounted) return;
      setState(() {
        _results = items;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Unable to search tracks right now.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
        child: SizedBox(
          height: 420,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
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
              const SizedBox(height: 14),
              const Text(
                'Add Tracks to Queue',
                style: TextStyle(
                  color: _textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('queue_add_tracks_search_field'),
                controller: _queryController,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search songs or artists',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.arrow_forward_rounded),
                    onPressed: () => _search(_queryController.text.trim()),
                  ),
                ),
                onSubmitted: (value) => _search(value.trim()),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                    ? Center(
                        child: Text(
                          _error!,
                          style: const TextStyle(color: Color(0xFFFFB4AB)),
                        ),
                      )
                    : _results.isEmpty
                    ? const Center(
                        child: Text(
                          'No matching tracks found.',
                          style: TextStyle(color: _textSecondary),
                        ),
                      )
                    : ListView.builder(
                        itemCount: _results.length,
                        itemBuilder: (context, idx) {
                          final item = _results[idx];
                          final track = item.toTrackModel();
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: PlaylistCover(
                              coverUrl: item.artworkUrl,
                              size: 40,
                              borderRadius: 8,
                              seedKey: item.id,
                            ),
                            title: Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: _textPrimary),
                            ),
                            subtitle: Text(
                              item.artistName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _textSecondary,
                                fontSize: 12,
                              ),
                            ),
                            trailing: IconButton(
                              key: Key('queue_append_track_${item.id}'),
                              tooltip: 'Append to queue',
                              icon: const Icon(
                                Icons.add_circle_outline_rounded,
                                color: _primaryViolet,
                              ),
                              onPressed: () {
                                if (widget.playerProvider.state.currentTrack ==
                                    null) {
                                  unawaited(
                                    widget.playerProvider.playTrack(
                                      track,
                                      queue: <TrackModel>[track],
                                    ),
                                  );
                                } else {
                                  widget.queueProvider.addToQueue(track);
                                }
                                widget.onFeedback(
                                  'Added "${track.title}" to queue.',
                                );
                              },
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Static equalizer bar glyph indicating the active playing track in the queue.
class MiniEqBars extends StatelessWidget {
  const MiniEqBars({super.key});

  static const Color _primaryViolet = Color(0xFFD0BCFF);

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Container(
          width: 3,
          height: 11,
          decoration: BoxDecoration(
            color: _primaryViolet,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 2),
        Container(
          width: 3,
          height: 17,
          decoration: BoxDecoration(
            color: _primaryViolet,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 2),
        Container(
          width: 3,
          height: 8,
          decoration: BoxDecoration(
            color: _primaryViolet,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 2),
        Container(
          width: 3,
          height: 14,
          decoration: BoxDecoration(
            color: _primaryViolet,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ],
    );
  }
}
