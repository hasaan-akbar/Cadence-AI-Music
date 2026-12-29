import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../music_player/models/track_model.dart';
import '../../music_player/providers/player_provider.dart';
import '../models/lyrics_generation_models.dart';
import '../models/user_lyrics_model.dart';
import '../providers/lyrics_provider.dart';
import 'personal_lyrics_editor_screen.dart';
import 'personal_lyrics_library_screen.dart';

/// One-click Automatic AI Lyrics Generation screen.
///
/// Automatically analyzes the currently playing track (from [PlayerProvider] or
/// an explicitly supplied [track]) and generates original lyrics without asking
/// the user to fill out any manual questionnaire.
class AiLyricsGeneratorScreen extends StatefulWidget {
  const AiLyricsGeneratorScreen({super.key, this.track});

  final TrackModel? track;

  @override
  State<AiLyricsGeneratorScreen> createState() =>
      _AiLyricsGeneratorScreenState();
}

class _AiLyricsGeneratorScreenState extends State<AiLyricsGeneratorScreen> {
  static const Color _bgLowest = Color(0xFF0D0D16);
  static const Color _surfaceCanvas = Color(0xFF13121C);
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _secondaryBlue = Color(0xFFADC6FF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _errorColor = Color(0xFFFFB4AB);

  String? _autoTriggeredTrackId;

  TrackModel? _resolveTrack(BuildContext context) {
    if (widget.track != null) return widget.track;
    try {
      return Provider.of<PlayerProvider>(
        context,
        listen: true,
      ).state.currentTrack;
    } on ProviderNotFoundException {
      return null;
    }
  }

  void _maybeAutoGenerate(LyricsProvider provider, TrackModel? track) {
    if (track == null || track.id.trim().isEmpty) return;
    if (_autoTriggeredTrackId == track.id) return;
    _autoTriggeredTrackId = track.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(provider.generateLyricsForTrack(track));
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<LyricsProvider>();
    final activeTrack = _resolveTrack(context);
    _maybeAutoGenerate(provider, activeTrack);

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
              _buildTrackSummaryBanner(activeTrack, provider),
              const SizedBox(height: 16),
              _buildOutputArea(context, provider, activeTrack),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openLanguagePicker(
    BuildContext context, {
    required LyricsProvider provider,
    required TrackModel track,
  }) async {
    final currentCode =
        provider.displayLanguageOverrideForTrack(track.id) ??
        provider.displayLanguageCode ??
        provider.generatedLyrics?.effectiveDisplayLanguage;

    final selectedCode = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: _surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Select Lyrics Language',
                  style: TextStyle(
                    color: _textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: LyricsGenerationPresets.languages.length,
                    separatorBuilder: (_, _) => const Divider(
                      color: Color(0xFF28283F),
                      height: 1,
                    ),
                    itemBuilder: (_, index) {
                      final lang = LyricsGenerationPresets.languages[index];
                      final isSelected = lang.code == currentCode;
                      return ListTile(
                        key: Key('ai_gen_lang_option_${lang.code}'),
                        dense: true,
                        title: Text(
                          lang.displayLabel,
                          style: TextStyle(
                            color: isSelected ? _primaryViolet : _textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          lang.defaultScript,
                          style: const TextStyle(
                            color: _textSecondary,
                            fontSize: 11.5,
                          ),
                        ),
                        trailing: isSelected
                            ? const Icon(
                                Icons.check_circle_rounded,
                                color: _primaryViolet,
                                size: 18,
                              )
                            : null,
                        onTap: () => Navigator.of(sheetContext).pop(lang.code),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (selectedCode == null || !mounted) return;
    await provider.generateLyricsForTrack(
      track,
      displayLanguage: selectedCode,
    );
  }

  Widget _buildTrackSummaryBanner(
    TrackModel? track,
    LyricsProvider provider,
  ) {
    final activeLangCode = track != null
        ? (provider.displayLanguageOverrideForTrack(track.id) ??
              provider.displayLanguageCode ??
              provider.generatedLyrics?.effectiveDisplayLanguage)
        : null;
    final activeLangLabel = activeLangCode != null
        ? LyricsGenerationPresets.findLanguage(activeLangCode).name
        : 'Language';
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.auto_awesome_rounded,
                color: _primaryViolet,
                size: 22,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track != null
                          ? track.title
                          : 'Play a song to auto-generate lyrics',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      track != null
                          ? '${track.artistName} • One-click intelligent AI analysis'
                          : 'No active track detected in the player.',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              if (track != null) ...[
                const SizedBox(width: 8),
                FilledButton.tonalIcon(
                  key: const Key('lyrics_gen_regenerate_button'),
                  onPressed: provider.isGenerating
                      ? null
                      : () => provider.generateLyricsForTrack(track),
                  icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                  label: const Text('Generate'),
                ),
              ],
            ],
          ),
          if (track != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: ActionChip(
                key: const Key('lyrics_gen_language_selector'),
                avatar: const Icon(
                  Icons.language_rounded,
                  size: 16,
                  color: _primaryViolet,
                ),
                label: Text('Language: $activeLangLabel'),
                onPressed: provider.isGenerating
                    ? null
                    : () => _openLanguagePicker(
                        context,
                        provider: provider,
                        track: track,
                      ),
                backgroundColor: _surfaceContainer,
                labelStyle: const TextStyle(
                  color: _textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
                side: BorderSide(color: _primaryViolet.withValues(alpha: 0.35)),
                visualDensity: VisualDensity.compact,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildOutputArea(
    BuildContext context,
    LyricsProvider provider,
    TrackModel? activeTrack,
  ) {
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
              'Analyzing track and composing original lyrics...',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _textPrimary,
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            SizedBox(height: 4),
            Text(
              'Automatically inferring language, mood, genre, and structure.',
              textAlign: TextAlign.center,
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
            if (activeTrack != null) ...[
              const SizedBox(height: 14),
              FilledButton.icon(
                key: const Key('lyrics_gen_retry_button'),
                onPressed: () => provider.generateLyricsForTrack(activeTrack),
                style: FilledButton.styleFrom(
                  backgroundColor: _primaryViolet,
                  foregroundColor: _onPrimary,
                ),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Try Again'),
              ),
            ],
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
                key: const Key('lyrics_gen_result_text'),
                textAlign: displayedIsRtl ? TextAlign.right : TextAlign.left,
                style: const TextStyle(
                  color: _textPrimary,
                  fontSize: 15,
                  height: 1.65,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      key: const Key('lyrics_gen_initial_state'),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: _surfaceCanvas,
        borderRadius: BorderRadius.circular(18),
      ),
      child: const Column(
        children: [
          Icon(Icons.music_note_rounded, color: _primaryViolet, size: 36),
          SizedBox(height: 12),
          Text(
            'One-Click AI Lyrics',
            style: TextStyle(
              color: _textPrimary,
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          SizedBox(height: 6),
          Text(
            'Play any song and tap AI Generate Lyrics from the Lyrics screen to automatically create original lyrics.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _textSecondary, fontSize: 13, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _metaBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
