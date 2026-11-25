import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';
import '../models/subscription_plan_model.dart';
import '../widgets/subscription_plan_card.dart';

/// Screen showcasing Cadence AI membership tiers.
class MembershipScreen extends StatelessWidget {
  const MembershipScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Membership Plans')),
      body: const Padding(
        padding: EdgeInsets.all(AppDimensions.md),
        child: SubscriptionPlanCard(
          plan: SubscriptionPlanModel(
            id: 'pro',
            name: 'Cadence Pro',
            priceLabel: 'Premium AI Studio & Lossless Audio',
          ),
        ),
      ),
    );
  }
}
