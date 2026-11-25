import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/app_text_field.dart';

/// Screen for editing display name, avatar, and bio.
class EditProfileScreen extends StatelessWidget {
  const EditProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Edit Profile')),
      body: const Padding(
        padding: EdgeInsets.all(AppDimensions.md),
        child: AppTextField(labelText: 'Display Name'),
      ),
    );
  }
}
