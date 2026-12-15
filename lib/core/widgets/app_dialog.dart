import 'package:flutter/material.dart';

import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';
import 'app_network_image.dart';

/// Semantic tone for an individual row inside a confirmation dialog's impact
/// breakdown list (Stitch `cadence_ai_confirmation_dialogs`).
enum AppDialogImpactTone { destructive, info, safe }

/// Structured impact line item shown inside [AppDialog] or [AppBottomSheet]
/// before a user approves a high-impact or destructive operation.
class AppDialogImpactItem {
  const AppDialogImpactItem({
    required this.icon,
    required this.title,
    this.subtitle,
    this.metric,
    this.tone = AppDialogImpactTone.info,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? metric;
  final AppDialogImpactTone tone;
}

/// Resolution returned by [AppDialog.showQueueOverwrite] and
/// [AppBottomSheet.showQueueOverwrite] (SRS FR-AI-04, BR-004, Screen 10).
enum QueueOverwriteAction { cancel, append, replace }

/// Shared Cadence AI palette constants matching Stitch
/// `cadence_ai_confirmation_dialogs` and `DESIGN.md`.
abstract final class AppDialogTokens {
  static const Color surfaceLowest = Color(0xFF0D0D16);
  static const Color surfaceLow = Color(0xFF1B1B24);
  static const Color surfaceContainer = Color(0xFF1F1F28);
  static const Color surfaceHigh = Color(0xFF292933);
  static const Color surfaceHighest = Color(0xFF34343E);
  static const Color borderSubtle = Color(0xFF494454);
  static const Color primaryViolet = Color(0xFFD0BCFF);
  static const Color primaryContainer = Color(0xFFA078FF);
  static const Color onPrimary = Color(0xFF3C0091);
  static const Color secondaryBlue = Color(0xFFADC6FF);
  static const Color signalGreen = Color(0xFF4AE176);
  static const Color errorRose = Color(0xFFFFB4AB);
  static const Color onError = Color(0xFF690005);
  static const Color errorContainer = Color(0xFF93000A);
  static const Color onErrorContainer = Color(0xFFFFDAD6);
  static const Color textPrimary = Color(0xFFE4E1EE);
  static const Color textSecondary = Color(0xFFCBC3D7);
  static const Color textMuted = Color(0xFF958EA0);
}

/// Reusable Cadence AI confirmation dialog implementing Stitch
/// `cadence_ai_confirmation_dialogs` (SRS Screen 10, FR-AI-04, BR-017).
///
/// Supports:
/// - Standard and destructive confirmation themes with top accent bar and badge.
/// - Optional structured [impactItems] breakdown list showing exact affected
///   counts, sizes, or safety guarantees.
/// - Optional protective acknowledgement checkbox ([requireAcknowledgement])
///   that keeps destructive primary CTAs disabled until explicitly checked.
/// - Full compatibility with both dark and light themes and mobile safe areas.
class AppDialog extends StatefulWidget {
  const AppDialog({
    super.key,
    required this.title,
    required this.message,
    this.confirmLabel = 'Confirm',
    this.cancelLabel = 'Cancel',
    this.onConfirm,
    this.onCancel,
    this.isDestructive = false,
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
  final VoidCallback? onConfirm;
  final VoidCallback? onCancel;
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

  /// Presents a styled [AppDialog] and returns `true` only if the user
  /// explicitly confirms. Cancelling or dismissing returns `false`.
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
    bool barrierDismissible = true,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: barrierDismissible,
      builder: (_) => AppDialog(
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

  /// Presents the reusable Queue Overwrite confirmation dialog (Stitch
  /// `Live Queue Overwrite`, SRS FR-AI-04, BR-004, Screen 10).
  ///
  /// Returns [QueueOverwriteAction.append], [QueueOverwriteAction.replace], or
  /// [QueueOverwriteAction.cancel] when dismissed/cancelled.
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
    bool barrierDismissible = true,
  }) async {
    final result = await showDialog<QueueOverwriteAction>(
      context: context,
      barrierDismissible: barrierDismissible,
      builder: (_) => AppQueueOverwriteDialog(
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
      ),
    );
    return result ?? QueueOverwriteAction.cancel;
  }

  @override
  State<AppDialog> createState() => _AppDialogState();
}

class _AppDialogState extends State<AppDialog> {
  late bool _acknowledged;

  @override
  void initState() {
    super.initState();
    _acknowledged =
        !widget.requireAcknowledgement || widget.initialAcknowledged;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardColor = isDark
        ? AppDialogTokens.surfaceHigh
        : theme.colorScheme.surface;
    final borderColor = isDark
        ? AppDialogTokens.borderSubtle.withValues(alpha: 0.45)
        : theme.colorScheme.outlineVariant;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      elevation: 0,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: borderColor),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.55 : 0.18),
                blurRadius: 28,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // Top accent gradient strip matching Stitch reference
                Container(
                  height: 5,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: widget.isDestructive
                          ? const <Color>[
                              AppDialogTokens.errorRose,
                              AppDialogTokens.primaryContainer,
                              AppDialogTokens.errorRose,
                            ]
                          : const <Color>[
                              AppDialogTokens.primaryContainer,
                              AppDialogTokens.primaryViolet,
                              AppDialogTokens.secondaryBlue,
                            ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(18),
                  child: AppConfirmationBody(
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
                    showAcknowledgementCheckbox:
                        widget.acknowledgementLabel != null,
                    acknowledged: _acknowledged,
                    onAcknowledgementChanged: (value) {
                      setState(() => _acknowledged = value);
                    },
                    canConfirm: !widget.requireAcknowledgement || _acknowledged,
                    extraContent: widget.extraContent,
                    confirmButtonKey: widget.confirmButtonKey,
                    cancelButtonKey: widget.cancelButtonKey,
                    acknowledgementKey: widget.acknowledgementKey,
                    onCancel: () {
                      widget.onCancel?.call();
                      Navigator.of(context).pop(false);
                    },
                    onConfirm: () {
                      widget.onConfirm?.call();
                      Navigator.of(context).pop(true);
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Reusable confirmation body shared by [AppDialog] and
/// [AppBottomSheet.showConfirmation] to avoid duplicating confirmation layouts.
class AppConfirmationBody extends StatelessWidget {
  const AppConfirmationBody({
    super.key,
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.isDestructive,
    required this.onCancel,
    required this.onConfirm,
    this.badgeLabel,
    this.contextTag,
    this.confirmIcon,
    this.impactItems = const <AppDialogImpactItem>[],
    this.acknowledgementLabel,
    this.showAcknowledgementCheckbox = false,
    this.acknowledged = true,
    this.onAcknowledgementChanged,
    this.canConfirm = true,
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
  final VoidCallback onCancel;
  final VoidCallback onConfirm;
  final String? badgeLabel;
  final String? contextTag;
  final IconData? confirmIcon;
  final List<AppDialogImpactItem> impactItems;
  final String? acknowledgementLabel;
  final bool showAcknowledgementCheckbox;
  final bool acknowledged;
  final ValueChanged<bool>? onAcknowledgementChanged;
  final bool canConfirm;
  final Widget? extraContent;
  final Key? confirmButtonKey;
  final Key? cancelButtonKey;
  final Key? acknowledgementKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final resolvedBadge =
        badgeLabel ??
        (isDestructive ? 'Irreversible Operation' : 'Confirmation Required');

    final Color badgeBg = isDestructive
        ? (isDark
              ? AppDialogTokens.errorContainer
              : theme.colorScheme.errorContainer)
        : (isDark
              ? AppDialogTokens.primaryContainer.withValues(alpha: 0.22)
              : theme.colorScheme.primaryContainer);
    final Color badgeFg = isDestructive
        ? (isDark
              ? AppDialogTokens.onErrorContainer
              : theme.colorScheme.onErrorContainer)
        : (isDark ? AppDialogTokens.primaryViolet : theme.colorScheme.primary);

    final Color primaryBg = isDestructive
        ? (isDark ? AppDialogTokens.errorRose : theme.colorScheme.error)
        : AppDialogTokens.primaryContainer;
    final Color primaryFg = isDestructive
        ? (isDark ? AppDialogTokens.onError : theme.colorScheme.onError)
        : AppDialogTokens.onPrimary;

    final Color cancelBg = isDark
        ? AppDialogTokens.surfaceHighest
        : theme.colorScheme.surfaceContainerHighest;
    final Color cancelFg = isDark
        ? AppDialogTokens.textPrimary
        : theme.colorScheme.onSurface;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Warning / confirmation badge row
        Row(
          children: <Widget>[
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      isDestructive
                          ? Icons.warning_rounded
                          : Icons.verified_user_outlined,
                      size: 14,
                      color: badgeFg,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        resolvedBadge.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.9,
                          color: badgeFg,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (contextTag != null &&
                contextTag!.trim().isNotEmpty) ...<Widget>[
              const SizedBox(width: 8),
              Text(
                contextTag!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: isDark
                      ? AppDialogTokens.textMuted
                      : theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),

        // Editorial Serif Title
        Text(
          title,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontFamily: AppFonts.display,
            fontWeight: FontWeight.w700,
            color: isDark
                ? AppDialogTokens.textPrimary
                : theme.colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 8),

        // Description
        Text(
          message,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: isDark
                ? AppDialogTokens.textSecondary
                : theme.colorScheme.onSurfaceVariant,
            height: 1.45,
          ),
        ),

        if (impactItems.isNotEmpty) ...<Widget>[
          const SizedBox(height: 14),
          for (var i = 0; i < impactItems.length; i++) ...<Widget>[
            _ImpactBreakdownTile(item: impactItems[i], isDark: isDark),
            if (i < impactItems.length - 1) const SizedBox(height: 8),
          ],
        ],

        if (extraContent != null) ...<Widget>[
          const SizedBox(height: 12),
          extraContent!,
        ],

        if (showAcknowledgementCheckbox &&
            acknowledgementLabel != null) ...<Widget>[
          const SizedBox(height: 14),
          InkWell(
            key:
                acknowledgementKey ??
                const Key('app_dialog_acknowledgement_checkbox'),
            onTap: onAcknowledgementChanged == null
                ? null
                : () => onAcknowledgementChanged!(!acknowledged),
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isDark
                    ? AppDialogTokens.surfaceContainer
                    : theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: acknowledged
                      ? (isDestructive
                            ? AppDialogTokens.errorRose.withValues(alpha: 0.45)
                            : AppDialogTokens.primaryViolet.withValues(
                                alpha: 0.45,
                              ))
                      : (isDark
                            ? AppDialogTokens.borderSubtle.withValues(
                                alpha: 0.4,
                              )
                            : theme.colorScheme.outlineVariant),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: acknowledged
                          ? primaryBg
                          : (isDark
                                ? AppDialogTokens.surfaceHighest
                                : theme.colorScheme.surface),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: acknowledged
                            ? primaryBg
                            : (isDark
                                  ? AppDialogTokens.borderSubtle
                                  : theme.colorScheme.outline),
                      ),
                    ),
                    child: acknowledged
                        ? Icon(Icons.check_rounded, size: 16, color: primaryFg)
                        : null,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      acknowledgementLabel!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isDark
                            ? AppDialogTokens.textPrimary
                            : theme.colorScheme.onSurface,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],

        const SizedBox(height: 18),

        // Primary CTA (48dp ergonomic target)
        SizedBox(
          height: 48,
          child: FilledButton(
            key: confirmButtonKey,
            onPressed: canConfirm ? onConfirm : null,
            style: FilledButton.styleFrom(
              backgroundColor: primaryBg,
              foregroundColor: primaryFg,
              disabledBackgroundColor: primaryBg.withValues(alpha: 0.32),
              disabledForegroundColor: primaryFg.withValues(alpha: 0.55),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (confirmIcon != null || isDestructive) ...<Widget>[
                  Icon(confirmIcon ?? Icons.delete_forever_rounded, size: 19),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    confirmLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
        const SizedBox(height: 8),

        // Secondary Cancel CTA (48dp ergonomic target)
        SizedBox(
          height: 48,
          child: TextButton(
            key: cancelButtonKey,
            onPressed: onCancel,
            style: TextButton.styleFrom(
              backgroundColor: cancelBg,
              foregroundColor: cancelFg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
              ),
            ),
            child: Text(
              cancelLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
            ),
          ),
        ),
      ],
    );
  }
}

class _ImpactBreakdownTile extends StatelessWidget {
  const _ImpactBreakdownTile({required this.item, required this.isDark});

  final AppDialogImpactItem item;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final Color iconBg;
    final Color accentColor;
    switch (item.tone) {
      case AppDialogImpactTone.destructive:
        iconBg = AppDialogTokens.errorContainer.withValues(alpha: 0.55);
        accentColor = AppDialogTokens.errorRose;
      case AppDialogImpactTone.info:
        iconBg = isDark
            ? AppDialogTokens.surfaceHighest
            : theme.colorScheme.secondaryContainer;
        accentColor = isDark
            ? AppDialogTokens.secondaryBlue
            : theme.colorScheme.secondary;
      case AppDialogImpactTone.safe:
        iconBg = isDark
            ? AppDialogTokens.surfaceHighest
            : AppDialogTokens.signalGreen.withValues(alpha: 0.16);
        accentColor = AppDialogTokens.signalGreen;
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isDark
            ? AppDialogTokens.surfaceLowest
            : theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(item.icon, size: 19, color: accentColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? AppDialogTokens.textPrimary
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                    if (item.metric != null &&
                        item.metric!.trim().isNotEmpty) ...<Widget>[
                      const SizedBox(width: 8),
                      Text(
                        item.metric!,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: accentColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
                if (item.subtitle != null &&
                    item.subtitle!.trim().isNotEmpty) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    item.subtitle!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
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
        ],
      ),
    );
  }
}

/// Reusable Queue Overwrite dialog implementing the Stitch
/// `Live Queue Overwrite` card (SRS FR-AI-04, BR-004, Screen 10).
class AppQueueOverwriteDialog extends StatelessWidget {
  const AppQueueOverwriteDialog({
    super.key,
    required this.title,
    required this.message,
    required this.hasExistingQueue,
    this.kickerLabel = 'Live Queue Overwrite',
    this.statusTag,
    this.artworkUrl,
    this.appendLabel = 'Append to Queue',
    this.replaceLabel = 'Replace & Play',
    this.singleLoadLabel = 'Load Queue',
    this.cancelLabel = 'Cancel',
    this.appendButtonKey,
    this.replaceButtonKey,
    this.cancelButtonKey,
  });

  final String title;
  final String message;
  final bool hasExistingQueue;
  final String kickerLabel;
  final String? statusTag;
  final String? artworkUrl;
  final String appendLabel;
  final String replaceLabel;
  final String singleLoadLabel;
  final String cancelLabel;
  final Key? appendButtonKey;
  final Key? replaceButtonKey;
  final Key? cancelButtonKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardColor = isDark
        ? AppDialogTokens.surfaceLow
        : theme.colorScheme.surface;
    final borderColor = isDark
        ? AppDialogTokens.borderSubtle.withValues(alpha: 0.45)
        : theme.colorScheme.outlineVariant;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      elevation: 0,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: borderColor),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.5 : 0.16),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: SingleChildScrollView(
            child: AppQueueOverwriteBody(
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
              onSelect: (action) => Navigator.of(context).pop(action),
            ),
          ),
        ),
      ),
    );
  }
}

/// Reusable queue-overwrite confirmation layout shared by
/// [AppQueueOverwriteDialog] and [AppBottomSheet.showQueueOverwrite].
class AppQueueOverwriteBody extends StatelessWidget {
  const AppQueueOverwriteBody({
    super.key,
    required this.title,
    required this.message,
    required this.hasExistingQueue,
    required this.onSelect,
    this.kickerLabel = 'Live Queue Overwrite',
    this.statusTag,
    this.artworkUrl,
    this.appendLabel = 'Append to Queue',
    this.replaceLabel = 'Replace & Play',
    this.singleLoadLabel = 'Load Queue',
    this.cancelLabel = 'Cancel',
    this.appendButtonKey,
    this.replaceButtonKey,
    this.cancelButtonKey,
  });

  final String title;
  final String message;
  final bool hasExistingQueue;
  final ValueChanged<QueueOverwriteAction> onSelect;
  final String kickerLabel;
  final String? statusTag;
  final String? artworkUrl;
  final String appendLabel;
  final String replaceLabel;
  final String singleLoadLabel;
  final String cancelLabel;
  final Key? appendButtonKey;
  final Key? replaceButtonKey;
  final Key? cancelButtonKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cleanArt = artworkUrl?.trim() ?? '';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Kicker & Status Tag
        Row(
          children: <Widget>[
            Icon(
              Icons.queue_music_rounded,
              size: 18,
              color: isDark
                  ? AppDialogTokens.primaryViolet
                  : theme.colorScheme.primary,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                kickerLabel.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: isDark
                      ? AppDialogTokens.primaryViolet
                      : theme.colorScheme.primary,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
            ),
            if (statusTag != null && statusTag!.trim().isNotEmpty) ...<Widget>[
              const SizedBox(width: 8),
              Text(
                statusTag!,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: isDark
                      ? AppDialogTokens.textSecondary
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),

        // Media preview + title & message
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: isDark
                    ? AppDialogTokens.surfaceHighest
                    : theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
              ),
              clipBehavior: Clip.antiAlias,
              child: cleanArt.isNotEmpty
                  ? AppNetworkImage(
                      imageUrl: cleanArt,
                      width: 48,
                      height: 48,
                      borderRadius: 10,
                    )
                  : Icon(
                      Icons.library_music_rounded,
                      color: isDark
                          ? AppDialogTokens.primaryViolet
                          : theme.colorScheme.primary,
                      size: 24,
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontFamily: AppFonts.display,
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? AppDialogTokens.textPrimary
                          : theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    message,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isDark
                          ? AppDialogTokens.textSecondary
                          : theme.colorScheme.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Dual side-by-side actions when queue exists, or single primary load
        if (hasExistingQueue)
          Row(
            children: <Widget>[
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: FilledButton.tonal(
                    key: appendButtonKey,
                    onPressed: () => onSelect(QueueOverwriteAction.append),
                    style: FilledButton.styleFrom(
                      backgroundColor: isDark
                          ? AppDialogTokens.surfaceHigh
                          : theme.colorScheme.surfaceContainerHighest,
                      foregroundColor: isDark
                          ? AppDialogTokens.textPrimary
                          : theme.colorScheme.onSurface,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        const Icon(Icons.playlist_add_rounded, size: 17),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            appendLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: FilledButton(
                    key: replaceButtonKey,
                    onPressed: () => onSelect(QueueOverwriteAction.replace),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppDialogTokens.primaryContainer,
                      foregroundColor: AppDialogTokens.onPrimary,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        const Icon(Icons.play_circle_outline_rounded, size: 17),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            replaceLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          )
        else
          SizedBox(
            height: 46,
            child: FilledButton.icon(
              key: appendButtonKey ?? replaceButtonKey,
              onPressed: () => onSelect(QueueOverwriteAction.replace),
              style: FilledButton.styleFrom(
                backgroundColor: AppDialogTokens.primaryContainer,
                foregroundColor: AppDialogTokens.onPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.play_circle_outline_rounded, size: 18),
              label: Text(
                singleLoadLabel,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),

        const SizedBox(height: 8),
        SizedBox(
          height: 40,
          child: TextButton(
            key: cancelButtonKey,
            onPressed: () => onSelect(QueueOverwriteAction.cancel),
            child: Text(cancelLabel),
          ),
        ),
      ],
    );
  }
}
