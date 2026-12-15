import 'package:flutter/material.dart';

/// Editing toolbar providing Undo, Redo, Add Line, live timestamp stamping, and
/// Save actions for the Cadence AI Lyrics Editor (SRS §6.3, FR-LYR-07..09).
class LyricsEditToolbar extends StatelessWidget {
  const LyricsEditToolbar({
    super.key,
    this.onStampTimestamp,
    this.onSave,
    this.onUndo,
    this.onRedo,
    this.onAddLine,
    this.canUndo = false,
    this.canRedo = false,
    this.canStamp = false,
    this.isSaving = false,
    this.hasUnsavedChanges = false,
  });

  final VoidCallback? onStampTimestamp;
  final VoidCallback? onSave;
  final VoidCallback? onUndo;
  final VoidCallback? onRedo;
  final VoidCallback? onAddLine;
  final bool canUndo;
  final bool canRedo;
  final bool canStamp;
  final bool isSaving;
  final bool hasUnsavedChanges;

  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: const BoxDecoration(
        color: _surfaceContainer,
        border: Border(bottom: BorderSide(color: Color(0xFF28283F), width: 1)),
      ),
      child: Row(
        children: [
          IconButton(
            key: const Key('lyrics_editor_undo_button'),
            tooltip: 'Undo',
            visualDensity: VisualDensity.compact,
            onPressed: canUndo && !isSaving ? onUndo : null,
            icon: Icon(
              Icons.undo_rounded,
              size: 20,
              color: canUndo
                  ? _textPrimary
                  : _textSecondary.withValues(alpha: 0.35),
            ),
          ),
          IconButton(
            key: const Key('lyrics_editor_redo_button'),
            tooltip: 'Redo',
            visualDensity: VisualDensity.compact,
            onPressed: canRedo && !isSaving ? onRedo : null,
            icon: Icon(
              Icons.redo_rounded,
              size: 20,
              color: canRedo
                  ? _textPrimary
                  : _textSecondary.withValues(alpha: 0.35),
            ),
          ),
          IconButton(
            key: const Key('lyrics_editor_add_line_button'),
            tooltip: 'Add lyric line',
            visualDensity: VisualDensity.compact,
            onPressed: !isSaving ? onAddLine : null,
            icon: const Icon(
              Icons.add_circle_outline_rounded,
              size: 20,
              color: _textPrimary,
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: OutlinedButton.icon(
              key: const Key('lyrics_editor_stamp_button'),
              onPressed: canStamp && !isSaving ? onStampTimestamp : null,
              style: OutlinedButton.styleFrom(
                foregroundColor: _primaryViolet,
                side: BorderSide(
                  color: canStamp
                      ? _primaryViolet.withValues(alpha: 0.55)
                      : const Color(0xFF34343E),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                minimumSize: const Size(0, 36),
              ),
              icon: const Icon(Icons.timer_outlined, size: 16),
              label: const Text(
                'Stamp Time',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12),
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            key: const Key('lyrics_editor_save_button'),
            onPressed: !isSaving ? onSave : null,
            style: FilledButton.styleFrom(
              backgroundColor: _primaryViolet,
              foregroundColor: _onPrimary,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              minimumSize: const Size(0, 36),
            ),
            icon: isSaving
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: _onPrimary,
                    ),
                  )
                : const Icon(Icons.check_rounded, size: 16),
            label: Text(
              hasUnsavedChanges ? 'Save' : 'Saved',
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

