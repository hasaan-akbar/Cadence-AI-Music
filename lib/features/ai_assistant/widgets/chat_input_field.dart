import 'package:flutter/material.dart';

import '../../../core/theme/app_text_styles.dart';

/// Pill-shaped conversational input bar matching Stitch `cadence_ai_ai_assistant`
/// (`#neural-agent-input` + `#neural-send-btn`) and `DESIGN.md`.
class ChatInputField extends StatefulWidget {
  const ChatInputField({
    super.key,
    this.controller,
    this.focusNode,
    this.onSend,
    this.onToggleSuggestions,
    this.onVoiceTap,
    this.isSending = false,
    this.enabled = true,
    this.maxLength = 1000,
    this.hintText = 'Ask Cadence for playlists, similar tracks, moods...',
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final VoidCallback? onSend;
  final VoidCallback? onToggleSuggestions;
  final VoidCallback? onVoiceTap;
  final bool isSending;
  final bool enabled;
  final int maxLength;
  final String hintText;

  @override
  State<ChatInputField> createState() => _ChatInputFieldState();
}

class _ChatInputFieldState extends State<ChatInputField> {
  TextEditingController? _internalController;
  FocusNode? _internalFocusNode;
  bool _hasFocus = false;

  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _borderColor = Color(0xFF494454);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _outline = Color(0xFF958EA0);

  TextEditingController get _effectiveController =>
      widget.controller ?? (_internalController ??= TextEditingController());

  FocusNode get _effectiveFocusNode =>
      widget.focusNode ?? (_internalFocusNode ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _effectiveFocusNode.addListener(_handleFocusChange);
    _effectiveController.addListener(_handleTextChange);
  }

  @override
  void didUpdateWidget(covariant ChatInputField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode?.removeListener(_handleFocusChange);
      _effectiveFocusNode.addListener(_handleFocusChange);
    }
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_handleTextChange);
      _effectiveController.addListener(_handleTextChange);
    }
  }

  @override
  void dispose() {
    _effectiveFocusNode.removeListener(_handleFocusChange);
    _effectiveController.removeListener(_handleTextChange);
    _internalController?.dispose();
    _internalFocusNode?.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    final next = _effectiveFocusNode.hasFocus;
    if (next != _hasFocus && mounted) {
      setState(() => _hasFocus = next);
    }
  }

  void _handleTextChange() {
    if (mounted) {
      setState(() {});
    }
  }

  bool get _canSubmit =>
      widget.enabled &&
      !widget.isSending &&
      _effectiveController.text.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      decoration: BoxDecoration(
        color: _surfaceHigh,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: _hasFocus
              ? _primaryViolet
              : _borderColor.withValues(alpha: 0.7),
          width: 1,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Tooltip(
            message: 'Quick prompts',
            child: InkWell(
              key: const Key('assistant_prompts_toggle'),
              customBorder: const CircleBorder(),
              onTap: widget.enabled ? widget.onToggleSuggestions : null,
              child: const SizedBox(
                width: 36,
                height: 36,
                child: Icon(
                  Icons.graphic_eq_rounded,
                  size: 20,
                  color: _textSecondary,
                ),
              ),
            ),
          ),
          Expanded(
            child: TextField(
              key: const Key('assistant_prompt_input'),
              controller: _effectiveController,
              focusNode: _effectiveFocusNode,
              enabled: widget.enabled && !widget.isSending,
              maxLength: widget.maxLength,
              maxLines: 3,
              minLines: 1,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) {
                if (_canSubmit) {
                  widget.onSend?.call();
                }
              },
              style: const TextStyle(
                fontFamily: AppFonts.primary,
                fontSize: 14,
                color: _textPrimary,
                height: 1.35,
              ),
              decoration: InputDecoration(
                isDense: true,
                counterText: '',
                filled: false,
                fillColor: Colors.transparent,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 8,
                ),
                hintText: widget.isSending
                    ? 'Generating response...'
                    : widget.hintText,
                hintStyle: const TextStyle(
                  fontFamily: AppFonts.primary,
                  fontSize: 13.5,
                  color: _outline,
                ),
              ),
            ),
          ),
          if (widget.onVoiceTap != null)
            Tooltip(
              message: 'Voice input',
              child: InkWell(
                key: const Key('assistant_voice_button'),
                customBorder: const CircleBorder(),
                onTap: widget.enabled && !widget.isSending
                    ? widget.onVoiceTap
                    : null,
                child: const SizedBox(
                  width: 36,
                  height: 36,
                  child: Icon(
                    Icons.mic_none_rounded,
                    size: 20,
                    color: _textSecondary,
                  ),
                ),
              ),
            ),
          const SizedBox(width: 4),
          Tooltip(
            message: 'Send message',
            child: Material(
              color: _canSubmit
                  ? _primaryViolet
                  : _primaryViolet.withValues(alpha: 0.35),
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: const Key('assistant_send_button'),
                onTap: _canSubmit ? widget.onSend : null,
                child: SizedBox(
                  width: 38,
                  height: 38,
                  child: Center(
                    child: widget.isSending
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _onPrimary,
                            ),
                          )
                        : const Icon(
                            Icons.arrow_upward_rounded,
                            size: 19,
                            color: _onPrimary,
                          ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
