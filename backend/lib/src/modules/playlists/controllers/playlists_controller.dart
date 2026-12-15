import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../../../shared/responses/api_response.dart';
import '../../auth/services/auth_session_service.dart';
import '../dto/ai_playlist_proposal_dto.dart';
import '../dto/playlists_query_dto.dart';
import '../services/ai_playlist_proposal_service.dart';
import '../services/playlists_service.dart';

/// HTTP controller for Cadence AI Playlists Hub endpoints (`/api/v1/playlists`).
class PlaylistsController {
  const PlaylistsController({
    required this.service,
    required this.sessionService,
    this.proposalService,
  });

  final PlaylistsService service;
  final AuthSessionService sessionService;
  final AiPlaylistProposalService? proposalService;

  /// `GET /api/v1/playlists?filter=<all|owned|ai|curated>&sort=<recent|alphabetical|most_tracks>&q=<optional>&limit=<optional>`
  ///
  /// Supports guest browsing of public/curated playlists when unauthenticated,
  /// and includes personal owned playlists when a valid Bearer JWT is provided.
  /// Invalid/expired Bearer tokens return HTTP 401.
  Future<Response> getPlaylistsHub(Request request) async {
    final userId = await _resolveOptionalUserId(request);
    final query = PlaylistsHubQueryDto.fromQueryParameters(
      request.url.queryParameters,
    );
    final payload = await service.getPlaylistsHub(query: query, userId: userId);
    return ApiResponse.ok(payload);
  }

  /// `GET /api/v1/playlists/<playlistId>` (optional Bearer JWT).
  Future<Response> getPlaylistDetails(
    Request request,
    String playlistId,
  ) async {
    final userId = await _resolveOptionalUserId(request);
    final payload = await service.getPlaylistDetails(
      playlistId: playlistId,
      userId: userId,
    );
    return ApiResponse.ok(payload);
  }

  /// `POST /api/v1/playlists/ai-proposals` (strictly authenticated; SRS §11.2, FR-PL-04).
  Future<Response> generateAiProposal(Request request) async {
    final activeProposalService = proposalService;
    if (activeProposalService == null) {
      throw const ServiceUnavailableException(
        'AI playlist proposal service is not configured.',
      );
    }
    final userId = _requireUserId(request);
    final body = await _readJsonObject(request);
    final dto = AiPlaylistProposalDto.fromJson(body);
    final payload = await activeProposalService.generateProposal(
      userId: userId,
      dto: dto,
    );
    return ApiResponse.ok(payload);
  }

  /// `POST /api/v1/playlists` (strictly authenticated).
  Future<Response> createPlaylist(Request request) async {
    final userId = _requireUserId(request);
    final body = await _readJsonObject(request);
    final dto = CreatePlaylistDto.fromJson(body);
    final created = await service.createPlaylist(userId: userId, dto: dto);
    return ApiResponse.created(created);
  }

  /// `PATCH /api/v1/playlists/<playlistId>` (strictly authenticated & owner-only).
  Future<Response> updatePlaylist(Request request, String playlistId) async {
    final userId = _requireUserId(request);
    final body = await _readJsonObject(request);
    final dto = UpdatePlaylistDto.fromJson(body);
    final payload = await service.updatePlaylist(
      userId: userId,
      playlistId: playlistId,
      dto: dto,
    );
    return ApiResponse.ok(payload);
  }

  /// `POST /api/v1/playlists/<playlistId>/tracks` (strictly authenticated & owner-only).
  Future<Response> addTrackToPlaylist(
    Request request,
    String playlistId,
  ) async {
    final userId = _requireUserId(request);
    final body = await _readJsonObject(request);
    final dto = AddPlaylistTrackDto.fromJson(body);
    final payload = await service.addTrackToPlaylist(
      userId: userId,
      playlistId: playlistId,
      trackId: dto.trackId,
    );
    return ApiResponse.ok(payload);
  }

  /// `DELETE /api/v1/playlists/<playlistId>/tracks/<trackId>` (strictly authenticated & owner-only).
  Future<Response> removeTrackFromPlaylist(
    Request request,
    String playlistId,
    String trackId,
  ) async {
    final userId = _requireUserId(request);
    final payload = await service.removeTrackFromPlaylist(
      userId: userId,
      playlistId: playlistId,
      trackId: trackId,
    );
    return ApiResponse.ok(payload);
  }

  /// `DELETE /api/v1/playlists/<playlistId>` (strictly authenticated & owner-only).
  Future<Response> deletePlaylist(Request request, String playlistId) async {
    final userId = _requireUserId(request);
    final result = await service.deletePlaylist(
      userId: userId,
      playlistId: playlistId,
    );
    return ApiResponse.ok(result);
  }

  Future<String?> _resolveOptionalUserId(Request request) async {
    final header = request.headers['authorization'];
    if (header == null || header.trim().isEmpty) return null;
    if (!header.startsWith('Bearer ')) {
      throw const UnauthorizedException('Invalid Authorization header format.');
    }
    final token = header.substring('Bearer '.length).trim();
    if (token.isEmpty) {
      throw const UnauthorizedException('Bearer token is empty.');
    }
    final claims = await sessionService.verifyBearerToken(token);
    final userId = claims['sub'];
    if (userId is! String || userId.isEmpty) {
      throw const UnauthorizedException('Authenticated user ID is missing.');
    }
    return userId;
  }

  String _requireUserId(Request request) {
    final claims = request.context[authContextKey];
    if (claims is! Map<String, Object?>) {
      throw const UnauthorizedException('Authentication is required.');
    }
    final userId = claims['sub'];
    if (userId is! String || userId.isEmpty) {
      throw const UnauthorizedException('Authenticated user ID is missing.');
    }
    return userId;
  }

  Future<Map<String, dynamic>> _readJsonObject(Request request) async {
    final raw = await request.readAsString();
    if (raw.trim().isEmpty) {
      throw const BadRequestException('Request body is required.');
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      throw const BadRequestException('Request body must be valid JSON.');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const BadRequestException('Request body must be a JSON object.');
    }
    return decoded;
  }
}
