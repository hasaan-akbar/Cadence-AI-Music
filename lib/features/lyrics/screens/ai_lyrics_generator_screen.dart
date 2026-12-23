import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/lyrics_generation_models.dart';
import '../models/user_lyrics_model.dart';
import '../providers/lyrics_provider.dart';
import 'personal_lyrics_editor_screen.dart';
import 'personal_lyrics_library_screen.dart';

/// Cadence AI Original Lyrics Generator screen (Phase 5, Stage 3).
///
/// Uses the existing [LyricsProvider] (`Provider` / `ChangeNotifier`) and
/// Cadence AI's purple & electric-blue visual identity. Generated lyrics stay
/// in session state only (permanent saving belongs to Stage 6).
class AiLyricsGeneratorScreen extends StatefulWidget {
  const AiLyricsGeneratorScreen({super.key});

  @override
  State<AiLyricsGeneratorScreen> createState() =>
      _AiLyricsGeneratorScreenState();
}

class _AiLyricsGeneratorScreenState extends State<AiLyricsGeneratorScreen> {
  static const Color _bgLowest = Color(0xFF0D0D16);
  static const Color _surfaceCanvas = Color(0xFF13121C);
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _secondaryBlue = Color(0xFFADC6FF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _errorColor = Color(0xFFFFB4AB);

  final TextEditingController _themeController = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _instructionsController = TextEditingController();

  String _selectedGenre = LyricsGenerationPresets.genres.first;
  String _selectedMood = LyricsGenerationPresets.moods.first;
  String _selectedLength = 'medium';
  LyricsLanguageOption _selectedLanguage =
      LyricsGenerationPresets.languages.first;
  String _selectedScript =
      LyricsGenerationPresets.languages.first.defaultScript;
  final List<String> _selectedStructure = List<String>.from(
    LyricsGenerationPresets.defaultStructure,
  );
  String? _localValidationError;

  void _selectLanguage(LyricsLanguageOption option) {
    setState(() {
      _selectedLanguage = option;
      _selectedScript = option.defaultScript;
    });
  }

  @override
  void dispose() {
    _themeController.dispose();
    _titleController.dispose();
    _instructionsController.dispose();
    super.dispose();
  }

  void _toggleSection(String section) {
    setState(() {
      if (_selectedStructure.contains(section)) {
        if (_selectedStructure.length > 1) {
          _selectedStructure.remove(section);
        }
      } else if (_selectedStructure.length < 12) {
        _selectedStructure.add(section);
      }
    });
  }

  Future<void> _handleGenerate(LyricsProvider provider) async {
    if (provider.isGenerating) return;

    final theme = _themeController.text.trim();
    if (theme.length < 3) {
      setState(() {
        _localValidationError =
            'Enter a song theme with at least 3 characters.';
      });
      return;
    }

    setState(() => _localValidationError = null);

    final request = LyricsGenerationRequestModel(
      theme: theme,
      genre: _selectedGenre,
      mood: _selectedMood,
      songTitle: _titleController.text.trim().isEmpty
          ? null
          : _titleController.text.trim(),
      structure: List<String>.from(_selectedStructure),
      length: _selectedLength,
      creativeInstructions: _instructionsController.text.trim().isEmpty
          ? null
          : _instructionsController.text.trim(),
      language: _selectedLanguage.code,
      script: _selectedScript,
    );

    await provider.generateOriginalLyrics(request);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<LyricsProvider>();

    return Scaffold(
      backgroundColor: _bgLowest,
      appBar: AppBar(
        backgroundColor: _surfaceCanvas,
        foregroundColor: _textPrimary,
        elevation: 0,
        title: const Text(
          'AI Lyrics Generator',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
        ),
        actions: [
          IconButton(
            key: const Key('lyrics_gen_open_library_button'),
            tooltip: 'My Saved Lyrics',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const PersonalLyricsLibraryScreen(),
                ),
              );
            },
            icon: const Icon(
              Icons.library_books_outlined,
              color: _secondaryBlue,
            ),
          ),
          if (provider.hasGeneratedLyrics ||
              provider.generationErrorMessage != null)
            IconButton(
              key: const Key('lyrics_gen_clear_button'),
              tooltip: 'Clear generated lyrics',
              onPressed: provider.clearGeneratedLyrics,
              icon: const Icon(Icons.refresh_rounded, color: _textSecondary),
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeaderBanner(),
              const SizedBox(height: 16),
              _buildFormCard(provider),
              const SizedBox(height: 16),
              _buildOutputArea(context, provider),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderBanner() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: <Color>[
            _primaryViolet.withValues(alpha: 0.16),
            _secondaryBlue.withValues(alpha: 0.12),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _primaryViolet.withValues(alpha: 0.25)),
      ),
      child: const Row(
        children: [
          Icon(Icons.auto_awesome_rounded, color: _primaryViolet, size: 22),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'Generate 100% original multilingual lyrics tailored to your language, script, theme, mood, and song structure.',
              style: TextStyle(color: _textPrimary, fontSize: 13, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormCard(LyricsProvider provider) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surfaceCanvas,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _surfaceHigh),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Song Theme *',
            style: TextStyle(
              color: _textPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('lyrics_gen_theme_input'),
            controller: _themeController,
            maxLength: 300,
            maxLines: 2,
            style: const TextStyle(color: _textPrimary, fontSize: 14),
            decoration: _inputDecoration(
              hint: 'e.g. Long-distance relationship across different time zones',
              errorText: _localValidationError,
            ),
            onChanged: (_) {
              if (_localValidationError != null) {
                setState(() => _localValidationError = null);
              }
            },
          ),
          const SizedBox(height: 12),
          const Text(
            'Song Title (Optional)',
            style: TextStyle(
              color: _textPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('lyrics_gen_title_input'),
            controller: _titleController,
            maxLength: 120,
            style: const TextStyle(color: _textPrimary, fontSize: 14),
            decoration: _inputDecoration(hint: 'e.g. Across the Distance'),
          ),
          const SizedBox(height: 12),
          const Text(
            'Language',
            style: TextStyle(
              color: _textPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: LyricsGenerationPresets.languages
                .map((lang) {
                  final selected = lang.code == _selectedLanguage.code;
                  return ChoiceChip(
                    key: Key('lyrics_gen_lang_${lang.code}'),
                    label: Text(lang.displayLabel),
                    selected: selected,
                    onSelected: (_) => _selectLanguage(lang),
                    selectedColor: _primaryViolet.withValues(alpha: 0.25),
                    backgroundColor: _surfaceContainer,
                    labelStyle: TextStyle(
                      color: selected ? _primaryViolet : _textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                    side: BorderSide(
                      color: selected
                          ? _primaryViolet.withValues(alpha: 0.65)
                          : _surfaceHigh,
                    ),
                    visualDensity: VisualDensity.compact,
                  );
                })
                .toList(growable: false),
          ),
          if (_selectedLanguage.hasMultipleScripts) ...[
            const SizedBox(height: 12),
            const Text(
              'Writing Script',
              style: TextStyle(
                color: _textPrimary,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _selectedLanguage.scripts
                  .map((script) {
                    final selected = script.name == _selectedScript;
                    return ChoiceChip(
                      key: Key('lyrics_gen_script_${script.name}'),
                      label: Text(
                        '${script.name} (${script.isRtl ? 'RTL' : 'LTR'})',
                      ),
                      selected: selected,
                      onSelected: (_) =>
                          setState(() => _selectedScript = script.name),
                      selectedColor: _secondaryBlue.withValues(alpha: 0.22),
                      backgroundColor: _surfaceContainer,
                      labelStyle: TextStyle(
                        color: selected ? _secondaryBlue : _textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                      side: BorderSide(
                        color: selected
                            ? _secondaryBlue.withValues(alpha: 0.65)
                            : _surfaceHigh,
                      ),
                      visualDensity: VisualDensity.compact,
                    );
                  })
                  .toList(growable: false),
            ),
          ],
          const SizedBox(height: 14),
          const Text(
            'Genre',
            style: TextStyle(
              color: _textPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: LyricsGenerationPresets.genres
                .map((genre) {
                  final selected = genre == _selectedGenre;
                  return ChoiceChip(
                    key: Key('lyrics_gen_genre_$genre'),
                    label: Text(genre),
                    selected: selected,
                    onSelected: (_) => setState(() => _selectedGenre = genre),
                    selectedColor: _primaryViolet.withValues(alpha: 0.25),
                    backgroundColor: _surfaceContainer,
                    labelStyle: TextStyle(
                      color: selected ? _primaryViolet : _textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                    side: BorderSide(
                      color: selected
                          ? _primaryViolet.withValues(alpha: 0.65)
                          : _surfaceHigh,
                    ),
                    visualDensity: VisualDensity.compact,
                  );
                })
                .toList(growable: false),
          ),
          const SizedBox(height: 14),
          const Text(
            'Mood',
            style: TextStyle(
              color: _textPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: LyricsGenerationPresets.moods
                .map((mood) {
                  final selected = mood == _selectedMood;
                  return ChoiceChip(
                    key: Key('lyrics_gen_mood_$mood'),
                    label: Text(mood),
                    selected: selected,
                    onSelected: (_) => setState(() => _selectedMood = mood),
                    selectedColor: _secondaryBlue.withValues(alpha: 0.22),
                    backgroundColor: _surfaceContainer,
                    labelStyle: TextStyle(
                      color: selected ? _secondaryBlue : _textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                    side: BorderSide(
                      color: selected
                          ? _secondaryBlue.withValues(alpha: 0.65)
                          : _surfaceHigh,
                    ),
                    visualDensity: VisualDensity.compact,
                  );
                })
                .toList(growable: false),
          ),
          const SizedBox(height: 14),
          const Text(
            'Length',
            style: TextStyle(
              color: _textPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: LyricsGenerationPresets.lengths
                .map((len) {
                  final selected = len == _selectedLength;
                  final label =
                      '${len[0].toUpperCase()}${len.substring(1)}';
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: ChoiceChip(
                        key: Key('lyrics_gen_length_$len'),
                        label: Center(child: Text(label)),
                        selected: selected,
                        onSelected: (_) =>
                            setState(() => _selectedLength = len),
                        selectedColor: _primaryViolet.withValues(alpha: 0.25),
                        backgroundColor: _surfaceContainer,
                        labelStyle: TextStyle(
                          color: selected ? _primaryViolet : _textSecondary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  );
                })
                .toList(growable: false),
          ),
          const SizedBox(height: 14),
          const Text(
            'Song Structure',
            style: TextStyle(
              color: _textPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: LyricsGenerationPresets.selectableSections
                .map((section) {
                  final selected = _selectedStructure.contains(section);
                  return FilterChip(
                    key: Key('lyrics_gen_section_$section'),
                    label: Text(section),
                    selected: selected,
                    onSelected: (_) => _toggleSection(section),
                    selectedColor: _secondaryBlue.withValues(alpha: 0.22),
                    backgroundColor: _surfaceContainer,
                    checkmarkColor: _secondaryBlue,
                    labelStyle: TextStyle(
                      color: selected ? _secondaryBlue : _textSecondary,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                    visualDensity: VisualDensity.compact,
                  );
                })
                .toList(growable: false),
          ),
          const SizedBox(height: 14),
          const Text(
            'Additional Creative Instructions (Optional)',
            style: TextStyle(
              color: _textPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('lyrics_gen_instructions_input'),
            controller: _instructionsController,
            maxLength: 500,
            maxLines: 3,
            style: const TextStyle(color: _textPrimary, fontSize: 14),
            decoration: _inputDecoration(
              hint:
                  'Describe imagery, tempo, or tone (e.g. dreamy acoustic vibe, vivid city lights)',
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            key: const Key('lyrics_gen_submit_button'),
            onPressed: provider.isGenerating
                ? null
                : () => _handleGenerate(provider),
            style: FilledButton.styleFrom(
              backgroundColor: _primaryViolet,
              foregroundColor: _onPrimary,
              disabledBackgroundColor: _primaryViolet.withValues(alpha: 0.35),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: provider.isGenerating
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: _onPrimary,
                    ),
                  )
                : const Icon(Icons.auto_awesome_rounded, size: 18),
            label: Text(
              provider.isGenerating
                  ? 'Generating Original Lyrics...'
                  : 'Generate Original Lyrics',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOutputArea(BuildContext context, LyricsProvider provider) {
    if (provider.isGenerating) {
      return Container(
        key: const Key('lyrics_gen_loading_state'),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: _surfaceCanvas,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _primaryViolet.withValues(alpha: 0.35)),
        ),
        child: const Column(
          children: [
            CircularProgressIndicator(color: _primaryViolet),
            SizedBox(height: 14),
            Text(
              'Composing original lyrics...',
              style: TextStyle(
                color: _textPrimary,
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            SizedBox(height: 4),
            Text(
              'Structuring your verses, chorus, and emotional arc.',
              style: TextStyle(color: _textSecondary, fontSize: 12.5),
            ),
          ],
        ),
      );
    }

    if (provider.generationErrorMessage != null) {
      final String title;
      final IconData icon;
      if (provider.isGenerationProviderUnavailable) {
        title = 'AI Provider Unavailable';
        icon = Icons.cloud_off_rounded;
      } else if (provider.isGenerationRateLimited) {
        title = 'Rate Limit Reached';
        icon = Icons.hourglass_top_rounded;
      } else if (provider.isGenerationInvalidRequest) {
        title = 'Invalid Generation Request';
        icon = Icons.policy_outlined;
      } else {
        title = 'Generation Failed';
        icon = Icons.error_outline_rounded;
      }

      return Container(
        key: const Key('lyrics_gen_error_state'),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: _surfaceCanvas,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _errorColor.withValues(alpha: 0.4)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: _errorColor, size: 20),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: const TextStyle(
                    color: _errorColor,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              provider.generationErrorMessage!,
              style: const TextStyle(
                color: _textSecondary,
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ],
        ),
      );
    }

    final result = provider.generatedLyrics;
    if (result != null && result.hasGeneratedLyrics) {
      final isUrdu = result.languageCode == 'ur';
      final showingRoman = isUrdu &&
          provider.showGeneratedRomanUrdu &&
          provider.generatedRomanUrduText != null;
      final displayedLyrics =
          showingRoman ? provider.generatedRomanUrduText! : result.lyrics!;
      final displayedIsRtl = showingRoman ? false : result.isRtl;

      return Container(
        key: const Key('lyrics_gen_result_card'),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: _surfaceCanvas,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _primaryViolet.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    result.title ?? 'Original Lyrics',
                    style: const TextStyle(
                      color: _textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('lyrics_gen_copy_button'),
                  tooltip: 'Copy lyrics',
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(text: displayedLyrics),
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Generated lyrics copied to clipboard.'),
                        ),
                      );
                    }
                  },
                  icon: const Icon(
                    Icons.copy_rounded,
                    color: _primaryViolet,
                    size: 20,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const Key('lyrics_gen_edit_save_button'),
                onPressed: () {
                  final draft = UserLyricsDraft.fromGenerated(
                    result,
                    romanUrduText: provider.generatedRomanUrduText,
                  );
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          PersonalLyricsEditorScreen(initialDraft: draft),
                    ),
                  );
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: _primaryViolet,
                  side: BorderSide(
                    color: _primaryViolet.withValues(alpha: 0.45),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.edit_note_rounded, size: 18),
                label: const Text(
                  'Edit & Save to Library',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _metaBadge(result.genre, _primaryViolet),
                _metaBadge(result.mood, _secondaryBlue),
                _metaBadge(
                  result.nativeLanguageName != null &&
                          result.nativeLanguageName != result.language
                      ? '${result.language} • ${result.nativeLanguageName}'
                      : result.language,
                  _textSecondary,
                ),
                _metaBadge(
                  showingRoman
                      ? 'Roman Urdu (LTR)'
                      : '${result.script} (${result.isRtl ? 'RTL' : 'LTR'})',
                  _secondaryBlue,
                ),
                if (result.wordCount > 0)
                  _metaBadge('${result.wordCount} words', _textSecondary),
              ],
            ),
            if (isUrdu) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  ChoiceChip(
                    key: const Key('lyrics_gen_toggle_urdu'),
                    label: const Text('اردو'),
                    selected: !showingRoman,
                    onSelected: provider.isTransliterating
                        ? null
                        : (_) => provider.setGeneratedRomanUrduMode(false),
                    selectedColor: _primaryViolet.withValues(alpha: 0.25),
                    backgroundColor: _surfaceContainer,
                    labelStyle: TextStyle(
                      color: !showingRoman ? _primaryViolet : _textSecondary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    key: const Key('lyrics_gen_toggle_roman'),
                    label: const Text('Roman Urdu'),
                    selected: showingRoman,
                    onSelected: provider.isTransliterating
                        ? null
                        : (_) => provider.setGeneratedRomanUrduMode(true),
                    selectedColor: _secondaryBlue.withValues(alpha: 0.22),
                    backgroundColor: _surfaceContainer,
                    labelStyle: TextStyle(
                      color: showingRoman ? _secondaryBlue : _textSecondary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (provider.isTransliterating) ...[
                    const SizedBox(width: 10),
                    const SizedBox(
                      key: Key('lyrics_gen_transliterating_spinner'),
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: _secondaryBlue,
                      ),
                    ),
                  ],
                ],
              ),
              if (provider.transliterationErrorMessage != null) ...[
                const SizedBox(height: 8),
                Text(
                  provider.transliterationErrorMessage!,
                  key: const Key('lyrics_gen_transliteration_error'),
                  style: const TextStyle(color: _errorColor, fontSize: 12),
                ),
              ],
            ],
            const SizedBox(height: 16),
            Directionality(
              key: const Key('lyrics_gen_result_directionality'),
              textDirection:
                  displayedIsRtl ? TextDirection.rtl : TextDirection.ltr,
              child: SelectableText(
                displayedLyrics,
                textAlign: displayedIsRtl ? TextAlign.right : TextAlign.left,
                style: TextStyle(
                  color: _textPrimary,
                  fontSize: displayedIsRtl ? 16 : 14.5,
                  height: displayedIsRtl ? 1.85 : 1.6,
                ),
              ),
            ),
            if (result.languageValidationWarning != null) ...[
              const SizedBox(height: 10),
              Text(
                result.languageValidationWarning!,
                style: const TextStyle(
                  color: Color(0xFFF59E0B),
                  fontSize: 12,
                ),
              ),
            ],
            if (result.policyNote != null) ...[
              const SizedBox(height: 14),
              Text(
                result.policyNote!,
                style: TextStyle(
                  color: _textSecondary.withValues(alpha: 0.75),
                  fontSize: 11.5,
                ),
              ),
            ],
          ],
        ),
      );
    }

    return Container(
      key: const Key('lyrics_gen_initial_state'),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _surfaceCanvas,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _surfaceHigh),
      ),
      child: const Column(
        children: [
          Icon(Icons.lyrics_outlined, color: _secondaryBlue, size: 32),
          SizedBox(height: 10),
          Text(
            'Ready to Write',
            style: TextStyle(
              color: _textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          SizedBox(height: 6),
          Text(
            'Enter a theme and choose your genre, mood, and structure to generate original lyrics.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _textSecondary, fontSize: 13, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _metaBadge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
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

  InputDecoration _inputDecoration({
    required String hint,
    String? errorText,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(
        color: _textSecondary.withValues(alpha: 0.55),
        fontSize: 13.5,
      ),
      errorText: errorText,
      filled: true,
      fillColor: _surfaceContainer,
      counterStyle: TextStyle(
        color: _textSecondary.withValues(alpha: 0.6),
        fontSize: 11,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _surfaceHigh),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _surfaceHigh),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _primaryViolet),
      ),
    );
  }
}
