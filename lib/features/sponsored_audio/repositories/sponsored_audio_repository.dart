import '../models/sponsored_audio_model.dart';
import '../services/sponsored_audio_service.dart';

/// Repository coordinating backend sponsored-audio eligibility, ad-disclosure
/// consent persistence, and saved offers.
class SponsoredAudioRepository {
  SponsoredAudioRepository({SponsoredAudioService? service})
    : _service = service ?? SponsoredAudioService();

  final SponsoredAudioService _service;

  Future<SponsoredAudioStatusModel> getStatus({String? accessToken}) async {
    final data = await _service.fetchStatus(accessToken: accessToken);
    return SponsoredAudioStatusModel.fromMap(data);
  }

  Future<SponsoredAudioStatusModel> updateConsent({
    required String accessToken,
    required bool consentAccepted,
  }) async {
    final data = await _service.updateConsent(
      accessToken: accessToken,
      consentAccepted: consentAccepted,
    );
    return SponsoredAudioStatusModel.fromMap(data);
  }

  Future<List<SavedSponsoredOfferModel>> saveOffer({
    required String accessToken,
    required String campaignId,
  }) async {
    final data = await _service.saveOffer(
      accessToken: accessToken,
      campaignId: campaignId,
    );
    return _parseOffers(data['savedOffers']);
  }

  Future<List<SavedSponsoredOfferModel>> removeOffer({
    required String accessToken,
    required String campaignId,
  }) async {
    final data = await _service.removeOffer(
      accessToken: accessToken,
      campaignId: campaignId,
    );
    return _parseOffers(data['savedOffers']);
  }

  static List<SavedSponsoredOfferModel> _parseOffers(Object? raw) {
    if (raw is! List) return const <SavedSponsoredOfferModel>[];
    return raw
        .whereType<Map>()
        .map(
          (item) =>
              SavedSponsoredOfferModel.fromMap(Map<String, dynamic>.from(item)),
        )
        .toList(growable: false);
  }
}
