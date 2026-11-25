import 'package:flutter/material.dart';

import '../../../shared/widgets/section_header.dart';

/// Displays a group of AI radio stations under a category heading.
class RadioCategorySection extends StatelessWidget {
  const RadioCategorySection({super.key, required this.categoryTitle});

  final String categoryTitle;

  @override
  Widget build(BuildContext context) {
    return SectionHeader(title: categoryTitle);
  }
}
