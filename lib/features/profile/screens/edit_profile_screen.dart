import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/app_network_image.dart';
import '../../authentication/providers/auth_provider.dart';
import '../models/profile_model.dart';
import '../providers/profile_provider.dart';

/// Selected local profile avatar image payload queued for MongoDB GridFS
/// upload via `POST /api/v1/media/upload` (`purpose: 'profile_avatar'`).
class SelectedAvatarMedia {
  const SelectedAvatarMedia({
    required this.fileName,
    required this.mimeType,
    required this.bytes,
  });

  final String fileName;
  final String mimeType;
  final Uint8List bytes;
}

/// Cadence AI Edit Profile screen (SRS FR-AUTH-05, §10, §11.2, Stitch
/// `cadence_ai_user_profile`).
///
/// Allows authenticated users to update their display name, handle, bio,
/// profile avatar (uploaded to MongoDB GridFS or URL), and favorite genres,
/// synchronizing successful updates with [ProfileProvider], [AuthProvider],
/// and MongoDB (`PATCH /api/v1/users/me`).
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({
    super.key,
    this.profileProvider,
    this.authProvider,
    this.onPickAvatarImage,
  });

  final ProfileProvider? profileProvider;
  final AuthProvider? authProvider;
  final Future<SelectedAvatarMedia?> Function()? onPickAvatarImage;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  static const int _minDisplayNameLength = 2;
  static const int _maxDisplayNameLength = 80;
  static const int _maxBioLength = 200;
  static const int _maxHandleLength = 30;
  static const int _maxFavoriteGenres = 10;
  static const int _maxAvatarBytes = 5 * 1024 * 1024;
  static const Set<String> _allowedImageMimes = <String>{
    'image/jpeg',
    'image/png',
    'image/webp',
  };
  static final RegExp _handlePattern = RegExp(r'^[a-z0-9._-]{3,30}$');

  static const List<String> _genreCatalog = <String>[
    'Ambient',
    'Synthwave',
    'Lo-Fi',
    'Electronic',
    'Indie',
    'Jazz',
    'Classical',
    'Hip-Hop',
    'R&B',
    'Pop',
    'Rock',
    'IDM',
  ];

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _displayNameController = TextEditingController();
  final TextEditingController _handleController = TextEditingController();
  final TextEditingController _bioController = TextEditingController();

  ProfileProvider? _ownedProfileProvider;
  ProfileProvider? _activeProfileProvider;
  AuthProvider? _activeAuthProvider;

  bool _hydratedFromProfile = false;
  bool _allowPopWithoutConfirm = false;
  String? _initialDisplayName;
  String? _initialHandle;
  String? _initialBio;
  String? _initialAvatarUrl;
  List<String> _initialGenres = const <String>[];

  String? _pendingAvatarUrl;
  bool _avatarCleared = false;
  SelectedAvatarMedia? _selectedAvatarMedia;
  final List<String> _selectedGenres = <String>[];
  String? _localError;

  @override
  void initState() {
    super.initState();
    _displayNameController.addListener(_onTextChanged);
    _handleController.addListener(_onTextChanged);
    _bioController.addListener(_onTextChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    _activeAuthProvider =
        widget.authProvider ?? _maybeRead<AuthProvider>(context);

    if (_activeProfileProvider == null) {
      final inherited = _maybeRead<ProfileProvider>(context);
      if (widget.profileProvider != null) {
        _activeProfileProvider = widget.profileProvider;
      } else if (inherited != null) {
        _activeProfileProvider = inherited;
      } else {
        _ownedProfileProvider = ProfileProvider(
          readAccessToken: _activeAuthProvider?.getAccessToken,
        );
        _activeProfileProvider = _ownedProfileProvider;
      }

      final provider = _activeProfileProvider!;
      provider.addListener(_onProfileProviderChanged);
      if (provider.profile != null) {
        _hydrateFromProfile(provider.profile!);
      } else if (!provider.isLoading) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            provider.loadProfile();
          }
        });
      }
    }
  }

  void _onProfileProviderChanged() {
    if (!mounted) return;
    final profile = _activeProfileProvider?.profile;
    if (profile != null && !_hydratedFromProfile) {
      _hydrateFromProfile(profile);
      setState(() {});
    }
  }

  void _hydrateFromProfile(ProfileModel profile) {
    _hydratedFromProfile = true;
    final name = profile.displayName.trim();
    final handle = profile.handle.trim().replaceFirst(RegExp(r'^@+'), '');
    final bio = profile.bio?.trim() ?? '';

    _initialDisplayName = name;
    _initialHandle = handle;
    _initialBio = bio;
    _initialAvatarUrl = profile.avatarUrl?.trim();
    _initialGenres = List<String>.from(profile.favoriteGenres);

    _displayNameController.text = name;
    _handleController.text = handle;
    _bioController.text = bio;
    _pendingAvatarUrl = _initialAvatarUrl;
    _avatarCleared = false;
    _selectedAvatarMedia = null;
    _selectedGenres
      ..clear()
      ..addAll(profile.favoriteGenres);
  }

  void _onTextChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _activeProfileProvider?.removeListener(_onProfileProviderChanged);
    _displayNameController.removeListener(_onTextChanged);
    _handleController.removeListener(_onTextChanged);
    _bioController.removeListener(_onTextChanged);
    _displayNameController.dispose();
    _handleController.dispose();
    _bioController.dispose();
    _ownedProfileProvider?.dispose();
    super.dispose();
  }

  static T? _maybeRead<T>(BuildContext context) {
    try {
      return Provider.of<T>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
  }

  bool get _hasUnsavedChanges {
    if (!_hydratedFromProfile) return false;
    final nameChanged =
        _displayNameController.text.trim() != (_initialDisplayName ?? '');
    final handleChanged =
        _normalizeHandle(_handleController.text) != (_initialHandle ?? '');
    final bioChanged = _bioController.text.trim() != (_initialBio ?? '');
    final avatarChanged =
        _selectedAvatarMedia != null ||
        _avatarCleared ||
        (_pendingAvatarUrl ?? '') != (_initialAvatarUrl ?? '');
    final genresChanged = !_listEquals(_selectedGenres, _initialGenres);
    return nameChanged ||
        handleChanged ||
        bioChanged ||
        avatarChanged ||
        genresChanged;
  }

  static bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].toLowerCase() != b[i].toLowerCase()) return false;
    }
    return true;
  }

  static String _normalizeHandle(String raw) {
    var normalized = raw.trim().toLowerCase();
    if (normalized.startsWith('@')) {
      normalized = normalized.substring(1);
    }
    return normalized;
  }

  static String _initialsFor(String displayName, String email) {
    final parts = displayName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList(growable: false);
    if (parts.isNotEmpty) {
      if (parts.length == 1) return parts.first[0].toUpperCase();
      return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
    }
    if (email.trim().isNotEmpty) {
      return email.trim()[0].toUpperCase();
    }
    return 'C';
  }

  static String? _mimeTypeFromPath(String path) {
    final lower = path.trim().toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.webp')) return 'image/webp';
    return null;
  }

  Future<void> _handleChangeAvatarTap() async {
    final picker = widget.onPickAvatarImage;
    if (picker != null) {
      final picked = await picker();
      if (!mounted || picked == null) return;
      _applyPickedAvatarMedia(picked);
      return;
    }

    await _openAvatarSourceSheet();
  }

  void _applyPickedAvatarMedia(SelectedAvatarMedia media) {
    final mime = media.mimeType.trim().toLowerCase();
    if (!_allowedImageMimes.contains(mime)) {
      setState(() {
        _localError = 'Profile photo must be a PNG, JPEG, or WebP image.';
      });
      return;
    }
    if (media.bytes.isEmpty || media.bytes.length > _maxAvatarBytes) {
      setState(() {
        _localError = 'Profile photo must be smaller than 5 MB.';
      });
      return;
    }
    setState(() {
      _selectedAvatarMedia = SelectedAvatarMedia(
        fileName: media.fileName.trim().isEmpty
            ? 'profile_avatar.png'
            : media.fileName.trim(),
        mimeType: mime,
        bytes: media.bytes,
      );
      _avatarCleared = false;
      _localError = null;
    });
  }

  void _handleRemoveAvatar() {
    setState(() {
      _selectedAvatarMedia = null;
      _pendingAvatarUrl = null;
      _avatarCleared = true;
      _localError = null;
    });
  }

  Future<void> _openAvatarSourceSheet() async {
    final pathController = TextEditingController();
    final urlController = TextEditingController(
      text:
          (_pendingAvatarUrl != null &&
              (_pendingAvatarUrl!.startsWith('http://') ||
                  _pendingAvatarUrl!.startsWith('https://')))
          ? _pendingAvatarUrl!
          : '',
    );
    String? sheetError;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1F1F28),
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
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFF484554),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Update Profile Photo',
                    style: Theme.of(sheetContext).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Upload a local PNG, JPEG, or WebP file (up to 5 MB) to '
                    'MongoDB GridFS or paste an image URL.',
                    style: Theme.of(sheetContext).textTheme.bodySmall?.copyWith(
                      color: Theme.of(sheetContext)
                          .colorScheme
                          .onSurfaceVariant,
                    ),
                  ),
                  if (sheetError != null) ...<Widget>[
                    const SizedBox(height: 10),
                    Text(
                      sheetError!,
                      style: const TextStyle(
                        color: Color(0xFFFF8693),
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  TextField(
                    key: const Key('edit_profile_avatar_file_path_input'),
                    controller: pathController,
                    decoration: const InputDecoration(
                      labelText: 'Local Image File Path (GridFS Upload)',
                      hintText: '/path/to/avatar.png',
                      prefixIcon: Icon(Icons.upload_file_rounded),
                    ),
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    key: const Key('edit_profile_load_local_file_button'),
                    onPressed: () async {
                      final rawPath = pathController.text.trim();
                      if (rawPath.isEmpty) {
                        setSheetState(
                          () => sheetError = 'Enter a local image file path.',
                        );
                        return;
                      }
                      final mime = _mimeTypeFromPath(rawPath);
                      if (mime == null) {
                        setSheetState(
                          () => sheetError =
                              'Supported formats: .png, .jpg, .jpeg, .webp.',
                        );
                        return;
                      }
                      try {
                        final file = File(rawPath);
                        if (!await file.exists()) {
                          setSheetState(
                            () => sheetError =
                                'File not found at the specified path.',
                          );
                          return;
                        }
                        final bytes = await file.readAsBytes();
                        if (bytes.isEmpty || bytes.length > _maxAvatarBytes) {
                          setSheetState(
                            () => sheetError =
                                'Image must be between 1 byte and 5 MB.',
                          );
                          return;
                        }
                        final fileName = rawPath
                            .split(RegExp(r'[/\\]'))
                            .last
                            .trim();
                        if (!mounted) return;
                        _applyPickedAvatarMedia(
                          SelectedAvatarMedia(
                            fileName: fileName.isEmpty
                                ? 'profile_avatar.png'
                                : fileName,
                            mimeType: mime,
                            bytes: bytes,
                          ),
                        );
                        if (sheetContext.mounted) {
                          Navigator.of(sheetContext).pop();
                        }
                      } catch (_) {
                        setSheetState(
                          () => sheetError = 'Could not read image file.',
                        );
                      }
                    },
                    icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                    label: const Text('Use Local File for GridFS Upload'),
                  ),
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('edit_profile_avatar_url_input'),
                    controller: urlController,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'Or Direct Image URL (https://)',
                      hintText: 'https://example.com/avatar.jpg',
                      prefixIcon: Icon(Icons.link_rounded),
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    key: const Key('edit_profile_apply_url_button'),
                    onPressed: () {
                      final trimmed = urlController.text.trim();
                      if (trimmed.isEmpty) {
                        setSheetState(
                          () => sheetError = 'Enter a valid http(s) image URL.',
                        );
                        return;
                      }
                      final valid =
                          trimmed.startsWith('https://') ||
                          trimmed.startsWith('http://');
                      if (!valid || trimmed.length > 500) {
                        setSheetState(
                          () => sheetError = 'URL must start with https:// or http:// (max 500 chars).',
                        );
                        return;
                      }
                      setState(() {
                        _selectedAvatarMedia = null;
                        _pendingAvatarUrl = trimmed;
                        _avatarCleared = false;
                        _localError = null;
                      });
                      Navigator.of(sheetContext).pop();
                    },
                    child: const Text('Apply Image URL'),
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

  void _toggleGenre(String genre) {
    final existingIdx = _selectedGenres.indexWhere(
      (g) => g.toLowerCase() == genre.toLowerCase(),
    );
    setState(() {
      if (existingIdx >= 0) {
        _selectedGenres.removeAt(existingIdx);
        _localError = null;
      } else if (_selectedGenres.length >= _maxFavoriteGenres) {
        _localError =
            'You can select up to $_maxFavoriteGenres favorite genres.';
      } else {
        _selectedGenres.add(genre);
        _localError = null;
      }
    });
  }

  Future<void> _handleSave() async {
    final provider = _activeProfileProvider;
    if (provider == null || provider.isBusy) return;

    setState(() => _localError = null);
    provider.clearError();

    final formState = _formKey.currentState;
    if (formState == null || !formState.validate()) {
      return;
    }

    final displayName = _displayNameController.text.trim();
    final handle = _normalizeHandle(_handleController.text);
    final bioText = _bioController.text.trim();

    String? uploadedMediaId;
    String? uploadedMediaUrl;

    if (_selectedAvatarMedia != null) {
      final media = _selectedAvatarMedia!;
      final uploaded = await provider.uploadAvatar(
        fileName: media.fileName,
        mimeType: media.mimeType,
        bytes: media.bytes,
      );
      if (!mounted) return;
      if (uploaded == null) {
        return;
      }
      uploadedMediaId = uploaded.mediaId;
      uploadedMediaUrl = uploaded.url;
    }

    final includeBio = bioText != (_initialBio ?? '');
    final includeAvatarMediaId = uploadedMediaId != null;
    final includeAvatarUrl =
        uploadedMediaUrl != null ||
        _avatarCleared ||
        (_pendingAvatarUrl ?? '') != (_initialAvatarUrl ?? '');
    final genresChanged = !_listEquals(_selectedGenres, _initialGenres);

    final nextDisplayName = displayName != (_initialDisplayName ?? '')
        ? displayName
        : null;
    final nextHandle = handle != (_initialHandle ?? '') ? handle : null;

    if (nextDisplayName == null &&
        nextHandle == null &&
        !includeBio &&
        !includeAvatarUrl &&
        !includeAvatarMediaId &&
        !genresChanged) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('No changes to save.')));
      return;
    }

    final ok = await provider.updateProfile(
      displayName: nextDisplayName,
      handle: nextHandle,
      bio: bioText.isEmpty ? null : bioText,
      includeBio: includeBio,
      avatarUrl: _avatarCleared
          ? null
          : (uploadedMediaUrl ?? _pendingAvatarUrl),
      includeAvatarUrl: includeAvatarUrl,
      avatarMediaId: uploadedMediaId,
      includeAvatarMediaId: includeAvatarMediaId,
      favoriteGenres: genresChanged ? List<String>.from(_selectedGenres) : null,
    );

    if (!mounted || !ok) return;

    final updatedProfile = provider.profile;
    if (updatedProfile != null) {
      _activeAuthProvider?.syncProfileSummary(
        displayName: updatedProfile.displayName,
        avatarUrl: updatedProfile.avatarUrl,
        clearAvatarUrl: updatedProfile.avatarUrl == null,
      );
      _hydrateFromProfile(updatedProfile);
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Profile updated successfully.')),
      );

    _allowPopWithoutConfirm = true;
    Navigator.of(context).pop(true);
  }

  Future<void> _handleBackNavigation() async {
    if (!_hasUnsavedChanges || (_activeProfileProvider?.isBusy ?? false)) {
      if (mounted) {
        _allowPopWithoutConfirm = true;
        Navigator.of(context).pop(false);
      }
      return;
    }

    final discard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Discard unsaved changes?'),
          content: const Text(
            'Your profile edits have not been saved yet. Discard them and go back?',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Keep Editing'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFFF6B7A),
                foregroundColor: const Color(0xFF13121C),
              ),
              child: const Text('Discard'),
            ),
          ],
        );
      },
    );

    if (discard == true && mounted) {
      _allowPopWithoutConfirm = true;
      Navigator.of(context).pop(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = _activeProfileProvider!;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final canvasColor = isDark
        ? const Color(0xFF13121C)
        : theme.scaffoldBackgroundColor;
    final barColor = isDark
        ? const Color(0xFF0D0D16)
        : theme.colorScheme.surface;

    return ListenableBuilder(
      listenable: provider,
      builder: (context, _) {
        final isBusy = provider.isBusy;
        final canSave = _hydratedFromProfile && !isBusy && _hasUnsavedChanges;

        return PopScope(
          canPop: _allowPopWithoutConfirm || !_hasUnsavedChanges,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) {
              _handleBackNavigation();
            }
          },
          child: Scaffold(
            backgroundColor: canvasColor,
            appBar: AppBar(
              backgroundColor: barColor,
              leading: IconButton(
                tooltip: 'Back',
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: _handleBackNavigation,
              ),
              title: const Text('Edit Profile'),
              actions: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: TextButton(
                    key: const Key('edit_profile_appbar_save_button'),
                    onPressed: canSave ? _handleSave : null,
                    child: Text(
                      provider.isUploadingAvatar
                          ? 'Uploading...'
                          : (provider.isUpdating ? 'Saving...' : 'Save'),
                    ),
                  ),
                ),
              ],
            ),
            body: _buildBody(context, provider, isBusy),
          ),
        );
      },
    );
  }

  Widget _buildBody(
    BuildContext context,
    ProfileProvider provider,
    bool isBusy,
  ) {
    if (provider.isLoading && provider.profile == null) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFFA078FF)),
      );
    }

    if (provider.isUnauthenticated && provider.profile == null) {
      return _buildGuestGate(context, isExpired: provider.isSessionExpired);
    }

    final profile = provider.profile;
    if (profile == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppDimensions.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                provider.errorMessage ?? 'Unable to load profile.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: provider.loadProfile,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardColor = isDark
        ? const Color(0xFF1B1B24)
        : theme.colorScheme.surface;
    final borderColor = isDark
        ? const Color(0xFF2E2C3E)
        : theme.colorScheme.outlineVariant;
    final accentViolet = isDark ? const Color(0xFFD0BCFF) : AppColors.primary;
    final errorBanner = _localError ?? provider.errorMessage;

    final hasAvatarPreview =
        _selectedAvatarMedia != null ||
        (!_avatarCleared &&
            _pendingAvatarUrl != null &&
            _pendingAvatarUrl!.isNotEmpty);

    // Combine catalog genres with any custom genres already on the user's profile.
    final allGenres = <String>[
      ..._genreCatalog,
      for (final g in _selectedGenres)
        if (!_genreCatalog.any((c) => c.toLowerCase() == g.toLowerCase())) g,
    ];

    return SafeArea(
      top: false,
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (provider.isSessionExpired) ...<Widget>[
                _buildBanner(
                  context,
                  icon: Icons.lock_clock_rounded,
                  message: 'Your session expired. Sign in again to save profile changes.',
                  actionLabel: 'Sign In',
                  onAction: () =>
                      Navigator.of(context).pushNamed(RouteNames.signIn),
                ),
                const SizedBox(height: 14),
              ] else if (errorBanner != null &&
                  errorBanner.isNotEmpty) ...<Widget>[
                _buildBanner(
                  context,
                  icon: Icons.error_outline_rounded,
                  message: errorBanner,
                  isError: true,
                ),
                const SizedBox(height: 14),
              ],

              // Avatar Studio Card
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: cardColor,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  children: <Widget>[
                    Stack(
                      clipBehavior: Clip.none,
                      children: <Widget>[
                        Container(
                          width: 106,
                          height: 106,
                          padding: const EdgeInsets.all(3),
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: <Color>[
                                Color(0xFFD0BCFF),
                                Color(0xFFA078FF),
                                Color(0xFF4F28B8),
                              ],
                            ),
                          ),
                          child: Container(
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isDark
                                  ? const Color(0xFF13121C)
                                  : theme.colorScheme.surface,
                            ),
                            child: _buildAvatarPreview(
                              initials: _initialsFor(
                                _displayNameController.text,
                                profile.email,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Material(
                            color: const Color(0xFFA078FF),
                            shape: const CircleBorder(),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: isBusy ? null : _handleChangeAvatarTap,
                              child: const Padding(
                                padding: EdgeInsets.all(8),
                                child: Icon(
                                  Icons.camera_alt_rounded,
                                  size: 16,
                                  color: Color(0xFF13121C),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _selectedAvatarMedia != null
                          ? 'Queued for GridFS upload: ${_selectedAvatarMedia!.fileName}'
                          : 'PNG, JPEG, or WebP up to 5 MB',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: _selectedAvatarMedia != null
                            ? accentViolet
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Expanded(
                          child: OutlinedButton.icon(
                            key: const Key('edit_profile_change_photo_button'),
                            onPressed: isBusy ? null : _handleChangeAvatarTap,
                            icon: const Icon(
                              Icons.photo_library_outlined,
                              size: 17,
                            ),
                            label: const Text(
                              'Change Photo',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        if (hasAvatarPreview) ...<Widget>[
                          const SizedBox(width: 10),
                          OutlinedButton.icon(
                            key: const Key('edit_profile_remove_photo_button'),
                            onPressed: isBusy ? null : _handleRemoveAvatar,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFFF8693),
                              side: BorderSide(
                                color: const Color(0xFFFF6B7A)
                                    .withValues(alpha: 0.45),
                              ),
                            ),
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 17,
                            ),
                            label: const Text('Remove'),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Identity Form Card
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: cardColor,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      'IDENTITY DETAILS',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: accentViolet,
                        letterSpacing: 1.1,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _FieldLabelRow(
                      label: 'Display Name',
                      counter:
                          '${_displayNameController.text.trim().length}/$_maxDisplayNameLength',
                    ),
                    const SizedBox(height: 6),
                    TextFormField(
                      key: const Key('edit_profile_display_name_input'),
                      controller: _displayNameController,
                      enabled: !isBusy,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        hintText: 'Your display name',
                        prefixIcon: Icon(Icons.person_outline_rounded),
                      ),
                      validator: (value) {
                        final trimmed = value?.trim() ?? '';
                        if (trimmed.isEmpty) {
                          return 'Display name is required.';
                        }
                        if (trimmed.length < _minDisplayNameLength) {
                          return 'Display name must be at least 2 characters.';
                        }
                        if (trimmed.length > _maxDisplayNameLength) {
                          return 'Display name must be 80 characters or fewer.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    _FieldLabelRow(
                      label: 'Handle',
                      counter:
                          '${_normalizeHandle(_handleController.text).length}/$_maxHandleLength',
                    ),
                    const SizedBox(height: 6),
                    TextFormField(
                      key: const Key('edit_profile_handle_input'),
                      controller: _handleController,
                      enabled: !isBusy,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        hintText: 'your.handle',
                        prefixText: '@',
                        prefixIcon: Icon(Icons.alternate_email_rounded),
                      ),
                      validator: (value) {
                        final normalized = _normalizeHandle(value ?? '');
                        if (normalized.isEmpty) {
                          return 'Handle is required.';
                        }
                        if (!_handlePattern.hasMatch(normalized)) {
                          return 'Use 3-30 lowercase letters, numbers, ".", "_", or "-".';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    _FieldLabelRow(
                      label: 'Bio',
                      counter:
                          '${_bioController.text.trim().length}/$_maxBioLength',
                    ),
                    const SizedBox(height: 6),
                    TextFormField(
                      key: const Key('edit_profile_bio_input'),
                      controller: _bioController,
                      enabled: !isBusy,
                      minLines: 3,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        hintText:
                            'Share a short note about your taste in sound',
                        alignLabelWithHint: true,
                      ),
                      validator: (value) {
                        final trimmed = value?.trim() ?? '';
                        if (trimmed.length > _maxBioLength) {
                          return 'Bio must be 200 characters or fewer.';
                        }
                        return null;
                      },
                    ),
                    if (profile.email.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF14141E)
                              : theme.colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: <Widget>[
                            Icon(
                              Icons.mail_outline_rounded,
                              size: 18,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    'Account Email (Read-only)',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  Text(
                                    profile.email,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyMedium,
                                  ),
                                ],
                              ),
                            ),
                            if (profile.isEmailVerified)
                              Icon(
                                Icons.verified_rounded,
                                size: 18,
                                color: accentViolet,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Favorite Genres Card (SRS FR-AUTH-05 profile preferences)
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: cardColor,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            'FAVORITE GENRES',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: accentViolet,
                              letterSpacing: 1.1,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          '${_selectedGenres.length}/$_maxFavoriteGenres selected',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Tune recommendations and listening identity tags.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: allGenres
                          .map((genre) {
                            final selected = _selectedGenres.any(
                              (g) => g.toLowerCase() == genre.toLowerCase(),
                            );
                            return FilterChip(
                              label: Text(genre),
                              selected: selected,
                              onSelected: isBusy
                                  ? null
                                  : (_) => _toggleGenre(genre),
                              selectedColor: const Color(0xFF3C0091),
                              checkmarkColor: const Color(0xFFE9DDFF),
                            );
                          })
                          .toList(growable: false),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),

              // Save CTA
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const Key('edit_profile_save_button'),
                  onPressed: (_hydratedFromProfile && !isBusy)
                      ? _handleSave
                      : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFA078FF),
                    foregroundColor: const Color(0xFF13121C),
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: isBusy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Color(0xFF13121C),
                          ),
                        )
                      : const Icon(Icons.check_rounded, size: 19),
                  label: Text(
                    provider.isUploadingAvatar
                        ? 'Uploading Photo to GridFS...'
                        : (provider.isUpdating
                              ? 'Saving Profile...'
                              : 'Save Changes'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAvatarPreview({required String initials}) {
    if (_selectedAvatarMedia != null) {
      return ClipOval(
        child: Image.memory(
          _selectedAvatarMedia!.bytes,
          width: 96,
          height: 96,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _InitialsAvatar(initials: initials),
        ),
      );
    }

    final cleanUrl = _avatarCleared ? '' : (_pendingAvatarUrl?.trim() ?? '');
    if (cleanUrl.isNotEmpty) {
      final resolvedUrl = cleanUrl.startsWith('/')
          ? '${ApiConstants.baseUrl}$cleanUrl'
          : cleanUrl;
      return ClipOval(
        child: AppNetworkImage(
          imageUrl: resolvedUrl,
          width: 96,
          height: 96,
          borderRadius: AppDimensions.radiusFull,
        ),
      );
    }

    return _InitialsAvatar(initials: initials);
  }

  Widget _buildGuestGate(BuildContext context, {required bool isExpired}) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: const Color(0xFF1B1B24),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFF2E2C3E)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(
                Icons.lock_outline_rounded,
                size: 36,
                color: Color(0xFFD0BCFF),
              ),
              const SizedBox(height: 14),
              Text(
                isExpired ? 'Your session expired' : 'Sign in to edit profile',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Authentication is required to update your profile details and '
                'upload avatar images.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton(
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

  Widget _buildBanner(
    BuildContext context, {
    required IconData icon,
    required String message,
    bool isError = false,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final bgColor = isError ? const Color(0xFF2B1C27) : const Color(0xFF242136);
    final borderColor = isError
        ? const Color(0xFFFF6B7A).withValues(alpha: 0.45)
        : const Color(0xFFA078FF).withValues(alpha: 0.45);
    final iconColor = isError
        ? const Color(0xFFFF8693)
        : const Color(0xFFD0BCFF);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 19, color: iconColor),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message, style: Theme.of(context).textTheme.bodySmall),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(onPressed: onAction, child: Text(actionLabel)),
        ],
      ),
    );
  }
}

class _FieldLabelRow extends StatelessWidget {
  const _FieldLabelRow({required this.label, required this.counter});

  final String label;
  final String counter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Text(
          counter,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _InitialsAvatar extends StatelessWidget {
  const _InitialsAvatar({required this.initials});

  final String initials;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 96,
      height: 96,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFF4F28B8), Color(0xFF26174A)],
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        initials,
        style: Theme.of(context).textTheme.headlineMedium?.copyWith(
          color: const Color(0xFFE9DDFF),
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
