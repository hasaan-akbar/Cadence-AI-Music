import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/app_network_image.dart';

/// Header displaying user avatar, display name, and bio.
class ProfileHeader extends StatelessWidget {
  const ProfileHeader({
    super.key,
    required this.displayName,
    this.bio,
    this.avatarUrl,
  });

  final String displayName;
  final String? bio;
  final String? avatarUrl;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppDimensions.md),
      child: Column(
        children: [
          AppNetworkImage(
            imageUrl: avatarUrl,
            width: 88,
            height: 88,
            borderRadius: AppDimensions.radiusFull,
          ),
          const SizedBox(height: AppDimensions.sm),
          Text(displayName, style: Theme.of(context).textTheme.headlineMedium),
          if (bio != null) Text(bio!),
        ],
      ),
    );
  }
}
