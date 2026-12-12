import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../library/providers/library_provider.dart';
import '../models/playlist_model.dart';
import '../providers/playlist_provider.dart';
import '../widgets/playlist_cover.dart';

/// Selected local cover image payload queued for MongoDB GridFS upload.
class SelectedCoverMedia {
  const SelectedCoverMedia({
    required this.fileName,
    required this.mimeType,
    required this.bytes,
  });

  final String fileName;
  final String mimeType;
  final Uint8List bytes;
}

/// Cadence AI Create Playlist screen (SRS FR-PL-01, FR-PL-03, §10.1–10.3,
/// §11.1, BR-001, BR-002) styled to match `DESIGN.md` and
/// `cadence_ai_playlists_hub`.
class CreatePlaylistScreen extends StatefulWidget {
  const CreatePlaylistScreen({super.key, this.provider, this.onPickCoverImage});

  /// Optional provider override for widget tests or route-level injection.
  final PlaylistProvider? provider;

  /// Optional image picker callback supplying raw image bytes for GridFS upload.
  final Future<SelectedCoverMedia?> Function()? onPickCoverImage;

  @override
  State<CreatePlaylistScreen> createState() => _CreatePlaylistScreenState();
}

class _CreatePlaylistScreenState extends State<CreatePlaylistScreen> {
  static const Color _bgCanvas = Color(0xFF0D0D16);
  static const Color _surfaceLow = Color(0xFF15151E);
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _surfaceLowest = Color(0xFF080811);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _onPrimaryDark = Color(0xFF181822);
  static const Color _secondaryBlue = Color(0xFFADC6FF);
  static const Color _textPrimary = Color(0xFFE4E0EE);
  static const Color _textSecondary = Color(0xFFC9C4D6);
  static const Color _outlineMuted = Color(0xFF484554);

  static const int _maxNameLength = 100;
  static const int _maxDescriptionLength = 300;
  static const int _maxCoverBytes = 5 * 1024 * 1024;
  static const Set<String> _allowedImageMimes = <String>{
    'image/jpeg',
    'image/png',
    'image/webp',
  };

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();

  String _visibility = 'private';
  String? _selectedArtworkRef;
  SelectedCoverMedia? _selectedCoverMedia;
  String? _localError;

  @override
  void initState() {
    super.initState();
    _nameController.addListener(_onFormFieldChanged);
    _descriptionController.addListener(_onFormFieldChanged);
  }

  @override
  void dispose() {
    _nameController.removeListener(_onFormFieldChanged);
    _descriptionController.removeListener(_onFormFieldChanged);
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _onFormFieldChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  PlaylistProvider _resolveProvider(BuildContext context) {
    return widget.provider ?? context.read<PlaylistProvider>();
  }

  bool _isUserAuthenticated(BuildContext context, PlaylistProvider provider) {
    try {
      final auth = context.watch<AuthProvider>();
      return auth.isAuthenticated;
    } catch (_) {
      // In isolated tests without AuthProvider, allow when a token reader or
      // authenticated provider state is present.
      return provider.isAuthenticated || provider.readAccessToken != null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = _resolveProvider(context);
    final isSignedIn = _isUserAuthenticated(context, provider);

    return AnimatedBuilder(
      animation: provider,
      builder: (context, _) {
        final isBusy = provider.isCreating || provider.isUploadingCover;

        return Scaffold(
          backgroundColor: _bgCanvas,
          appBar: AppBar(
            backgroundColor: _bgCanvas,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            leading: IconButton(
              tooltip: 'Close',
              onPressed: isBusy ? null : () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.close_rounded, color: _textPrimary),
            ),
            title: const Text(
              'Create Playlist',
              style: TextStyle(
                color: _textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
              ),
            ),
            actions: [
              if (isSignedIn)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: TextButton(
                    key: const Key('create_playlist_appbar_submit'),
                    onPressed: isBusy
                        ? null
                        : () => _handleSubmit(context, provider),
                    child: Text(
                      isBusy ? 'Saving...' : 'Create',
                      style: TextStyle(
                        color: isBusy ? _textSecondary : _primaryViolet,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          body: SafeArea(
            top: false,
            child: !isSignedIn
                ? _buildGuestSignInGate(context)
                : _buildFormBody(context, provider, isBusy),
          ),
        );
      },
    );
  }

  Widget _buildGuestSignInGate(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: _surfaceContainer,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _outlineMuted.withValues(alpha: 0.35)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: _primaryViolet.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.lock_outline_rounded,
                  color: _primaryViolet,
                  size: 28,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Sign In to Create Playlists',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _textPrimary,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Personal playlists are saved privately to your Cadence AI account and synced across your library.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _textSecondary,
                  fontSize: 13.5,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                key: const Key('create_playlist_guest_signin_button'),
                onPressed: () =>
                    Navigator.of(context).pushNamed(RouteNames.signIn),
                style: FilledButton.styleFrom(
                  backgroundColor: _primaryViolet,
                  foregroundColor: _onPrimaryDark,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text(
                  'Sign In',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFormBody(
    BuildContext context,
    PlaylistProvider provider,
    bool isBusy,
  ) {
    final errorText = _localError ?? provider.errorMessage;
    final hasCustomCover =
        _selectedCoverMedia != null ||
        (_selectedArtworkRef != null && _selectedArtworkRef!.isNotEmpty);

    return Form(
      key: _formKey,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 36),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'NEW SOUND SPACE',
              style: TextStyle(
                color: _primaryViolet,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Shape your personal playlist',
              style: TextStyle(
                color: _textPrimary,
                fontSize: 24,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),
            if (provider.isSessionExpired) ...[
              const SizedBox(height: 16),
              _buildSessionExpiredBanner(context),
            ] else if (errorText != null && errorText.isNotEmpty) ...[
              const SizedBox(height: 16),
              _buildErrorBanner(errorText),
            ],
            const SizedBox(height: 20),
            _buildCoverSelectionCard(context, isBusy, hasCustomCover),
            const SizedBox(height: 22),
            _buildFieldHeader(
              label: 'Playlist Name',
              counter: '${_nameController.text.trim().length}/$_maxNameLength',
              requiredMark: true,
            ),
            const SizedBox(height: 8),
            TextFormField(
              key: const Key('create_playlist_name_input'),
              controller: _nameController,
              enabled: !isBusy,
              textInputAction: TextInputAction.next,
              style: const TextStyle(
                color: _textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
              decoration: _inputDecoration(
                hintText: 'e.g. Late Night Focus',
                prefixIcon: Icons.queue_music_rounded,
              ),
              validator: (value) {
                final trimmed = value?.trim() ?? '';
                if (trimmed.isEmpty) {
                  return 'Playlist name is required.';
                }
                if (trimmed.length > _maxNameLength) {
                  return 'Playlist name must be $_maxNameLength characters or fewer.';
                }
                return null;
              },
            ),
            const SizedBox(height: 20),
            _buildFieldHeader(
              label: 'Description',
              counter:
                  '${_descriptionController.text.trim().length}/$_maxDescriptionLength',
            ),
            const SizedBox(height: 8),
            TextFormField(
              key: const Key('create_playlist_description_input'),
              controller: _descriptionController,
              enabled: !isBusy,
              minLines: 3,
              maxLines: 5,
              textInputAction: TextInputAction.newline,
              style: const TextStyle(
                color: _textPrimary,
                fontSize: 14,
                height: 1.4,
              ),
              decoration: _inputDecoration(
                hintText:
                    'Optional mood, context, or notes for this playlist...',
              ),
              validator: (value) {
                final trimmed = value?.trim() ?? '';
                if (trimmed.length > _maxDescriptionLength) {
                  return 'Description must be $_maxDescriptionLength characters or fewer.';
                }
                return null;
              },
            ),
            const SizedBox(height: 22),
            const Text(
              'Privacy & Visibility',
              style: TextStyle(
                color: _textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'New playlists default to Private so only you can view or edit them.',
              style: TextStyle(color: _textSecondary, fontSize: 12.5),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _VisibilityOptionCard(
                    key: const Key('create_playlist_visibility_private'),
                    icon: Icons.lock_outline_rounded,
                    title: 'Private',
                    subtitle: 'Only in your library',
                    selected: _visibility == 'private',
                    enabled: !isBusy,
                    onTap: () => setState(() => _visibility = 'private'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _VisibilityOptionCard(
                    key: const Key('create_playlist_visibility_public'),
                    icon: Icons.public_rounded,
                    title: 'Public',
                    subtitle: 'Visible in Playlists Hub',
                    selected: _visibility == 'public',
                    enabled: !isBusy,
                    onTap: () => setState(() => _visibility = 'public'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),
            SizedBox(
              height: 52,
              child: FilledButton(
                key: const Key('create_playlist_submit_button'),
                onPressed: isBusy
                    ? null
                    : () => _handleSubmit(context, provider),
                style: FilledButton.styleFrom(
                  backgroundColor: _primaryViolet,
                  foregroundColor: _onPrimaryDark,
                  disabledBackgroundColor: _primaryViolet.withValues(
                    alpha: 0.45,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: isBusy
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: _onPrimaryDark,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            provider.isUploadingCover
                                ? 'Uploading Cover...'
                                : 'Creating Playlist...',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      )
                    : const Text(
                        'Create Playlist',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCoverSelectionCard(
    BuildContext context,
    bool isBusy,
    bool hasCustomCover,
  ) {
    final previewSeed = _nameController.text.trim().isNotEmpty
        ? _nameController.text.trim()
        : 'new_playlist';

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _outlineMuted.withValues(alpha: 0.35)),
      ),
      child: Column(
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              PlaylistCover(
                key: const Key('create_playlist_cover_preview'),
                coverUrl: _selectedCoverMedia == null
                    ? _selectedArtworkRef
                    : null,
                previewBytes: _selectedCoverMedia?.bytes,
                size: 164,
                borderRadius: 16,
                seedKey: previewSeed,
              ),
              Positioned(
                top: 10,
                left: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _surfaceHigh.withValues(alpha: 0.88),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.1),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _visibility == 'public'
                            ? Icons.public_rounded
                            : Icons.lock_outline_rounded,
                        size: 12,
                        color: _visibility == 'public'
                            ? _secondaryBlue
                            : _textPrimary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _visibility == 'public' ? 'Public' : 'Private',
                        style: TextStyle(
                          color: _visibility == 'public'
                              ? _secondaryBlue
                              : _textPrimary,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_selectedCoverMedia != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                'GridFS Cover Ready: ${_selectedCoverMedia!.fileName}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _primaryViolet,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              OutlinedButton.icon(
                key: const Key('create_playlist_upload_cover_button'),
                onPressed: isBusy ? null : () => _handleCoverUploadTap(context),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _textPrimary,
                  side: BorderSide(color: _outlineMuted.withValues(alpha: 0.7)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                ),
                icon: const Icon(
                  Icons.add_photo_alternate_outlined,
                  size: 18,
                  color: _primaryViolet,
                ),
                label: const Text(
                  'Upload Cover',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
              if (hasCustomCover) ...[
                const SizedBox(width: 10),
                TextButton(
                  key: const Key('create_playlist_clear_cover_button'),
                  onPressed: isBusy
                      ? null
                      : () {
                          setState(() {
                            _selectedCoverMedia = null;
                            _selectedArtworkRef = null;
                            _localError = null;
                          });
                        },
                  child: const Text(
                    'Reset',
                    style: TextStyle(
                      color: _textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Cover Style',
              style: TextStyle(
                color: _textSecondary.withValues(alpha: 0.9),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: PlaylistCoverPreset.values.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final preset = PlaylistCoverPreset.values[index];
                final selected =
                    _selectedCoverMedia == null &&
                    _selectedArtworkRef == preset.artworkRef;
                return InkWell(
                  key: Key('create_playlist_preset_${preset.key}'),
                  borderRadius: BorderRadius.circular(12),
                  onTap: isBusy
                      ? null
                      : () {
                          setState(() {
                            _selectedCoverMedia = null;
                            _selectedArtworkRef = preset.artworkRef;
                            _localError = null;
                          });
                        },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? _primaryViolet.withValues(alpha: 0.16)
                          : _surfaceLow,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: selected
                            ? _primaryViolet
                            : _outlineMuted.withValues(alpha: 0.35),
                        width: selected ? 1.5 : 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: preset.colors
                                  .map(Color.new)
                                  .toList(growable: false),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          preset.label,
                          style: TextStyle(
                            color: selected ? _primaryViolet : _textPrimary,
                            fontSize: 12,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w500,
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
      ),
    );
  }

  Widget _buildFieldHeader({
    required String label,
    required String counter,
    bool requiredMark = false,
  }) {
    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: _textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (requiredMark)
                const Text(
                  ' *',
                  style: TextStyle(
                    color: _primaryViolet,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
        ),
        Text(
          counter,
          style: const TextStyle(color: _textSecondary, fontSize: 12),
        ),
      ],
    );
  }

  InputDecoration _inputDecoration({
    required String hintText,
    IconData? prefixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: TextStyle(
        color: _textSecondary.withValues(alpha: 0.65),
        fontSize: 14,
      ),
      filled: true,
      fillColor: _surfaceLowest,
      prefixIcon: prefixIcon == null
          ? null
          : Icon(prefixIcon, color: _textSecondary, size: 20),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: _outlineMuted.withValues(alpha: 0.45)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: _outlineMuted.withValues(alpha: 0.45)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _primaryViolet, width: 1.4),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFFFB4AB)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFFFB4AB), width: 1.4),
      ),
    );
  }

  Widget _buildSessionExpiredBanner(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: _surfaceHigh,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _primaryViolet.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(Icons.lock_clock_rounded, color: _primaryViolet, size: 20),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Your session expired. Sign in again to save this playlist.',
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

  Widget _buildErrorBanner(String message) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF331D24),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFFFFB4AB).withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: Color(0xFFFFB4AB),
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: _textPrimary, fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleCoverUploadTap(BuildContext context) async {
    final picker = widget.onPickCoverImage;
    if (picker != null) {
      final picked = await picker();
      if (!mounted || picked == null) return;
      _applyPickedCoverMedia(picked);
      return;
    }

    await _openCoverSourceSheet(context);
  }

  void _applyPickedCoverMedia(SelectedCoverMedia media) {
    final normalizedMime = media.mimeType.trim().toLowerCase();
    if (!_allowedImageMimes.contains(normalizedMime)) {
      setState(() {
        _localError = 'Cover artwork must be a PNG, JPEG, or WebP image.';
      });
      return;
    }
    if (media.bytes.isEmpty || media.bytes.length > _maxCoverBytes) {
      setState(() {
        _localError = 'Cover image must be smaller than 5 MB.';
      });
      return;
    }
    setState(() {
      _selectedCoverMedia = SelectedCoverMedia(
        fileName: media.fileName,
        mimeType: normalizedMime,
        bytes: media.bytes,
      );
      _selectedArtworkRef = null;
      _localError = null;
    });
  }

  Future<void> _openCoverSourceSheet(BuildContext context) async {
    final pathController = TextEditingController();
    final urlController = TextEditingController(
      text:
          (_selectedArtworkRef != null &&
              !_selectedArtworkRef!.startsWith('preset:'))
          ? _selectedArtworkRef!
          : '',
    );
    String? sheetError;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                16,
                20,
                MediaQuery.of(sheetContext).viewInsets.bottom + 24,
              ),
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
                    'Add Cover Artwork',
                    style: TextStyle(
                      color: _textPrimary,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Load a local PNG, JPEG, or WebP file to store in GridFS, or attach an HTTPS image URL.',
                    style: TextStyle(color: _textSecondary, fontSize: 12.5),
                  ),
                  if (sheetError != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      sheetError!,
                      style: const TextStyle(
                        color: Color(0xFFFFB4AB),
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  TextField(
                    key: const Key('create_playlist_cover_file_input'),
                    controller: pathController,
                    style: const TextStyle(color: _textPrimary, fontSize: 13.5),
                    decoration: _inputDecoration(
                      hintText: 'Local image file path (.png, .jpg, .webp)',
                      prefixIcon: Icons.upload_file_rounded,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      key: const Key('create_playlist_load_file_button'),
                      onPressed: () async {
                        final rawPath = pathController.text.trim();
                        if (rawPath.isEmpty) {
                          setSheetState(() {
                            sheetError = 'Enter a local image file path first.';
                          });
                          return;
                        }
                        final mime = _inferImageMimeType(rawPath);
                        if (mime == null) {
                          setSheetState(() {
                            sheetError = 'Only .png, .jpg, .jpeg, and .webp files are supported.';
                          });
                          return;
                        }
                        try {
                          final file = File(rawPath);
                          if (!await file.exists()) {
                            setSheetState(() {
                              sheetError = 'File not found at "$rawPath".';
                            });
                            return;
                          }
                          final bytes = await file.readAsBytes();
                          if (bytes.isEmpty || bytes.length > _maxCoverBytes) {
                            setSheetState(() {
                              sheetError = 'Image file must be non-empty and under 5 MB.';
                            });
                            return;
                          }
                          final fileName = file.uri.pathSegments.isNotEmpty
                              ? file.uri.pathSegments.last
                              : 'playlist_cover.png';
                          if (sheetContext.mounted) {
                            Navigator.of(sheetContext).pop();
                          }
                          if (mounted) {
                            _applyPickedCoverMedia(
                              SelectedCoverMedia(
                                fileName: fileName,
                                mimeType: mime,
                                bytes: Uint8List.fromList(bytes),
                              ),
                            );
                          }
                        } catch (_) {
                          setSheetState(() {
                            sheetError = 'Could not read that file.';
                          });
                        }
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: _primaryViolet,
                        foregroundColor: _onPrimaryDark,
                      ),
                      child: const Text('Attach Local Image (GridFS)'),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    key: const Key('create_playlist_cover_url_input'),
                    controller: urlController,
                    style: const TextStyle(color: _textPrimary, fontSize: 13.5),
                    decoration: _inputDecoration(
                      hintText: 'Or paste image URL (https://...)',
                      prefixIcon: Icons.link_rounded,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      key: const Key('create_playlist_apply_url_button'),
                      onPressed: () {
                        final rawUrl = urlController.text.trim();
                        final uri = Uri.tryParse(rawUrl);
                        final isValid =
                            uri != null &&
                            (uri.scheme == 'https' || uri.scheme == 'http') &&
                            uri.host.isNotEmpty;
                        if (!isValid) {
                          setSheetState(() {
                            sheetError =
                                'Enter a valid http:// or https:// image URL.';
                          });
                          return;
                        }
                        Navigator.of(sheetContext).pop();
                        if (mounted) {
                          setState(() {
                            _selectedCoverMedia = null;
                            _selectedArtworkRef = rawUrl;
                            _localError = null;
                          });
                        }
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _primaryViolet,
                        side: const BorderSide(color: _primaryViolet),
                      ),
                      child: const Text('Use Image URL'),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    pathController.dispose();
    urlController.dispose();
  }

  String? _inferImageMimeType(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.webp')) return 'image/webp';
    return null;
  }

  Future<void> _handleSubmit(
    BuildContext context,
    PlaylistProvider provider,
  ) async {
    setState(() => _localError = null);
    final form = _formKey.currentState;
    if (form == null || !form.validate()) return;

    final name = _nameController.text.trim();
    final description = _descriptionController.text.trim();
    final coverMedia = _selectedCoverMedia;

    final created = await provider.createPlaylist(
      name: name,
      description: description.isNotEmpty ? description : null,
      visibility: _visibility,
      artworkUrl: coverMedia == null ? _selectedArtworkRef : null,
      coverBytes: coverMedia?.bytes,
      coverFileName: coverMedia?.fileName,
      coverMimeType: coverMedia?.mimeType,
    );

    if (!context.mounted) return;
    if (created == null) return;

    // Synchronize the user's Library immediately so the new playlist appears
    // without waiting for a separate pull-to-refresh (SRS FR-PL-01, FR-LIB-01).
    _syncLibraryWithCreatedPlaylist(context, created);

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(content: Text('Created "${created.title}".')),
    );

    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(created);
    }
  }

  void _syncLibraryWithCreatedPlaylist(
    BuildContext context,
    PlaylistModel created,
  ) {
    try {
      final library = context.read<LibraryProvider>();
      library.registerCreatedPlaylist(
        id: created.id,
        title: created.title,
        artworkUrl: created.coverUrl,
        visibility: created.resolvedVisibility,
        trackCount: created.resolvedTrackCount,
        totalDurationSeconds: created.totalDurationSeconds,
        isAiGenerated: created.isAiGenerated,
        createdAt: created.createdAt ?? created.updatedAt,
      );
    } catch (_) {
      // LibraryProvider is optional in isolated unit/widget tests.
    }
  }
}

class _VisibilityOptionCard extends StatelessWidget {
  const _VisibilityOptionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const primaryViolet = Color(0xFFD0BCFF);
    const surfaceContainer = Color(0xFF1F1F28);
    const outlineMuted = Color(0xFF484554);

    return Material(
      color: selected
          ? primaryViolet.withValues(alpha: 0.14)
          : surfaceContainer,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected
                  ? primaryViolet
                  : outlineMuted.withValues(alpha: 0.35),
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    icon,
                    size: 18,
                    color: selected ? primaryViolet : const Color(0xFFC9C4D6),
                  ),
                  const Spacer(),
                  Icon(
                    selected
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                    size: 18,
                    color: selected ? primaryViolet : const Color(0xFF958EA0),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? primaryViolet : const Color(0xFFE4E0EE),
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFFC9C4D6),
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
