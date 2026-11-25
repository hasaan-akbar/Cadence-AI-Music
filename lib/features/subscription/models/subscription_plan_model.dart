/// Represents an available Cadence AI membership tier.
class SubscriptionPlanModel {
  const SubscriptionPlanModel({
    required this.id,
    required this.name,
    required this.priceLabel,
    this.features = const <String>[],
  });

  final String id;
  final String name;
  final String priceLabel;
  final List<String> features;

  factory SubscriptionPlanModel.fromMap(Map<String, dynamic> map) {
    return SubscriptionPlanModel(
      id: map['id'] as String? ?? '',
      name: map['name'] as String? ?? '',
      priceLabel: map['priceLabel'] as String? ?? '',
      features: List<String>.from(
        map['features'] as Iterable? ?? const <String>[],
      ),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'priceLabel': priceLabel,
      'features': features,
    };
  }
}
