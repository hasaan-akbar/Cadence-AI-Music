import 'package:flutter/material.dart';

import '../models/recommendation_model.dart';

/// Card presenting a recommended track and its match explanation.
class RecommendationCard extends StatelessWidget {
  const RecommendationCard({
    super.key,
    required this.recommendation,
    this.onTap,
  });

  final RecommendationModel recommendation;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        onTap: onTap,
        title: Text(recommendation.title),
        subtitle: Text(recommendation.reason),
      ),
    );
  }
}
