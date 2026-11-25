import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';
import '../models/subscription_plan_model.dart';

/// Card presenting a subscription tier and its benefits.
class SubscriptionPlanCard extends StatelessWidget {
  const SubscriptionPlanCard({super.key, required this.plan, this.onSelect});

  final SubscriptionPlanModel plan;
  final VoidCallback? onSelect;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppDimensions.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(plan.name, style: Theme.of(context).textTheme.titleLarge),
            Text(plan.priceLabel),
            const SizedBox(height: AppDimensions.sm),
            ElevatedButton(
              onPressed: onSelect,
              child: const Text('Select Plan'),
            ),
          ],
        ),
      ),
    );
  }
}
