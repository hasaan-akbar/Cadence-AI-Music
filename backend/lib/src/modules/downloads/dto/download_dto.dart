import '../../../shared/exceptions/api_exception.dart';
import '../models/download_record_model.dart';

/// Validated query parameters for `GET /api/v1/downloads`.
class DownloadsQueryDto {
  const DownloadsQueryDto({
    this.category,
    this.status,
    this.searchQuery,
    this.sort = 'recent',
    this.includeAvailable = true,
  });

  final String? category;
  final String? status;
  final String? searchQuery;
  final String sort;
  final bool includeAvailable;

  static const Set<String> allowedSorts = <String>{'recent', 'size', 'title'};

  factory DownloadsQueryDto.fromQueryParameters(Map<String, String> params) {
    final rawCategory = params['category']?.trim().toLowerCase();
    String? category;
    if (rawCategory != null && rawCategory.isNotEmpty && rawCategory != 'all') {
      if (!DownloadCategoryValues.all.contains(rawCategory)) {
        throw BadRequestException(
          'Invalid category "$rawCategory". Allowed: all, '
          '${DownloadCategoryValues.all.join(', ')}.',
        );
      }
      category = rawCategory;
    }

    final rawStatus = params['status']?.trim().toLowerCase();
    String? status;
    if (rawStatus != null && rawStatus.isNotEmpty && rawStatus != 'all') {
      if (!DownloadStatusValues.all.contains(rawStatus)) {
        throw BadRequestException(
          'Invalid status "$rawStatus". Allowed: '
          '${DownloadStatusValues.all.join(', ')}.',
        );
      }
      status = rawStatus;
    }

    final rawSort = params['sort']?.trim().toLowerCase() ?? 'recent';
    if (!allowedSorts.contains(rawSort)) {
      throw BadRequestException(
        'Invalid sort "$rawSort". Allowed: ${allowedSorts.join(', ')}.',
      );
    }

    final rawQuery = params['q']?.trim();
    final includeAvailable =
        params['includeAvailable']?.trim().toLowerCase() != 'false';

    return DownloadsQueryDto(
      category: category,
      status: status,
      searchQuery: (rawQuery != null && rawQuery.isNotEmpty) ? rawQuery : null,
      sort: rawSort,
      includeAvailable: includeAvailable,
    );
  }
}

/// Validated request payload for `POST /api/v1/downloads`.
class RegisterDownloadDto {
  const RegisterDownloadDto({
    required this.trackId,
    this.quality = DownloadQualityValues.high,
    this.category = DownloadCategoryValues.track,
  });

  final String trackId;
  final String quality;
  final String category;

  factory RegisterDownloadDto.fromJson(Map<String, dynamic> json) {
    final rawTrackId = json['trackId'];
    if (rawTrackId is! String || rawTrackId.trim().isEmpty) {
      throw const BadRequestException('Field "trackId" is required.');
    }
    final trackId = rawTrackId.trim();
    if (trackId.length > 128) {
      throw const BadRequestException('Field "trackId" is too long.');
    }

    final rawQuality =
        (json['quality'] as String?)?.trim().toLowerCase() ??
        DownloadQualityValues.high;
    if (!DownloadQualityValues.all.contains(rawQuality)) {
      throw BadRequestException(
        'Invalid quality "$rawQuality". Allowed: '
        '${DownloadQualityValues.all.join(', ')}.',
      );
    }

    final rawCategory =
        (json['category'] as String?)?.trim().toLowerCase() ??
        DownloadCategoryValues.track;
    if (!DownloadCategoryValues.all.contains(rawCategory)) {
      throw BadRequestException(
        'Invalid category "$rawCategory". Allowed: '
        '${DownloadCategoryValues.all.join(', ')}.',
      );
    }

    return RegisterDownloadDto(
      trackId: trackId,
      quality: rawQuality,
      category: rawCategory,
    );
  }
}

/// Validated request payload for `PATCH /api/v1/downloads/<trackId>`.
class UpdateDownloadStatusDto {
  const UpdateDownloadStatusDto({this.status, this.sizeBytes, this.quality});

  final String? status;
  final int? sizeBytes;
  final String? quality;

  factory UpdateDownloadStatusDto.fromJson(Map<String, dynamic> json) {
    String? status;
    if (json.containsKey('status')) {
      final rawStatus = json['status'];
      if (rawStatus is! String ||
          !DownloadStatusValues.all.contains(rawStatus.trim().toLowerCase())) {
        throw BadRequestException(
          'Invalid status. Allowed: ${DownloadStatusValues.all.join(', ')}.',
        );
      }
      status = rawStatus.trim().toLowerCase();
    }

    int? sizeBytes;
    if (json.containsKey('sizeBytes')) {
      final rawSize = json['sizeBytes'];
      if (rawSize is! num || rawSize < 0) {
        throw const BadRequestException(
          'Field "sizeBytes" must be a non-negative integer.',
        );
      }
      sizeBytes = rawSize.toInt();
    }

    String? quality;
    if (json.containsKey('quality')) {
      final rawQuality = json['quality'];
      if (rawQuality is! String ||
          !DownloadQualityValues.all.contains(
            rawQuality.trim().toLowerCase(),
          )) {
        throw BadRequestException(
          'Invalid quality. Allowed: ${DownloadQualityValues.all.join(', ')}.',
        );
      }
      quality = rawQuality.trim().toLowerCase();
    }

    if (status == null && sizeBytes == null && quality == null) {
      throw const BadRequestException(
        'At least one of "status", "sizeBytes", or "quality" must be provided.',
      );
    }

    return UpdateDownloadStatusDto(
      status: status,
      sizeBytes: sizeBytes,
      quality: quality,
    );
  }
}
