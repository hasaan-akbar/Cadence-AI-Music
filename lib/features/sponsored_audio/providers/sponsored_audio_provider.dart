import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/network/network_exceptions.dart';
import '../models/sponsored_audio_model.dart';
import '../repositories/sponsored_audio_repository.dart';

/// `ChangeNotifier` state provider for Sponsored Audio eligibility, ad
/// disclosure consent, saved offers, and skip-timer countdown (SRS Screen 44,
/// §2.2, OD-08).
class SponsoredAudioProvider extends ChangeNotifier {
  SponsoredAudioProvider({
    SponsoredAudioRepository? repository,
    this.readAccessToken,
  }) : _repository = repository ?? SponsoredAudioRepository();

  final SponsoredAudioRepository _repository;
  final Future<String?> Function()? readAccessToken;

  SponsoredAudioStatusModel _status = const SponsoredAudioStatusModel();
  bool _isLoading = false;
  bool _isMutating = false;
  bool _hasLoadedOnce = false;
  bool _isAuthenticated = false;
  String? _errorMessage;
  int _remainingSkipSeconds = 0;
  Timer? _skipTimer;
  bool _isDisposed = false;
  int _requestToken = 0;

  SponsoredAudioStatusModel get status => _status;
  bool get isLoading => _isLoading;
  bool get isMutating => _isMutating;
  bool get hasLoadedOnce => _hasLoadedOnce;
  bool get isAuthenticated => _isAuthenticated;
  String? get errorMessage => _errorMessage;
  int get remainingSkipSeconds => _remainingSkipSeconds;
  bool get canSkipNow => _remainingSkipSeconds <= 0;

  bool isOfferSaved(String campaignId) =>
      _status.savedOffers.any((o) => o.campaignId == campaignId);

  Future<String?> _getToken() async {
    final reader = readAccessToken;
    if (reader == null) return null;
    try {
      return await reader();
    } catch (_) {
      return null;
    }
  }

  /// Fetches live backend sponsored-audio eligibility, subscription ad-free
  /// status, and any real active provider slot.
  Future<void> loadStatus({bool silent = false}) async {
    final tokenId = ++_requestToken;
    final accessToken = await _getToken();
    if (tokenId != _requestToken || _isDisposed) return;

    final hasToken = accessToken != null && accessToken.trim().isNotEmpty;
    if (!silent) {
      _isLoading = true;
    }
    _errorMessage = null;
    _safeNotify();

    try {
      final result = await _repository.getStatus(
        accessToken: hasToken ? accessToken : null,
      );
      if (tokenId != _requestToken || _isDisposed) return;
      _status = result;
      _isAuthenticated = hasToken;
      _hasLoadedOnce = true;
      _configureSkipTimer(result.activeSlot);
    } on UnauthorizedNetworkException {
      if (tokenId != _requestToken || _isDisposed) return;
      _isAuthenticated = false;
      try {
        _status = await _repository.getStatus();
      } catch (_) {}
      _errorMessage = 'Your session expired. Sign in again to manage ad-disclosure consent.';
      _hasLoadedOnce = true;
      _stopSkipTimer();
    } on NetworkException catch (e) {
      if (tokenId != _requestToken || _isDisposed) return;
      _errorMessage = e.message;
      _hasLoadedOnce = true;
    } catch (_) {
      if (tokenId != _requestToken || _isDisposed) return;
      _errorMessage = 'Unable to load sponsored audio status right now.';
      _hasLoadedOnce = true;
    } finally {
      if (tokenId == _requestToken && !_isDisposed) {
        _isLoading = false;
        _safeNotify();
      }
    }
  }

  /// Persists explicit ad-disclosure consent in MongoDB
  /// (`PATCH /api/v1/sponsored-audio/consent`).
  Future<bool> setConsent(bool accepted) async {
    final accessToken = await _getToken();
    if (_isDisposed || accessToken == null || accessToken.trim().isEmpty) {
      _errorMessage = 'Sign in to save your ad-disclosure consent preference.';
      _safeNotify();
      return false;
    }

    _isMutating = true;
    _errorMessage = null;
    _safeNotify();

    try {
      final updated = await _repository.updateConsent(
        accessToken: accessToken,
        consentAccepted: accepted,
      );
      if (_isDisposed) return false;
      _status = updated;
      _configureSkipTimer(updated.activeSlot);
      _safeNotify();
      return true;
    } on NetworkException catch (e) {
      if (_isDisposed) return false;
      _errorMessage = e.message;
      _safeNotify();
      return false;
    } catch (_) {
      if (_isDisposed) return false;
      _errorMessage = 'Unable to save consent preference.';
      _safeNotify();
      return false;
    } finally {
      if (!_isDisposed) {
        _isMutating = false;
        _safeNotify();
      }
    }
  }

  /// Saves an offer from an active backend-verified campaign to the user's profile.
  Future<bool> saveOffer(String campaignId) async {
    final accessToken = await _getToken();
    if (_isDisposed || accessToken == null || accessToken.trim().isEmpty) {
      _errorMessage = 'Sign in to save sponsor offers to your profile.';
      _safeNotify();
      return false;
    }

    _isMutating = true;
    _errorMessage = null;
    _safeNotify();

    try {
      final offers = await _repository.saveOffer(
        accessToken: accessToken,
        campaignId: campaignId,
      );
      if (_isDisposed) return false;
      _status = SponsoredAudioStatusModel(
        adProviderConfigured: _status.adProviderConfigured,
        adProvider: _status.adProvider,
        adFreeEntitled: _status.adFreeEntitled,
        currentTier: _status.currentTier,
        consentRequired: _status.consentRequired,
        consentAccepted: _status.consentAccepted,
        consentUpdatedAt: _status.consentUpdatedAt,
        shouldShowSponsoredBreak: _status.shouldShowSponsoredBreak,
        reasonCode: _status.reasonCode,
        statusMessage: _status.statusMessage,
        disclosureText: _status.disclosureText,
        activeSlot: _status.activeSlot,
        savedOffers: offers,
      );
      _safeNotify();
      return true;
    } on NetworkException catch (e) {
      if (_isDisposed) return false;
      _errorMessage = e.message;
      _safeNotify();
      return false;
    } catch (_) {
      if (_isDisposed) return false;
      _errorMessage = 'Unable to save sponsor offer.';
      _safeNotify();
      return false;
    } finally {
      if (!_isDisposed) {
        _isMutating = false;
        _safeNotify();
      }
    }
  }

  /// Removes a saved sponsor offer from the user's profile in MongoDB.
  Future<bool> removeOffer(String campaignId) async {
    final accessToken = await _getToken();
    if (_isDisposed || accessToken == null || accessToken.trim().isEmpty) {
      return false;
    }

    _isMutating = true;
    _errorMessage = null;
    _safeNotify();

    try {
      final offers = await _repository.removeOffer(
        accessToken: accessToken,
        campaignId: campaignId,
      );
      if (_isDisposed) return false;
      _status = SponsoredAudioStatusModel(
        adProviderConfigured: _status.adProviderConfigured,
        adProvider: _status.adProvider,
        adFreeEntitled: _status.adFreeEntitled,
        currentTier: _status.currentTier,
        consentRequired: _status.consentRequired,
        consentAccepted: _status.consentAccepted,
        consentUpdatedAt: _status.consentUpdatedAt,
        shouldShowSponsoredBreak: _status.shouldShowSponsoredBreak,
        reasonCode: _status.reasonCode,
        statusMessage: _status.statusMessage,
        disclosureText: _status.disclosureText,
        activeSlot: _status.activeSlot,
        savedOffers: offers,
      );
      _safeNotify();
      return true;
    } on NetworkException catch (e) {
      if (_isDisposed) return false;
      _errorMessage = e.message;
      _safeNotify();
      return false;
    } finally {
      if (!_isDisposed) {
        _isMutating = false;
        _safeNotify();
      }
    }
  }

  void _configureSkipTimer(SponsoredCampaignModel? slot) {
    _stopSkipTimer();
    if (slot == null || slot.skipAfterSeconds <= 0) {
      _remainingSkipSeconds = 0;
      return;
    }
    _remainingSkipSeconds = slot.skipAfterSeconds;
    _skipTimer = Timer.periodic(const Duration(seconds: 1), (Timer timer) {
      if (_isDisposed) {
        timer.cancel();
        return;
      }
      if (_remainingSkipSeconds <= 1) {
        _remainingSkipSeconds = 0;
        timer.cancel();
      } else {
        _remainingSkipSeconds--;
      }
      _safeNotify();
    });
  }

  void _stopSkipTimer() {
    _skipTimer?.cancel();
    _skipTimer = null;
  }

  void clearForSignOut() {
    _requestToken++;
    _stopSkipTimer();
    _remainingSkipSeconds = 0;
    _status = const SponsoredAudioStatusModel();
    _isAuthenticated = false;
    _hasLoadedOnce = false;
    _errorMessage = null;
    _safeNotify();
  }

  void _safeNotify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _stopSkipTimer();
    super.dispose();
  }
}
