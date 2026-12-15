import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/network/network_exceptions.dart';
import '../models/listening_insights_model.dart';
import '../repositories/insights_repository.dart';

/// Manages state for the strictly authenticated Cadence AI Listening Insights
/// screen (SRS Screen 22, FR-AN-01).
class InsightsProvider extends ChangeNotifier {
  InsightsProvider({InsightsRepository? repository, this.readAccessToken})
    : _repository = repository ?? InsightsRepository();

  final InsightsRepository _repository;
  final Future<String?> Function()? readAccessToken;

  ListeningInsightsModel? _insights;
  InsightsPeriod _selectedPeriod = InsightsPeriod.week;
  int _selectedHour = 14;
  bool _isLoading = false;
  bool _isExporting = false;
  bool _hasLoadedOnce = false;
  bool _isUnauthenticated = false;
  bool _isSessionExpired = false;
  String? _errorMessage;
  String? _statusMessage;
  String? _lastExportJson;
  bool _isDisposed = false;
  int _requestToken = 0;

  ListeningInsightsModel? get insights => _insights;
  InsightsPeriod get selectedPeriod => _selectedPeriod;
  int get selectedHour => _selectedHour;
  bool get isLoading => _isLoading;
  bool get isExporting => _isExporting;
  bool get hasLoadedOnce => _hasLoadedOnce;
  bool get isUnauthenticated => _isUnauthenticated;
  bool get isSessionExpired => _isSessionExpired;
  String? get errorMessage => _errorMessage;
  String? get statusMessage => _statusMessage;
  String? get lastExportJson => _lastExportJson;

  HourlyActivityPoint? get selectedHourBucket {
    final buckets = _insights?.hourlyActivity;
    if (buckets == null || buckets.isEmpty) return null;
    final idx = _selectedHour.clamp(0, buckets.length - 1);
    return buckets[idx];
  }

  Future<String?> _getToken() async {
    final reader = readAccessToken;
    if (reader == null) return null;
    try {
      return await reader();
    } catch (_) {
      return null;
    }
  }

  /// Loads aggregated insights strictly for the currently authenticated user.
  Future<void> loadInsights({InsightsPeriod? period}) async {
    final targetPeriod = period ?? _selectedPeriod;
    _selectedPeriod = targetPeriod;
    final tokenId = ++_requestToken;

    final accessToken = await _getToken();
    if (tokenId != _requestToken || _isDisposed) return;

    if (accessToken == null || accessToken.trim().isEmpty) {
      _insights = null;
      _isLoading = false;
      _hasLoadedOnce = true;
      _isUnauthenticated = true;
      _isSessionExpired = false;
      _errorMessage = null;
      _safeNotify();
      return;
    }

    _isLoading = true;
    _isUnauthenticated = false;
    _isSessionExpired = false;
    _errorMessage = null;
    _safeNotify();

    try {
      final result = await _repository.getInsights(
        accessToken: accessToken,
        period: targetPeriod,
      );
      if (tokenId != _requestToken || _isDisposed) return;
      _insights = result;
      _hasLoadedOnce = true;
      if (result?.peakHour != null) {
        _selectedHour = result!.peakHour!.clamp(0, 23);
      }
    } on UnauthorizedNetworkException catch (e) {
      if (tokenId != _requestToken || _isDisposed) return;
      _insights = null;
      _isSessionExpired = true;
      _errorMessage = e.message;
    } on NetworkException catch (e) {
      if (tokenId != _requestToken || _isDisposed) return;
      _errorMessage = e.message;
    } catch (e) {
      if (tokenId != _requestToken || _isDisposed) return;
      _errorMessage = 'Could not load listening insights: $e';
    } finally {
      if (tokenId == _requestToken && !_isDisposed) {
        _isLoading = false;
        _safeNotify();
      }
    }
  }

  Future<void> setPeriod(InsightsPeriod period) async {
    if (_selectedPeriod == period && _hasLoadedOnce && _errorMessage == null) {
      return;
    }
    await loadInsights(period: period);
  }

  void setSelectedHour(int hour) {
    final clamped = hour.clamp(0, 23);
    if (_selectedHour == clamped) return;
    _selectedHour = clamped;
    _safeNotify();
  }

  /// Calls `GET /api/v1/insights/export` and returns formatted JSON for the
  /// authenticated user's own listening summary.
  Future<String?> exportInsightsJson() async {
    final accessToken = await _getToken();
    if (accessToken == null || accessToken.trim().isEmpty) {
      _isUnauthenticated = true;
      _errorMessage = 'Sign in to export your listening insights.';
      _safeNotify();
      return null;
    }

    _isExporting = true;
    _errorMessage = null;
    _statusMessage = null;
    _safeNotify();

    try {
      final payload = await _repository.exportInsights(
        accessToken: accessToken,
        period: _selectedPeriod,
      );
      final encoded = const JsonEncoder.withIndent('  ').convert(payload);
      _lastExportJson = encoded;
      _statusMessage =
          'Exported ${_selectedPeriod.label.toLowerCase()} listening profile JSON.';
      _safeNotify();
      return encoded;
    } on UnauthorizedNetworkException catch (e) {
      _isSessionExpired = true;
      _errorMessage = e.message;
      _safeNotify();
      return null;
    } on NetworkException catch (e) {
      _errorMessage = e.message;
      _safeNotify();
      return null;
    } catch (e) {
      _errorMessage = 'Could not export listening insights: $e';
      _safeNotify();
      return null;
    } finally {
      if (!_isDisposed) {
        _isExporting = false;
        _safeNotify();
      }
    }
  }

  void clearMessages() {
    if (_errorMessage == null && _statusMessage == null) return;
    _errorMessage = null;
    _statusMessage = null;
    _safeNotify();
  }

  void clearForSignOut() {
    _requestToken++;
    _insights = null;
    _isLoading = false;
    _isExporting = false;
    _hasLoadedOnce = false;
    _isUnauthenticated = true;
    _isSessionExpired = false;
    _errorMessage = null;
    _statusMessage = null;
    _lastExportJson = null;
    _safeNotify();
  }

  void _safeNotify() {
    if (!_isDisposed) notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
