import 'package:flutter/material.dart';

/// Toggle button for enabling or disabling lyric translations.
class LyricsTranslationButton extends StatelessWidget {
  const LyricsTranslationButton({
    super.key,
    this.isEnabled = false,
    this.onPressed,
  });

  final bool isEnabled;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      icon: Icon(
        Icons.translate,
        color: isEnabled ? Theme.of(context).colorScheme.primary : null,
      ),
    );
  }
}
