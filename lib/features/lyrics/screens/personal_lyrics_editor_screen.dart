import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/lyrics_generation_models.dart';
import '../models/user_lyrics_model.dart';
import '../providers/lyrics_provider.dart';
import 'lyrics_sync_editor_screen.dart';

/// Cadence AI Personal Lyrics Editor screen (Phase 5, Stage 6).
///
/// Supports:
/// - Creating new original personal lyrics
/// - Editing saved [UserLyricsModel] documents from MongoDB (`user_lyrics`)
/// - Opening prefilled from AI-generated lyrics ([initialDraft]) without
///   auto-saving until the user explicitly taps Save
/// - Preserving original Urdu text separately from derived Roman Urdu text
/// - Preserving LRC synchronized timestamps and Unicode text
/// - Optimistic concurrency conflict reload (`HTTP 409`)
class PersonalLyricsEditorScreen extends StatefulWidget {
  const PersonalLyricsEditorScreen({
    super.key,
    this.existingLyrics,
    this.initialDraft,
  });

  final UserLyricsModel? existingLyrics;
  final UserLyricsDraft? initialDraft;

  @override
  State<PersonalLyricsEditorScreen> createState() =>
      _PersonalLyricsEditorScreenState();
}

class _PersonalLyricsEditorScreenState
    extends State<PersonalLyricsEditorScreen> {
  static const Color _bgLowest = Color(0xFF0D0D16);
  static const Color _surfaceCanvas = Color(0xFF13121C);
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _secondaryBlue = Color(0xFFADC6FF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _errorColor = Color(0xFFFFB4AB);

  late final TextEditingController _titleController;
  late final TextEditingController _artistController;
  late final TextEditingController _albumController;
  late final TextEditingController _lyricsController;
  late final TextEditingController _romanUrduController;
  late final TextEditingController _tagsController;

  UserLyricsModel? _savedRecord;
  late LyricsLanguageOption _selectedLanguage;
  late String _selectedScript;
  late String _lyricsSource;
  late bool _isFavorite;
  late List<UserLyricsSyncedLineModel> _syncedLines;
  String? _originalLyricsSnapshot;
  String? _localValidationError;
  bool _editingRomanTab = false;

  bool get _isEditingExisting => _savedRecord != null;

  @override
  void initState() {
    super.initState();
    _savedRecord = widget.existingLyrics;
    final existing = widget.existingLyrics;
    final draft = widget.initialDraft;

    _titleController = TextEditingController(
      text: existing?.title ?? draft?.title ?? '',
    );
    _artistController = TextEditingController(
      text: existing?.artist ?? draft?.artist ?? '',
    );
    _albumController = TextEditingController(
      text: existing?.album ?? draft?.album ?? '',
    );
    _lyricsController = TextEditingController(
      text: existing?.lyricsText ?? draft?.lyricsText ?? '',
    );
    _romanUrduController = TextEditingController(
      text:
          existing?.transliteratedLyricsText ??
          draft?.transliteratedLyricsText ??
          '',
    );
    final initialTags = existing?.tags ?? draft?.tags ?? const <String>[];
    _tagsController = TextEditingController(text: initialTags.join(', '));

    final initialLangCode =
        existing?.languageCode ?? draft?.languageCode ?? 'en';
    _selectedLanguage = LyricsGenerationPresets.languages.firstWhere(
      (l) => l.code == initialLangCode,
      orElse: () => LyricsGenerationPresets.languages.first,
    );
    final rawScript =
        existing?.script ?? draft?.script ?? _selectedLanguage.defaultScript;
    final scriptNames = _selectedLanguage.scripts.map((s) => s.name).toList();
    _selectedScript = scriptNames.contains(rawScript)
        ? rawScript
        : _selectedLanguage.defaultScript;

    _lyricsSource =
        existing?.lyricsSource ?? draft?.lyricsSource ?? 'user_created';
    _isFavorite = existing?.isFavorite ?? draft?.isFavorite ?? false;
    _syncedLines = existing?.syncedLines ?? draft?.syncedLines ?? const [];
    _originalLyricsSnapshot =
        existing?.originalLyricsText ?? draft?.originalLyricsText;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _artistController.dispose();
    _albumController.dispose();
    _lyricsController.dispose();
    _romanUrduController.dispose();
    _tagsController.dispose();
    super.dispose();
  }

  bool get _isPrimaryRtl => _selectedLanguage.isRtlForScript(_selectedScript);

  List<String> _parseTags() {
    return _tagsController.text
        .split(',')
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .take(10)
        .toList(growable: false);
  }

  UserLyricsDraft _buildDraft() {
    final romanText = _selectedLanguage.code == 'ur'
        ? _romanUrduController.text.trim()
        : '';
    return UserLyricsDraft(
      title: _titleController.text.trim(),
      artist: _artistController.text.trim(),
      album: _albumController.text.trim(),
      lyricsText: _lyricsController.text,
      originalLyricsText: _originalLyricsSnapshot ?? _lyricsController.text,
      transliteratedLyricsText: romanText.isEmpty ? null : romanText,
      languageCode: _selectedLanguage.code,
      nativeLanguageName: _selectedLanguage.nativeName,
      script: _selectedScript,
      textDirection: _isPrimaryRtl ? 'rtl' : 'ltr',
      romanization: romanText.isEmpty ? null : 'cadence_standard',
      lyricsSource: _lyricsSource,
      isFavorite: _isFavorite,
      tags: _parseTags(),
      syncedLines: _syncedLines,
      version: _savedRecord?.version,
    );
  }

  Future<void> _handleSave(LyricsProvider provider) async {
    if (provider.isSavingUserLyrics) return;

    final title = _titleController.text.trim();
    final body = _lyricsController.text;
    if (title.isEmpty) {
      setState(() {
        _localValidationError = 'Please enter a song title before saving.';
      });
      return;
    }
    if (body.trim().isEmpty) {
      setState(() {
        _localValidationError = 'Please enter lyrics content before saving.';
      });
      return;
    }

    setState(() => _localValidationError = null);
    final draft = _buildDraft();

    final UserLyricsModel? saved;
    if (_isEditingExisting) {
      saved = await provider.updateUserLyrics(
        lyricsId: _savedRecord!.id,
        draft: draft,
      );
    } else {
      saved = await provider.createUserLyrics(draft);
    }

    if (!mounted) return;
    if (saved != null) {
      setState(() {
        _savedRecord = saved;
        _originalLyricsSnapshot = saved!.originalLyricsText;
        _syncedLines = saved.syncedLines;
        _isFavorite = saved.isFavorite;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isEditingExisting
                ? 'Lyrics saved to your personal library.'
                : 'Lyrics created successfully.',
          ),
        ),
      );
    }
  }

  Future<void> _handleReloadLatest(LyricsProvider provider) async {
    final current = _savedRecord;
    if (current == null) return;
    final latest = await provider.fetchSavedLyricsById(current.id);
    if (!mounted || latest == null) return;
    setState(() {
      _savedRecord = latest;
      _titleController.text = latest.title;
      _artistController.text = latest.artist;
      _albumController.text = latest.album;
      _lyricsController.text = latest.lyricsText;
      _romanUrduController.text = latest.transliteratedLyricsText ?? '';
      _tagsController.text = latest.tags.join(', ');
      _isFavorite = latest.isFavorite;
      _syncedLines = latest.syncedLines;
      _originalLyricsSnapshot = latest.originalLyricsText;
    });
  }

  Future<void> _confirmAndDelete(LyricsProvider provider) async {
    final current = _savedRecord;
    if (current == null || provider.isDeletingUserLyrics) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _surfaceContainer,
        title: const Text(
          'Delete Saved Lyrics?',
          style: TextStyle(color: _textPrimary),
        ),
        content: Text(
          'Are you sure you want to permanently delete "${current.title}"?',
          style: const TextStyle(color: _textSecondary),
        ),
        actions: [
          TextButton(
            key: const Key('personal_editor_delete_cancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('personal_editor_delete_confirm'),
            style: FilledButton.styleFrom(
              backgroundColor: _errorColor,
              foregroundColor: const Color(0xFF690005),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    final deleted = await provider.deleteUserLyrics(current.id);
    if (!mounted) return;
    if (deleted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saved lyrics deleted.')),
      );
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<LyricsProvider>(
      builder: (context, provider, _) {
        final isUrdu = _selectedLanguage.code == 'ur';

        return Scaffold(
          backgroundColor: _bgLowest,
          appBar: AppBar(
            backgroundColor: _surfaceCanvas,
            foregroundColor: _textPrimary,
            elevation: 0,
            title: Text(
              _isEditingExisting ? 'Edit Saved Lyrics' : 'Lyrics Editor',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
            ),
            actions: [
              IconButton(
                key: const Key('personal_editor_favorite_button'),
                tooltip: _isFavorite
                    ? 'Remove from favorites'
                    : 'Mark as favorite',
                onPressed: () async {
                  setState(() => _isFavorite = !_isFavorite);
                  if (_isEditingExisting) {
                    final updated = await provider.toggleUserLyricsFavorite(
                      _savedRecord!.id,
                      isFavorite: _isFavorite,
                    );
                    if (updated != null && mounted) {
                      setState(() {
                        _savedRecord = updated;
                        _isFavorite = updated.isFavorite;
                      });
                    }
                  }
                },
                icon: Icon(
                  _isFavorite
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  color: _isFavorite ? _primaryViolet : _textSecondary,
                ),
              ),
              if (_isEditingExisting)
                IconButton(
                  key: const Key('personal_editor_sync_timing_button'),
                  tooltip: 'Adjust Lyrics Timing',
                  onPressed: () async {
                    final saved = _savedRecord;
                    if (saved == null) return;
                    await Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            LyricsSyncEditorScreen(userLyrics: saved),
                      ),
                    );
                  },
                  icon: const Icon(
                    Icons.av_timer_rounded,
                    color: _secondaryBlue,
                  ),
                ),
              if (_isEditingExisting)
                IconButton(
                  key: const Key('personal_editor_delete_button'),
                  tooltip: 'Delete lyrics',
                  onPressed: provider.isDeletingUserLyrics
                      ? null
                      : () => _confirmAndDelete(provider),
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: _errorColor,
                  ),
                ),
            ],
          ),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                if (provider.versionConflictDetected)
                  _buildConflictBanner(provider),
                if (provider.userLyricsActionError != null &&
                    !provider.versionConflictDetected)
                  _buildErrorBanner(provider.userLyricsActionError!),
                if (_localValidationError != null)
                  _buildErrorBanner(_localValidationError!),
                _buildMetadataCard(),
                const SizedBox(height: 16),
                _buildLyricsCard(isUrdu),
                const SizedBox(height: 20),
                FilledButton.icon(
                  key: const Key('personal_editor_save_button'),
                  onPressed: provider.isSavingUserLyrics
                      ? null
                      : () => _handleSave(provider),
                  style: FilledButton.styleFrom(
                    backgroundColor: _primaryViolet,
                    foregroundColor: _onPrimary,
                    disabledBackgroundColor: _primaryViolet.withValues(
                      alpha: 0.35,
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: provider.isSavingUserLyrics
                      ? const SizedBox(
                          key: Key('personal_editor_saving_spinner'),
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: _onPrimary,
                          ),
                        )
                      : const Icon(Icons.save_rounded, size: 18),
                  label: Text(
                    provider.isSavingUserLyrics
                        ? 'Saving...'
                        : (_isEditingExisting
                              ? 'Update Lyrics'
                              : 'Save Lyrics'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ),
              ],
            ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildConflictBanner(LyricsProvider provider) {
    return Container(
      key: const Key('personal_editor_conflict_banner'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFF59E0B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Version Conflict Detected',
            style: TextStyle(
              color: Color(0xFFF59E0B),
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            provider.userLyricsActionError ??
                'This lyrics document was updated elsewhere. Reload the latest version before saving.',
            style: const TextStyle(color: _textSecondary, fontSize: 12.5),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            key: const Key('personal_editor_reload_latest_button'),
            onPressed: () => _handleReloadLatest(provider),
            icon: const Icon(Icons.refresh_rounded, size: 16),
            label: const Text('Reload Latest Version'),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      key: const Key('personal_editor_error_banner'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _errorColor.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: _errorColor, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: _errorColor, fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetadataCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surfaceCanvas,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _primaryViolet.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _badge(
                _lyricsSource == 'ai_generated'
                    ? 'AI Generated'
                    : 'User Created',
                _primaryViolet,
              ),
              const SizedBox(width: 8),
              if (_syncedLines.isNotEmpty)
                _badge(
                  'LRC Synced (${_syncedLines.length})',
                  _secondaryBlue,
                ),
              if (_savedRecord != null) ...[
                const Spacer(),
                Text(
                  'v${_savedRecord!.version}',
                  style: const TextStyle(color: _textSecondary, fontSize: 12),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            key: const Key('personal_editor_title_input'),
            controller: _titleController,
            style: const TextStyle(color: _textPrimary, fontSize: 15),
            decoration: _inputDecoration('Song Title *'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('personal_editor_artist_input'),
                  controller: _artistController,
                  style: const TextStyle(color: _textPrimary, fontSize: 14),
                  decoration: _inputDecoration('Artist (optional)'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  key: const Key('personal_editor_album_input'),
                  controller: _albumController,
                  style: const TextStyle(color: _textPrimary, fontSize: 14),
                  decoration: _inputDecoration('Album (optional)'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  key: const Key('personal_editor_language_dropdown'),
                  initialValue: _selectedLanguage.code,
                  dropdownColor: _surfaceContainer,
                  style: const TextStyle(color: _textPrimary, fontSize: 13.5),
                  decoration: _inputDecoration('Language'),
                  items: LyricsGenerationPresets.languages
                      .map(
                        (lang) => DropdownMenuItem<String>(
                          value: lang.code,
                          child: Text(lang.displayLabel),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (code) {
                    if (code == null) return;
                    final next = LyricsGenerationPresets.languages.firstWhere(
                      (l) => l.code == code,
                    );
                    setState(() {
                      _selectedLanguage = next;
                      _selectedScript = next.defaultScript;
                      if (next.code != 'ur') {
                        _editingRomanTab = false;
                      }
                    });
                  },
                ),
              ),
              if (_selectedLanguage.hasMultipleScripts) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: const Key('personal_editor_script_dropdown'),
                    initialValue: _selectedScript,
                    dropdownColor: _surfaceContainer,
                    style: const TextStyle(color: _textPrimary, fontSize: 13.5),
                    decoration: _inputDecoration('Script'),
                    items: _selectedLanguage.scripts
                        .map(
                          (s) => DropdownMenuItem<String>(
                            value: s.name,
                            child: Text(s.name),
                          ),
                        )
                        .toList(growable: false),
                    onChanged: (script) {
                      if (script == null) return;
                      setState(() => _selectedScript = script);
                    },
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('personal_editor_tags_input'),
            controller: _tagsController,
            style: const TextStyle(color: _textPrimary, fontSize: 13.5),
            decoration: _inputDecoration('Tags (comma separated, e.g. Pop, Acoustic)'),
          ),
        ],
      ),
    );
  }

  Widget _buildLyricsCard(bool isUrdu) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surfaceCanvas,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _primaryViolet.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isUrdu) ...[
            Row(
              children: [
                ChoiceChip(
                  key: const Key('personal_editor_tab_urdu'),
                  label: const Text('اردو (Original)'),
                  selected: !_editingRomanTab,
                  onSelected: (_) => setState(() => _editingRomanTab = false),
                  selectedColor: _primaryViolet.withValues(alpha: 0.25),
                  backgroundColor: _surfaceContainer,
                  labelStyle: TextStyle(
                    color: !_editingRomanTab ? _primaryViolet : _textSecondary,
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  key: const Key('personal_editor_tab_roman'),
                  label: const Text('Roman Urdu (Derived)'),
                  selected: _editingRomanTab,
                  onSelected: (_) => setState(() => _editingRomanTab = true),
                  selectedColor: _secondaryBlue.withValues(alpha: 0.25),
                  backgroundColor: _surfaceContainer,
                  labelStyle: TextStyle(
                    color: _editingRomanTab ? _secondaryBlue : _textSecondary,
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              _editingRomanTab
                  ? 'Editing Roman Urdu keeps your original Urdu lyrics intact.'
                  : 'Original Urdu script (RTL). Switch to Roman Urdu to edit the derived version separately.',
              style: const TextStyle(color: _textSecondary, fontSize: 11.5),
            ),
            const SizedBox(height: 10),
          ],
          if (!isUrdu || !_editingRomanTab)
            Directionality(
              key: const Key('personal_editor_lyrics_directionality'),
              textDirection:
                  _isPrimaryRtl ? TextDirection.rtl : TextDirection.ltr,
              child: TextField(
                key: const Key('personal_editor_lyrics_input'),
                controller: _lyricsController,
                maxLines: 14,
                minLines: 8,
                textAlign: _isPrimaryRtl ? TextAlign.right : TextAlign.left,
                style: TextStyle(
                  color: _textPrimary,
                  fontSize: _isPrimaryRtl ? 16 : 14.5,
                  height: _isPrimaryRtl ? 1.8 : 1.55,
                ),
                decoration: _inputDecoration(
                  'Write or edit your lyrics here (supports LRC [mm:ss.xx] timestamps)...',
                ),
              ),
            )
          else
            Directionality(
              key: const Key('personal_editor_roman_directionality'),
              textDirection: TextDirection.ltr,
              child: TextField(
                key: const Key('personal_editor_roman_input'),
                controller: _romanUrduController,
                maxLines: 14,
                minLines: 8,
                textAlign: TextAlign.left,
                style: const TextStyle(
                  color: _textPrimary,
                  fontSize: 14.5,
                  height: 1.55,
                ),
                decoration: _inputDecoration(
                  'Optional Roman Urdu derived version (Cadence Standard)...',
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _badge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: _textSecondary, fontSize: 13),
      filled: true,
      fillColor: _surfaceContainer,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _primaryViolet, width: 1.2),
      ),
    );
  }
}
