import 'package:flutter/material.dart';

import '../../../core/widgets/app_text_field.dart';

/// Search input bar for querying tracks, artists, and playlists.
class CadenceSearchBar extends StatelessWidget {
  const CadenceSearchBar({super.key, this.controller, this.onChanged});

  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return AppTextField(
      controller: controller,
      labelText: 'Search songs, artists, or moods',
      prefixIcon: const Icon(Icons.search),
      onChanged: onChanged,
    );
  }
}
