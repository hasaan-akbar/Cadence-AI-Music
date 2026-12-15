import '../../../shared/exceptions/api_exception.dart';

/// Request DTO for `PATCH /api/v1/sponsored-audio/consent` (SRS Screen 44:
/// explicit ad disclosure & consent required before sponsored breaks).
class UpdateSponsoredConsentDto {
  const UpdateSponsoredConsentDto({required this.consentAccepted});

  final bool consentAccepted;

  static const Set<String> _allowedKeys = <String>{'consentAccepted'};

  factory UpdateSponsoredConsentDto.fromJson(Map<String, Object?> json) {
    for (final key in json.keys) {
      if (!_allowedKeys.contains(key)) {
        throw BadRequestException(
          'Unsupported field "$key" on sponsored-audio consent update.',
        );
      }
    }
    final raw = json['consentAccepted'];
    if (raw is! bool) {
      throw const BadRequestException('consentAccepted must be a boolean.');
    }
    return UpdateSponsoredConsentDto(consentAccepted: raw);
  }
}
