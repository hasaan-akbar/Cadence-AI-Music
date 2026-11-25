/// Represents a user's active subscription record.
class SubscriptionModel {
  const SubscriptionModel({
    required this.userId,
    required this.planId,
    required this.isActive,
    this.renewsAt,
  });

  final String userId;
  final String planId;
  final bool isActive;
  final DateTime? renewsAt;

  factory SubscriptionModel.fromMap(Map<String, dynamic> map) {
    return SubscriptionModel(
      userId: map['userId'] as String? ?? '',
      planId: map['planId'] as String? ?? '',
      isActive: map['isActive'] as bool? ?? false,
      renewsAt: DateTime.tryParse(map['renewsAt'] as String? ?? ''),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'userId': userId,
      'planId': planId,
      'isActive': isActive,
      'renewsAt': renewsAt?.toIso8601String(),
    };
  }
}
