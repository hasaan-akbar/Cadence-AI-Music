import 'package:mongo_dart/mongo_dart.dart';

import '../../../database/database_collections.dart';
import '../../../database/mongo_connection.dart';
import '../models/sponsored_audio_models.dart';

/// Repository contract for user sponsored-audio consent, saved offers, and
/// real provider-configured campaign resolution (zero simulated ad networks).
abstract interface class SponsoredAudioRepository {
  Future<UserSponsoredStateRecord> getUserSponsoredState(String userId);

  Future<UserSponsoredStateRecord> updateConsent({
    required String userId,
    required bool consentAccepted,
  });

  Future<SponsoredCampaignRecord?> findActiveCampaign();

  Future<SponsoredCampaignRecord?> findCampaignById(String campaignId);

  Future<List<SavedSponsoredOfferRecord>> saveOffer({
    required String userId,
    required SavedSponsoredOfferRecord offer,
  });

  Future<List<SavedSponsoredOfferRecord>> removeOffer({
    required String userId,
    required String campaignId,
  });
}

/// MongoDB implementation reusing `users` (`preferences.sponsoredAudioConsent`,
/// `preferences.sponsoredAudioConsentUpdatedAt`, `savedSponsoredOffers`) with
/// zero unnecessary collections.
class MongoSponsoredAudioRepository implements SponsoredAudioRepository {
  const MongoSponsoredAudioRepository(this._connection);

  final MongoConnection _connection;

  @override
  Future<UserSponsoredStateRecord> getUserSponsoredState(String userId) async {
    final users = await _connection.getCollection(DatabaseCollections.users);
    final doc = await users.findOne(where.eq('userId', userId));
    if (doc == null) return const UserSponsoredStateRecord();

    final prefs = doc['preferences'] is Map
        ? Map<String, dynamic>.from(doc['preferences'] as Map)
        : const <String, dynamic>{};
    final consentAccepted = (prefs['sponsoredAudioConsent'] as bool?) ?? false;
    final rawUpdated = prefs['sponsoredAudioConsentUpdatedAt'];
    final updatedAt = rawUpdated is DateTime
        ? rawUpdated.toUtc()
        : (rawUpdated is String
              ? DateTime.tryParse(rawUpdated)?.toUtc()
              : null);

    final rawOffers = doc['savedSponsoredOffers'];
    final savedOffers = rawOffers is List
        ? rawOffers
              .whereType<Map<dynamic, dynamic>>()
              .map(
                (item) => SavedSponsoredOfferRecord.fromDocument(
                  Map<String, dynamic>.from(item),
                ),
              )
              .toList(growable: false)
        : const <SavedSponsoredOfferRecord>[];

    return UserSponsoredStateRecord(
      consentAccepted: consentAccepted,
      consentUpdatedAt: updatedAt,
      savedOffers: savedOffers,
    );
  }

  @override
  Future<UserSponsoredStateRecord> updateConsent({
    required String userId,
    required bool consentAccepted,
  }) async {
    final users = await _connection.getCollection(DatabaseCollections.users);
    final now = DateTime.now().toUtc();
    await users.updateOne(
      where.eq('userId', userId),
      modify
          .set('preferences.sponsoredAudioConsent', consentAccepted)
          .set('preferences.sponsoredAudioConsentUpdatedAt', now)
          .set('updatedAt', now),
    );
    return getUserSponsoredState(userId);
  }

  /// No simulated ad campaigns are returned when no ad provider is integrated
  /// (SRS Screen 44, §2.2, OD-08).
  @override
  Future<SponsoredCampaignRecord?> findActiveCampaign() async => null;

  @override
  Future<SponsoredCampaignRecord?> findCampaignById(String campaignId) async =>
      null;

  @override
  Future<List<SavedSponsoredOfferRecord>> saveOffer({
    required String userId,
    required SavedSponsoredOfferRecord offer,
  }) async {
    final current = await getUserSponsoredState(userId);
    final updated = <SavedSponsoredOfferRecord>[
      offer,
      ...current.savedOffers.where((o) => o.campaignId != offer.campaignId),
    ];
    final users = await _connection.getCollection(DatabaseCollections.users);
    await users.updateOne(
      where.eq('userId', userId),
      modify
          .set(
            'savedSponsoredOffers',
            updated.map((o) => o.toDocument()).toList(growable: false),
          )
          .set('updatedAt', DateTime.now().toUtc()),
    );
    return updated;
  }

  @override
  Future<List<SavedSponsoredOfferRecord>> removeOffer({
    required String userId,
    required String campaignId,
  }) async {
    final current = await getUserSponsoredState(userId);
    final updated = current.savedOffers
        .where((o) => o.campaignId != campaignId)
        .toList(growable: false);
    final users = await _connection.getCollection(DatabaseCollections.users);
    await users.updateOne(
      where.eq('userId', userId),
      modify
          .set(
            'savedSponsoredOffers',
            updated.map((o) => o.toDocument()).toList(growable: false),
          )
          .set('updatedAt', DateTime.now().toUtc()),
    );
    return updated;
  }
}
