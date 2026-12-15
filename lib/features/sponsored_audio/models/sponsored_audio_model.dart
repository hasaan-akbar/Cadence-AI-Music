/// Represents a real server-delivered sponsored audio slot returned when an
/// external ad provider (`AD_PROVIDER`) is configured (SRS Screen 44).
class SponsoredCampaignModel {
  const SponsoredCampaignModel({
    required this.campaignId,
    required this.sponsorName,
    required this.headline,
    required this.description,
    required this.audioUrl,
    required this.durationSeconds,
    required this.skipAfterSeconds,
    this.disclosureLabel = 'Sponsored Audio',
    this.offerTitle,
    this.offerCode,
    this.offerUrl,
  });

  final String campaignId;
  final String sponsorName;
  final String headline;
  final String description;
  final String audioUrl;
  final int durationSeconds;
  final int skipAfterSeconds;
  final String disclosureLabel;
  final String? offerTitle;
  final String? offerCode;
  final String? offerUrl;

  factory SponsoredCampaignModel.fromMap(Map<String, dynamic> map) {
    return SponsoredCampaignModel(
      campaignId: (map['campaignId'] as String?) ?? '',
      sponsorName: (map['sponsorName'] as String?) ?? '',
      headline: (map['headline'] as String?) ?? '',
      description: (map['description'] as String?) ?? '',
      audioUrl: (map['audioUrl'] as String?) ?? '',
      durationSeconds: (map['durationSeconds'] as num?)?.round() ?? 30,
      skipAfterSeconds: (map['skipAfterSeconds'] as num?)?.round() ?? 5,
      disclosureLabel: (map['disclosureLabel'] as String?) ?? 'Sponsored Audio',
      offerTitle: map['offerTitle'] as String?,
      offerCode: map['offerCode'] as String?,
      offerUrl: map['offerUrl'] as String?,
    );
  }
}

/// Owner-scoped saved offer reference persisted in MongoDB `users.savedSponsoredOffers`.
class SavedSponsoredOfferModel {
  const SavedSponsoredOfferModel({
    required this.campaignId,
    required this.sponsorName,
    required this.offerTitle,
    this.offerCode,
    this.offerUrl,
    required this.savedAt,
  });

  final String campaignId;
  final String sponsorName;
  final String offerTitle;
  final String? offerCode;
  final String? offerUrl;
  final DateTime savedAt;

  factory SavedSponsoredOfferModel.fromMap(Map<String, dynamic> map) {
    return SavedSponsoredOfferModel(
      campaignId: (map['campaignId'] as String?) ?? '',
      sponsorName: (map['sponsorName'] as String?) ?? '',
      offerTitle: (map['offerTitle'] as String?) ?? '',
      offerCode: map['offerCode'] as String?,
      offerUrl: map['offerUrl'] as String?,
      savedAt:
          DateTime.tryParse(map['savedAt'] as String? ?? '')?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }
}

/// Server-computed sponsored audio eligibility, subscription ad-free status,
/// ad-disclosure consent, and active campaign slot (if any).
class SponsoredAudioStatusModel {
  const SponsoredAudioStatusModel({
    this.adProviderConfigured = false,
    this.adProvider = 'unconfigured',
    this.adFreeEntitled = false,
    this.currentTier = 'guest',
    this.consentRequired = true,
    this.consentAccepted = false,
    this.consentUpdatedAt,
    this.shouldShowSponsoredBreak = false,
    this.reasonCode = 'ad_provider_not_configured',
    this.statusMessage = '',
    this.disclosureText = '',
    this.activeSlot,
    this.savedOffers = const <SavedSponsoredOfferModel>[],
  });

  final bool adProviderConfigured;
  final String adProvider;
  final bool adFreeEntitled;
  final String currentTier;
  final bool consentRequired;
  final bool consentAccepted;
  final DateTime? consentUpdatedAt;
  final bool shouldShowSponsoredBreak;
  final String reasonCode;
  final String statusMessage;
  final String disclosureText;
  final SponsoredCampaignModel? activeSlot;
  final List<SavedSponsoredOfferModel> savedOffers;

  factory SponsoredAudioStatusModel.fromMap(Map<String, dynamic> map) {
    final rawSlot = map['activeSlot'];
    final activeSlot = rawSlot is Map
        ? SponsoredCampaignModel.fromMap(Map<String, dynamic>.from(rawSlot))
        : null;
    final rawOffers = map['savedOffers'];
    final savedOffers = rawOffers is List
        ? rawOffers
              .whereType<Map>()
              .map(
                (o) => SavedSponsoredOfferModel.fromMap(
                  Map<String, dynamic>.from(o),
                ),
              )
              .toList(growable: false)
        : const <SavedSponsoredOfferModel>[];

    return SponsoredAudioStatusModel(
      adProviderConfigured: (map['adProviderConfigured'] as bool?) ?? false,
      adProvider: (map['adProvider'] as String?) ?? 'unconfigured',
      adFreeEntitled: (map['adFreeEntitled'] as bool?) ?? false,
      currentTier: (map['currentTier'] as String?) ?? 'guest',
      consentRequired: (map['consentRequired'] as bool?) ?? true,
      consentAccepted: (map['consentAccepted'] as bool?) ?? false,
      consentUpdatedAt: map['consentUpdatedAt'] is String
          ? DateTime.tryParse(map['consentUpdatedAt'] as String)?.toUtc()
          : null,
      shouldShowSponsoredBreak:
          (map['shouldShowSponsoredBreak'] as bool?) ?? false,
      reasonCode:
          (map['reasonCode'] as String?) ?? 'ad_provider_not_configured',
      statusMessage: (map['statusMessage'] as String?) ?? '',
      disclosureText: (map['disclosureText'] as String?) ?? '',
      activeSlot: activeSlot,
      savedOffers: savedOffers,
    );
  }
}
