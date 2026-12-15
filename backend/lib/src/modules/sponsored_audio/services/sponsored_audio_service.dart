import '../../../shared/exceptions/api_exception.dart';
import '../../subscriptions/services/subscriptions_service.dart';
import '../dto/sponsored_audio_dto.dart';
import '../models/sponsored_audio_models.dart';
import '../repositories/sponsored_audio_repository.dart';

/// Server-side eligibility, ad-disclosure consent, premium ad-free exemption,
/// and saved-offer service for Cadence AI Sponsored Audio Experience
/// (SRS Screen 44, §2.2, OD-08, FR-SUB-02, BR-016).
///
/// Guarantees:
/// - Active Pro / Studio members (verified via [SubscriptionsService]) are
///   always exempt from sponsored breaks (`adFreeEntitled: true`).
/// - When no real ad provider (`AD_PROVIDER`) is configured, NEVER synthesizes
///   fake ads or simulated monetization.
/// - Requires explicit user ad-disclosure consent before delivering any
///   provider-backed sponsored audio slot.
class SponsoredAudioService {
  const SponsoredAudioService({
    required this.repository,
    required this.subscriptionsService,
    this.adProviderName,
  });

  final SponsoredAudioRepository repository;
  final SubscriptionsService subscriptionsService;
  final String? adProviderName;

  bool get isAdProviderConfigured =>
      adProviderName != null && adProviderName!.trim().isNotEmpty;

  /// Evaluates sponsored-audio eligibility for [userId] (or guest when null).
  Future<Map<String, Object?>> getStatus({String? userId}) async {
    var adFreeEntitled = false;
    var currentTier = 'guest';
    var userState = const UserSponsoredStateRecord();

    if (userId != null && userId.isNotEmpty) {
      final sub = await subscriptionsService.getUserSubscription(userId);
      adFreeEntitled = sub['isPremium'] == true;
      currentTier = (sub['planId'] as String?) ?? 'free';
      userState = await repository.getUserSponsoredState(userId);
    }

    SponsoredCampaignRecord? activeSlot;
    String reasonCode;
    String statusMessage;

    if (adFreeEntitled) {
      reasonCode = 'ad_free_membership';
      statusMessage = 'Your active membership includes ad-free listening with zero sponsored breaks.';
    } else if (!isAdProviderConfigured) {
      reasonCode = 'ad_provider_not_configured';
      statusMessage = 'No advertising provider is configured on this server (AD_PROVIDER unset). Playback continues uninterrupted without simulated ads.';
    } else if (userId != null && !userState.consentAccepted) {
      reasonCode = 'consent_required';
      statusMessage = 'Ad disclosure consent is required before sponsored audio experiences can be presented.';
    } else {
      activeSlot = await repository.findActiveCampaign();
      if (activeSlot == null) {
        reasonCode = 'no_active_campaign';
        statusMessage = 'No sponsored audio campaign is currently scheduled for this session.';
      } else {
        reasonCode = 'sponsored_slot_available';
        statusMessage =
            'Sponsored audio provided via ${adProviderName!.trim()}.';
      }
    }

    return <String, Object?>{
      'adProviderConfigured': isAdProviderConfigured,
      'adProvider': isAdProviderConfigured
          ? adProviderName!.trim()
          : 'unconfigured',
      'adFreeEntitled': adFreeEntitled,
      'currentTier': currentTier,
      'consentRequired': !adFreeEntitled,
      'consentAccepted': userState.consentAccepted,
      'consentUpdatedAt': userState.consentUpdatedAt?.toUtc().toIso8601String(),
      'shouldShowSponsoredBreak': activeSlot != null,
      'reasonCode': reasonCode,
      'statusMessage': statusMessage,
      'disclosureText': 'When an approved advertising provider is enabled for Free-tier accounts, sponsored audio interludes are clearly labeled, skippable after the minimum timer, and never shown to active Cadence Pro or Studio members.',
      'activeSlot': activeSlot?.toApiJson(),
      'savedOffers': userState.savedOffers
          .map((o) => o.toApiJson())
          .toList(growable: false),
    };
  }

  /// Persists the authenticated user's ad-disclosure consent decision.
  Future<Map<String, Object?>> updateConsent({
    required String userId,
    required UpdateSponsoredConsentDto dto,
  }) async {
    await repository.updateConsent(
      userId: userId,
      consentAccepted: dto.consentAccepted,
    );
    return getStatus(userId: userId);
  }

  /// Saves an offer from an active server-verified campaign to the caller's
  /// profile in MongoDB (rejects fabricated/unknown campaign IDs with 404).
  Future<Map<String, Object?>> saveOffer({
    required String userId,
    required String campaignId,
  }) async {
    if (!isAdProviderConfigured) {
      throw const ServiceUnavailableException(
        'No advertising provider is configured on this server.',
        'ad_provider_not_configured',
      );
    }
    final normalized = campaignId.trim();
    if (normalized.isEmpty) {
      throw const BadRequestException('campaignId is required.');
    }
    final campaign = await repository.findCampaignById(normalized);
    if (campaign == null ||
        campaign.offerTitle == null ||
        campaign.offerTitle!.trim().isEmpty) {
      throw const NotFoundException('Sponsored campaign offer not found.');
    }

    final saved = await repository.saveOffer(
      userId: userId,
      offer: SavedSponsoredOfferRecord(
        campaignId: campaign.campaignId,
        sponsorName: campaign.sponsorName,
        offerTitle: campaign.offerTitle!,
        offerCode: campaign.offerCode,
        offerUrl: campaign.offerUrl,
        savedAt: DateTime.now().toUtc(),
      ),
    );
    return <String, Object?>{
      'saved': true,
      'savedOffers': saved.map((o) => o.toApiJson()).toList(growable: false),
    };
  }

  /// Removes a saved sponsor offer from the caller's profile in MongoDB.
  Future<Map<String, Object?>> removeOffer({
    required String userId,
    required String campaignId,
  }) async {
    final normalized = campaignId.trim();
    if (normalized.isEmpty) {
      throw const BadRequestException('campaignId is required.');
    }
    final updated = await repository.removeOffer(
      userId: userId,
      campaignId: normalized,
    );
    return <String, Object?>{
      'removed': true,
      'savedOffers': updated.map((o) => o.toApiJson()).toList(growable: false),
    };
  }
}
