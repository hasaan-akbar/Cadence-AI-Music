import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../../core/network/network_exceptions.dart';
import '../models/assistant_conversation_model.dart';
import '../models/assistant_recommendation_model.dart';
import '../models/assistant_response_model.dart';
import '../models/chat_message_model.dart';
import '../models/mood_activity_model.dart';
import '../models/personalization_model.dart';
import '../repositories/assistant_repository.dart';
import '../services/ai_response_processor.dart';

/// Manages authenticated AI Assistant conversation threads, message history,
/// personalized recommendations, typing/loading states, suggestion cards,
/// error recovery, and BR-011 idempotent retries
/// (SRS FR-AI-01..04, FR-SEC-01, BR-011, Phase 7.1).
class AssistantProvider extends ChangeNotifier {
  AssistantProvider({
    AssistantRepository? repository,
    this.responseProcessor = const AiResponseProcessor(),
    this.readAccessToken,
  }) : _repository = repository ?? AssistantRepository();

  final AssistantRepository _repository;
  final AiResponseProcessor responseProcessor;
  final Future<String?> Function()? readAccessToken;

  static const int maxPromptLength = 1000;
  static const Duration _discoveryCacheTtl = Duration(seconds: 60);
  static const Duration _conversationsCacheTtl = Duration(seconds: 30);

  static const List<String> defaultSuggestedPrompts = <String>[
    'Create a transitional playlist for late-night focus',
    'Recommend tracks similar to what I am playing',
    'Build an upbeat workout mix',
    'Preview a punchier drum stem balance',
  ];

  final List<ChatMessageModel> _messages = <ChatMessageModel>[];
  final List<AssistantConversationModel> _conversations =
      <AssistantConversationModel>[];
  List<String> _suggestedPrompts = List<String>.from(defaultSuggestedPrompts);
  AssistantProviderStatus _providerStatus = const AssistantProviderStatus();
  AssistantRecommendationResult? _latestRecommendations;
  RecommendationFeedPayload? _recommendationFeed;
  MoodActivityDiscoveryResult? _moodActivityResult;
  UserMusicProfileModel? _userMusicProfile;
  PersonalMusicInsightsModel? _personalInsights;

  String? _activeConversationId;
  bool _isLoadingHistory = false;
  bool _isLoadingConversations = false;
  bool _isLoadingRecommendations = false;
  bool _isLoadingMoodActivity = false;
  bool _hasLoadedHistory = false;
  bool _isTyping = false;
  bool _isClearing = false;
  bool _isUnauthenticated = false;
  bool _isSessionExpired = false;
  String? _errorMessage;
  int _historyRequestToken = 0;
  final Random _random = Random();
  DateTime? _conversationsLoadedAt;
  final Map<String, ({DateTime cachedAt, RecommendationFeedPayload data})>
  _feedCache =
      <String, ({DateTime cachedAt, RecommendationFeedPayload data})>{};
  final Map<String, ({DateTime cachedAt, MoodActivityDiscoveryResult data})>
  _moodActivityCache =
      <String, ({DateTime cachedAt, MoodActivityDiscoveryResult data})>{};

  List<ChatMessageModel> get messages => List.unmodifiable(_messages);
  List<AssistantConversationModel> get conversations =>
      List.unmodifiable(_conversations);
  String? get activeConversationId => _activeConversationId;
  AssistantConversationModel? get activeConversation {
    final id = _activeConversationId;
    if (id == null) return null;
    for (final conv in _conversations) {
      if (conv.id == id) return conv;
    }
    return null;
  }

  AssistantRecommendationResult? get latestRecommendations =>
      _latestRecommendations;
  RecommendationFeedPayload? get recommendationFeed => _recommendationFeed;
  MoodActivityDiscoveryResult? get moodActivityResult => _moodActivityResult;
  UserMusicProfileModel? get userMusicProfile => _userMusicProfile;
  PersonalMusicInsightsModel? get personalInsights => _personalInsights;
  List<String> get suggestedPrompts => List.unmodifiable(_suggestedPrompts);
  AssistantProviderStatus get providerStatus => _providerStatus;
  bool get isLoadingHistory => _isLoadingHistory;
  bool get isLoadingConversations => _isLoadingConversations;
  bool get isLoadingRecommendations => _isLoadingRecommendations;
  bool get isLoadingMoodActivity => _isLoadingMoodActivity;
  bool get hasLoadedHistory => _hasLoadedHistory;
  bool get isTyping => _isTyping;
  bool get isClearing => _isClearing;
  bool get isUnauthenticated => _isUnauthenticated;
  bool get isSessionExpired => _isSessionExpired;
  String? get errorMessage => _errorMessage;
  bool get hasMessages => _messages.isNotEmpty;

  /// Loads the authenticated user's persisted conversation history from the
  /// Dart backend (`GET /api/v1/assistant/messages`).
  Future<void> loadHistory({
    bool refresh = false,
    String? conversationId,
  }) async {
    final token = ++_historyRequestToken;
    final targetConversationId = conversationId ?? _activeConversationId;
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
      final payload = await _repository.fetchHistory(
        accessToken: accessToken,
        conversationId: targetConversationId,
      );
      if (token != _historyRequestToken) return;

      _messages
        ..clear()
        ..addAll(payload.messages);
      if (payload.suggestedPrompts.isNotEmpty) {
        _suggestedPrompts = responseProcessor.sanitizeSuggestedPrompts(
          payload.suggestedPrompts,
        );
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

  /// Loads the authenticated user's saved conversation threads
  /// (`GET /api/v1/assistant/conversations`).
  Future<void> loadConversations({
    bool includeArchived = false,
    bool forceRefresh = false,
  }) async {
    if (_isLoadingConversations) return;
    if (!forceRefresh &&
        !includeArchived &&
        _conversations.isNotEmpty &&
        _conversationsLoadedAt != null &&
        DateTime.now().difference(_conversationsLoadedAt!) <
            _conversationsCacheTtl) {
      return;
    }

    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _conversations.clear();
      _conversationsLoadedAt = null;
      _isUnauthenticated = true;
      notifyListeners();
      return;
    }

    _isLoadingConversations = true;
    notifyListeners();

    try {
      final list = await _repository.listConversations(
        accessToken: accessToken,
        includeArchived: includeArchived,
      );
      _conversations
        ..clear()
        ..addAll(list);
      _conversationsLoadedAt = DateTime.now();
      _isUnauthenticated = false;
      _isSessionExpired = false;
    } on UnauthorizedNetworkException catch (e) {
      _isSessionExpired = true;
      _errorMessage = e.message;
    } on NetworkException catch (e) {
      _errorMessage = e.message;
    } catch (_) {
      _errorMessage = 'Unable to load conversations right now.';
    } finally {
      _isLoadingConversations = false;
      notifyListeners();
    }
  }

  /// Creates a new conversation thread and activates it for subsequent turns.
  Future<AssistantConversationModel?> createConversation({
    String? title,
  }) async {
    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _isUnauthenticated = true;
      notifyListeners();
      return null;
    }

    try {
      final created = await _repository.createConversation(
        accessToken: accessToken,
        title: title,
      );
      _conversations.insert(0, created);
      _activeConversationId = created.id;
      _messages.clear();
      _suggestedPrompts = List<String>.from(defaultSuggestedPrompts);
      _hasLoadedHistory = true;
      _errorMessage = null;
      notifyListeners();
      return created;
    } on UnauthorizedNetworkException catch (e) {
      _isSessionExpired = true;
      _errorMessage = e.message;
      notifyListeners();
      return null;
    } on NetworkException catch (e) {
      _errorMessage = e.message;
      notifyListeners();
      return null;
    } catch (_) {
      _errorMessage = 'Unable to start a new conversation right now.';
      notifyListeners();
      return null;
    }
  }

  /// Renames an existing owner-scoped conversation thread.
  Future<AssistantConversationModel?> renameConversation(
    String conversationId,
    String newTitle,
  ) async {
    final trimmed = newTitle.trim();
    if (trimmed.isEmpty) return null;
    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _isUnauthenticated = true;
      notifyListeners();
      return null;
    }

    try {
      final updated = await _repository.updateConversation(
        conversationId: conversationId,
        accessToken: accessToken,
        title: trimmed,
      );
      final idx = _conversations.indexWhere((c) => c.id == conversationId);
      if (idx != -1) {
        _conversations[idx] = updated;
      }
      _errorMessage = null;
      notifyListeners();
      return updated;
    } on UnauthorizedNetworkException catch (e) {
      _isSessionExpired = true;
      _errorMessage = e.message;
      notifyListeners();
      return null;
    } on NetworkException catch (e) {
      _errorMessage = e.message;
      notifyListeners();
      return null;
    } catch (_) {
      _errorMessage = 'Unable to rename conversation right now.';
      notifyListeners();
      return null;
    }
  }

  /// Switches the active conversation thread and loads its messages.
  Future<void> selectConversation(String? conversationId) async {
    _activeConversationId = conversationId;
    _hasLoadedHistory = false;
    notifyListeners();
    await loadHistory(refresh: true, conversationId: conversationId);
  }

  /// Deletes a conversation thread and resets local state if it was active.
  Future<bool> deleteConversation(String conversationId) async {
    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _isUnauthenticated = true;
      notifyListeners();
      return false;
    }

    try {
      await _repository.deleteConversation(
        conversationId: conversationId,
        accessToken: accessToken,
      );
      _conversations.removeWhere((c) => c.id == conversationId);
      if (_activeConversationId == conversationId) {
        _activeConversationId = null;
        _messages.clear();
        _suggestedPrompts = List<String>.from(defaultSuggestedPrompts);
      }
      notifyListeners();
      return true;
    } on UnauthorizedNetworkException catch (e) {
      _isSessionExpired = true;
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } on NetworkException catch (e) {
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } catch (_) {
      _errorMessage = 'Unable to delete conversation right now.';
      notifyListeners();
      return false;
    }
  }

  /// Fetches catalog-grounded, personalized recommendations
  /// (`POST /api/v1/assistant/recommendations`).
  Future<AssistantRecommendationResult?> loadRecommendations({
    String? seedPrompt,
    String? mood,
    List<String> genres = const <String>[],
    String? language,
    int? minBpm,
    int? maxBpm,
    int limit = 6,
    int page = 1,
    Map<String, dynamic>? playbackContext,
  }) async {
    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _isUnauthenticated = true;
      notifyListeners();
      return null;
    }

    _isLoadingRecommendations = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final result = await _repository.fetchRecommendations(
        accessToken: accessToken,
        seedPrompt: seedPrompt,
        mood: mood,
        genres: genres,
        language: language,
        minBpm: minBpm,
        maxBpm: maxBpm,
        limit: limit,
        page: page,
        playbackContext: playbackContext,
      );
      _latestRecommendations = result;
      return result;
    } on UnauthorizedNetworkException catch (e) {
      _isSessionExpired = true;
      _errorMessage = e.message;
      return null;
    } on NetworkException catch (e) {
      _errorMessage = e.message;
      return null;
    } catch (_) {
      _errorMessage = 'Unable to load personalized recommendations right now.';
      return null;
    } finally {
      _isLoadingRecommendations = false;
      notifyListeners();
    }
  }

  /// Loads paginated Phase 7.3 Discovery Category recommendation shelves
  /// (`GET /api/v1/assistant/recommendations/feed`).
  Future<RecommendationFeedPayload?> loadRecommendationFeed({
    String? category,
    int limit = 6,
    int page = 1,
    bool forceRefresh = false,
  }) async {
    final cacheKey = '${category ?? ''}|$limit|$page';
    if (!forceRefresh) {
      final cached = _feedCache[cacheKey];
      if (cached != null &&
          DateTime.now().difference(cached.cachedAt) < _discoveryCacheTtl) {
        _recommendationFeed = cached.data;
        notifyListeners();
        return cached.data;
      }
    }

    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _isUnauthenticated = true;
      notifyListeners();
      return null;
    }

    _isLoadingRecommendations = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final feed = await _repository.fetchRecommendationFeed(
        accessToken: accessToken,
        category: category,
        limit: limit,
        page: page,
      );
      _recommendationFeed = feed;
      _feedCache[cacheKey] = (cachedAt: DateTime.now(), data: feed);
      return feed;
    } on UnauthorizedNetworkException catch (e) {
      _isSessionExpired = true;
      _errorMessage = e.message;
      return null;
    } on NetworkException catch (e) {
      _errorMessage = e.message;
      return null;
    } catch (_) {
      _errorMessage = 'Unable to load discovery recommendations right now.';
      return null;
    } finally {
      _isLoadingRecommendations = false;
      notifyListeners();
    }
  }

  /// Loads paginated tracks similar to [trackId]
  /// (`GET /api/v1/assistant/recommendations/similar/<trackId>`).
  Future<AssistantRecommendationResult?> loadSimilarTracks(
    String trackId, {
    int limit = 6,
    int page = 1,
  }) async {
    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _isUnauthenticated = true;
      notifyListeners();
      return null;
    }

    _isLoadingRecommendations = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final result = await _repository.fetchSimilarTracks(
        trackId: trackId,
        accessToken: accessToken,
        limit: limit,
        page: page,
      );
      _latestRecommendations = result;
      return result;
    } on UnauthorizedNetworkException catch (e) {
      _isSessionExpired = true;
      _errorMessage = e.message;
      return null;
    } on NetworkException catch (e) {
      _errorMessage = e.message;
      return null;
    } catch (_) {
      _errorMessage = 'Unable to load similar tracks right now.';
      return null;
    } finally {
      _isLoadingRecommendations = false;
      notifyListeners();
    }
  }

  /// Loads personalized recommendations for a user-selected [mood] and/or
  /// [activity] (`GET /api/v1/assistant/recommendations/mood-activity`).
  Future<MoodActivityDiscoveryResult?> loadMoodActivityDiscovery({
    String? mood,
    String? activity,
    int limit = 10,
    int page = 1,
    bool forceRefresh = false,
  }) async {
    final cacheKey = '${mood ?? ''}|${activity ?? ''}|$limit|$page';
    if (!forceRefresh) {
      final cached = _moodActivityCache[cacheKey];
      if (cached != null &&
          DateTime.now().difference(cached.cachedAt) < _discoveryCacheTtl) {
        _moodActivityResult = cached.data;
        notifyListeners();
        return cached.data;
      }
    }

    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _isUnauthenticated = true;
      notifyListeners();
      return null;
    }

    _isLoadingMoodActivity = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final result = await _repository.fetchMoodActivityDiscovery(
        accessToken: accessToken,
        mood: mood,
        activity: activity,
        limit: limit,
        page: page,
      );
      _moodActivityResult = result;
      _moodActivityCache[cacheKey] = (cachedAt: DateTime.now(), data: result);
      return result;
    } on UnauthorizedNetworkException catch (e) {
      _isSessionExpired = true;
      _errorMessage = e.message;
      return null;
    } on NetworkException catch (e) {
      _errorMessage = e.message;
      return null;
    } catch (_) {
      _errorMessage =
          'Unable to load mood & activity recommendations right now.';
      return null;
    } finally {
      _isLoadingMoodActivity = false;
      notifyListeners();
    }
  }

  /// Asynchronously records one or more listening interaction events without
  /// blocking playback or throwing into UI callers (Phase 7.5).
  Future<int> recordListeningEvents(List<ListeningEventInput> events) async {
    if (events.isEmpty) return 0;
    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) return 0;
    try {
      final recorded = await _repository.recordPersonalizationEvents(
        accessToken: accessToken,
        events: events,
      );
      if (recorded > 0) {
        _feedCache.clear();
        _moodActivityCache.clear();
      }
      return recorded;
    } catch (_) {
      return 0;
    }
  }

  /// Loads the authenticated user's personalized music profile (Phase 7.5).
  Future<UserMusicProfileModel?> loadUserMusicProfile() async {
    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _isUnauthenticated = true;
      notifyListeners();
      return null;
    }
    try {
      final profile = await _repository.fetchUserMusicProfile(
        accessToken: accessToken,
      );
      _userMusicProfile = profile;
      notifyListeners();
      return profile;
    } on UnauthorizedNetworkException catch (e) {
      _isSessionExpired = true;
      _errorMessage = e.message;
      notifyListeners();
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Loads personal music insights computed from collected interactions.
  Future<PersonalMusicInsightsModel?> loadPersonalInsights({
    int windowDays = 30,
  }) async {
    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _isUnauthenticated = true;
      notifyListeners();
      return null;
    }
    try {
      final insights = await _repository.fetchPersonalInsights(
        accessToken: accessToken,
        windowDays: windowDays,
      );
      _personalInsights = insights;
      notifyListeners();
      return insights;
    } on UnauthorizedNetworkException catch (e) {
      _isSessionExpired = true;
      _errorMessage = e.message;
      notifyListeners();
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Clears all personalization history for the authenticated user.
  Future<bool> clearPersonalizationHistory() async {
    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) return false;
    try {
      await _repository.clearPersonalizationHistory(accessToken: accessToken);
      _userMusicProfile = null;
      _personalInsights = null;
      _feedCache.clear();
      _moodActivityCache.clear();
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Sends a natural-language prompt to the backend AI assistant, persisting
  /// the turn in MongoDB and preserving [idempotencyKey] across retries.
  Future<bool> sendPrompt(
    String text, {
    String? conversationId,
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

    final targetConversationId = conversationId ?? _activeConversationId;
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
          conversationId: targetConversationId,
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
        conversationId: targetConversationId,
        idempotencyKey: idempotencyKey,
        playbackContext: playbackContext,
      );

      if (optimisticUserId != null && response.userMessage != null) {
        final idx = _messages.indexWhere((m) => m.id == optimisticUserId);
        if (idx != -1) {
          _messages[idx] = response.userMessage!;
        }
      }

      final assistantMsg = responseProcessor.toAssistantMessage(
        response,
        fallbackConversationId: targetConversationId,
      );

      _messages.add(assistantMsg);
      final cleanedPrompts = responseProcessor.sanitizeSuggestedPrompts(
        response.suggestedPrompts,
      );
      if (cleanedPrompts.isNotEmpty) {
        _suggestedPrompts = cleanedPrompts;
      }
      _providerStatus = responseProcessor.resolveProviderStatus(
        response,
        current: _providerStatus,
      );
      _hasLoadedHistory = true;
      return true;
    } on UnauthorizedNetworkException catch (e) {
      _isSessionExpired = true;
      _errorMessage = e.message;
      _messages.add(
        ChatMessageModel(
          id: 'err_${DateTime.now().microsecondsSinceEpoch}',
          conversationId: targetConversationId,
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
          conversationId: targetConversationId,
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
          conversationId: targetConversationId,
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
      conversationId: errorMessage.conversationId,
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
  Future<bool> clearHistory({String? conversationId}) async {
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
      await _repository.clearHistory(
        accessToken: accessToken,
        conversationId: conversationId ?? _activeConversationId,
      );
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
    _conversations.clear();
    _activeConversationId = null;
    _latestRecommendations = null;
    _recommendationFeed = null;
    _moodActivityResult = null;
    _userMusicProfile = null;
    _personalInsights = null;
    _conversationsLoadedAt = null;
    _feedCache.clear();
    _moodActivityCache.clear();
    _suggestedPrompts = List<String>.from(defaultSuggestedPrompts);
    _isLoadingHistory = false;
    _isLoadingConversations = false;
    _isLoadingRecommendations = false;
    _isLoadingMoodActivity = false;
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
