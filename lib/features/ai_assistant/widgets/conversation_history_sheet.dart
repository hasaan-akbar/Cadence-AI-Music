import 'package:flutter/material.dart';

import '../../../core/theme/app_text_styles.dart';
import '../models/assistant_conversation_model.dart';

/// Modal bottom sheet allowing the user to start a new AI Assistant
/// conversation, revisit previous persisted conversations, or delete them
/// (Phase 7.2).
class ConversationHistorySheet extends StatelessWidget {
  const ConversationHistorySheet({
    super.key,
    required this.conversations,
    required this.activeConversationId,
    required this.isLoading,
    required this.onCreateNew,
    required this.onSelectConversation,
    required this.onDeleteConversation,
  });

  final List<AssistantConversationModel> conversations;
  final String? activeConversationId;
  final bool isLoading;
  final VoidCallback onCreateNew;
  final ValueChanged<String?> onSelectConversation;
  final ValueChanged<AssistantConversationModel> onDeleteConversation;

  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _borderColor = Color(0xFF28283F);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _errorColor = Color(0xFFFFB4AB);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('assistant_conversation_history_sheet'),
      decoration: const BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        border: Border(top: BorderSide(color: _borderColor)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(top: 10, bottom: 12),
                decoration: BoxDecoration(
                  color: _textSecondary.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Conversations',
                      style: TextStyle(
                        fontFamily: AppFonts.display,
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: _textPrimary,
                      ),
                    ),
                  ),
                  FilledButton.icon(
                    key: const Key('assistant_sheet_new_conversation'),
                    style: FilledButton.styleFrom(
                      backgroundColor: _primaryViolet,
                      foregroundColor: _onPrimary,
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () {
                      Navigator.of(context).pop();
                      onCreateNew();
                    },
                    icon: const Icon(Icons.add_rounded, size: 17),
                    label: const Text('New Chat'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            const Divider(height: 1, color: _borderColor),
            Flexible(
              child: isLoading && conversations.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(28),
                      child: Center(
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _primaryViolet,
                        ),
                      ),
                    )
                  : conversations.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.forum_outlined,
                            size: 32,
                            color: _textSecondary.withValues(alpha: 0.6),
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'No saved conversation threads yet',
                            style: TextStyle(
                              fontFamily: AppFonts.interactive,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: _textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Start a new chat to organize discovery sessions by mood, artist, or playlist.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: AppFonts.primary,
                              fontSize: 12.5,
                              color: _textSecondary,
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
                      itemCount: conversations.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 6),
                      itemBuilder: (context, index) {
                        final conv = conversations[index];
                        final isSelected = conv.id == activeConversationId;
                        return Material(
                          color: isSelected
                              ? _primaryViolet.withValues(alpha: 0.14)
                              : _surfaceHigh,
                          borderRadius: BorderRadius.circular(12),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            key: Key('assistant_conversation_item_${conv.id}'),
                            onTap: () {
                              Navigator.of(context).pop();
                              onSelectConversation(conv.id);
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    isSelected
                                        ? Icons.chat_bubble_rounded
                                        : Icons.chat_bubble_outline_rounded,
                                    size: 18,
                                    color: isSelected
                                        ? _primaryViolet
                                        : _textSecondary,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          conv.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: AppFonts.interactive,
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w600,
                                            color: isSelected
                                                ? _primaryViolet
                                                : _textPrimary,
                                          ),
                                        ),
                                        if (conv.lastMessagePreview != null &&
                                            conv.lastMessagePreview!
                                                .trim()
                                                .isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            conv.lastMessagePreview!,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontFamily: AppFonts.primary,
                                              fontSize: 11.5,
                                              color: _textSecondary,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  IconButton(
                                    key: Key(
                                      'assistant_delete_conversation_${conv.id}',
                                    ),
                                    tooltip: 'Delete Conversation',
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () {
                                      Navigator.of(context).pop();
                                      onDeleteConversation(conv);
                                    },
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      size: 18,
                                      color: _errorColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
