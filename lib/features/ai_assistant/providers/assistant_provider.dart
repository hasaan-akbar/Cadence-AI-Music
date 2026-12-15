import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../../core/network/network_exceptions.dart';
import '../models/assistant_response_model.dart';
import '../models/chat_message_model.dart';
import '../repositories/assistant_repository.dart';

/// Manages authenticated AI Assistant conversation history, typing/loading
/// states, suggestion cards, error recovery, and BR-011 idempotent retries
/// (SRS FR-AI-01..04, FR-SEC-01, BR-011).
class AssistantProvider extends ChangeNotifier {
  AssistantProvider({AssistantRepository? repository, this.readAccessToken})
    : _repository = repository ?? AssistantRepository();

  final AssistantRepository _repository;
  final Future<String?> Function()? readAccessToken;

  static const int maxPromptLength = 1000;

  static const List<String> defaultSuggestedPrompts = <String>[
    'Create a transitional playlist for late-night focus',
    'Recommend tracks similar to what I am playing',
    'Build an upbeat workout mix',
    'Preview a punchier drum stem balance',
  ];

  final List<ChatMessageModel> _messages = <ChatMessageModel>[];
  List<String> _suggestedPrompts = List<String>.from(defaultSuggestedPrompts);
  AssistantProviderStatus _providerStatus = const AssistantProviderStatus();

  bool _isLoadingHistory = false;
  bool _hasLoadedHistory = false;
  bool _isTyping = false;
  bool _isClearing = false;
  bool _isUnauthenticated = false;
  bool _isSessionExpired = false;
  String? _errorMessage;
  int _historyRequestToken = 0;
  final Random _random = Random();

  List<ChatMessageModel> get messages => List.unmodifiable(_messages);
  List<String> get suggestedPrompts => List.unmodifiable(_suggestedPrompts);
  AssistantProviderStatus get providerStatus => _providerStatus;
  bool get isLoadingHistory => _isLoadingHistory;
  bool get hasLoadedHistory => _hasLoadedHistory;
  bool get isTyping => _isTyping;
  bool get isClearing => _isClearing;
  bool get isUnauthenticated => _isUnauthenticated;
  bool get isSessionExpired => _isSessionExpired;
  String? get errorMessage => _errorMessage;
  bool get hasMessages => _messages.isNotEmpty;

  /// Loads the authenticated user's persisted conversation history from the
  /// Dart backend (`GET /api/v1/assistant/messages`).
  Future<void> loadHistory({bool refresh = false}) async {
    final token = ++_historyRequestToken;
    _errorMessage = null;
    _isSessionExpired = false;
    _isUnauthenticated = false;

    final accessToken = await _readTokenSafely();
    if (token != _historyRequestToken) return;

    if (accessToken == null || accessToken.isEmpty) {
      _messages.clear();
      _isUnauthenticated = true;
      _hasLoadedHistory = true;
      _isLoadingHistory = false;
      notifyListeners();
      return;
    }

    if (!refresh || !_hasLoadedHistory) {
      _isLoadingHistory = true;
      notifyListeners();
    }

    try {
      final payload = await _repository.fetchHistory(accessToken: accessToken);
      if (token != _historyRequestToken) return;

      _messages
        ..clear()
        ..addAll(payload.messages);
      if (payload.suggestedPrompts.isNotEmpty) {
        _suggestedPrompts = payload.suggestedPrompts;
      }
      _providerStatus = payload.providerStatus;
      _hasLoadedHistory = true;
      _isUnauthenticated = false;
      _isSessionExpired = false;
      _errorMessage = null;
    } on UnauthorizedNetworkException catch (e) {
      if (token != _historyRequestToken) return;
      _isSessionExpired = true;
      _errorMessage = e.message;
    } on NetworkException catch (e) {
      if (token != _historyRequestToken) return;
      _errorMessage = e.message;
    } catch (_) {
      if (token != _historyRequestToken) return;
      _errorMessage =
          'Unable to load your conversation history right now. Please retry.';
    } finally {
      if (token == _historyRequestToken) {
        _isLoadingHistory = false;
        notifyListeners();
      }
    }
  }

  /// Sends a natural-language prompt to the backend AI assistant, persisting
  /// the turn in MongoDB and preserving [idempotencyKey] across retries.
  Future<bool> sendPrompt(
    String text, {
    Map<String, dynamic>? playbackContext,
    String? retryIdempotencyKey,
    String? replacingErrorMessageId,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || _isTyping) return false;
    if (trimmed.length > maxPromptLength) {
      _errorMessage = 'Please keep messages under $maxPromptLength characters.';
      notifyListeners();
      return false;
    }

    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _isUnauthenticated = true;
      _errorMessage = 'Sign in to chat with Cadence AI Assistant.';
      notifyListeners();
      return false;
    }

    final idempotencyKey = retryIdempotencyKey ?? _generateIdempotencyKey();

    // When retrying a failed turn, replace only the inline error bubble without
    // duplicating the user's bubble.
    String? optimisticUserId;
    if (replacingErrorMessageId != null) {
      _messages.removeWhere((m) => m.id == replacingErrorMessageId);
    } else {
      optimisticUserId = 'local_${DateTime.now().microsecondsSinceEpoch}';
      _messages.add(
        ChatMessageModel(
          id: optimisticUserId,
          content: trimmed,
          isUser: true,
          timestamp: DateTime.now(),
          idempotencyKey: idempotencyKey,
        ),
      );
    }

    _isTyping = true;
    _isUnauthenticated = false;
    _isSessionExpired = false;
    _errorMessage = null;
    notifyListeners();

    try {
      final response = await _repository.askAssistant(
        trimmed,
        accessToken: accessToken,
        idempotencyKey: idempotencyKey,
        playbackContext: playbackContext,
      );

      if (optimisticUserId != null && response.userMessage != null) {
        final idx = _messages.indexWhere((m) => m.id == optimisticUserId);
        if (idx != -1) {
          _messages[idx] = response.userMessage!;
        }
      }

      final assistantMsg =
          response.assistantMessage ??
          ChatMessageModel(
            id: 'ai_${DateTime.now().microsecondsSinceEpoch}',
            content: response.replyText,
            isUser: false,
            timestamp: DateTime.now(),
            intent: response.intent,
            badgeLabel: response.badgeLabel,
            proposal: response.proposal,
            stemPreview: response.stemPreview,
            recommendedTrackIds: response.recommendedTrackIds,
            suggestedPrompts: response.suggestedPrompts,
            provider: response.provider,
            modelVersion: response.modelVersion,
          );

      _messages.add(assistantMsg);
      if (response.suggestedPrompts.isNotEmpty) {
        _suggestedPrompts = response.suggestedPrompts;
      }
      if (response.provider != null && response.provider!.isNotEmpty) {
        _providerStatus = AssistantProviderStatus(
          provider: response.provider!,
          modelVersion: response.modelVersion ?? _providerStatus.modelVersion,
          externalConfigured: response.provider != 'catalog_assistant',
        );
      }
      _hasLoadedHistory = true;
      return true;
    } on UnauthorizedNetworkException catch (e) {
      _isSessionExpired = true;
      _errorMessage = e.message;
      _messages.add(
        ChatMessageModel(
          id: 'err_${DateTime.now().microsecondsSinceEpoch}',
          content: 'Your session expired. Please sign in again to continue this conversation.',
          isUser: false,
          timestamp: DateTime.now(),
          isError: true,
          retryPrompt: trimmed,
          idempotencyKey: idempotencyKey,
        ),
      );
      return false;
    } on NetworkException catch (e) {
      _errorMessage = e.message;
      _messages.add(
        ChatMessageModel(
          id: 'err_${DateTime.now().microsecondsSinceEpoch}',
          content: e.message,
          isUser: false,
          timestamp: DateTime.now(),
          isError: true,
          retryPrompt: trimmed,
          idempotencyKey: idempotencyKey,
        ),
      );
      return false;
    } catch (_) {
      const fallback =
          'Could not reach Cadence AI right now. Check your connection and try again.';
      _errorMessage = fallback;
      _messages.add(
        ChatMessageModel(
          id: 'err_${DateTime.now().microsecondsSinceEpoch}',
          content: fallback,
          isUser: false,
          timestamp: DateTime.now(),
          isError: true,
          retryPrompt: trimmed,
          idempotencyKey: idempotencyKey,
        ),
      );
      return false;
    } finally {
      _isTyping = false;
      notifyListeners();
    }
  }

  /// Retries a failed message turn reusing its original BR-011 idempotency key.
  Future<bool> retryFailedMessage(
    ChatMessageModel errorMessage, {
    Map<String, dynamic>? playbackContext,
  }) {
    final prompt = errorMessage.retryPrompt;
    if (prompt == null || prompt.trim().isEmpty) return Future.value(false);
    return sendPrompt(
      prompt,
      playbackContext: playbackContext,
      retryIdempotencyKey: errorMessage.idempotencyKey,
      replacingErrorMessageId: errorMessage.id,
    );
  }

  /// Marks an assistant playlist proposal card as saved after `POST /api/v1/playlists`
  /// actually succeeds (SRS FR-AI-03).
  void markProposalSaved(String messageId) {
    final idx = _messages.indexWhere((m) => m.id == messageId);
    if (idx == -1) return;
    _messages[idx] = _messages[idx].copyWith(isSavedProposal: true);
    notifyListeners();
  }

  /// Clears the authenticated user's persisted conversation history in MongoDB.
  Future<bool> clearHistory() async {
    if (_isClearing) return false;
    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _isUnauthenticated = true;
      notifyListeners();
      return false;
    }

    _isClearing = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _repository.clearHistory(accessToken: accessToken);
      _messages.clear();
      _suggestedPrompts = List<String>.from(defaultSuggestedPrompts);
      return true;
    } on UnauthorizedNetworkException catch (e) {
      _isSessionExpired = true;
      _errorMessage = e.message;
      return false;
    } on NetworkException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (_) {
      _errorMessage = 'Could not clear conversation history right now.';
      return false;
    } finally {
      _isClearing = false;
      notifyListeners();
    }
  }

  /// Resets private conversation state when the user signs out (SRS FR-SEC-01).
  void clearForSignOut() {
    _historyRequestToken++;
    _messages.clear();
    _suggestedPrompts = List<String>.from(defaultSuggestedPrompts);
    _isLoadingHistory = false;
    _hasLoadedHistory = false;
    _isTyping = false;
    _isClearing = false;
    _isUnauthenticated = true;
    _isSessionExpired = false;
    _errorMessage = null;
    notifyListeners();
  }

  void clearError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    notifyListeners();
  }

  Future<String?> _readTokenSafely() async {
    final reader = readAccessToken;
    if (reader == null) return null;
    try {
      return await reader();
    } catch (_) {
      return null;
    }
  }

  String _generateIdempotencyKey() {
    final micros = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    final rand = _random.nextInt(1 << 30).toRadixString(36);
    return 'idem_${micros}_$rand';
  }
}
