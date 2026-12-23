import 'package:mongo_dart/mongo_dart.dart';

import '../../../database/database_collections.dart';
import '../../../database/mongo_connection.dart';
import '../models/subscription_models.dart';

/// Repository contract for trusted MongoDB subscription, entitlement, and
/// sanitized payment transaction storage (`subscriptions`,
/// `payment_transactions`, `users.entitlementRef`, and `ai_tasks`).
abstract interface class SubscriptionsRepository {
  Future<SubscriptionRecord?> findByUserId(String userId);

  Future<SubscriptionRecord> upsertSubscription(SubscriptionRecord record);

  Future<int> countMonthlyStemIsolations({
    required String userId,
    required DateTime monthStartUtc,
  });

  Future<PaymentTransactionRecord?> findTransactionById(String transactionId);

  Future<PaymentTransactionRecord?> findTransactionByIdempotencyKey({
    required String userId,
    required String idempotencyKey,
  });

  Future<PaymentTransactionRecord> createTransaction(
    PaymentTransactionRecord record,
  );

  Future<PaymentTransactionRecord> updateTransaction(
    PaymentTransactionRecord record,
  );

  Future<List<PaymentTransactionRecord>> listTransactionsForUser({
    required String userId,
    int limit = 20,
  });
}

/// MongoDB implementation operating on `subscriptions`,
/// `payment_transactions`, `users`, and `ai_tasks`.
class MongoSubscriptionsRepository implements SubscriptionsRepository {
  const MongoSubscriptionsRepository(this._connection);

  final MongoConnection _connection;

  @override
  Future<SubscriptionRecord?> findByUserId(String userId) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.subscriptions,
    );
    final doc = await collection.findOne(where.eq('userId', userId));
    if (doc == null) return null;
    return SubscriptionRecord.fromDocument(doc);
  }

  @override
  Future<SubscriptionRecord> upsertSubscription(
    SubscriptionRecord record,
  ) async {
    final subscriptions = await _connection.getCollection(
      DatabaseCollections.subscriptions,
    );
    final existing = await subscriptions.findOne(
      where.eq('userId', record.userId),
    );
    if (existing == null) {
      await subscriptions.insertOne(record.toDocument());
    } else {
      await subscriptions.updateOne(
        where.eq('userId', record.userId),
        modify
            .set('planId', record.planId)
            .set('status', record.status)
            .set('billingCycle', record.billingCycle)
            .set('provider', record.provider)
            .set('effectiveFrom', record.effectiveFrom.toUtc())
            .set('effectiveUntil', record.effectiveUntil?.toUtc())
            .set('trialUsed', record.trialUsed)
            .set('cancelAtPeriodEnd', record.cancelAtPeriodEnd)
            .set('updatedAt', record.updatedAt.toUtc()),
      );
    }

    // Mirror compact read-only reference summary onto `users.entitlementRef`
    // (SRS §10.1) so profile/admin queries stay aligned without trusting client writes.
    final users = await _connection.getCollection(DatabaseCollections.users);
    await users.updateOne(
      where.eq('userId', record.userId),
      modify
          .set('entitlementRef', <String, Object?>{
            'planId': record.effectivePlanId(),
            'status': record.effectiveStatus(),
            'effectiveUntil': record.effectiveUntil?.toUtc(),
            'updatedAt': record.updatedAt.toUtc(),
          })
          .set('updatedAt', record.updatedAt.toUtc()),
    );

    return record;
  }

  @override
  Future<int> countMonthlyStemIsolations({
    required String userId,
    required DateTime monthStartUtc,
  }) async {
    final tasks = await _connection.getCollection(DatabaseCollections.aiTasks);
    return tasks.count(
      where
          .eq('userId', userId)
          .eq('taskType', 'stem_isolation')
          .ne('status', 'failed')
          .ne('status', 'cancelled')
          .gte('createdAt', monthStartUtc.toUtc()),
    );
  }

  @override
  Future<PaymentTransactionRecord?> findTransactionById(
    String transactionId,
  ) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.paymentTransactions,
    );
    final doc = await collection.findOne(
      where.eq('transactionId', transactionId),
    );
    if (doc == null) return null;
    return PaymentTransactionRecord.fromDocument(doc);
  }

  @override
  Future<PaymentTransactionRecord?> findTransactionByIdempotencyKey({
    required String userId,
    required String idempotencyKey,
  }) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.paymentTransactions,
    );
    final doc = await collection.findOne(
      where.eq('userId', userId).eq('idempotencyKey', idempotencyKey),
    );
    if (doc == null) return null;
    return PaymentTransactionRecord.fromDocument(doc);
  }

  @override
  Future<PaymentTransactionRecord> createTransaction(
    PaymentTransactionRecord record,
  ) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.paymentTransactions,
    );
    await collection.insertOne(record.toDocument());
    return record;
  }

  @override
  Future<PaymentTransactionRecord> updateTransaction(
    PaymentTransactionRecord record,
  ) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.paymentTransactions,
    );
    await collection.updateOne(
      where.eq('transactionId', record.transactionId),
      modify
          .set('status', record.status)
          .set('providerReference', record.providerReference)
          .set('verifiedAt', record.verifiedAt?.toUtc())
          .set('updatedAt', record.updatedAt.toUtc()),
    );
    return record;
  }

  @override
  Future<List<PaymentTransactionRecord>> listTransactionsForUser({
    required String userId,
    int limit = 20,
  }) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.paymentTransactions,
    );
    final docs = await collection
        .find(
          where
              .eq('userId', userId)
              .sortBy('createdAt', descending: true)
              .limit(limit),
        )
        .toList();
    return docs
        .map(PaymentTransactionRecord.fromDocument)
        .toList(growable: false);
  }
}
