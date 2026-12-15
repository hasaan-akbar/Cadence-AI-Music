/// Represents a server-delivered sponsored audio campaign slot when a real
/// advertising provider is configured (`AD_PROVIDER` set, SRS Screen 44).
class SponsoredCampaignRecord {
  const SponsoredCampaignRecord({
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

  Map<String, Object?> toApiJson() => <String, Object?>{
    'campaignId': campaignId,
    'sponsorName': sponsorName,
    'headline': headline,
    'description': description,
    'audioUrl': audioUrl,
    'durationSeconds': durationSeconds,
    'skipAfterSeconds': skipAfterSeconds,
    'disclosureLabel': disclosureLabel,
    'offerTitle': offerTitle,
    'offerCode': offerCode,
    'offerUrl': offerUrl,
  };
}

/// Owner-scoped saved sponsor offer reference persisted on `users.savedSponsoredOffers`.
class SavedSponsoredOfferRecord {
  const SavedSponsoredOfferRecord({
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

  factory SavedSponsoredOfferRecord.fromDocument(Map<String, dynamic> doc) {
    final rawDate = doc['savedAt'];
    final savedAt = rawDate is DateTime
        ? rawDate.toUtc()
        : (rawDate is String
              ? DateTime.tryParse(rawDate)?.toUtc() ?? DateTime.now().toUtc()
              : DateTime.now().toUtc());
    return SavedSponsoredOfferRecord(
      campaignId: (doc['campaignId'] as String?) ?? '',
      sponsorName: (doc['sponsorName'] as String?) ?? '',
      offerTitle: (doc['offerTitle'] as String?) ?? '',
      offerCode: doc['offerCode'] as String?,
      offerUrl: doc['offerUrl'] as String?,
      savedAt: savedAt,
    );
  }

  Map<String, Object?> toDocument() => <String, Object?>{
    'campaignId': campaignId,
    'sponsorName': sponsorName,
    'offerTitle': offerTitle,
    'offerCode': offerCode,
    'offerUrl': offerUrl,
    'savedAt': savedAt.toUtc(),
  };

  Map<String, Object?> toApiJson() => <String, Object?>{
    'campaignId': campaignId,
    'sponsorName': sponsorName,
    'offerTitle': offerTitle,
    'offerCode': offerCode,
    'offerUrl': offerUrl,
    'savedAt': savedAt.toUtc().toIso8601String(),
  };
}

/// User-level sponsored audio disclosure consent and saved offers snapshot.
class UserSponsoredStateRecord {
  const UserSponsoredStateRecord({
    this.consentAccepted = false,
    this.consentUpdatedAt,
    this.savedOffers = const <SavedSponsoredOfferRecord>[],
  });

  final bool consentAccepted;
  final DateTime? consentUpdatedAt;
  final List<SavedSponsoredOfferRecord> savedOffers;
}
