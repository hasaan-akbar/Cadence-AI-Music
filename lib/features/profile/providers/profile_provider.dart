import 'package:flutter/foundation.dart';

import '../../../core/network/network_exceptions.dart';
import '../models/profile_model.dart';
import '../repositories/profile_repository.dart';

/// Manages authenticated user profile state for `ProfileScreen` and
/// `EditProfileScreen` using `ChangeNotifier`.
class ProfileProvider extends ChangeNotifier {
  ProfileProvider({ProfileRepository? repository, this.readAccessToken})
    : _repository = repository ?? ProfileRepository();

  final ProfileRepository _repository;
  final Future<String?> Function()? readAccessToken;

  ProfileModel? _profile;
  bool _isLoading = false;
  bool _isUpdating = false;
  bool _isUploadingAvatar = false;
  bool _hasLoadedOnce = false;
  bool _isUnauthenticated = false;
  bool _isSessionExpired = false;
  String? _errorMessage;
  String? _statusMessage;
  bool _isDisposed = false;
  int _requestToken = 0;

  ProfileModel? get profile => _profile;
  bool get isLoading => _isLoading;
  bool get isUpdating => _isUpdating;
  bool get isUploadingAvatar => _isUploadingAvatar;
  bool get isBusy => _isLoading || _isUpdating || _isUploadingAvatar;
  bool get hasLoadedOnce => _hasLoadedOnce;
  bool get isUnauthenticated => _isUnauthenticated;
  bool get isSessionExpired => _isSessionExpired;
  String? get errorMessage => _errorMessage;
  String? get statusMessage => _statusMessage;

  Future<String?> _getToken() async {
    final reader = readAccessToken;
    if (reader == null) return null;
    try {
      return await reader();
    } catch (_) {
      return null;
    }
  }

  /// Loads the authenticated user's profile and real statistics from MongoDB
  /// via `GET /api/v1/users/me`.
  Future<void> loadProfile({bool silent = false}) async {
    final tokenId = ++_requestToken;
    final accessToken = await _getToken();
    if (tokenId != _requestToken || _isDisposed) return;

    if (accessToken == null || accessToken.trim().isEmpty) {
      _profile = null;
      _isLoading = false;
      _hasLoadedOnce = true;
      _isUnauthenticated = true;
      _isSessionExpired = false;
      _errorMessage = null;
      _safeNotify();
      return;
    }

    if (!silent) {
      _isLoading = true;
    }
    _isUnauthenticated = false;
    _isSessionExpired = false;
    _errorMessage = null;
    _safeNotify();

    try {
      final fetched = await _repository.getCurrentProfile(
        accessToken: accessToken,
      );
      if (tokenId != _requestToken || _isDisposed) return;
      _profile = fetched;
      _hasLoadedOnce = true;
      _errorMessage = null;
    } on NetworkException catch (e) {
      if (tokenId != _requestToken || _isDisposed) return;
      if (e is UnauthorizedNetworkException || e.statusCode == 401) {
        _profile = null;
        _isUnauthenticated = true;
        _isSessionExpired = true;
        _errorMessage = 'Your session has expired. Please sign in again to view your profile.';
      } else {
        _errorMessage = e.message;
      }
      _hasLoadedOnce = true;
    } catch (e) {
      if (tokenId != _requestToken || _isDisposed) return;
      _errorMessage = _friendlyError(e);
      _hasLoadedOnce = true;
    } finally {
      if (tokenId == _requestToken && !_isDisposed) {
        _isLoading = false;
        _safeNotify();
      }
    }
  }

  /// Uploads a local avatar image to MongoDB GridFS (`POST /api/v1/media/upload`)
  /// and returns its [UploadedAvatarMedia] reference, or `null` on failure.
  Future<UploadedAvatarMedia?> uploadAvatar({
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
  }) async {
    final accessToken = await _getToken();
    if (_isDisposed) return null;

    if (accessToken == null || accessToken.trim().isEmpty) {
      _isUnauthenticated = true;
      _errorMessage = 'Sign in to upload a profile image.';
      _safeNotify();
      return null;
    }

    _isUploadingAvatar = true;
    _errorMessage = null;
    _safeNotify();

    try {
      final uploaded = await _repository.uploadAvatar(
        accessToken: accessToken,
        fileName: fileName,
        mimeType: mimeType,
        bytes: bytes,
      );
      return uploaded;
    } on NetworkException catch (e) {
      if (_isDisposed) return null;
      if (e is UnauthorizedNetworkException || e.statusCode == 401) {
        _profile = null;
        _isUnauthenticated = true;
        _isSessionExpired = true;
        _errorMessage = 'Your session has expired. Please sign in again.';
      } else {
        _errorMessage = e.message;
      }
      _safeNotify();
      return null;
    } catch (e) {
      if (_isDisposed) return null;
      _errorMessage = _friendlyError(e);
      _safeNotify();
      return null;
    } finally {
      if (!_isDisposed) {
        _isUploadingAvatar = false;
        _safeNotify();
      }
    }
  }

  /// Updates permitted profile attributes via `PATCH /api/v1/users/me`.
  Future<bool> updateProfile({
    String? displayName,
    String? bio,
    bool includeBio = false,
    String? avatarUrl,
    bool includeAvatarUrl = false,
    String? avatarMediaId,
    bool includeAvatarMediaId = false,
    String? handle,
    List<String>? favoriteGenres,
  }) async {
    final accessToken = await _getToken();
    if (_isDisposed) return false;

    if (accessToken == null || accessToken.trim().isEmpty) {
      _isUnauthenticated = true;
      _errorMessage = 'Sign in to update your profile.';
      _safeNotify();
      return false;
    }

    _isUpdating = true;
    _errorMessage = null;
    _statusMessage = null;
    _safeNotify();

    try {
      final updated = await _repository.updateCurrentProfile(
        accessToken: accessToken,
        displayName: displayName,
        bio: bio,
        includeBio: includeBio,
        avatarUrl: avatarUrl,
        includeAvatarUrl: includeAvatarUrl,
        avatarMediaId: avatarMediaId,
        includeAvatarMediaId: includeAvatarMediaId,
        handle: handle,
        favoriteGenres: favoriteGenres,
      );
      if (_isDisposed) return false;
      _profile = updated;
      _hasLoadedOnce = true;
      _statusMessage = 'Profile updated successfully.';
      _safeNotify();
      return true;
    } on NetworkException catch (e) {
      if (_isDisposed) return false;
      if (e is UnauthorizedNetworkException || e.statusCode == 401) {
        _profile = null;
        _isUnauthenticated = true;
        _isSessionExpired = true;
        _errorMessage = 'Your session has expired. Please sign in again.';
      } else {
        _errorMessage = e.message;
      }
      _safeNotify();
      return false;
    } catch (e) {
      if (_isDisposed) return false;
      _errorMessage = _friendlyError(e);
      _safeNotify();
      return false;
    } finally {
      if (!_isDisposed) {
        _isUpdating = false;
        _safeNotify();
      }
    }
  }

  /// Immediately clears cached profile data when the user signs out or
  /// switches accounts so no previous user's identity ever flashes.
  void clearForSignOut() {
    _requestToken++;
    _profile = null;
    _isLoading = false;
    _isUpdating = false;
    _isUploadingAvatar = false;
    _hasLoadedOnce = false;
    _isUnauthenticated = true;
    _isSessionExpired = false;
    _errorMessage = null;
    _statusMessage = null;
    _safeNotify();
  }

  void clearError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    _safeNotify();
  }

  void clearStatusMessage() {
    if (_statusMessage == null) return;
    _statusMessage = null;
    _safeNotify();
  }

  static String _friendlyError(Object error) {
    if (error is NetworkException) {
      return error.message;
    }
    return 'Unable to update your profile right now. Please try again.';
  }

  void _safeNotify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
