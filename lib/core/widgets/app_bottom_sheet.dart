import 'package:flutter/material.dart';

import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';
import 'app_dialog.dart';

/// Reusable Cadence AI modal bottom sheet container aligned with `DESIGN.md`
/// and Stitch confirmation/modal sheets.
///
/// Supports direct composition via `AppBottomSheet(title: ..., child: ...)` as
/// well as static presentation helpers [AppBottomSheet.show],
/// [AppBottomSheet.showConfirmation], and [AppBottomSheet.showQueueOverwrite]
/// sharing the same confirmation components as [AppDialog].
class AppBottomSheet extends StatelessWidget {
  const AppBottomSheet({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.badgeLabel,
    this.showCloseButton = true,
  });

  final String title;
  final Widget child;
  final String? subtitle;
  final String? badgeLabel;
  final bool showCloseButton;

  /// Presents any custom content inside a styled [AppBottomSheet].
  static Future<T?> show<T>(
    BuildContext context, {
    required String title,
    required Widget child,
    String? subtitle,
    String? badgeLabel,
    bool showCloseButton = true,
    bool isScrollControlled = true,
    bool isDismissible = true,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: isScrollControlled,
      isDismissible: isDismissible,
      backgroundColor: isDark
          ? AppDialogTokens.surfaceContainer
          : theme.colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => AppBottomSheet(
        title: title,
        subtitle: subtitle,
        badgeLabel: badgeLabel,
        showCloseButton: showCloseButton,
        child: child,
      ),
    );
  }

  /// Presents a destructive or standard confirmation inside a modal bottom
  /// sheet reusing [AppConfirmationBody] (zero UI duplication with [AppDialog]).
  static Future<bool> showConfirmation(
    BuildContext context, {
    required String title,
    required String message,
    String confirmLabel = 'Confirm',
    String cancelLabel = 'Cancel',
    bool isDestructive = false,
    String? badgeLabel,
    String? contextTag,
    IconData? confirmIcon,
    List<AppDialogImpactItem> impactItems = const <AppDialogImpactItem>[],
    String? acknowledgementLabel,
    bool requireAcknowledgement = false,
    bool initialAcknowledged = false,
    Widget? extraContent,
    Key? confirmButtonKey,
    Key? cancelButtonKey,
    Key? acknowledgementKey,
    bool isDismissible = true,
  }) async {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      isDismissible: isDismissible,
      backgroundColor: isDark
          ? AppDialogTokens.surfaceHigh
          : theme.colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _ConfirmationBottomSheetBody(
        title: title,
        message: message,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
        isDestructive: isDestructive,
        badgeLabel: badgeLabel,
        contextTag: contextTag,
        confirmIcon: confirmIcon,
        impactItems: impactItems,
        acknowledgementLabel: acknowledgementLabel,
        requireAcknowledgement: requireAcknowledgement,
        initialAcknowledged: initialAcknowledged,
        extraContent: extraContent,
        confirmButtonKey: confirmButtonKey,
        cancelButtonKey: cancelButtonKey,
        acknowledgementKey: acknowledgementKey,
      ),
    );
    return result == true;
  }

  /// Presents the reusable Queue Overwrite choice sheet (SRS FR-AI-04, BR-004).
  static Future<QueueOverwriteAction> showQueueOverwrite(
    BuildContext context, {
    required String title,
    required String message,
    required bool hasExistingQueue,
    String kickerLabel = 'Live Queue Overwrite',
    String? statusTag,
    String? artworkUrl,
    String appendLabel = 'Append to Queue',
    String replaceLabel = 'Replace & Play',
    String singleLoadLabel = 'Load Queue',
    String cancelLabel = 'Cancel',
    Key? appendButtonKey,
    Key? replaceButtonKey,
    Key? cancelButtonKey,
    bool isDismissible = true,
  }) async {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final result = await showModalBottomSheet<QueueOverwriteAction>(
      context: context,
      isScrollControlled: true,
      isDismissible: isDismissible,
      backgroundColor: isDark
          ? AppDialogTokens.surfaceLow
          : theme.colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const _SheetDragHandle(),
              const SizedBox(height: 14),
              AppQueueOverwriteBody(
                title: title,
                message: message,
                hasExistingQueue: hasExistingQueue,
                kickerLabel: kickerLabel,
                statusTag: statusTag,
                artworkUrl: artworkUrl,
                appendLabel: appendLabel,
                replaceLabel: replaceLabel,
                singleLoadLabel: singleLoadLabel,
                cancelLabel: cancelLabel,
                appendButtonKey: appendButtonKey,
                replaceButtonKey: replaceButtonKey,
                cancelButtonKey: cancelButtonKey,
                onSelect: (action) => Navigator.of(sheetContext).pop(action),
              ),
            ],
          ),
        ),
      ),
    );
    return result ?? QueueOverwriteAction.cancel;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppDimensions.md,
          12,
          AppDimensions.md,
          AppDimensions.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const _SheetDragHandle(),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      if (badgeLabel != null &&
                          badgeLabel!.trim().isNotEmpty) ...<Widget>[
                        Text(
                          badgeLabel!.toUpperCase(),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: isDark
                                ? AppDialogTokens.primaryViolet
                                : theme.colorScheme.primary,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.9,
                          ),
                        ),
                        const SizedBox(height: 2),
                      ],
                      Text(
                        title,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontFamily: AppFonts.display,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (subtitle != null &&
                          subtitle!.trim().isNotEmpty) ...<Widget>[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: isDark
                                ? AppDialogTokens.textSecondary
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (showCloseButton)
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
              ],
            ),
            const SizedBox(height: AppDimensions.md),
            child,
          ],
        ),
      ),
    );
  }
}

class _ConfirmationBottomSheetBody extends StatefulWidget {
  const _ConfirmationBottomSheetBody({
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.isDestructive,
    this.badgeLabel,
    this.contextTag,
    this.confirmIcon,
    this.impactItems = const <AppDialogImpactItem>[],
    this.acknowledgementLabel,
    this.requireAcknowledgement = false,
    this.initialAcknowledged = false,
    this.extraContent,
    this.confirmButtonKey,
    this.cancelButtonKey,
    this.acknowledgementKey,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;
  final bool isDestructive;
  final String? badgeLabel;
  final String? contextTag;
  final IconData? confirmIcon;
  final List<AppDialogImpactItem> impactItems;
  final String? acknowledgementLabel;
  final bool requireAcknowledgement;
  final bool initialAcknowledged;
  final Widget? extraContent;
  final Key? confirmButtonKey;
  final Key? cancelButtonKey;
  final Key? acknowledgementKey;

  @override
  State<_ConfirmationBottomSheetBody> createState() =>
      _ConfirmationBottomSheetBodyState();
}

class _ConfirmationBottomSheetBodyState
    extends State<_ConfirmationBottomSheetBody> {
  late bool _acknowledged;

  @override
  void initState() {
    super.initState();
    _acknowledged =
        !widget.requireAcknowledgement || widget.initialAcknowledged;
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const _SheetDragHandle(),
            const SizedBox(height: 14),
            AppConfirmationBody(
              title: widget.title,
              message: widget.message,
              confirmLabel: widget.confirmLabel,
              cancelLabel: widget.cancelLabel,
              isDestructive: widget.isDestructive,
              badgeLabel: widget.badgeLabel,
              contextTag: widget.contextTag,
              confirmIcon: widget.confirmIcon,
              impactItems: widget.impactItems,
              acknowledgementLabel: widget.acknowledgementLabel,
              showAcknowledgementCheckbox: widget.acknowledgementLabel != null,
              acknowledged: _acknowledged,
              onAcknowledgementChanged: (v) =>
                  setState(() => _acknowledged = v),
              canConfirm: !widget.requireAcknowledgement || _acknowledged,
              extraContent: widget.extraContent,
              confirmButtonKey: widget.confirmButtonKey,
              cancelButtonKey: widget.cancelButtonKey,
              acknowledgementKey: widget.acknowledgementKey,
              onCancel: () => Navigator.of(context).pop(false),
              onConfirm: () => Navigator.of(context).pop(true),
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetDragHandle extends StatelessWidget {
  const _SheetDragHandle();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Container(
        width: 40,
        height: 4,
        decoration: BoxDecoration(
          color: isDark
              ? AppDialogTokens.borderSubtle
              : Theme.of(context).colorScheme.outlineVariant,
          borderRadius: BorderRadius.circular(999),
        ),
      ),
    );
  }
}
